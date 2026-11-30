-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_outline(p_template_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tpl public.workspace_templates;
  v_compat jsonb;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.workspace_template_readable(p_template_id) then
    raise exception 'unknown template';
  end if;
  select * into v_tpl from public.workspace_templates where id = p_template_id;
  v_compat := public.template_compatibility(v_tpl, null);
  return jsonb_build_object(
    'compatibility', v_compat->>'status',
    'reason', v_compat->'reason',
    'groups', coalesce((
      select jsonb_agg(jsonb_build_object('group', s.grp, 'entities', s.keys) order by s.first_ord)
        from (select e.value->>'group' as grp,
                     jsonb_agg(e.value->>'key' order by e.ord) as keys,
                     min(e.ord) as first_ord
                from jsonb_array_elements(public.deployable_entities()) with ordinality e(value, ord)
               where (e.value->>'key') in (select jsonb_array_elements_text(v_compat->'selected'))
               group by e.value->>'group') s), '[]'::jsonb));
end $function$
