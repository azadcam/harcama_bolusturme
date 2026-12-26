-- =============================================================================
-- Migration 007 [D7]: Davet Kodunu Yenileme (Yalnızca Grup Kurucusu)
-- Sızan davet kodunu geçersiz kılıp yeni benzersiz 6 haneli kod üretir ve
-- activity_logs kaydı oluşturur.
-- =============================================================================

create or replace function public.regenerate_invite_code(
  target_group_id uuid
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_group public.groups;
  v_new_code text;
  v_actor_name text;
begin
  if v_uid is null then
    raise exception 'Oturum açmanız gerekiyor.';
  end if;

  select * into v_group
  from public.groups
  where id = target_group_id
  for update;

  if v_group.id is null then
    raise exception 'Grup bulunamadı.';
  end if;

  if v_group.created_by <> v_uid then
    raise exception 'Davet kodunu yalnızca grup kurucusu yenileyebilir.';
  end if;

  loop
    v_new_code := public.generate_invite_code();
    exit when v_new_code <> v_group.invite_code;
  end loop;

  update public.groups
  set invite_code = v_new_code
  where id = target_group_id;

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
    target_group_id,
    coalesce(v_actor_name, 'Üye'),
    'invite_code_regenerated',
    coalesce(v_actor_name, 'Üye') || ' grup davet kodunu yeniledi.'
  );

  return v_new_code;
end;
$$;

grant execute on function public.regenerate_invite_code(uuid) to authenticated;
