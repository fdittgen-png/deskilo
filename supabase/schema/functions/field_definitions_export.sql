-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.field_definitions_export(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
      'key', d.key,
      'type', d.type,
      'required', d.required,
      'personal_data', d.personal_data,
      'visibility', d.visibility,
      'contexts', to_jsonb(d.contexts),
      'group_key', d.group_key,
      'sort_order', d.sort_order,
      'validation', d.validation,
      'active', d.active,
      'labels', (select coalesce(jsonb_object_agg(l.locale, jsonb_build_object(
                     'label', l.label, 'help_text', l.help_text)), '{}'::jsonb)
                   from public.workspace_field_labels l
                  where l.definition_id = d.id),
      'options', (select coalesce(jsonb_agg(jsonb_build_object(
                      'key', o.key, 'sort_order', o.sort_order, 'active', o.active,
                      'labels', (select coalesce(jsonb_object_agg(ol.locale, ol.label), '{}'::jsonb)
                                   from public.workspace_field_option_labels ol
                                  where ol.option_id = o.id))
                      order by o.sort_order, o.key), '[]'::jsonb)
                    from public.workspace_field_options o
                   where o.definition_id = d.id))
      order by d.group_key, d.sort_order, d.key), '[]'::jsonb)
    from public.workspace_field_definitions d
   where d.workspace_id = p_workspace_id;
$function$
