-- =============================================================================
-- Migration 003 [D3]: Sıfır Toplam Değişmezi (Split Sum = Total Amount)
-- Ertelenmiş (DEFERRABLE INITIALLY DEFERRED) constraint trigger ile transaction
-- commit edilirken expense_splits toplamının expenses.total_amount değerine
-- kuruşuna kadar tam eşit olması zorunlu kılınır.
-- =============================================================================

create or replace function public.enforce_expense_splits_sum()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_expense_id uuid;
  v_total_kurus bigint;
  v_splits_kurus bigint;
  v_split_count int;
begin
  if tg_table_name = 'expenses' then
    v_expense_id := new.id;
  else
    v_expense_id := coalesce(new.expense_id, old.expense_id);
  end if;

  if v_expense_id is null then
    return null;
  end if;

  select round(e.total_amount * 100)::bigint
    into v_total_kurus
  from public.expenses e
  where e.id = v_expense_id;

  -- Harcama silindiyse (cascade) kontrol gerekmez.
  if not found then
    return null;
  end if;

  select
    count(*)::int,
    coalesce(sum(round(es.share_amount * 100)::bigint), 0)
  into
    v_split_count,
    v_splits_kurus
  from public.expense_splits es
  where es.expense_id = v_expense_id;

  if v_split_count = 0 or v_splits_kurus <> v_total_kurus then
    raise exception using
      errcode = '23514',
      message = format(
        'Harcama paylarının toplamı harcama tutarına kuruşuna kadar eşit olmalıdır (toplam: %s kuruş, paylar: %s kuruş, fark: %s kuruş).',
        v_total_kurus,
        v_splits_kurus,
        (v_total_kurus - v_splits_kurus)
      );
  end if;

  return null;
end;
$$;

drop trigger if exists trg_expenses_enforce_splits_sum on public.expenses;
create constraint trigger trg_expenses_enforce_splits_sum
  after insert or update of total_amount on public.expenses
  deferrable initially deferred
  for each row
  execute function public.enforce_expense_splits_sum();

drop trigger if exists trg_expense_splits_enforce_sum on public.expense_splits;
create constraint trigger trg_expense_splits_enforce_sum
  after insert or update or delete on public.expense_splits
  deferrable initially deferred
  for each row
  execute function public.enforce_expense_splits_sum();
