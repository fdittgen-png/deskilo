-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_dispose(p_record client_records, p_action text, p_cause text, p_by_member_id uuid, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform set_config('deskilo.record_disposal', p_record.id::text, true);
  if p_action = 'erase' then
    -- the notes and the released holds go with it, by their foreign keys
    delete from public.client_records where id = p_record.id;
  elsif p_action = 'anonymise' then
    delete from public.client_record_note_revisions where record_id = p_record.id;
    delete from public.client_record_holds where record_id = p_record.id;
    update public.client_records
       set state = 'anonymised', member_id = null, purpose = null, author_member_id = null, revision = p_record.revision + 1
     where id = p_record.id;
  elsif p_action = 'archive' then
    update public.client_records set state = 'archived', revision = p_record.revision + 1 where id = p_record.id;
  else
    raise exception 'not an action of a retention policy' using errcode = 'DKX06', detail = 'terms';
  end if;
  perform set_config('deskilo.record_disposal', '', true);
  insert into public.client_record_disposals (workspace_id, record_id, member_id, action, cause, retention_policy_id,
                                              retention_policy_version, disposed_by_member_id, request_id)
  values (p_record.workspace_id, p_record.id, p_record.member_id, p_action, p_cause, p_record.retention_policy_id,
          p_record.retention_policy_version, p_by_member_id, p_request_id);
end;
$function$
