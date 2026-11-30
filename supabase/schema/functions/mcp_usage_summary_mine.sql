-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_usage_summary_mine(p_installation_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_day timestamptz := date_trunc('day', now(), 'UTC');
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if public.mcp_is_delegated() then raise exception 'native client required' using errcode = '42501'; end if;
  return jsonb_build_object(
    'installation_id', coalesce(p_installation_id, public.installation_id()),
    'since', v_day,
    'clients', coalesce((
      select jsonb_agg(jsonb_build_object(
               'client_id', s.client_id,
               'client_name', coalesce(c.name, s.client_id),
               'requests_today', s.requests,
               'refusals', s.refusals,
               'applied', s.applied,
               'pending_validation', s.pending,
               'last_used_at', s.last_used_at)
             order by s.last_used_at desc, s.client_id)
        from (select coalesce(u.client_id, '') as client_id,
                     count(*) filter (where u.created_at >= v_day) as requests,
                     count(*) filter (where u.created_at >= v_day
                                        and u.outcome in ('denied', 'validation_error', 'rate_limited')) as refusals,
                     count(*) filter (where u.created_at >= v_day
                                        and u.outcome = 'completed' and u.mutation) as applied,
                     count(*) filter (where u.created_at >= v_day
                                        and u.outcome = 'pending_validation') as pending,
                     max(u.created_at) as last_used_at
                from public.mcp_usage u
               where u.local_user_id = auth.uid()
                 and u.installation_id = coalesce(p_installation_id, public.installation_id())
               group by coalesce(u.client_id, '')) s
        left join public.mcp_clients c on c.client_id = s.client_id), '[]'::jsonb));
end;
$function$
