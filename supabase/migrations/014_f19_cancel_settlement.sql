-- =============================================================================
-- Migration 014 [F19]: Yanlış Kaydedilen Ödemeyi Geri Alma (Soft Delete)
-- Yalnızca ödemeyi kaydeden alacaklı (expenses.created_by = auth.uid() veya
-- ilgili alacaklı üyenin user_id'si = auth.uid()) mahsuplaşma kaydını iptal
-- edebilir. Fiziksel silme yerine deleted_at / deleted_by işaretlenir ve
-- activity_logs kaydı yazılır.
-- =============================================================================

create or replace function public.cancel_recorded_settlement(p_expense_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_expense public.expenses;
  v_is_creditor_user boolean := false;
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
    raise exception 'Ödeme kaydı bulunamadı veya zaten iptal edilmiş.';
  end if;

  if not v_expense.is_settlement then
    raise exception 'Bu işlem yalnızca ödeme kayıtları için kullanılabilir.';
  end if;

  select exists (
    select 1
    from public.expense_splits es
    inner join public.group_members gm on gm.id = es.member_id
    where es.expense_id = v_expense.id
      and gm.user_id = v_uid
  ) into v_is_creditor_user;

  if not (v_expense.created_by = v_uid or v_is_creditor_user) then
    raise exception 'Bu ödeme kaydını yalnızca ödemeyi kaydeden alacaklı iptal edebilir.';
  end if;

  update public.expenses
  set deleted_at = now(),
      deleted_by = v_uid
  where id = p_expense_id;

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
    v_expense.group_id,
    v_actor_name,
    'settlement_cancelled',
    v_actor_name || ' "' || v_expense.title || '" ödeme kaydını iptal etti.',
    round(v_expense.total_amount, 2)
  );
end;
$$;

grant execute on function public.cancel_recorded_settlement(uuid) to authenticated;
