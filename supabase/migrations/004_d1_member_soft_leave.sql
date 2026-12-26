-- =============================================================================
-- Migration 004 [D1]: Üye Ayrılma (Soft Leave) ve Geçmiş Harcama Koruması
-- Üye silindiğinde geçmiş harcamaların ve bakiyelerin yok olmaması için
-- ON DELETE CASCADE -> ON DELETE RESTRICT yapılır ve left_at ile soft leave
-- uygulanır. Bakiyesi kuruş bazında 0 olmayan üye gruptan çıkarılamaz.
-- =============================================================================

alter table public.group_members
  add column if not exists left_at timestamptz;

-- group_members(id) referanslı ON DELETE CASCADE FK'larını ON DELETE RESTRICT ile değiştir.
do $$
declare
  v_rec record;
begin
  for v_rec in
    select
      c.conname,
      c.conrelid::regclass as tbl
    from pg_constraint c
    where c.contype = 'f'
      and c.confrelid = 'public.group_members'::regclass
      and c.conrelid in (
        'public.expenses'::regclass,
        'public.expense_splits'::regclass,
        'public.settlement_requests'::regclass
      )
  loop
    execute format('alter table %s drop constraint %I', v_rec.tbl, v_rec.conname);
  end loop;
end $$;

alter table public.expenses
  add constraint expenses_payer_member_id_fkey
  foreign key (payer_member_id) references public.group_members (id) on delete restrict;

alter table public.expense_splits
  add constraint expense_splits_member_id_fkey
  foreign key (member_id) references public.group_members (id) on delete restrict;

alter table public.settlement_requests
  add constraint settlement_requests_from_member_id_fkey
  foreign key (from_member_id) references public.group_members (id) on delete restrict;

alter table public.settlement_requests
  add constraint settlement_requests_to_member_id_fkey
  foreign key (to_member_id) references public.group_members (id) on delete restrict;

-- Aktif üyelik kontrolü (ayrılan üyeler left_at is not null).
create or replace function public.is_group_member(p_group_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.group_members gm
    where gm.group_id = p_group_id
      and gm.user_id = auth.uid()
      and gm.left_at is null
  );
$$;

-- Davet koduyla yeniden katılma: Daha önce ayrılmışsa kaydı yeniden aktifleştir.
create or replace function public.join_group_by_invite_code(p_invite_code text)
returns public.groups
language plpgsql
security definer
set search_path = public
as $$
declare
  v_group public.groups;
  v_profile public.profiles;
  v_existing public.group_members;
  v_display_name text;
begin
  if auth.uid() is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  select * into v_group
  from public.groups
  where upper(invite_code) = upper(trim(p_invite_code))
  limit 1;

  if v_group.id is null then
    raise exception 'Bu davet koduna sahip bir grup bulunamadı.';
  end if;

  select * into v_profile
  from public.profiles
  where id = auth.uid();

  v_display_name := coalesce(nullif(trim(v_profile.full_name), ''), 'Üye');

  select * into v_existing
  from public.group_members
  where group_id = v_group.id
    and user_id = auth.uid()
  for update;

  if v_existing.id is null then
    insert into public.group_members (group_id, user_id, display_name, is_guest)
    values (v_group.id, auth.uid(), v_display_name, false);

    insert into public.activity_logs (group_id, actor_name, action_type, description)
    values (
      v_group.id,
      v_display_name,
      'member_joined',
      v_display_name || ' davet koduyla gruba katıldı.'
    );
  elsif v_existing.left_at is not null then
    update public.group_members
    set left_at = null,
        display_name = v_display_name
    where id = v_existing.id;

    insert into public.activity_logs (group_id, actor_name, action_type, description)
    values (
      v_group.id,
      v_display_name,
      'member_joined',
      v_display_name || ' gruba yeniden katıldı.'
    );
  end if;

  return v_group;
end;
$$;

-- İstemciden doğrudan fiziksel silmeyi kapat; tüm çıkışlar RPC üzerinden yapılır.
drop policy if exists "group_members_delete_member" on public.group_members;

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
  v_member public.group_members;
  v_paid_kurus bigint;
  v_share_kurus bigint;
  v_net_kurus bigint;
  v_pending_count int;
  v_actor_name text;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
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
    and e.payer_member_id = p_member_id;

  select coalesce(sum(round(es.share_amount * 100)::bigint), 0)
    into v_share_kurus
  from public.expense_splits es
  inner join public.expenses e on e.id = es.expense_id
  where e.group_id = p_group_id
    and es.member_id = p_member_id;

  v_net_kurus := v_paid_kurus - v_share_kurus;

  if v_net_kurus > 0 then
    raise exception 'Bu üyenin grupta % TL alacağı olduğu için çıkarılamaz. Önce hesaplaşmayı tamamlayın.',
      to_char(v_net_kurus / 100.0, 'FM999999990.00');
  elsif v_net_kurus < 0 then
    raise exception 'Bu üyenin grupta % TL borcu olduğu için çıkarılamaz. Önce hesaplaşmayı tamamlayın.',
      to_char((-v_net_kurus) / 100.0, 'FM999999990.00');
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
  )
  values (
    p_group_id,
    coalesce(v_actor_name, 'Üye'),
    'member_left',
    v_member.display_name || ' gruptan ayrıldı.'
  );
end;
$$;

grant execute on function public.leave_or_remove_group_member(uuid, uuid) to authenticated;
