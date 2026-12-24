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
  if p_action in ('erase', 'anonymise') then
    -- the notes and the released holds go with it, by their foreign keys
    delete from public.client_records where id = p_record.id;
    if p_action = 'anonymise' then
      -- a row under an id nobody is told; the creation as its day, for the hour would find it again in what was seen before
      insert into public.client_records (workspace_id, category, retention_policy_id, retention_policy_version, state, created_at)
      select w.id, p_record.category, p_record.retention_policy_id, p_record.retention_policy_version, 'anonymised',
             date_trunc('day', p_record.created_at at time zone z.name) at time zone z.name
        from public.workspaces w cross join lateral (select coalesce(nullif(w.timezone, ''), 'UTC') as name) z
       where w.id = p_record.workspace_id;
    end if;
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
