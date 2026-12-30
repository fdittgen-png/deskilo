-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_get_setup_status(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refusal jsonb := public.mcp_setup_refusal(c.workspace_id, p_args, array['workspace_id']);
  v_status jsonb;
  v_steps jsonb;
  v_next_milestone text;
  v_next_rank bigint;
  v_next_step text;
begin
  if v_refusal is not null then return v_refusal; end if;
  v_status := public.workspace_setup_status(c.workspace_id);
  -- The first milestone this space has chosen and not reached (the app's
  -- SetupStatus.nextMilestone).
  select m->>'milestone', o into v_next_milestone, v_next_rank
    from jsonb_array_elements(v_status->'milestones') with ordinality x(m, o)
   where (m->>'applies')::boolean and not (m->>'reached')::boolean
   order by o limit 1;
  -- What an assistant may do with each step: a step with a credential only
  -- in the app; a step only the person can tell is done marked done; an
  -- optional one set aside; anything else done by the person on its screen.
  select coalesce(jsonb_agg(s || jsonb_build_object('assistant', case
           when public.setup_step_holds_secret(s->>'step') then 'in_app_only'
           when s->>'state' in ('ready', 'not_applicable', 'deferred') then 'none'
           when (s->>'manual')::boolean then 'mark_done'
           when not (s->>'required')::boolean then 'set_aside'
           else 'in_app' end) order by i), '[]'::jsonb)
    into v_steps
    from jsonb_array_elements(v_status->'steps') with ordinality x(s, i);
  -- The one next action (the app's SetupStatus.nextStep): what the first
  -- goal needs, else what the next milestone needs, else what a later one
  -- needs, else an optional step.
  select s->>'step' into v_next_step
    from jsonb_array_elements(v_status->'steps') with ordinality x(s, i)
   where s->>'state' = 'needs_configuration'
   order by case
              when (s->>'required')::boolean and v_next_rank is not null
                   and (select o from jsonb_array_elements(v_status->'milestones') with ordinality y(m, o)
                         where m->>'milestone' = s->>'milestone') <= v_next_rank then 0
              when (s->>'required')::boolean then 1
              else 2 end, i
   limit 1;
  return public.mcp_outcome('completed', jsonb_build_object(
    'steps', v_steps,
    'milestones', v_status->'milestones',
    'first_goal', v_status->'first_goal',
    'next_milestone', v_next_milestone,
    'next_step', coalesce(public.setup_goal_next_step(v_status), v_next_step),
    'levels', public.setup_current_levels_on(
      (select coalesce(feature_flags, '{}'::jsonb) from public.workspaces where id = c.workspace_id),
      (select country_code from public.workspaces where id = c.workspace_id), public.business_country_day(c.workspace_id))));
end;
$function$
