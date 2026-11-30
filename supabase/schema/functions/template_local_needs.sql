-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_local_needs(p_template_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tpl public.workspace_templates;
  v_flags jsonb;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if not public.workspace_template_readable(p_template_id) then
    raise exception 'unknown template';
  end if;
  select * into v_tpl from public.workspace_templates where id = p_template_id;
  v_flags := coalesce(v_tpl.configuration->'workspace'->'feature_flags', '{}'::jsonb);
  return coalesce((select jsonb_agg(s order by ord)
                     from jsonb_array_elements(public.template_local_slot_catalogue()) with ordinality c(s, ord)
                    where coalesce((v_flags->>(s->>'feature'))::boolean, false)), '[]'::jsonb)
      || coalesce((select jsonb_agg(jsonb_build_object('slot', 'named_validators', 'event_type', e->>'event_type',
                                    'required', true, 'route', '/validation', 'fields',
                                    jsonb_build_array('tables.validation_policies[].eligible_admin_ids'))
                                    order by e->>'event_type')
                     from jsonb_array_elements(coalesce(v_tpl.configuration->'tables'->'validation_policies', '[]'::jsonb)) e
                    where coalesce((e->>'named_validators')::boolean, false)), '[]'::jsonb);
end;
$function$
