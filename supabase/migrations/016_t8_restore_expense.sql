-- =============================================================================
-- Migration 016 [T8]: Silinen Harcamayı Geri Alma (Soft-Delete Restore RPC)
-- 005_d4_expense_permissions.sql içindeki soft-delete kalıbının simetriğidir.
-- Yalnızca harcamayı iptal eden kişi (deleted_by = auth.uid()) veya grup
-- kurucusu, silinme üzerinden en fazla 5 dakika geçmiş normal harcamaları
-- geri alabilir. İşlem deleted_at / deleted_by alanlarını temizler ve
-- activity_logs tablosuna 'expense_restored' kaydı yazar.
-- =============================================================================

create or replace function public.restore_expense(p_expense_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_expense public.expenses;
  v_actor_name text;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  select * into v_expense
  from public.expenses
  where id = p_expense_id
  for update;

  if v_expense.id is null then
    raise exception 'Harcama bulunamadı.';
  end if;

  if v_expense.is_settlement then
    raise exception 'Bu işlem yalnızca harcama kayıtları için kullanılabilir.';
  end if;

  if v_expense.deleted_at is null then
    raise exception 'Bu harcama zaten aktif.';
  end if;

  if not (
    v_expense.deleted_by = v_uid
    or public.is_group_creator(v_expense.group_id)
  ) then
    raise exception 'Bu harcamayı yalnızca iptal eden kişi veya grup kurucusu geri alabilir.';
  end if;

  if now() - v_expense.deleted_at > interval '5 minutes' then
    raise exception 'Harcama geri alma süresi (5 dakika) doldu.';
  end if;

  update public.expenses
  set deleted_at = null,
      deleted_by = null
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
  )
  values (
    v_expense.group_id,
    v_actor_name,
    'expense_restored',
    v_actor_name || ' "' || v_expense.title || '" harcamasını geri aldı.',
    round(v_expense.total_amount, 2)
  );
end;
$$;

grant execute on function public.restore_expense(uuid) to authenticated;
