-- =============================================================================
-- Migration 005 [D4]: Harcama İzinleri ve Soft Delete (deleted_at / deleted_by)
-- Bir harcamayı yalnızca oluşturan (created_by), ödeyen (payer_member_id
-- kullanıcısı) veya grup kurucusu düzenleyebilir / iptal edebilir.
-- Fiziksel silme kapatılır; cancel_expense RPC soft delete uygular ve
-- bakiye/üye çıkış kontrolleri deleted_at is null kayıtları baz alır.
-- =============================================================================

alter table public.expenses
  add column if not exists deleted_at timestamptz,
  add column if not exists deleted_by uuid references auth.users (id) on delete set null;

create index if not exists idx_expenses_group_active
  on public.expenses (group_id, date desc)
  where deleted_at is null;

create or replace function public.can_manage_expense(p_expense_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.expenses e
    left join public.group_members pm on pm.id = e.payer_member_id
    where e.id = p_expense_id
      and auth.uid() is not null
      and e.deleted_at is null
      and (
        e.created_by = auth.uid()
        or public.is_group_creator(e.group_id)
        or pm.user_id = auth.uid()
      )
  );
$$;

-- RLS politikalarını sıkılaştır: aktif harcamaları göster, fiziksel silmeyi kapat.
drop policy if exists "expenses_select_member" on public.expenses;
create policy "expenses_select_member"
  on public.expenses for select
  using (public.is_group_member(group_id) and deleted_at is null);

drop policy if exists "expenses_update_member" on public.expenses;
drop policy if exists "expenses_update_authorized" on public.expenses;
create policy "expenses_update_authorized"
  on public.expenses for update
  using (
    deleted_at is null
    and public.is_group_member(group_id)
    and (
      created_by = auth.uid()
      or public.is_group_creator(group_id)
      or exists (
        select 1
        from public.group_members pm
        where pm.id = payer_member_id
          and pm.user_id = auth.uid()
      )
    )
  )
  with check (
    public.is_group_member(group_id)
    and (
      created_by = auth.uid()
      or public.is_group_creator(group_id)
      or exists (
        select 1
        from public.group_members pm
        where pm.id = payer_member_id
          and pm.user_id = auth.uid()
      )
    )
  );

drop policy if exists "expenses_delete_member" on public.expenses;
drop policy if exists "expense_splits_delete_member" on public.expense_splits;

-- Güvenli harcama iptali (soft delete). İlişkili receipt_image_url döner.
create or replace function public.cancel_expense(p_expense_id uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_expense public.expenses;
  v_payer_user_id uuid;
  v_actor_name text;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  select * into v_expense
  from public.expenses
  where id = p_expense_id
  for update;

  if v_expense.id is null or v_expense.deleted_at is not null then
    raise exception 'Harcama bulunamadı veya zaten iptal edilmiş.';
  end if;

  select gm.user_id into v_payer_user_id
  from public.group_members gm
  where gm.id = v_expense.payer_member_id;

  if not (
    v_expense.created_by = v_uid
    or public.is_group_creator(v_expense.group_id)
    or (v_payer_user_id is not null and v_payer_user_id = v_uid)
  ) then
    raise exception 'Bu harcamayı yalnızca ekleyen, ödeyen veya grup kurucusu iptal edebilir.';
  end if;

  update public.expenses
  set deleted_at = now(),
      deleted_by = v_uid
  where id = p_expense_id;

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
    v_expense.group_id,
    coalesce(v_actor_name, 'Üye'),
    'expense_deleted',
    coalesce(v_actor_name, 'Üye') || ' "' || v_expense.title || '" harcamasını iptal etti.',
    round(v_expense.total_amount, 2)
  );

  return v_expense.receipt_image_url;
end;
$$;

grant execute on function public.can_manage_expense(uuid) to authenticated;
grant execute on function public.cancel_expense(uuid) to authenticated;

-- Üye çıkış kontrolünü soft-delete edilen harcamaları hariç tutacak şekilde güncelle.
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
