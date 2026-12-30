-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_book_for_client_options_v2(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_any boolean := public.session_books_for_anyone(p_workspace_id);
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not (v_any or public.has_permission(p_workspace_id, 'bookOwnAppointments')) then
    perform public.refuse('DKN01', null, 'booking for a client is not allowed');
  end if;
  return jsonb_build_object(
    'appointments', case when public.feature_effective(p_workspace_id, 'sessionAppointments')
                         then public.session_book_for_client_options_v1(p_workspace_id) else '[]'::jsonb end,
    'classes', case when not v_any then '[]'::jsonb else coalesce((
      select jsonb_agg(jsonb_build_object('id', sv.id, 'name', sv.name, 'dates', coalesce((
               select jsonb_agg(jsonb_build_object('session_id', s.id, 'starts_at', s.starts_at, 'ends_at', s.ends_at,
                        'practitioner', (select p.display_name from public.session_practitioners p where p.id = s.practitioner_id),
                        'leaders', public.session_leaders_json(s.id),
                        'capacity', s.capacity, 'taken', public.session_places_taken(s.id)) order by s.starts_at, s.id)
                 from public.sessions s
                where s.workspace_id = p_workspace_id and s.service_id = sv.id and s.state = 'scheduled'
                  and s.origin <> 'appointment' and s.starts_at > public.business_now(p_workspace_id)), '[]'::jsonb)) order by lower(sv.name), sv.id)
        from public.services sv
       where sv.workspace_id = p_workspace_id and sv.active and sv.offered_as in ('class', 'course')), '[]'::jsonb) end);
end;
$function$
