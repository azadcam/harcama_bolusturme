-- =============================================================================
-- Migration 015 [N2]: Ödeme Yöntemi, Opsiyonel Not ve Private Dekont Fotoğrafı
-- settlement_requests ve expenses tablolarına payment_method, payment_note ve
-- payment_receipt_path sütunları eklenir; private payment_receipts storage
-- bucket'ı ve yalnızca grup üyelerine açık RLS politikaları oluşturulur;
-- create_settlement_request, approve_settlement_request ve
-- record_guest_settlement RPC'leri geriye dönük uyumlu varsayılan
-- parametrelerle güncellenir.
-- =============================================================================

-- 1. Tablo Sütunları
alter table public.settlement_requests
  add column if not exists payment_method text not null default 'transfer'
    check (payment_method in ('cash', 'transfer', 'other')),
  add column if not exists payment_note text null,
  add column if not exists payment_receipt_path text null;

alter table public.expenses
  add column if not exists payment_method text not null default 'transfer'
    check (payment_method in ('cash', 'transfer', 'other')),
  add column if not exists payment_note text null,
  add column if not exists payment_receipt_path text null;

-- 2. Private Storage Bucket: payment_receipts
-- Dosya yolu formatı: <group_id>/<filename>
insert into storage.buckets (id, name, public)
values ('payment_receipts', 'payment_receipts', false)
on conflict (id) do update set public = false;

drop policy if exists "payment_receipts_select_group_member" on storage.objects;
create policy "payment_receipts_select_group_member"
  on storage.objects for select
  using (
    bucket_id = 'payment_receipts'
    and public.is_group_member(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists "payment_receipts_insert_group_member" on storage.objects;
create policy "payment_receipts_insert_group_member"
  on storage.objects for insert
  with check (
    bucket_id = 'payment_receipts'
    and public.is_group_member(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists "payment_receipts_delete_authorized" on storage.objects;
create policy "payment_receipts_delete_authorized"
  on storage.objects for delete
  using (
    bucket_id = 'payment_receipts'
    and (
      owner = auth.uid()
      or public.is_group_creator(((storage.foldername(name))[1])::uuid)
    )
  );

-- 3. Eski overload imzalarını temizle (PostgREST çakışmasını önler)
drop function if exists public.create_settlement_request(uuid, uuid, uuid, numeric);
drop function if exists public.approve_settlement_request(uuid);
drop function if exists public.record_guest_settlement(uuid, uuid, uuid, numeric);

-- 4. create_settlement_request (geriye dönük uyumlu varsayılan parametreler)
create or replace function public.create_settlement_request(
  p_group_id uuid,
  p_from_member_id uuid,
  p_to_member_id uuid,
  p_amount numeric(12, 2),
  p_payment_method text default 'transfer',
  p_payment_note text default null,
  p_payment_receipt_path text default null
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
  v_method text;
  v_note text;
  v_receipt_path text;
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

  v_method := coalesce(nullif(lower(trim(p_payment_method)), ''), 'transfer');
  if v_method not in ('cash', 'transfer', 'other') then
    raise exception 'Geçersiz ödeme yöntemi. Nakit, Havale/EFT veya Diğer seçin.';
  end if;

  v_note := nullif(left(trim(coalesce(p_payment_note, '')), 240), '');
  v_receipt_path := nullif(trim(coalesce(p_payment_receipt_path, '')), '');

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
    status,
    payment_method,
    payment_note,
    payment_receipt_path
  ) values (
    p_group_id,
    p_from_member_id,
    p_to_member_id,
    round(v_amount_kurus / 100.0, 2),
    'pending',
    v_method,
    v_note,
    v_receipt_path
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

-- 5. approve_settlement_request (ödeme bilgilerini expenses kaydına taşır)
create or replace function public.approve_settlement_request(
  p_request_id uuid,
  p_payment_method text default null,
  p_payment_note text default null,
  p_payment_receipt_path text default null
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
  v_method text;
  v_note text;
  v_receipt_path text;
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

  v_method := coalesce(
    nullif(lower(trim(p_payment_method)), ''),
    v_req.payment_method,
    'transfer'
  );
  if v_method not in ('cash', 'transfer', 'other') then
    raise exception 'Geçersiz ödeme yöntemi. Nakit, Havale/EFT veya Diğer seçin.';
  end if;

  v_note := coalesce(
    nullif(left(trim(coalesce(p_payment_note, '')), 240), ''),
    v_req.payment_note
  );
  v_receipt_path := coalesce(
    nullif(trim(coalesce(p_payment_receipt_path, '')), ''),
    v_req.payment_receipt_path
  );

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
    created_by,
    payment_method,
    payment_note,
    payment_receipt_path
  ) values (
    v_req.group_id,
    v_req.from_member_id,
    case when v_is_partial then 'Kısmi Borç Ödemesi' else 'Borç Ödemesi' end,
    round(v_req_kurus / 100.0, 2),
    'Mahsuplaşma',
    'custom',
    now(),
    true,
    v_uid,
    v_method,
    v_note,
    v_receipt_path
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

-- 6. record_guest_settlement (geriye dönük uyumlu varsayılan parametreler)
create or replace function public.record_guest_settlement(
  p_group_id uuid,
  p_from_member_id uuid,
  p_to_member_id uuid,
  p_amount numeric(12, 2),
  p_payment_method text default 'transfer',
  p_payment_note text default null,
  p_payment_receipt_path text default null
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
  v_method text;
  v_note text;
  v_receipt_path text;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  if p_from_member_id = p_to_member_id then
    raise exception 'Aynı üye için ödeme kaydı oluşturulamaz.';
  end if;

  v_method := coalesce(nullif(lower(trim(p_payment_method)), ''), 'transfer');
  if v_method not in ('cash', 'transfer', 'other') then
    raise exception 'Geçersiz ödeme yöntemi. Nakit, Havale/EFT veya Diğer seçin.';
  end if;

  v_note := nullif(left(trim(coalesce(p_payment_note, '')), 240), '');
  v_receipt_path := nullif(trim(coalesce(p_payment_receipt_path, '')), '');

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
    created_by,
    payment_method,
    payment_note,
    payment_receipt_path
  ) values (
    p_group_id,
    p_from_member_id,
    case when v_is_partial then 'Kısmi Misafir Ödemesi' else 'Misafir Ödemesi' end,
    round(v_amount_kurus / 100.0, 2),
    'Mahsuplaşma',
    'custom',
    now(),
    true,
    v_uid,
    v_method,
    v_note,
    v_receipt_path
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

grant execute on function public.create_settlement_request(uuid, uuid, uuid, numeric, text, text, text) to authenticated;
grant execute on function public.approve_settlement_request(uuid, text, text, text) to authenticated;
grant execute on function public.record_guest_settlement(uuid, uuid, uuid, numeric, text, text, text) to authenticated;
