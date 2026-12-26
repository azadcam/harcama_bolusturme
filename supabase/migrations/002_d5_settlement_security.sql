-- =============================================================================
-- Migration 002 [D5]: Ödeme Onay Yetkilendirmesi ve Eşzamanlılık Koruması
-- Yalnızca alacaklı (to_member_id'nin user_id'si) onay/red verebilir; borçlu
-- kendi talebini onaylayamaz ve atomik UPDATE ... WHERE status = 'pending'
-- ile çift mahsuplaşma engellenir.
-- =============================================================================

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
  v_actor_name text;
  v_expense_id uuid;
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

create or replace function public.reject_settlement_request(
  p_request_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_from_user_id uuid;
  v_to_user_id uuid;
  v_req public.settlement_requests;
  v_actor_name text;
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
    raise exception 'Kendi oluşturduğunuz ödeme talebini reddedemezsiniz.';
  end if;

  if v_to_user_id is null or v_to_user_id <> v_uid then
    raise exception 'Bu ödeme talebini yalnızca alacaklı üye reddedebilir.';
  end if;

  update public.settlement_requests
  set status = 'rejected',
      resolved_at = now()
  where id = p_request_id
    and status = 'pending'
  returning * into v_req;

  if not found then
    raise exception 'Bu ödeme talebi zaten işleme alınmış.';
  end if;

  select coalesce(nullif(trim(p.full_name), ''), 'Üye')
    into v_actor_name
  from public.profiles p
  where p.id = v_uid;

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
    'settlement_rejected',
    coalesce(v_actor_name, 'Üye') || ' ödeme talebini reddetti.',
    round(v_req.amount, 2)
  );
end;
$$;

grant execute on function public.approve_settlement_request(uuid) to authenticated;
grant execute on function public.reject_settlement_request(uuid) to authenticated;

drop policy if exists "settlement_requests_update_member" on public.settlement_requests;
drop policy if exists "settlement_requests_update_creditor_only" on public.settlement_requests;

create policy "settlement_requests_update_creditor_only"
  on public.settlement_requests for update
  using (
    status = 'pending'
    and exists (
      select 1
      from public.group_members tm
      where tm.id = to_member_id
        and tm.group_id = settlement_requests.group_id
        and tm.user_id = auth.uid()
    )
    and not exists (
      select 1
      from public.group_members fm
      where fm.id = from_member_id
        and fm.group_id = settlement_requests.group_id
        and fm.user_id = auth.uid()
    )
  )
  with check (
    status in ('approved', 'rejected')
    and exists (
      select 1
      from public.group_members tm
      where tm.id = to_member_id
        and tm.group_id = settlement_requests.group_id
        and tm.user_id = auth.uid()
    )
    and not exists (
      select 1
      from public.group_members fm
      where fm.id = from_member_id
        and fm.group_id = settlement_requests.group_id
        and fm.user_id = auth.uid()
    )
  );
