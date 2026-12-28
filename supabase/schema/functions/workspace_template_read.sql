-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_template_read(p_template_id uuid, p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS workspace_templates
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_tpl public.workspace_templates; v_words jsonb;
begin
  select * into v_tpl from public.workspace_templates where id = p_template_id;
  if coalesce(v_tpl.words, '{}'::jsonb) = '{}'::jsonb then return v_tpl; end if;
  select jsonb_object_agg(w.key, w.value -> l.code) into v_words
    from (select public.workspace_template_language(v_tpl, p_workspace_id) as code) l, jsonb_each(v_tpl.words) w where w.value ? l.code;
  if v_words is null then return v_tpl; end if;
  v_tpl.name := coalesce(v_words ->> v_tpl.name, v_tpl.name);
  v_tpl.description := coalesce(v_words ->> v_tpl.description, v_tpl.description);
  v_tpl.configuration := public.configuration_in_words(v_tpl.configuration, v_words);
  v_tpl.floor_plan := public.configuration_in_words(v_tpl.floor_plan, v_words);
  return v_tpl;
end;
$function$
