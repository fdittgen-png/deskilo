-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_ready(p_workspace_id uuid, p_goal text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_missing text;
begin
  begin
    -- a goal without a check here is a fault and ends as unknown, never as ready
    case p_goal
      when 'class_booking' then v_missing := public.setup_goal_class_missing(p_workspace_id);
      when 'appointment' then v_missing := public.setup_goal_appointment_missing(p_workspace_id);
      when 'place_booking' then v_missing := public.setup_goal_place_missing(p_workspace_id);
      when 'membership_fee' then v_missing := public.setup_goal_fee_missing(p_workspace_id);
      -- a quote is sent only when the invoice it would become is complete
      when 'invoice', 'quote' then v_missing := public.setup_goal_customer_missing(p_workspace_id);
      when 'time' then v_missing := public.setup_goal_time_missing(p_workspace_id);
    end case;
    -- what there is to book is booked by a member, who needs the right to it
    if v_missing is null and p_goal in ('class_booking', 'appointment', 'place_booking')
       and not public.role_holds(p_workspace_id, 'member', 'makeReservations') then
      v_missing := 'members_may_not_book';
    end if;
  exception
    -- Whole classes by their first name: a fault or a refusal (any DK code) from inside the check. The reader has been
    -- judged before, so the rest of the guide goes on. What stops the whole server, or the time limit, is not caught.
    when plpgsql_error or case_not_found or cardinality_violation or data_exception
      or syntax_error_or_access_rule_violation or sqlstate 'DK000' then
      raise warning 'whether % can be done in % was not checked: % (%)', p_goal, p_workspace_id, sqlerrm, sqlstate;
      return jsonb_build_object('goal', p_goal, 'state', 'unknown', 'missing', null, 'step', null);
  end;
  return jsonb_build_object('goal', p_goal, 'state', case when v_missing is null then 'ready' else 'missing' end,
    'missing', v_missing, 'step', public.setup_goal_missing_steps() -> v_missing);
end;
$function$
