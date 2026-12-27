-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.passes_ending_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_month text := to_char(public.workspace_today(p_workspace_id), 'YYYY-MM');
  v_limits jsonb := public.overview_class_limits();
begin
  perform public.kpi_overview_scope(p_workspace_id, 'sessions.passes_ending', v_month, v_month);
  perform public.require_class_figure(p_workspace_id, 'sessions.passes_ending');
  return jsonb_build_object('max_sessions', v_limits -> 'pass_sessions', 'max_days', v_limits -> 'pass_days', 'passes', (
    select coalesce(jsonb_agg(jsonb_build_object('entitlement_id', p.entitlement_id, 'member_id', p.member_id,
             'name', public.session_person_name(m),
             'pass', p.pass, 'sessions_left', p.sessions_left, 'valid_until', p.valid_until)
             order by p.valid_until nulls last, p.sessions_left, p.entitlement_id), '[]'::jsonb)
      from public.passes_ending_on(p_workspace_id, public.workspace_today(p_workspace_id)) p
      join public.members m on m.id = p.member_id and public.session_bookable(p_workspace_id, m.id)));
end
$function$
