-- =============================================================================
-- Migration 001 [D2]: Atomik RPC Transaction Fonksiyonları
-- Harcama + split kayıtlarını ve ödeme onayını tek PostgreSQL transaction'ında
-- yürütür; herhangi bir doğrulama veya yazma hatasında tüm işlem geri alınır.
-- =============================================================================

create or replace function public.create_expense_with_splits(
  p_group_id uuid,
  p_payer_member_id uuid,
  p_title text,
  p_total_amount numeric(12, 2),
  p_category text,
  p_split_type text,
  p_date timestamptz,
  p_receipt_image_url text default null,
  p_splits jsonb default '[]'::jsonb
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_title text := trim(coalesce(p_title, ''));
  v_total_kurus bigint;
  v_splits_kurus bigint;
  v_split_count int;
  v_invalid_member_count int;
  v_negative_count int;
  v_actor_name text;
  v_expense_id uuid;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  if not public.is_group_member(p_group_id) then
    raise exception 'Bu gruba harcama ekleme yetkiniz yok.';
  end if;

  if v_title = '' then
    raise exception 'Harcama başlığı boş olamaz.';
  end if;

  if p_total_amount is null or p_total_amount <= 0 then
    raise exception 'Harcama tutarı sıfırdan büyük olmalıdır.';
  end if;

  if p_split_type not in ('equal', 'custom', 'percent') then
    raise exception 'Geçersiz bölüştürme tipi.';
  end if;

  if not exists (
    select 1
    from public.group_members gm
    where gm.id = p_payer_member_id
      and gm.group_id = p_group_id
  ) then
    raise exception 'Ödeyen üye bu gruba ait değil.';
  end if;

  if p_splits is null
     or jsonb_typeof(p_splits) <> 'array'
     or jsonb_array_length(p_splits) = 0 then
    raise exception 'En az bir pay kaydı gereklidir.';
  end if;

  select
    count(*)::int,
    coalesce(sum(round(s.share_amount * 100)::bigint), 0),
    count(*) filter (where s.share_amount is null or s.share_amount < 0)::int,
    count(*) filter (
      where not exists (
        select 1
        from public.group_members gm
        where gm.id = s.member_id
          and gm.group_id = p_group_id
      )
    )::int
  into
    v_split_count,
    v_splits_kurus,
    v_negative_count,
    v_invalid_member_count
  from jsonb_to_recordset(p_splits) as s(
    member_id uuid,
    share_amount numeric(12, 2),
    share_percent numeric(6, 2)
  );

  if v_split_count = 0 then
    raise exception 'En az bir pay kaydı gereklidir.';
  end if;

  if v_negative_count > 0 then
    raise exception 'Pay tutarları negatif olamaz.';
  end if;

  if v_invalid_member_count > 0 then
    raise exception 'Paylar içinde bu gruba ait olmayan üye bulunuyor.';
  end if;

  v_total_kurus := round(p_total_amount * 100)::bigint;
  if v_splits_kurus <> v_total_kurus then
    raise exception 'Payların toplamı harcama tutarına tam eşit olmalıdır (fark: % kuruş).',
      (v_total_kurus - v_splits_kurus);
  end if;

  select coalesce(nullif(trim(p.full_name), ''), 'Üye')
    into v_actor_name
  from public.profiles p
  where p.id = v_uid;

  insert into public.expenses (
    group_id,
    payer_member_id,
    title,
    total_amount,
    category,
    split_type,
    date,
    receipt_image_url,
    is_settlement,
    created_by
  )
  values (
    p_group_id,
    p_payer_member_id,
    v_title,
    round(p_total_amount, 2),
    coalesce(nullif(trim(p_category), ''), 'Diğer'),
    p_split_type,
    coalesce(p_date, now()),
    p_receipt_image_url,
    false,
    v_uid
  )
  returning id into v_expense_id;

  insert into public.expense_splits (
    expense_id,
    member_id,
    share_amount,
    share_percent
  )
  select
    v_expense_id,
    s.member_id,
    round(s.share_amount, 2),
    s.share_percent
  from jsonb_to_recordset(p_splits) as s(
    member_id uuid,
    share_amount numeric(12, 2),
    share_percent numeric(6, 2)
  );

  insert into public.activity_logs (
    group_id,
    actor_name,
    action_type,
    description,
    amount
  )
  values (
    p_group_id,
    coalesce(v_actor_name, 'Üye'),
    'expense_added',
    coalesce(v_actor_name, 'Üye') || ' "' || v_title || '" harcamasını ekledi.',
    round(p_total_amount, 2)
  );

  return v_expense_id;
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
  v_req public.settlement_requests;
  v_actor_name text;
  v_expense_id uuid;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  select * into v_req
  from public.settlement_requests
  where id = p_request_id
  for update;

  if v_req.id is null then
    raise exception 'Ödeme talebi bulunamadı.';
  end if;

  if not public.is_group_member(v_req.group_id) then
    raise exception 'Bu ödeme talebini onaylama yetkiniz yok.';
  end if;

  if v_req.status <> 'pending' then
    raise exception 'Bu ödeme talebi zaten işleme alınmış.';
  end if;

  select coalesce(nullif(trim(p.full_name), ''), 'Üye')
    into v_actor_name
  from public.profiles p
  where p.id = v_uid;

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
  )
  values (
    v_req.group_id,
    v_req.from_member_id,
    'Borç Ödemesi',
    round(v_req.amount, 2),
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
  )
  values (
    v_expense_id,
    v_req.to_member_id,
    round(v_req.amount, 2)
  );

  update public.settlement_requests
  set status = 'approved',
      resolved_at = now()
  where id = v_req.id;

  insert into public.activity_logs (
    group_id,
    actor_name,
    action_type,
    description,
    amount
  )
  values (
    v_req.group_id,
    coalesce(v_actor_name, 'Üye'),
    'settlement_approved',
    coalesce(v_actor_name, 'Üye') || ' ödeme talebini onayladı.',
    round(v_req.amount, 2)
  );

  return v_expense_id;
end;
$$;

grant execute on function public.create_expense_with_splits(
  uuid, uuid, text, numeric, text, text, timestamptz, text, jsonb
) to authenticated;

grant execute on function public.approve_settlement_request(uuid) to authenticated;
