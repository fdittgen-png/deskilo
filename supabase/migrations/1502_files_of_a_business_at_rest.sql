-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three rules more on the files; they say no only for a business at rest, and nothing an app reads is different)
--
-- A business at rest takes no change, and its files are part of it. The guard of the rest stands on the tables of public; who may
-- draw plans, design documents or issue invoices could still put, replace or remove a file of a business at rest.
--
-- The rules are restrictive: they come on top of those that say who may write, and allow nobody anything. Putting and replacing
-- a file gets the answer every other change gets (DKR24). A removal cannot: a rule about the rows a statement may see is asked for
-- rows of other businesses as well, and must not raise there. It finds no such file and removes nothing. Reading goes on. The
-- server itself (the service key) passes these rules: the operator's tool brings and takes away files of a business at rest.
-- The pictures of persons (avatars) belong to no business and do not rest.

-- The business whose folder holds [p_name], or null when the first folder names none. The folder is read as the rules that allow a write
-- read it, by a cast: an id has more than one spelling there.
create or replace function public.file_business(p_bucket text, p_name text)
returns uuid language plpgsql stable set search_path = public as $fn$
begin
  if p_bucket not in ('floor-plans', 'bank-statements', 'invoice-originals') then return null; end if;
  return ((storage.foldername(p_name))[1])::uuid;
exception when invalid_text_representation then
  return null;
end
$fn$;
revoke execute on function public.file_business(text, text) from public, anon;
grant execute on function public.file_business(text, text) to authenticated;
comment on function public.file_business(text, text) is 'The business whose folder holds a stored file; null for the picture of a person.';

-- Whether a business is 'awake' or 'at_rest' at this moment, or 'older_view' when the transaction cannot know. It takes the lock a guarded
-- row takes: putting to rest waits for this transaction, and this one waits for a rest that is beginning and then looks afresh. Not
-- for the app: it says of any business whether it rests.
create or replace function public.file_business_rests(p_workspace_id uuid)
returns text language plpgsql volatile security definer set search_path = public as $fn$
begin
  lock table public.businesses_at_rest in access share mode;
  if current_setting('transaction_isolation') not in ('read committed', 'read uncommitted') then
    begin
      perform 1 from public.workspaces w where w.id = p_workspace_id for share;
    exception when serialization_failure then
      return 'older_view';
    end;
  end if;
  return case when exists (select 1 from public.businesses_at_rest r where r.workspace_id = p_workspace_id) then 'at_rest' else 'awake' end;
end
$fn$;
revoke execute on function public.file_business_rests(uuid) from public, anon, authenticated;
comment on function public.file_business_rests(uuid) is
  'Whether a business is at rest now, looked at under the lock of the rest. Only for the rules on stored files.';

-- Whether a file may be put at [p_name], or the file [p_id] moved or replaced there. The old place of the file counts as well: the
-- statement still sees it there. A business has one folder, named as the database writes its id. Who is no member hears the same no
-- whether the business rests or not; the rules that allow a write are for members only.
create or replace function public.file_change_allowed(p_bucket text, p_name text, p_id uuid)
returns boolean language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_new uuid := public.file_business(p_bucket, p_name);
  v_business uuid;
begin
  if p_bucket in ('floor-plans', 'bank-statements', 'invoice-originals') and v_new::text is distinct from split_part(p_name, '/', 1) then
    return false;
  end if;
  for v_business in
    select v_new where v_new is not null
    union
    select f.b from (select public.file_business(o.bucket_id, o.name) as b from storage.objects o where o.id = p_id) f where f.b is not null
    order by 1
  loop
    if not coalesce(public.is_member_of(v_business), false) then return false; end if;
    case public.file_business_rests(v_business)
      when 'at_rest' then
        perform public.refuse('DKR24', jsonb_build_object('reason', 'at_rest'),
                              'this business is at rest: nothing is lost, and nothing can be changed until it goes on. Ask the operator of the server');
      when 'older_view' then
        perform public.refuse('DKR25', jsonb_build_object('reason', 'older_view'),
                              'this business was put to rest or woken meanwhile: try again');
      else null;
    end case;
  end loop;
  return true;
end
$fn$;
revoke execute on function public.file_change_allowed(text, text, uuid) from public, anon;
grant execute on function public.file_change_allowed(text, text, uuid) to authenticated;
comment on function public.file_change_allowed(text, text, uuid) is
  'Whether a stored file may be put or replaced: not while its business is at rest (DKR24).';

-- Whether a stored file must not be removed because its business is at rest, or because the transaction cannot know. It never raises. To
-- who is no member it always says false: the rules that allow a removal refuse them.
create or replace function public.file_at_rest(p_bucket text, p_name text)
returns boolean language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_business uuid := public.file_business(p_bucket, p_name);
begin
  if v_business is null or not coalesce(public.is_member_of(v_business), false) then return false; end if;
  return public.file_business_rests(v_business) <> 'awake';
end
$fn$;
revoke execute on function public.file_at_rest(text, text) from public, anon;
grant execute on function public.file_at_rest(text, text) to authenticated;
comment on function public.file_at_rest(text, text) is 'Whether a stored file stays because its business is at rest; false for who is no member.';

create policy business_rest_insert on storage.objects as restrictive for insert to authenticated
  with check (public.file_change_allowed(bucket_id, name, null));
create policy business_rest_update on storage.objects as restrictive for update to authenticated
  using (true) with check (public.file_change_allowed(bucket_id, name, id));
create policy business_rest_delete on storage.objects as restrictive for delete to authenticated
  using (not public.file_at_rest(bucket_id, name));

select public.set_deskilo_schema_version(1502);
