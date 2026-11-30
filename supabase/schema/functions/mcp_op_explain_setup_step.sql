-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_explain_setup_step(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refusal jsonb := public.mcp_setup_refusal(c.workspace_id, p_args, array['workspace_id', 'step']);
  v_status jsonb;
  v_steps jsonb;
begin
  if v_refusal is not null then return v_refusal; end if;
  if p_args ? 'step' and not exists (select 1 from jsonb_array_elements(public.setup_step_catalogue()) s
                                      where s->>'id' = p_args->>'step') then
    return public.mcp_outcome('validation_error', null, 'invalid_arguments');
  end if;
  v_status := public.mcp_op_get_setup_status(c, jsonb_build_object('workspace_id', c.workspace_id));
  if v_status->>'status' <> 'completed' then return v_status; end if;
  select coalesce(jsonb_agg(jsonb_build_object(
           'step', s->>'id', 'group', s->>'group', 'milestone', s->>'milestone', 'route', s->>'route',
           'required', (s->>'required')::boolean, 'depends_on', s->'depends_on', 'feature', s->>'feature',
           'actor', s->>'actor', 'estimate_minutes', (s->>'estimate_minutes')::int,
           'takes_credentials', coalesce((s->>'secret')::boolean, false),
           'state', st->>'state', 'reason', st->>'reason', 'blocked_by', st->'blocked_by',
           'manual', (st->>'manual')::boolean, 'assistant', coalesce(st->>'assistant', 'none'),
           'unlocks', (select coalesce(jsonb_agg(d->>'id' order by o), '[]'::jsonb)
                         from jsonb_array_elements(public.setup_step_catalogue()) with ordinality y(d, o)
                        where d->'depends_on' ? (s->>'id'))) order by i), '[]'::jsonb)
    into v_steps
    from jsonb_array_elements(public.setup_step_catalogue()) with ordinality x(s, i)
    left join lateral (select e from jsonb_array_elements(v_status->'data'->'steps') e
                        where e->>'step' = s->>'id' limit 1) t(st) on true
   where not p_args ? 'step' or s->>'id' = p_args->>'step';
  return public.mcp_outcome('completed', jsonb_build_object('steps', v_steps));
end;
$function$
