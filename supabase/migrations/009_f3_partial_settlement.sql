-- =============================================================================
-- Migration 009 [F3]: Kısmi Ödeme (Partial Settlement) Desteği
-- create_settlement_request RPC'si borçlunun mevcut açık borcundan büyük
-- olmayan pozitif tutar (0 < tutar <= kalan borç) için ödeme talebi açmasını
-- sağlar. approve_settlement_request D5 yetki ve eşzamanlılık kurallarını
-- koruyarak yalnızca onaylanan kısmi tutar kadar mahsuplaşma yazar.
-- =============================================================================

create or replace function public.create_settlement_request(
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
  v_remaining_limit bigint;
  v_actor_name text;
  v_request_id uuid;
  v_is_partial boolean;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  if not public.is_group_member(p_group_id) then
    raise exception 'Bu grupta ödeme talebi oluşturma yetkiniz yok.';
  end if;

  if p_from_member_id = p_to_member_id then
    raise exception 'Kendinize ödeme talebi oluşturamazsınız.';
  end if;

  select * into v_from_member
  from public.group_members
  where id = p_from_member_id
    and group_id = p_group_id;

  if v_from_member.id is null then
    raise exception 'Borçlu üye bu grupta bulunamadı.';
  end if;

  if v_from_member.user_id is null or v_from_member.user_id <> v_uid then
    raise exception 'Yalnızca kendi borcunuz için ödeme bildirimi oluşturabilirsiniz.';
  end if;

  select * into v_to_member
  from public.group_members
  where id = p_to_member_id
    and group_id = p_group_id;

  if v_to_member.id is null then
    raise exception 'Alacaklı üye bu grupta bulunamadı.';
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

  v_remaining_limit := least(
    v_debtor_debt - v_pending_from,
    v_creditor_credit - v_pending_to
  );

  if v_remaining_limit <= 0 then
    raise exception 'Aktif bir açık borç bulunmuyor.';
  end if;

  if v_amount_kurus > v_remaining_limit then
    raise exception 'Ödeme tutarı kalan borç tutarından (% TL) büyük olamaz.',
      to_char(v_remaining_limit / 100.0, 'FM999999990.00');
  end if;

  v_is_partial := v_amount_kurus < v_remaining_limit;

  insert into public.settlement_requests (
    group_id,
    from_member_id,
    to_member_id,
    amount,
    status
  ) values (
    p_group_id,
    p_from_member_id,
    p_to_member_id,
    round(v_amount_kurus / 100.0, 2),
    'pending'
  )
  returning id into v_request_id;

  select coalesce(nullif(trim(p.full_name), ''), 'Üye')
    into v_actor_name
  from public.profiles p
  where p.id = v_uid;
  v_actor_name := coalesce(v_actor_name, 'Üye');

  insert into public.activity_logs (
    group_id,
    actor_name,
    action_type,
    description,
    amount
  ) values (
    p_group_id,
    v_actor_name,
    'settlement_requested',
    case
      when v_is_partial then
        v_actor_name || ' kısmi ödeme yaptığını bildirdi (onay bekliyor).'
      else
        v_actor_name || ' ödeme yaptığını bildirdi (onay bekliyor).'
    end,
    round(v_amount_kurus / 100.0, 2)
  );

  return v_request_id;
end;
$$;

create or replace function public.approve_settlement_request(
  p_request_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_from_user_id uuid;
  v_to_user_id uuid;
  v_req public.settlement_requests;
  v_debtor_paid bigint;
  v_debtor_share bigint;
  v_creditor_paid bigint;
  v_creditor_share bigint;
  v_open_debt_kurus bigint;
  v_req_kurus bigint;
  v_actor_name text;
  v_expense_id uuid;
  v_is_partial boolean;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  select fm.user_id, tm.user_id
    into v_from_user_id, v_to_user_id
  from public.settlement_requests sr
  inner join public.group_members fm on fm.id = sr.from_member_id
  inner join public.group_members tm on tm.id = sr.to_member_id
  where sr.id = p_request_id;

  if not found then
    raise exception 'Ödeme talebi bulunamadı.';
  end if;

  if v_from_user_id = v_uid then
    raise exception 'Kendi oluşturduğunuz ödeme talebini onaylayamazsınız.';
  end if;

  if v_to_user_id is null or v_to_user_id <> v_uid then
    raise exception 'Bu ödeme talebini yalnızca alacaklı üye onaylayabilir.';
  end if;

  update public.settlement_requests
  set status = 'approved',
      resolved_at = now()
  where id = p_request_id
    and status = 'pending'
  returning * into v_req;

  if not found then
    raise exception 'Bu ödeme talebi zaten işleme alınmış.';
  end if;

  select coalesce(sum(round(e.total_amount * 100)::bigint), 0)
    into v_debtor_paid
  from public.expenses e
  where e.group_id = v_req.group_id
    and e.payer_member_id = v_req.from_member_id
    and e.deleted_at is null;

  select coalesce(sum(round(es.share_amount * 100)::bigint), 0)
    into v_debtor_share
  from public.expense_splits es
  inner join public.expenses e on e.id = es.expense_id
  where e.group_id = v_req.group_id
    and es.member_id = v_req.from_member_id
    and e.deleted_at is null;

  select coalesce(sum(round(e.total_amount * 100)::bigint), 0)
    into v_creditor_paid
  from public.expenses e
  where e.group_id = v_req.group_id
    and e.payer_member_id = v_req.to_member_id
    and e.deleted_at is null;

  select coalesce(sum(round(es.share_amount * 100)::bigint), 0)
    into v_creditor_share
  from public.expense_splits es
  inner join public.expenses e on e.id = es.expense_id
  where e.group_id = v_req.group_id
    and es.member_id = v_req.to_member_id
    and e.deleted_at is null;

  v_open_debt_kurus := least(
    greatest(v_debtor_share - v_debtor_paid, 0),
    greatest(v_creditor_paid - v_creditor_share, 0)
  );
  v_req_kurus := round(v_req.amount * 100)::bigint;

  if v_req_kurus <= 0 or v_req_kurus > v_open_debt_kurus then
    raise exception 'Ödeme tutarı güncel kalan borçtan büyük olduğu için onaylanamıyor.';
  end if;

  v_is_partial := v_req_kurus < v_open_debt_kurus;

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
    v_req.group_id,
    v_req.from_member_id,
    case when v_is_partial then 'Kısmi Borç Ödemesi' else 'Borç Ödemesi' end,
    round(v_req_kurus / 100.0, 2),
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
    v_req.to_member_id,
    round(v_req_kurus / 100.0, 2)
  );

  insert into public.activity_logs (
    group_id,
    actor_name,
    action_type,
    description,
    amount
  ) values (
    v_req.group_id,
    v_actor_name,
    'settlement_approved',
    case
      when v_is_partial then
        v_actor_name || ' kısmi ödeme talebini onayladı.'
      else
        v_actor_name || ' ödeme talebini onayladı.'
    end,
    round(v_req_kurus / 100.0, 2)
  );

  return v_expense_id;
end;
$$;

grant execute on function public.create_settlement_request(uuid, uuid, uuid, numeric) to authenticated;
grant execute on function public.approve_settlement_request(uuid) to authenticated;
