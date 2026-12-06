-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_list_sessions(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_window tstzrange := public.mcp_session_window(p_args);
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if v_window is null then
    return public.mcp_outcome('validation_error', null, 'invalid_arguments');
  end if;
  return public.mcp_outcome('completed', jsonb_build_object('items', (
    select coalesce(jsonb_agg(jsonb_build_object(
             'session_id', s.id, 'service', v.name, 'starts_at', s.starts_at, 'ends_at', s.ends_at,
             'capacity', s.capacity, 'taken', p.taken, 'waiting', p.waiting) order by s.starts_at, s.id), '[]'::jsonb)
      from public.session_places_core(c.workspace_id, lower(v_window), upper(v_window)) p
      join public.sessions s on s.id = p.session_id
      left join public.services v on v.id = s.service_id)));
end;
$function$
