-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_row_title(p_workspace_id uuid, p_spec jsonb, p_row jsonb, p_tables jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_out text[] := '{}'; v_f text; v_k text; v_target jsonb; v_local jsonb;
begin
  if p_spec ? 'name' then return nullif(p_row->>(p_spec->>'name'), ''); end if;
  for v_f in select jsonb_array_elements_text(coalesce(p_spec->'match', '[]'::jsonb)) loop
    if p_spec->'refs' ? v_f then
      select e.value into v_target from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_spec->'refs'->v_f->>0;
      for v_k in select x from jsonb_path_query(p_row->v_f, 'strict $.**') j(v), lateral (select j.v #>> '{}') t(x) where jsonb_typeof(j.v) = 'string' loop
        select e.value into v_local from jsonb_array_elements(case when jsonb_typeof(p_tables->(v_target->>'table')) = 'array' then p_tables->(v_target->>'table') else '[]'::jsonb end) e
         where e.value->>'row_key' = v_k limit 1;
        v_local := coalesce(v_local, public.configuration_row_local(p_workspace_id, v_target->>'table',
          public.configuration_row_find(p_workspace_id, v_target->>'table', v_k)));
        v_out := v_out || coalesce(v_local->>'name', v_local->>'label');
      end loop;
    elsif v_f = 'place' then v_out := v_out || regexp_replace(p_row->>v_f, '^[LODS]:', '');
    else v_out := v_out || (p_row->>v_f); end if;
  end loop;
  return nullif(array_to_string(v_out, ' · '), '');
end;
$function$
