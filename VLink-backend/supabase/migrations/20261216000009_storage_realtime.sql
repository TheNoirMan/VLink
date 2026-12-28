-- 009_storage_realtime.sql
set search_path = public, extensions;

-- STORAGE BUCKETS (free plan = 1 GB total, so cap every upload and compress in the app) ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('mechanic-photos',    'mechanic-photos',    true,  524288,  array['image/jpeg','image/png','image/webp']),
  ('review-photos',      'review-photos',      true,  524288,  array['image/jpeg','image/png','image/webp']),
  ('issue-photos',       'issue-photos',       false, 524288,  array['image/jpeg','image/png','image/webp']),
  ('mechanic-documents', 'mechanic-documents', false, 1048576, array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict (id) do nothing;

-- Path convention for every upload:  <auth.uid()>/<anything>.<ext>
create policy "upload own files" on storage.objects for insert to authenticated
  with check (bucket_id in ('mechanic-photos','review-photos','issue-photos','mechanic-documents')
              and (storage.foldername(name))[1] = auth.uid()::text);

create policy "delete own files" on storage.objects for delete to authenticated
  using (bucket_id in ('mechanic-photos','review-photos','issue-photos','mechanic-documents')
         and (storage.foldername(name))[1] = auth.uid()::text);

-- private buckets: owner, admin, and (issue photos only) the mechanic assigned to that job
create policy "read private own or admin" on storage.objects for select to authenticated
  using (bucket_id in ('issue-photos','mechanic-documents')
         and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));

create policy "read issue photo as assigned mechanic" on storage.objects for select to authenticated
  using (bucket_id = 'issue-photos'
         and exists (select 1 from public.jobs j
                      where j.issue_photo_path = storage.objects.name
                        and j.mechanic_id = auth.uid()
                        and j.status in ('accepted','en_route','arrived','inspecting','quoted','in_service','completed')));

-- REALTIME ----------------------------------------------------------------------------------------
-- Live mechanic location goes over a PRIVATE Broadcast channel named  job:<job_id>
-- Both participants may send and receive while the job is live. Client must use { config: { private: true } }.
create policy "job channel read" on realtime.messages for select to authenticated
  using (realtime.messages.extension in ('broadcast','presence') and public.can_access_job_channel(realtime.topic()));
create policy "job channel write" on realtime.messages for insert to authenticated
  with check (realtime.messages.extension in ('broadcast','presence') and public.can_access_job_channel(realtime.topic()));

-- Tables the apps subscribe to with postgres_changes (RLS still applies to every event)
alter publication supabase_realtime add table
  public.job_offers, public.jobs, public.messages, public.notifications, public.job_items;
