-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.decision_waits_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_names boolean;
  v_requests jsonb;
  v_bills jsonb;
begin
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or public.mcp_is_delegated() then
    perform public.refuse('DKN01', '{"reason": "member"}'::jsonb, 'not a member');
  end if;
  v_names := public.has_permission(p_workspace_id, 'viewDirectory') or public.has_permission(p_workspace_id, 'manageMembers');
  select coalesce(jsonb_agg(public.request_waits_json(w.e, v_me, v_names) order by (w.e).created_at desc, (w.e).id desc), '[]'::jsonb)
    into v_requests
    from (select e from public.events e
           where e.workspace_id = p_workspace_id and e.status = 'pending'
             and public.event_type_waits_for_decision(e.type) is true
             and public.event_readable(e.workspace_id, e.type, e.actor_member_id, e.subject_member_id)
             and public.booking_event_visible(e.workspace_id, e.reservation_id)
           order by e.created_at desc, e.id desc limit 200) w;
  if public.feature_effective(p_workspace_id, 'purchases') and public.has_permission(p_workspace_id, 'approveExpenses') then
    v_bills := public.decision_waits_for(p_workspace_id, 'approveExpenses', v_me);
    if not v_names then
      v_bills := jsonb_build_object('who', '[]'::jsonb,
        'more', jsonb_array_length(v_bills -> 'who') + (v_bills ->> 'more')::int);
    end if;
  end if;
  return jsonb_build_object('requests', v_requests, 'bills', v_bills);
end;
$function$
