-- =============================================================================
-- Migration 012 [F2]: Tekrarlayan Harcamalar
-- recurring_expenses tablosu, expenses üzerinde (recurring_id, recurring_period)
-- unique kısıtı ve eksik dönemleri idempotent + kuruş denk üreten
-- generate_due_recurring_expenses RPC fonksiyonu eklenir.
-- =============================================================================

create table if not exists public.recurring_expenses (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups (id) on delete cascade,
  payer_member_id uuid not null references public.group_members (id) on delete restrict,
  title text not null,
  total_amount numeric(12, 2) not null check (total_amount > 0),
  category text not null default 'Fatura',
  frequency text not null check (frequency in ('monthly', 'weekly')),
  day_of_period int not null check (day_of_period >= 1 and day_of_period <= 31),
  split_type text not null default 'equal' check (split_type in ('equal', 'custom', 'percent')),
  split_config jsonb not null default '[]'::jsonb,
  start_date date not null default current_date,
  is_active boolean not null default true,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists idx_recurring_expenses_group
  on public.recurring_expenses (group_id, is_active);

alter table public.expenses
  add column if not exists recurring_id uuid references public.recurring_expenses (id) on delete set null,
  add column if not exists recurring_period text;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'expenses_recurring_id_period_unique'
      and conrelid = 'public.expenses'::regclass
  ) then
    alter table public.expenses
      add constraint expenses_recurring_id_period_unique
      unique (recurring_id, recurring_period);
  end if;
end $$;

alter table public.recurring_expenses enable row level security;

drop policy if exists "recurring_expenses_select_member" on public.recurring_expenses;
create policy "recurring_expenses_select_member"
  on public.recurring_expenses for select
  using (public.is_group_member(group_id) or public.is_group_creator(group_id));

drop policy if exists "recurring_expenses_insert_member" on public.recurring_expenses;
create policy "recurring_expenses_insert_member"
  on public.recurring_expenses for insert
  with check (public.is_group_member(group_id));

drop policy if exists "recurring_expenses_update_member" on public.recurring_expenses;
create policy "recurring_expenses_update_member"
  on public.recurring_expenses for update
  using (public.is_group_member(group_id) or public.is_group_creator(group_id))
  with check (public.is_group_member(group_id) or public.is_group_creator(group_id));

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'recurring_expenses'
  ) then
    alter publication supabase_realtime add table public.recurring_expenses;
  end if;
end $$;

create or replace function public.generate_due_recurring_expenses(
  target_group_id uuid
)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rec public.recurring_expenses;
  v_today date := current_date;
  v_cursor date;
  v_due_date date;
  v_last_day int;
  v_period_key text;
  v_expense_id uuid;
  v_created_count int := 0;
  v_total_kurus bigint;
  v_cfg_count int;
  v_base_kurus bigint;
  v_rem_kurus bigint;
  v_bp_sum bigint;
  v_assigned_kurus bigint;
  v_max_idx int;
  v_shares bigint[];
  v_member_ids uuid[];
  v_percents numeric[];
  v_item record;
  v_idx int;
  v_actor_name text;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  if not (public.is_group_member(target_group_id) or public.is_group_creator(target_group_id)) then
    raise exception 'Bu grup için tekrarlayan gider üretme yetkiniz yok.';
  end if;

  select coalesce(nullif(trim(p.full_name), ''), 'Sistem')
    into v_actor_name
  from public.profiles p
  where p.id = v_uid;
  v_actor_name := coalesce(v_actor_name, 'Sistem');

  for v_rec in
    select *
    from public.recurring_expenses
    where group_id = target_group_id
      and is_active = true
      and start_date <= v_today
    order by created_at asc
  loop
    if v_rec.split_config is null
       or jsonb_typeof(v_rec.split_config) <> 'array'
       or jsonb_array_length(v_rec.split_config) = 0 then
      continue;
    end if;

    v_total_kurus := round(v_rec.total_amount * 100)::bigint;
    v_cfg_count := jsonb_array_length(v_rec.split_config);
    v_member_ids := array[]::uuid[];
    v_shares := array[]::bigint[];
    v_percents := array[]::numeric[];

    if v_rec.split_type = 'equal' then
      v_base_kurus := v_total_kurus / v_cfg_count;
      v_rem_kurus := v_total_kurus % v_cfg_count;
      v_idx := 0;
      for v_item in
        select s.member_id
        from jsonb_to_recordset(v_rec.split_config) as s(
          member_id uuid,
          share_amount numeric(12, 2),
          share_percent numeric(6, 2)
        )
      loop
        v_member_ids := array_append(v_member_ids, v_item.member_id);
        v_shares := array_append(
          v_shares,
          v_base_kurus + case when v_idx < v_rem_kurus then 1 else 0 end
        );
        v_percents := array_append(v_percents, null::numeric);
        v_idx := v_idx + 1;
      end loop;
    elsif v_rec.split_type = 'custom' then
      v_assigned_kurus := 0;
      for v_item in
        select s.member_id, coalesce(s.share_amount, 0) as share_amount
        from jsonb_to_recordset(v_rec.split_config) as s(
          member_id uuid,
          share_amount numeric(12, 2),
          share_percent numeric(6, 2)
        )
      loop
        v_member_ids := array_append(v_member_ids, v_item.member_id);
        v_shares := array_append(v_shares, round(v_item.share_amount * 100)::bigint);
        v_percents := array_append(v_percents, null::numeric);
        v_assigned_kurus := v_assigned_kurus + round(v_item.share_amount * 100)::bigint;
      end loop;
      if v_assigned_kurus <> v_total_kurus then
        raise exception 'Tekrarlayan gider "%" pay toplamı tutara eşit değil.', v_rec.title;
      end if;
    else
      v_bp_sum := 0;
      v_assigned_kurus := 0;
      v_max_idx := 1;
      v_idx := 1;
      for v_item in
        select s.member_id, coalesce(s.share_percent, 0) as share_percent
        from jsonb_to_recordset(v_rec.split_config) as s(
          member_id uuid,
          share_amount numeric(12, 2),
          share_percent numeric(6, 2)
        )
      loop
        v_member_ids := array_append(v_member_ids, v_item.member_id);
        v_percents := array_append(v_percents, v_item.share_percent);
        v_bp_sum := v_bp_sum + round(v_item.share_percent * 100)::bigint;
        v_shares := array_append(
          v_shares,
          round(v_total_kurus * round(v_item.share_percent * 100)::bigint / 10000.0)::bigint
        );
        v_assigned_kurus := v_assigned_kurus + v_shares[v_idx];
        if v_item.share_percent > v_percents[v_max_idx] then
          v_max_idx := v_idx;
        end if;
        v_idx := v_idx + 1;
      end loop;
      if v_bp_sum <> 10000 then
        raise exception 'Tekrarlayan gider "%" yüzdeler toplamı %%100 olmalıdır.', v_rec.title;
      end if;
      v_shares[v_max_idx] := v_shares[v_max_idx] + (v_total_kurus - v_assigned_kurus);
    end if;

    if v_rec.frequency = 'monthly' then
      v_cursor := date_trunc('month', v_rec.start_date)::date;
      while v_cursor <= date_trunc('month', v_today)::date loop
        v_last_day := extract(day from (v_cursor + interval '1 month - 1 day'))::int;
        v_due_date := v_cursor + (least(v_rec.day_of_period, v_last_day) - 1);
        if v_due_date >= v_rec.start_date and v_due_date <= v_today then
          v_period_key := to_char(v_due_date, 'YYYY-MM');
          v_expense_id := null;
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
            recurring_id,
            recurring_period
          ) values (
            v_rec.group_id,
            v_rec.payer_member_id,
            v_rec.title,
            round(v_total_kurus / 100.0, 2),
            v_rec.category,
            v_rec.split_type,
            v_due_date::timestamptz,
            false,
            coalesce(v_rec.created_by, v_uid),
            v_rec.id,
            v_period_key
          )
          on conflict (recurring_id, recurring_period) do nothing
          returning id into v_expense_id;

          if v_expense_id is not null then
            for v_idx in 1..array_length(v_member_ids, 1) loop
              insert into public.expense_splits (
                expense_id,
                member_id,
                share_amount,
                share_percent
              ) values (
                v_expense_id,
                v_member_ids[v_idx],
                round(v_shares[v_idx] / 100.0, 2),
                v_percents[v_idx]
              );
            end loop;

            insert into public.activity_logs (
              group_id,
              actor_name,
              action_type,
              description,
              amount
            ) values (
              v_rec.group_id,
              v_actor_name,
              'recurring_expense_generated',
              '"' || v_rec.title || '" tekrarlayan gideri (' || v_period_key || ') oluşturuldu.',
              round(v_total_kurus / 100.0, 2)
            );
            v_created_count := v_created_count + 1;
          end if;
        end if;
        v_cursor := (v_cursor + interval '1 month')::date;
      end loop;
    else
      -- weekly: ISO haftası (1 = Pazartesi .. 7 = Pazar)
      v_cursor := date_trunc('week', v_rec.start_date)::date;
      while v_cursor <= date_trunc('week', v_today)::date loop
        v_due_date := v_cursor + (least(greatest(v_rec.day_of_period, 1), 7) - 1);
        if v_due_date >= v_rec.start_date and v_due_date <= v_today then
          v_period_key := to_char(v_due_date, 'IYYY-"W"IW');
          v_expense_id := null;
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
            recurring_id,
            recurring_period
          ) values (
            v_rec.group_id,
            v_rec.payer_member_id,
            v_rec.title,
            round(v_total_kurus / 100.0, 2),
            v_rec.category,
            v_rec.split_type,
            v_due_date::timestamptz,
            false,
            coalesce(v_rec.created_by, v_uid),
            v_rec.id,
            v_period_key
          )
          on conflict (recurring_id, recurring_period) do nothing
          returning id into v_expense_id;

          if v_expense_id is not null then
            for v_idx in 1..array_length(v_member_ids, 1) loop
              insert into public.expense_splits (
                expense_id,
                member_id,
                share_amount,
                share_percent
              ) values (
                v_expense_id,
                v_member_ids[v_idx],
                round(v_shares[v_idx] / 100.0, 2),
                v_percents[v_idx]
              );
            end loop;

            insert into public.activity_logs (
              group_id,
              actor_name,
              action_type,
              description,
              amount
            ) values (
              v_rec.group_id,
              v_actor_name,
              'recurring_expense_generated',
              '"' || v_rec.title || '" tekrarlayan gideri (' || v_period_key || ') oluşturuldu.',
              round(v_total_kurus / 100.0, 2)
            );
            v_created_count := v_created_count + 1;
          end if;
        end if;
        v_cursor := v_cursor + 7;
      end loop;
    end if;
  end loop;

  return v_created_count;
end;
$$;

grant execute on function public.generate_due_recurring_expenses(uuid) to authenticated;
