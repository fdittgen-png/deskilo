-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_usage_summary_workspace(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_since timestamptz := date_trunc('day', now(), 'UTC') - interval '29 days';
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if public.mcp_is_delegated() then raise exception 'native client required' using errcode = '42501'; end if;
  if p_workspace_id is null or not public.has_permission(p_workspace_id, 'manageIntegrations') then
    begin
      perform public.require_database_reviewer();
    exception when others then
      raise exception 'only the workspace owner or a database administrator' using errcode = '42501';
    end;
  end if;
  return jsonb_build_object(
    'workspace_id', p_workspace_id,
    'since', v_since,
    'rows', coalesce((
      select jsonb_agg(jsonb_build_object(
               'day', s.day, 'operation', s.operation,
               'requests', s.requests, 'refusals', s.refusals, 'applied', s.applied,
               'pending_validation', s.pending, 'people', s.people)
             order by s.day desc, s.operation)
        from (select (u.created_at at time zone 'UTC')::date as day,
                     u.operation,
                     count(*) as requests,
                     count(*) filter (where u.outcome in ('denied', 'validation_error', 'rate_limited')) as refusals,
                     count(*) filter (where u.outcome = 'completed' and u.mutation) as applied,
                     count(*) filter (where u.outcome = 'pending_validation') as pending,
                     count(distinct u.local_user_id) as people
                from public.mcp_usage u
               where u.workspace_id = p_workspace_id
                 and u.installation_id = public.installation_id()
                 and u.created_at >= v_since
               group by 1, 2) s), '[]'::jsonb));
end;
$function$
