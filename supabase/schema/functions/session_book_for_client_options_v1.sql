-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_book_for_client_options_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_any boolean;
  v_me uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  v_any := public.session_books_for_anyone(p_workspace_id);
  if not v_any and not public.has_permission(p_workspace_id, 'bookOwnAppointments') then
    perform public.refuse('DKN01', null, 'booking for a client is not allowed');
  end if;
  v_me := public.session_caller_member(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'duration_minutes', x.duration_minutes,
                                        'practitioners', x.practitioners) order by lower(x.name), x.id)
      from (select sv.id, sv.name, sv.duration_minutes,
                   (select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.display_name)
                                     order by lower(p.display_name), p.id)
                      from public.session_practitioners p
                      join public.session_practitioner_services ps on ps.practitioner_id = p.id and ps.service_id = sv.id
                     where p.workspace_id = p_workspace_id and p.retired_at is null
                       and (v_any or p.member_id = v_me)
                       and public.session_place_refusal(p_workspace_id, sv.id, p.id) is null) as practitioners
              from public.services sv
             where sv.workspace_id = p_workspace_id and sv.offered_as = 'appointment' and sv.active
               and sv.duration_minutes is not null) x
     where x.practitioners is not null), '[]'::jsonb);
end;
$function$
