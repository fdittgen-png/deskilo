-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_step_markable(p_workspace_id uuid, p_step text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_step jsonb;
begin
  select e into v_step from jsonb_array_elements(public.workspace_setup_status(p_workspace_id)->'steps') e
   where e->>'step' = p_step limit 1;
  if v_step is null then
    raise exception 'the setup guide has no step %', coalesce(p_step, '(none)')
      using errcode = '22023';
  end if;
  -- The usual value of a step is kept by a person, never by an assistant in their name.
  if v_step->>'value' = 'usual' and not public.mcp_is_delegated() then
    return v_step;
  end if;
  if coalesce((v_step->>'required')::boolean, false)
     and not coalesce((v_step->>'manual')::boolean, false) then
    raise exception 'a required step cannot be set aside for later: it has to be set up'
      using errcode = '22023';
  end if;
  if v_step->>'state' in ('ready', 'not_applicable', 'deferred') then
    raise exception 'this step has nothing left to set aside' using errcode = '22023';
  end if;
  return v_step;
end;
$function$
