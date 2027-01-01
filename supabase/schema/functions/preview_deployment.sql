-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.preview_deployment(p_from uuid, p_to uuid, p_entities text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_set jsonb; v_e jsonb; v_i jsonb; v_out jsonb := '[]'::jsonb;
  v_added int; v_changed int; v_removed int; v_keys text[]; v_r record;
begin
  if not public.may_deploy(p_from, p_to) then raise exception 'not allowed to deploy in this direction'; end if;
  -- it shows what stands on the side that is written
  if auth.uid() is null or not public.has_permission(p_to, 'exportData') then raise exception 'only an owner exports the configuration' using errcode = 'DKN01'; end if;
  perform set_config('deskilo.deploying', p_from::text || ':' || p_to::text, true);
  v_set := public.configuration_change_set(p_to, public.deployment_state(p_from, p_entities), p_entities, 'mirror');
  for v_e in select value from jsonb_array_elements(v_set->'entities') loop
    v_added := 0; v_changed := 0; v_removed := 0; v_keys := '{}';
    for v_i in select value from jsonb_array_elements(v_e->'items') loop
      if v_i->>'scope' = 'workspace' then
        v_changed := v_changed + 1; v_keys := v_keys || (v_i->>'key');
      elsif v_i->>'op' = 'add' then
        v_added := v_added + 1; v_keys := v_keys || ('+' || (v_i->>'key'));
      elsif v_i->>'op' = 'change' then
        v_changed := v_changed + 1; v_keys := v_keys || ('~' || (v_i->>'key'));
      else
        v_removed := v_removed + 1; v_keys := v_keys || ('-' || (v_i->>'key'));
      end if;
    end loop;
    -- #1012 — the designs' images the target lacks are additions.
    if (v_e->>'key') = 'document_design' then
      for v_r in select s as name from public.report_image_names(p_from) s
                 where not exists (select 1 from public.report_image_names(p_to) t where t = s) loop
        v_added := v_added + 1; v_keys := v_keys || ('+image:' || v_r.name);
      end loop;
    end if;
    v_out := v_out || jsonb_build_object('key', v_e->>'key', 'kind', v_e->>'kind',
      'added', v_added, 'changed', v_changed, 'removed', v_removed, 'details', to_jsonb(v_keys),
      -- each row with why it needs a look and in which fields; what stands on either side is not repeated here
      'items', coalesce((select jsonb_agg(i.value - 'before' - 'after' order by i.ordinality) from jsonb_array_elements(v_e->'items') with ordinality i), '[]'::jsonb));
  end loop;
  return jsonb_build_object('direction', public.deployment_direction(p_from, p_to), 'entities', v_out);
end;
$function$
