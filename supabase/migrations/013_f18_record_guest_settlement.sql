-- =============================================================================
-- Migration 013 [F18]: Misafir Ödemesini Alacaklı Kaydeder (K6)
-- Borçlu üye aktif misafir (is_guest = true, user_id is null) ise ödemeyi
-- yalnızca ilgili alacaklı üye (to_member_id.user_id = auth.uid()) veya
-- alacaklı da misafirse grup kurucusu (groups.created_by = auth.uid())
-- kaydedebilir. Kısmi veya tam ödeme tek transaction içinde kuruş denk
-- expenses + expense_splits + activity_logs kayıtlarıyla yazılır.
-- =============================================================================

create or replace function public.record_guest_settlement(
  p_group_id uuid,
  p_from_member_id uuid,
  p_to_member_id uuid,
  p_amount numeric(12, 2)
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_group public.groups;
  v_from_member public.group_members;
  v_to_member public.group_members;
  v_amount_kurus bigint;
  v_debtor_paid bigint;
  v_debtor_share bigint;
  v_creditor_paid bigint;
  v_creditor_share bigint;
  v_debtor_debt bigint;
  v_creditor_credit bigint;
  v_pending_from bigint;
  v_pending_to bigint;
  v_open_debt_kurus bigint;
  v_is_partial boolean;
  v_actor_name text;
  v_expense_id uuid;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  if p_from_member_id = p_to_member_id then
    raise exception 'Aynı üye için ödeme kaydı oluşturulamaz.';
  end if;

  select * into v_group
  from public.groups
  where id = p_group_id
  for update;

  if v_group.id is null then
    raise exception 'Grup bulunamadı.';
  end if;

  select * into v_from_member
  from public.group_members
  where id = p_from_member_id
    and group_id = p_group_id
  for update;

  if v_from_member.id is null then
    raise exception 'Borçlu üye bu grupta bulunamadı.';
  end if;

  if v_from_member.left_at is not null then
    raise exception 'Ayrılmış bir misafir üye için ödeme kaydedilemez.';
  end if;

  if not v_from_member.is_guest or v_from_member.user_id is not null then
    raise exception 'Bu işlem yalnızca misafir borçlular için kullanılabilir.';
  end if;

  select * into v_to_member
  from public.group_members
  where id = p_to_member_id
    and group_id = p_group_id
  for update;

  if v_to_member.id is null then
    raise exception 'Alacaklı üye bu grupta bulunamadı.';
  end if;

  if v_to_member.left_at is not null then
    raise exception 'Ayrılmış bir alacaklı üye için ödeme kaydedilemez.';
  end if;

  if v_to_member.user_id is not null then
    if v_to_member.user_id <> v_uid then
      raise exception 'Misafir ödemesini yalnızca ilgili alacaklı üye kaydedebilir.';
    end if;
  else
    if v_group.created_by <> v_uid then
      raise exception 'Misafir alacaklı adına ödemeyi yalnızca grup kurucusu kaydedebilir.';
    end if;
  end if;

  if p_amount is null then
    raise exception 'Ödeme tutarı sıfırdan büyük olmalıdır.';
  end if;

  v_amount_kurus := round(p_amount * 100)::bigint;
  if v_amount_kurus <= 0 then
    raise exception 'Ödeme tutarı sıfırdan büyük olmalıdır.';
  end if;

  select coalesce(sum(round(e.total_amount * 100)::bigint), 0)
    into v_debtor_paid
  from public.expenses e
  where e.group_id = p_group_id
    and e.payer_member_id = p_from_member_id
    and e.deleted_at is null;

  select coalesce(sum(round(es.share_amount * 100)::bigint), 0)
    into v_debtor_share
  from public.expense_splits es
  inner join public.expenses e on e.id = es.expense_id
  where e.group_id = p_group_id
    and es.member_id = p_from_member_id
    and e.deleted_at is null;

  select coalesce(sum(round(e.total_amount * 100)::bigint), 0)
    into v_creditor_paid
  from public.expenses e
  where e.group_id = p_group_id
    and e.payer_member_id = p_to_member_id
    and e.deleted_at is null;

  select coalesce(sum(round(es.share_amount * 100)::bigint), 0)
    into v_creditor_share
  from public.expense_splits es
  inner join public.expenses e on e.id = es.expense_id
  where e.group_id = p_group_id
    and es.member_id = p_to_member_id
    and e.deleted_at is null;

  v_debtor_debt := greatest(v_debtor_share - v_debtor_paid, 0);
  v_creditor_credit := greatest(v_creditor_paid - v_creditor_share, 0);

  select coalesce(sum(round(sr.amount * 100)::bigint), 0)
    into v_pending_from
  from public.settlement_requests sr
  where sr.group_id = p_group_id
    and sr.status = 'pending'
    and sr.from_member_id = p_from_member_id;

  select coalesce(sum(round(sr.amount * 100)::bigint), 0)
    into v_pending_to
  from public.settlement_requests sr
  where sr.group_id = p_group_id
    and sr.status = 'pending'
    and sr.to_member_id = p_to_member_id;

  v_open_debt_kurus := least(
    greatest(v_debtor_debt - v_pending_from, 0),
    greatest(v_creditor_credit - v_pending_to, 0)
  );

  if v_open_debt_kurus <= 0 then
    raise exception 'Aktif bir açık borç bulunmuyor.';
  end if;

  if v_amount_kurus > v_open_debt_kurus then
    raise exception 'Ödeme tutarı kalan borç tutarından (% TL) büyük olamaz.',
      to_char(v_open_debt_kurus / 100.0, 'FM999999990.00');
  end if;

  v_is_partial := v_amount_kurus < v_open_debt_kurus;

  select coalesce(nullif(trim(p.full_name), ''), 'Üye')
    into v_actor_name
  from public.profiles p
  where p.id = v_uid;
  v_actor_name := coalesce(v_actor_name, 'Üye');

  insert into public.expenses (
    group_id,
    payer_member_id,
    title,
    total_amount,
    category,
    split_type,
    date,
    is_settlement,
    created_by
  ) values (
    p_group_id,
    p_from_member_id,
    case when v_is_partial then 'Kısmi Misafir Ödemesi' else 'Misafir Ödemesi' end,
    round(v_amount_kurus / 100.0, 2),
    'Mahsuplaşma',
    'custom',
    now(),
    true,
    v_uid
  )
  returning id into v_expense_id;

  insert into public.expense_splits (
    expense_id,
    member_id,
    share_amount
  ) values (
    v_expense_id,
    p_to_member_id,
    round(v_amount_kurus / 100.0, 2)
  );

  insert into public.activity_logs (
    group_id,
    actor_name,
    action_type,
    description,
    amount
  ) values (
    p_group_id,
    v_actor_name,
    'guest_settlement_recorded',
    case
      when v_is_partial then
        v_actor_name || ', ' || v_from_member.display_name || ' için kısmi misafir ödemesi kaydetti.'
      else
        v_actor_name || ', ' || v_from_member.display_name || ' için misafir ödemesi kaydetti.'
    end,
    round(v_amount_kurus / 100.0, 2)
  );

  return v_expense_id;
end;
$$;

grant execute on function public.record_guest_settlement(uuid, uuid, uuid, numeric) to authenticated;
