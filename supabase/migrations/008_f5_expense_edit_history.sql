-- =============================================================================
-- Migration 008 [F5]: Harcama Düzenleme ve Değişiklik Geçmişi
-- expense_history tablosunu ve yalnızca yetkili kullanıcıların (D4: oluşturan,
-- ödeyen veya grup kurucusu) çağırabileceği atomik update_expense_with_splits
-- RPC fonksiyonunu ekler. Ertelenmiş split toplamı kısıtıyla (003) uyumludur.
-- =============================================================================

alter table public.expenses
  add column if not exists updated_at timestamptz;

create table if not exists public.expense_history (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.expenses (id) on delete cascade,
  group_id uuid not null references public.groups (id) on delete cascade,
  changed_by uuid references public.profiles (id) on delete set null,
  changer_name text not null,
  field_name text not null,
  old_value text,
  new_value text,
  changed_at timestamptz not null default now()
);

create index if not exists idx_expense_history_expense
  on public.expense_history (expense_id, changed_at desc);

create index if not exists idx_expense_history_group
  on public.expense_history (group_id, changed_at desc);

alter table public.expense_history enable row level security;

drop policy if exists "expense_history_select_member" on public.expense_history;
create policy "expense_history_select_member"
  on public.expense_history for select
  using (public.is_group_member(group_id) or public.is_group_creator(group_id));

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'expense_history'
  ) then
    alter publication supabase_realtime add table public.expense_history;
  end if;
end $$;

create or replace function public.update_expense_with_splits(
  p_expense_id uuid,
  p_payer_member_id uuid,
  p_title text,
  p_total_amount numeric(12, 2),
  p_category text,
  p_split_type text,
  p_date timestamptz,
  p_receipt_image_url text default null,
  p_splits jsonb default '[]'::jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_old public.expenses;
  v_old_payer_user_id uuid;
  v_old_payer_name text;
  v_new_payer_name text;
  v_title text := trim(coalesce(p_title, ''));
  v_category text := coalesce(nullif(trim(p_category), ''), 'Diğer');
  v_date timestamptz := coalesce(p_date, now());
  v_total_kurus bigint;
  v_old_total_kurus bigint;
  v_splits_kurus bigint;
  v_split_count int;
  v_negative_count int;
  v_invalid_member_count int;
  v_old_splits_sig text;
  v_new_splits_sig text;
  v_actor_name text;
  v_changed_count int := 0;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  select * into v_old
  from public.expenses
  where id = p_expense_id
  for update;

  if v_old.id is null or v_old.deleted_at is not null then
    raise exception 'Harcama bulunamadı veya iptal edilmiş.';
  end if;

  if v_old.is_settlement then
    raise exception 'Mahsuplaşma kayıtları düzenlenemez.';
  end if;

  select gm.user_id, gm.display_name
    into v_old_payer_user_id, v_old_payer_name
  from public.group_members gm
  where gm.id = v_old.payer_member_id;

  if not (
    v_old.created_by = v_uid
    or public.is_group_creator(v_old.group_id)
    or (v_old_payer_user_id is not null and v_old_payer_user_id = v_uid)
  ) then
    raise exception 'Bu harcamayı yalnızca ekleyen, ödeyen veya grup kurucusu düzenleyebilir.';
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

  select gm.display_name into v_new_payer_name
  from public.group_members gm
  where gm.id = p_payer_member_id
    and gm.group_id = v_old.group_id;

  if not found then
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
          and gm.group_id = v_old.group_id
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
  v_old_total_kurus := round(v_old.total_amount * 100)::bigint;

  if v_splits_kurus <> v_total_kurus then
    raise exception 'Payların toplamı harcama tutarına tam eşit olmalıdır (fark: % kuruş).',
      (v_total_kurus - v_splits_kurus);
  end if;

  select coalesce(string_agg(sig, '|' order by sig), '')
    into v_old_splits_sig
  from (
    select es.member_id::text || ':' || round(es.share_amount * 100)::bigint::text as sig
    from public.expense_splits es
    where es.expense_id = p_expense_id
  ) old_s;

  select coalesce(string_agg(sig, '|' order by sig), '')
    into v_new_splits_sig
  from (
    select s.member_id::text || ':' || round(s.share_amount * 100)::bigint::text as sig
    from jsonb_to_recordset(p_splits) as s(
      member_id uuid,
      share_amount numeric(12, 2),
      share_percent numeric(6, 2)
    )
  ) new_s;

  select coalesce(nullif(trim(p.full_name), ''), 'Üye')
    into v_actor_name
  from public.profiles p
  where p.id = v_uid;
  v_actor_name := coalesce(v_actor_name, 'Üye');

  update public.expenses
  set payer_member_id = p_payer_member_id,
      title = v_title,
      total_amount = round(p_total_amount, 2),
      category = v_category,
      split_type = p_split_type,
      date = v_date,
      receipt_image_url = p_receipt_image_url,
      updated_at = now()
  where id = p_expense_id;

  delete from public.expense_splits
  where expense_id = p_expense_id;

  insert into public.expense_splits (
    expense_id,
    member_id,
    share_amount,
    share_percent
  )
  select
    p_expense_id,
    s.member_id,
    round(s.share_amount, 2),
    s.share_percent
  from jsonb_to_recordset(p_splits) as s(
    member_id uuid,
    share_amount numeric(12, 2),
    share_percent numeric(6, 2)
  );

  if v_old.title <> v_title then
    insert into public.expense_history (
      expense_id, group_id, changed_by, changer_name, field_name, old_value, new_value
    ) values (
      p_expense_id, v_old.group_id, v_uid, v_actor_name, 'title', v_old.title, v_title
    );
    v_changed_count := v_changed_count + 1;
  end if;

  if v_old_total_kurus <> v_total_kurus then
    insert into public.expense_history (
      expense_id, group_id, changed_by, changer_name, field_name, old_value, new_value
    ) values (
      p_expense_id,
      v_old.group_id,
      v_uid,
      v_actor_name,
      'total_amount',
      to_char(v_old_total_kurus / 100.0, 'FM999999990.00'),
      to_char(v_total_kurus / 100.0, 'FM999999990.00')
    );
    v_changed_count := v_changed_count + 1;
  end if;

  if v_old.category <> v_category then
    insert into public.expense_history (
      expense_id, group_id, changed_by, changer_name, field_name, old_value, new_value
    ) values (
      p_expense_id, v_old.group_id, v_uid, v_actor_name, 'category', v_old.category, v_category
    );
    v_changed_count := v_changed_count + 1;
  end if;

  if v_old.payer_member_id <> p_payer_member_id then
    insert into public.expense_history (
      expense_id, group_id, changed_by, changer_name, field_name, old_value, new_value
    ) values (
      p_expense_id,
      v_old.group_id,
      v_uid,
      v_actor_name,
      'payer_member_id',
      coalesce(v_old_payer_name, 'Üye'),
      coalesce(v_new_payer_name, 'Üye')
    );
    v_changed_count := v_changed_count + 1;
  end if;

  if v_old.split_type <> p_split_type then
    insert into public.expense_history (
      expense_id, group_id, changed_by, changer_name, field_name, old_value, new_value
    ) values (
      p_expense_id, v_old.group_id, v_uid, v_actor_name, 'split_type', v_old.split_type, p_split_type
    );
    v_changed_count := v_changed_count + 1;
  end if;

  if v_old.date::date <> v_date::date then
    insert into public.expense_history (
      expense_id, group_id, changed_by, changer_name, field_name, old_value, new_value
    ) values (
      p_expense_id,
      v_old.group_id,
      v_uid,
      v_actor_name,
      'date',
      to_char(v_old.date, 'DD.MM.YYYY'),
      to_char(v_date, 'DD.MM.YYYY')
    );
    v_changed_count := v_changed_count + 1;
  end if;

  if v_changed_count = 0 and v_old_splits_sig <> v_new_splits_sig then
    insert into public.expense_history (
      expense_id, group_id, changed_by, changer_name, field_name, old_value, new_value
    ) values (
      p_expense_id,
      v_old.group_id,
      v_uid,
      v_actor_name,
      'splits',
      'Önceki dağılım',
      'Güncel dağılım'
    );
  end if;

  insert into public.activity_logs (
    group_id,
    actor_name,
    action_type,
    description,
    amount
  ) values (
    v_old.group_id,
    v_actor_name,
    'expense_edited',
    v_actor_name || ' "' || v_title || '" harcamasını düzenledi.',
    round(p_total_amount, 2)
  );
end;
$$;

grant execute on function public.update_expense_with_splits(
  uuid, uuid, text, numeric, text, text, timestamptz, text, jsonb
) to authenticated;
