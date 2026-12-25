-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_second_person_approvers_v1(p_workspace_id uuid, p_action text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.counter_till_or_finance_actor(p_workspace_id);
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object('member_id', h.member_id, 'name', h.name) order by h.name, h.member_id)
      from public.decision_holders(p_workspace_id, public.counter_second_person_right(p_action), v_me) h), '[]'::jsonb);
end;
$function$
