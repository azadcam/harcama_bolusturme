-- =============================================================================
-- Migration 006 [G4]: Fiş Depolama (receipts) Silme Yetkisi Politikası
-- Yalnızca dosyanın sahibi, grup kurucusu veya ilgili harcamayı oluşturan /
-- ödeyen kullanıcı fiş görselini storage bucket'ından silebilir.
-- =============================================================================

drop policy if exists "receipts_delete_group_member" on storage.objects;
drop policy if exists "receipts_delete_authorized" on storage.objects;

create policy "receipts_delete_authorized"
  on storage.objects for delete
  using (
    bucket_id = 'receipts'
    and (
      owner = auth.uid()
      or public.is_group_creator(((storage.foldername(name))[1])::uuid)
      or exists (
        select 1
        from public.expenses e
        left join public.group_members pm on pm.id = e.payer_member_id
        where e.receipt_image_url = storage.objects.name
          and (
            e.created_by = auth.uid()
            or pm.user_id = auth.uid()
          )
      )
    )
  );
