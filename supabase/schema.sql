-- =============================================================================
-- Ortak v2.0 — Supabase PostgreSQL Şeması, Tetikleyiciler, RPC, RLS ve Storage
-- Tek seferde Supabase SQL Editor üzerinde çalıştırılmak üzere hazırlanmıştır.
-- =============================================================================

create extension if not exists "pgcrypto";

-- -----------------------------------------------------------------------------
-- 1. Yardımcı Kod Üreticiler
-- -----------------------------------------------------------------------------
create or replace function public.generate_user_code()
returns text
language plpgsql
as $$
declare
  v_code text;
begin
  loop
    v_code := 'ORT-' || lpad(floor(random() * 10000)::int::text, 4, '0');
    exit when not exists (
      select 1 from public.profiles where user_code = v_code
    );
  end loop;
  return v_code;
end;
$$;

create or replace function public.generate_invite_code()
returns text
language plpgsql
as $$
declare
  v_chars constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_code text;
  i int;
begin
  loop
    v_code := '';
    for i in 1..6 loop
      v_code := v_code || substr(v_chars, floor(random() * length(v_chars) + 1)::int, 1);
    end loop;
    exit when not exists (
      select 1 from public.groups where invite_code = v_code
    );
  end loop;
  return v_code;
end;
$$;

-- -----------------------------------------------------------------------------
-- 2. Tablolar
-- -----------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null default '',
  email text not null default '',
  user_code text not null unique default public.generate_user_code(),
  iban text,
  bank_name text,
  iban_holder_name text,
  created_at timestamptz not null default now()
);

create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  friend_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint friendships_no_self check (user_id <> friend_id),
  constraint friendships_unique_pair unique (user_id, friend_id)
);

create table if not exists public.groups (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  invite_code text not null unique default public.generate_invite_code(),
  created_by uuid not null references public.profiles (id) on delete cascade,
  is_archived boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.group_members (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups (id) on delete cascade,
  user_id uuid references public.profiles (id) on delete set null,
  display_name text not null,
  is_guest boolean not null default false,
  joined_at timestamptz not null default now()
);

create unique index if not exists idx_group_members_unique_user
  on public.group_members (group_id, user_id)
  where user_id is not null;

create table if not exists public.expenses (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups (id) on delete cascade,
  payer_member_id uuid not null references public.group_members (id) on delete cascade,
  title text not null,
  total_amount numeric(12, 2) not null check (total_amount > 0),
  category text not null,
  split_type text not null default 'equal' check (split_type in ('equal', 'custom', 'percent')),
  date timestamptz not null default now(),
  receipt_image_url text,
  is_settlement boolean not null default false,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.expense_splits (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.expenses (id) on delete cascade,
  member_id uuid not null references public.group_members (id) on delete cascade,
  share_amount numeric(12, 2) not null check (share_amount >= 0),
  share_percent numeric(6, 2)
);

create table if not exists public.settlement_requests (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups (id) on delete cascade,
  from_member_id uuid not null references public.group_members (id) on delete cascade,
  to_member_id uuid not null references public.group_members (id) on delete cascade,
  amount numeric(12, 2) not null check (amount > 0),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);

create table if not exists public.activity_logs (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups (id) on delete cascade,
  actor_name text not null,
  action_type text not null,
  description text not null,
  amount numeric(12, 2),
  created_at timestamptz not null default now()
);

create index if not exists idx_friendships_user on public.friendships (user_id);
create index if not exists idx_group_members_group on public.group_members (group_id);
create index if not exists idx_group_members_user on public.group_members (user_id);
create index if not exists idx_expenses_group on public.expenses (group_id, date desc);
create index if not exists idx_expense_splits_expense on public.expense_splits (expense_id);
create index if not exists idx_settlement_requests_group on public.settlement_requests (group_id, status);
create index if not exists idx_activity_logs_group on public.activity_logs (group_id, created_at desc);

-- -----------------------------------------------------------------------------
-- 3. Yeni Kullanıcı Kaydı Tetikleyicisi (Otomatik Profil + Benzersiz user_code)
-- -----------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name text;
begin
  v_name := coalesce(
    nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''),
    split_part(coalesce(new.email, ''), '@', 1),
    'Ortak Kullanıcı'
  );

  insert into public.profiles (id, full_name, email, user_code)
  values (
    new.id,
    v_name,
    coalesce(new.email, ''),
    public.generate_user_code()
  )
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- -----------------------------------------------------------------------------
-- 4. RLS Yardımcı Fonksiyonları (Özyinelemeyi önlemek için SECURITY DEFINER)
-- -----------------------------------------------------------------------------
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
  );
$$;

create or replace function public.is_group_creator(p_group_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.groups g
    where g.id = p_group_id
      and g.created_by = auth.uid()
  );
$$;

create or replace function public.shares_group_with(p_other_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.group_members me
    inner join public.group_members other
      on me.group_id = other.group_id
    where me.user_id = auth.uid()
      and other.user_id = p_other_user_id
  );
$$;

-- -----------------------------------------------------------------------------
-- 5. Güvenli RPC Fonksiyonları (IBAN Gizliliğini Korur)
-- -----------------------------------------------------------------------------
-- Yabancı kullanıcı araması: Yalnızca id, full_name ve user_code döner.
-- iban, bank_name, iban_holder_name ve email ASLA döndürülmez.
create or replace function public.search_user_by_code(p_code text)
returns table (
  id uuid,
  full_name text,
  user_code text
)
language sql
stable
security definer
set search_path = public
as $$
  select p.id, p.full_name, p.user_code
  from public.profiles p
  where auth.uid() is not null
    and upper(p.user_code) = upper(trim(p_code))
  limit 1;
$$;

-- Arkadaş listesi: Ortak grupta olunmayan arkadaşların IBAN'ı açığa çıkmaz.
create or replace function public.get_my_friends()
returns table (
  friendship_id uuid,
  friend_id uuid,
  full_name text,
  user_code text,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select f.id, p.id, p.full_name, p.user_code, f.created_at
  from public.friendships f
  inner join public.profiles p on p.id = f.friend_id
  where f.user_id = auth.uid()
  order by p.full_name asc;
$$;

-- Davet kodu ile gruba katılma
create or replace function public.join_group_by_invite_code(p_invite_code text)
returns public.groups
language plpgsql
security definer
set search_path = public
as $$
declare
  v_group public.groups;
  v_profile public.profiles;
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

  if not exists (
    select 1
    from public.group_members
    where group_id = v_group.id
      and user_id = auth.uid()
  ) then
    insert into public.group_members (group_id, user_id, display_name, is_guest)
    values (
      v_group.id,
      auth.uid(),
      coalesce(nullif(trim(v_profile.full_name), ''), 'Üye'),
      false
    );

    insert into public.activity_logs (group_id, actor_name, action_type, description)
    values (
      v_group.id,
      coalesce(nullif(trim(v_profile.full_name), ''), 'Üye'),
      'member_joined',
      coalesce(nullif(trim(v_profile.full_name), ''), 'Üye') || ' davet koduyla gruba katıldı.'
    );
  end if;

  return v_group;
end;
$$;

grant execute on function public.search_user_by_code(text) to authenticated;
grant execute on function public.get_my_friends() to authenticated;
grant execute on function public.join_group_by_invite_code(text) to authenticated;

-- -----------------------------------------------------------------------------
-- 6. Row Level Security (RLS) Politikaları
-- -----------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.groups enable row level security;
alter table public.group_members enable row level security;
alter table public.expenses enable row level security;
alter table public.expense_splits enable row level security;
alter table public.settlement_requests enable row level security;
alter table public.activity_logs enable row level security;

-- profiles: IBAN, banka adı ve hesap sahibi bilgisi yalnızca kendisi veya
-- ortak grupta bulunduğu kullanıcılar tarafından okunabilir.
drop policy if exists "profiles_select_self_or_group_mate" on public.profiles;
create policy "profiles_select_self_or_group_mate"
  on public.profiles for select
  using (auth.uid() = id or public.shares_group_with(id));

drop policy if exists "profiles_insert_self" on public.profiles;
create policy "profiles_insert_self"
  on public.profiles for insert
  with check (auth.uid() = id);

drop policy if exists "profiles_update_self" on public.profiles;
create policy "profiles_update_self"
  on public.profiles for update
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- friendships
drop policy if exists "friendships_select_own" on public.friendships;
create policy "friendships_select_own"
  on public.friendships for select
  using (auth.uid() = user_id);

drop policy if exists "friendships_insert_own" on public.friendships;
create policy "friendships_insert_own"
  on public.friendships for insert
  with check (auth.uid() = user_id);

drop policy if exists "friendships_delete_own" on public.friendships;
create policy "friendships_delete_own"
  on public.friendships for delete
  using (auth.uid() = user_id);

-- groups
drop policy if exists "groups_select_member" on public.groups;
create policy "groups_select_member"
  on public.groups for select
  using (public.is_group_member(id) or created_by = auth.uid());

drop policy if exists "groups_insert_auth" on public.groups;
create policy "groups_insert_auth"
  on public.groups for insert
  with check (created_by = auth.uid());

drop policy if exists "groups_update_member" on public.groups;
create policy "groups_update_member"
  on public.groups for update
  using (public.is_group_member(id))
  with check (public.is_group_member(id));

drop policy if exists "groups_delete_creator" on public.groups;
create policy "groups_delete_creator"
  on public.groups for delete
  using (created_by = auth.uid());

-- group_members
drop policy if exists "group_members_select_member" on public.group_members;
create policy "group_members_select_member"
  on public.group_members for select
  using (public.is_group_member(group_id) or public.is_group_creator(group_id));

drop policy if exists "group_members_insert_member_or_creator" on public.group_members;
create policy "group_members_insert_member_or_creator"
  on public.group_members for insert
  with check (public.is_group_member(group_id) or public.is_group_creator(group_id));

drop policy if exists "group_members_delete_member" on public.group_members;
create policy "group_members_delete_member"
  on public.group_members for delete
  using (public.is_group_member(group_id) or public.is_group_creator(group_id));

-- expenses
drop policy if exists "expenses_select_member" on public.expenses;
create policy "expenses_select_member"
  on public.expenses for select
  using (public.is_group_member(group_id));

drop policy if exists "expenses_insert_member" on public.expenses;
create policy "expenses_insert_member"
  on public.expenses for insert
  with check (public.is_group_member(group_id));

drop policy if exists "expenses_update_member" on public.expenses;
create policy "expenses_update_member"
  on public.expenses for update
  using (public.is_group_member(group_id))
  with check (public.is_group_member(group_id));

drop policy if exists "expenses_delete_member" on public.expenses;
create policy "expenses_delete_member"
  on public.expenses for delete
  using (public.is_group_member(group_id));

-- expense_splits
drop policy if exists "expense_splits_select_member" on public.expense_splits;
create policy "expense_splits_select_member"
  on public.expense_splits for select
  using (
    exists (
      select 1 from public.expenses e
      where e.id = expense_id
        and public.is_group_member(e.group_id)
    )
  );

drop policy if exists "expense_splits_insert_member" on public.expense_splits;
create policy "expense_splits_insert_member"
  on public.expense_splits for insert
  with check (
    exists (
      select 1 from public.expenses e
      where e.id = expense_id
        and public.is_group_member(e.group_id)
    )
  );

drop policy if exists "expense_splits_delete_member" on public.expense_splits;
create policy "expense_splits_delete_member"
  on public.expense_splits for delete
  using (
    exists (
      select 1 from public.expenses e
      where e.id = expense_id
        and public.is_group_member(e.group_id)
    )
  );

-- settlement_requests
drop policy if exists "settlement_requests_select_member" on public.settlement_requests;
create policy "settlement_requests_select_member"
  on public.settlement_requests for select
  using (public.is_group_member(group_id));

drop policy if exists "settlement_requests_insert_member" on public.settlement_requests;
create policy "settlement_requests_insert_member"
  on public.settlement_requests for insert
  with check (public.is_group_member(group_id));

drop policy if exists "settlement_requests_update_member" on public.settlement_requests;
create policy "settlement_requests_update_member"
  on public.settlement_requests for update
  using (public.is_group_member(group_id))
  with check (public.is_group_member(group_id));

-- activity_logs
drop policy if exists "activity_logs_select_member" on public.activity_logs;
create policy "activity_logs_select_member"
  on public.activity_logs for select
  using (public.is_group_member(group_id));

drop policy if exists "activity_logs_insert_member" on public.activity_logs;
create policy "activity_logs_insert_member"
  on public.activity_logs for insert
  with check (public.is_group_member(group_id));

-- -----------------------------------------------------------------------------
-- 7. Storage Bucket: receipts (Yalnızca grup üyelerine açık)
-- Dosya yolu formatı: <group_id>/<filename>
-- -----------------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('receipts', 'receipts', false)
on conflict (id) do nothing;

drop policy if exists "receipts_select_group_member" on storage.objects;
create policy "receipts_select_group_member"
  on storage.objects for select
  using (
    bucket_id = 'receipts'
    and public.is_group_member(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists "receipts_insert_group_member" on storage.objects;
create policy "receipts_insert_group_member"
  on storage.objects for insert
  with check (
    bucket_id = 'receipts'
    and public.is_group_member(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists "receipts_delete_group_member" on storage.objects;
create policy "receipts_delete_group_member"
  on storage.objects for delete
  using (
    bucket_id = 'receipts'
    and public.is_group_member(((storage.foldername(name))[1])::uuid)
  );

-- -----------------------------------------------------------------------------
-- 8. Realtime Yayını
-- -----------------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'group_members'
  ) then
    alter publication supabase_realtime add table public.group_members;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'expenses'
  ) then
    alter publication supabase_realtime add table public.expenses;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'expense_splits'
  ) then
    alter publication supabase_realtime add table public.expense_splits;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'settlement_requests'
  ) then
    alter publication supabase_realtime add table public.settlement_requests;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'activity_logs'
  ) then
    alter publication supabase_realtime add table public.activity_logs;
  end if;
end $$;
