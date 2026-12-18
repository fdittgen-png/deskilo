-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_records_of_v1(p_workspace_id uuid, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_path text := public.client_record_access(p_workspace_id, p_member_id, 'operational', null);
  v_list jsonb;
begin
  if v_path is null then
    perform public.client_record_closed();
  end if;
  -- the administrator, who keeps the records and their holds, also sees which are held
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'purpose', r.purpose, 'category', r.category, 'state', r.state,
                                               'revision', r.revision, 'review_needed', r.retention_policy_id is null,
                                               'created_at', r.created_at)
                            || case when v_path = 'administrator'
                                    then jsonb_build_object('held', public.client_record_held(p_workspace_id, r.id))
                                    else '{}'::jsonb end
                            order by r.created_at, r.id), '[]'::jsonb)
    into v_list
    from public.client_records r
   where r.workspace_id = p_workspace_id and r.member_id = p_member_id
     and (r.category = 'operational'
          or public.client_record_access(p_workspace_id, p_member_id, r.category, r.author_member_id) is not null);
  insert into public.client_record_reads (workspace_id, member_id, read_kind, reader_member_id, reach)
  values (p_workspace_id, p_member_id, 'records', public.client_record_reader(p_workspace_id), v_path);
  return v_list;
end;
$function$
