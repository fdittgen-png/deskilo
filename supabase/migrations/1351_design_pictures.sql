-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three rules more on the files; an earlier app shows a designer the same page and its upload is no longer refused)
--
-- Who may design the documents also keeps their pictures. A logo, a stamp or a signature stands under "<workspace>/report/" of
-- the floor-plans bucket, where only the owner could write (0036); who keeps the sites writes everywhere but there (0363). A
-- person with designDocuments saved a design and was refused the picture in it.
--
-- The rules of 0036 and 0363 stay as they are: this right opens the folder of the documents and nothing else of the bucket.

drop policy if exists floor_plans_insert_designs on storage.objects;
create policy floor_plans_insert_designs on storage.objects
  for insert with check (
    bucket_id = 'floor-plans'
    and coalesce((storage.foldername(name))[2], '') = 'report'
    and public.has_permission((storage.foldername(name))[1]::uuid, 'designDocuments')
  );

drop policy if exists floor_plans_update_designs on storage.objects;
create policy floor_plans_update_designs on storage.objects
  for update using (
    bucket_id = 'floor-plans'
    and coalesce((storage.foldername(name))[2], '') = 'report'
    and public.has_permission((storage.foldername(name))[1]::uuid, 'designDocuments')
  );

drop policy if exists floor_plans_delete_designs on storage.objects;
create policy floor_plans_delete_designs on storage.objects
  for delete using (
    bucket_id = 'floor-plans'
    and coalesce((storage.foldername(name))[2], '') = 'report'
    and public.has_permission((storage.foldername(name))[1]::uuid, 'designDocuments')
  );

select public.set_deskilo_schema_version(1351);
