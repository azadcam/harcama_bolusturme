-- =============================================================================
-- Migration 010 [F6]: Gruptan Ayrılma, Kurucu Devri ve Bakiye Kontrollü Arşivleme
-- 1. transfer_group_ownership: yalnızca kurucu, aktif misafir olmayan üyeye devir.
-- 2. archive_group: yalnızca kurucu, tüm üyelerin net bakiyesi kuruş bazında 0
--    ve bekleyen ödeme talebi yokken arşivleme.
-- 3. leave_or_remove_group_member: D1/D4 bakiye kontrolü korunarak, başka aktif
--    üye varken kurucunun devretmeden ayrılması engellenir.
-- =============================================================================

create or replace function public.transfer_group_ownership(
  target_group_id uuid,
  new_owner_user_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_group public.groups;
  v_new_owner_name text;
  v_actor_name text;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  select * into v_group
  from public.groups
  where id = target_group_id
  for update;

  if v_group.id is null then
    raise exception 'Grup bulunamadı.';
  end if;

  if v_group.created_by <> v_uid then
    raise exception 'Kuruculuğu yalnızca mevcut grup kurucusu devredebilir.';
  end if;

  if new_owner_user_id is null or new_owner_user_id = v_uid then
    raise exception 'Kuruculuk devri için farklı bir aktif üye seçin.';
  end if;

  select gm.display_name
    into v_new_owner_name
  from public.group_members gm
  where gm.group_id = target_group_id
    and gm.user_id = new_owner_user_id
    and gm.left_at is null
    and gm.is_guest = false
  limit 1;

  if not found then
    raise exception 'Kuruculuk yalnızca aktif ve kayıtlı bir grup üyesine devredilebilir.';
  end if;

  update public.groups
  set created_by = new_owner_user_id
  where id = target_group_id;

  select coalesce(nullif(trim(p.full_name), ''), 'Üye')
    into v_actor_name
  from public.profiles p
  where p.id = v_uid;
  v_actor_name := coalesce(v_actor_name, 'Üye');

  insert into public.activity_logs (
    group_id,
    actor_name,
    action_type,
    description
  ) values (
    target_group_id,
    v_actor_name,
    'ownership_transferred',
    v_actor_name || ', grup kuruculuğunu ' || coalesce(v_new_owner_name, 'Üye') || ' kişisine devretti.'
  );
end;
$$;

create or replace function public.archive_group(
  target_group_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_group public.groups;
  v_pending_count int;
  v_unsettled_count int;
  v_actor_name text;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  select * into v_group
  from public.groups
  where id = target_group_id
  for update;

  if v_group.id is null then
    raise exception 'Grup bulunamadı.';
  end if;

  if v_group.created_by <> v_uid then
    raise exception 'Grubu yalnızca grup kurucusu arşivleyebilir.';
  end if;

  select count(*)::int into v_pending_count
  from public.settlement_requests sr
  where sr.group_id = target_group_id
    and sr.status = 'pending';

  if v_pending_count > 0 then
    raise exception 'Grupta bekleyen ödeme talepleri bulunduğu için grup arşivlenemez.';
  end if;

  select count(*)::int into v_unsettled_count
  from (
    select
      gm.id,
      coalesce((
        select sum(round(e.total_amount * 100)::bigint)
        from public.expenses e
        where e.group_id = target_group_id
          and e.payer_member_id = gm.id
          and e.deleted_at is null
      ), 0)
      -
      coalesce((
        select sum(round(es.share_amount * 100)::bigint)
        from public.expense_splits es
        inner join public.expenses e on e.id = es.expense_id
        where e.group_id = target_group_id
          and es.member_id = gm.id
          and e.deleted_at is null
      ), 0) as net_kurus
    from public.group_members gm
    where gm.group_id = target_group_id
  ) balances
  where balances.net_kurus <> 0;

  if v_unsettled_count > 0 then
    raise exception 'Grupta kapatılmamış bakiyeler bulunduğu için grup arşivlenemez. Önce tüm borçları sıfırlayın.';
  end if;

  update public.groups
  set is_archived = true
  where id = target_group_id;

  select coalesce(nullif(trim(p.full_name), ''), 'Üye')
    into v_actor_name
  from public.profiles p
  where p.id = v_uid;
  v_actor_name := coalesce(v_actor_name, 'Üye');

  insert into public.activity_logs (
    group_id,
    actor_name,
    action_type,
    description
  ) values (
    target_group_id,
    v_actor_name,
    'group_archived',
    v_actor_name || ' grubu arşivledi.'
  );
end;
$$;

create or replace function public.leave_or_remove_group_member(
  p_group_id uuid,
  p_member_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_group public.groups;
  v_member public.group_members;
  v_paid_kurus bigint;
  v_share_kurus bigint;
  v_net_kurus bigint;
  v_pending_count int;
  v_other_active_count int;
  v_actor_name text;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  select * into v_group
  from public.groups
  where id = p_group_id
  for update;

  if v_group.id is null then
    raise exception 'Grup bulunamadı.';
  end if;

  if not (public.is_group_member(p_group_id) or public.is_group_creator(p_group_id)) then
    raise exception 'Bu grupta üye çıkarma yetkiniz yok.';
  end if;

  select * into v_member
  from public.group_members
  where id = p_member_id
    and group_id = p_group_id
  for update;

  if v_member.id is null then
    raise exception 'Üye bu grupta bulunamadı.';
  end if;

  if v_member.left_at is not null then
    raise exception 'Bu üye zaten gruptan ayrılmış.';
  end if;

  select count(*)::int into v_pending_count
  from public.settlement_requests sr
  where sr.group_id = p_group_id
    and sr.status = 'pending'
    and (sr.from_member_id = p_member_id or sr.to_member_id = p_member_id);

  if v_pending_count > 0 then
    raise exception 'Bu üyenin bekleyen ödeme talebi bulunduğu için gruptan ayrılamaz.';
  end if;

  select coalesce(sum(round(e.total_amount * 100)::bigint), 0)
    into v_paid_kurus
  from public.expenses e
  where e.group_id = p_group_id
    and e.payer_member_id = p_member_id
    and e.deleted_at is null;

  select coalesce(sum(round(es.share_amount * 100)::bigint), 0)
    into v_share_kurus
  from public.expense_splits es
  inner join public.expenses e on e.id = es.expense_id
  where e.group_id = p_group_id
    and es.member_id = p_member_id
    and e.deleted_at is null;

  v_net_kurus := v_paid_kurus - v_share_kurus;

  if v_net_kurus > 0 then
    raise exception 'Bu üyenin grupta % TL alacağı olduğu için çıkarılamaz. Önce hesaplaşmayı tamamlayın.',
      to_char(v_net_kurus / 100.0, 'FM999999990.00');
  elsif v_net_kurus < 0 then
    raise exception 'Bu üyenin grupta % TL borcu olduğu için çıkarılamaz. Önce hesaplaşmayı tamamlayın.',
      to_char((-v_net_kurus) / 100.0, 'FM999999990.00');
  end if;

  if v_member.user_id is not null and v_member.user_id = v_group.created_by then
    select count(*)::int into v_other_active_count
    from public.group_members gm
    where gm.group_id = p_group_id
      and gm.left_at is null
      and gm.id <> p_member_id;

    if v_other_active_count > 0 then
      raise exception 'Grupta başka aktif üyeler varken kurucu gruptan ayrılamaz. Önce kuruculuğu başka bir üyeye devredin.';
    end if;
  end if;

  update public.group_members
  set left_at = now()
  where id = p_member_id;

  select coalesce(nullif(trim(p.full_name), ''), 'Üye')
    into v_actor_name
  from public.profiles p
  where p.id = v_uid;

  insert into public.activity_logs (
    group_id,
    actor_name,
    action_type,
    description
  ) values (
    p_group_id,
    coalesce(v_actor_name, 'Üye'),
    'member_left',
    v_member.display_name || ' gruptan ayrıldı.'
  );
end;
$$;

grant execute on function public.transfer_group_ownership(uuid, uuid) to authenticated;
grant execute on function public.archive_group(uuid) to authenticated;
grant execute on function public.leave_or_remove_group_member(uuid, uuid) to authenticated;
