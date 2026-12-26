-- =============================================================================
-- Migration 011 [F1]: Misafir Üyeyi Gerçek Kullanıcıya Bağlama
-- guest_claim_requests tablosu, aynı misafir için tek aktif pending talep
-- kısıtı (partial unique index) ve üç güvenli RPC fonksiyonu eklenir.
-- =============================================================================

create table if not exists public.guest_claim_requests (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups (id) on delete cascade,
  guest_member_id uuid not null references public.group_members (id) on delete cascade,
  requester_user_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);

create unique index if not exists idx_guest_claim_requests_unique_pending
  on public.guest_claim_requests (guest_member_id)
  where status = 'pending';

create index if not exists idx_guest_claim_requests_group
  on public.guest_claim_requests (group_id, status);

alter table public.guest_claim_requests enable row level security;

drop policy if exists "guest_claim_requests_select_member" on public.guest_claim_requests;
create policy "guest_claim_requests_select_member"
  on public.guest_claim_requests for select
  using (public.is_group_member(group_id) or public.is_group_creator(group_id));

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'guest_claim_requests'
  ) then
    alter publication supabase_realtime add table public.guest_claim_requests;
  end if;
end $$;

create or replace function public.request_guest_claim(
  target_group_id uuid,
  target_guest_member_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_guest public.group_members;
  v_actor_name text;
  v_claim_id uuid;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  if not public.is_group_member(target_group_id) then
    raise exception 'Bu talep için grubun aktif üyesi olmalısınız.';
  end if;

  select * into v_guest
  from public.group_members
  where id = target_guest_member_id
    and group_id = target_group_id
  for update;

  if v_guest.id is null then
    raise exception 'Misafir üye bu grupta bulunamadı.';
  end if;

  if not v_guest.is_guest or v_guest.user_id is not null then
    raise exception 'Bu üye zaten gerçek bir kullanıcı hesabına bağlı.';
  end if;

  if v_guest.left_at is not null then
    raise exception 'Ayrılmış bir misafir üye için eşleşme talebi açılamaz.';
  end if;

  if exists (
    select 1
    from public.guest_claim_requests gcr
    where gcr.guest_member_id = target_guest_member_id
      and gcr.status = 'pending'
  ) then
    raise exception 'Bu misafir üye için zaten bekleyen bir eşleşme talebi var.';
  end if;

  insert into public.guest_claim_requests (
    group_id,
    guest_member_id,
    requester_user_id,
    status
  ) values (
    target_group_id,
    target_guest_member_id,
    v_uid,
    'pending'
  )
  returning id into v_claim_id;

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
    'guest_claim_requested',
    v_actor_name || ', "' || v_guest.display_name || '" misafir kaydı için eşleşme talebi gönderdi.'
  );

  return v_claim_id;
end;
$$;

create or replace function public.approve_guest_claim(
  claim_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_claim public.guest_claim_requests;
  v_guest public.group_members;
  v_existing public.group_members;
  v_has_refs boolean;
  v_requester_name text;
  v_actor_name text;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  select * into v_claim
  from public.guest_claim_requests
  where id = claim_id;

  if v_claim.id is null then
    raise exception 'Eşleşme talebi bulunamadı.';
  end if;

  if not public.is_group_creator(v_claim.group_id) then
    raise exception 'Misafir eşleşme talebini yalnızca grup kurucusu onaylayabilir.';
  end if;

  update public.guest_claim_requests
  set status = 'approved',
      resolved_at = now()
  where id = claim_id
    and status = 'pending'
  returning * into v_claim;

  if not found then
    raise exception 'Bu eşleşme talebi zaten işleme alınmış.';
  end if;

  select * into v_guest
  from public.group_members
  where id = v_claim.guest_member_id
    and group_id = v_claim.group_id
  for update;

  if v_guest.id is null or not v_guest.is_guest or v_guest.user_id is not null then
    raise exception 'Misafir üye kaydı zaten bağlanmış veya bulunamadı.';
  end if;

  -- Talep eden kullanıcının geçici boş üye satırını kontrol et.
  select * into v_existing
  from public.group_members
  where group_id = v_claim.group_id
    and user_id = v_claim.requester_user_id
    and id <> v_guest.id
  for update;

  if v_existing.id is not null then
    select (
      exists (select 1 from public.expenses e where e.payer_member_id = v_existing.id)
      or exists (select 1 from public.expense_splits es where es.member_id = v_existing.id)
      or exists (
        select 1 from public.settlement_requests sr
        where sr.from_member_id = v_existing.id or sr.to_member_id = v_existing.id
      )
    ) into v_has_refs;

    if v_has_refs then
      raise exception 'Kullanıcının mevcut üye kaydında harcama veya ödeme bulunduğu için otomatik birleştirme yapılamadı.';
    end if;

    delete from public.group_members
    where id = v_existing.id;
  end if;

  select nullif(trim(p.full_name), '')
    into v_requester_name
  from public.profiles p
  where p.id = v_claim.requester_user_id;

  update public.group_members
  set user_id = v_claim.requester_user_id,
      is_guest = false,
      display_name = coalesce(v_requester_name, display_name)
  where id = v_guest.id;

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
    v_claim.group_id,
    v_actor_name,
    'guest_claim_approved',
    v_actor_name || ', "' || v_guest.display_name || '" misafir kaydını ' ||
      coalesce(v_requester_name, 'kullanıcı') || ' hesabına bağladı.'
  );
end;
$$;

create or replace function public.reject_guest_claim(
  claim_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_claim public.guest_claim_requests;
  v_guest_name text;
  v_actor_name text;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  select * into v_claim
  from public.guest_claim_requests
  where id = claim_id;

  if v_claim.id is null then
    raise exception 'Eşleşme talebi bulunamadı.';
  end if;

  if not public.is_group_creator(v_claim.group_id) then
    raise exception 'Misafir eşleşme talebini yalnızca grup kurucusu reddedebilir.';
  end if;

  update public.guest_claim_requests
  set status = 'rejected',
      resolved_at = now()
  where id = claim_id
    and status = 'pending'
  returning * into v_claim;

  if not found then
    raise exception 'Bu eşleşme talebi zaten işleme alınmış.';
  end if;

  select gm.display_name into v_guest_name
  from public.group_members gm
  where gm.id = v_claim.guest_member_id;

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
    v_claim.group_id,
    v_actor_name,
    'guest_claim_rejected',
    v_actor_name || ', "' || coalesce(v_guest_name, 'misafir') || '" eşleşme talebini reddetti.'
  );
end;
$$;

grant execute on function public.request_guest_claim(uuid, uuid) to authenticated;
grant execute on function public.approve_guest_claim(uuid) to authenticated;
grant execute on function public.reject_guest_claim(uuid) to authenticated;
