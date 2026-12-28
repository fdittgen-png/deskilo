-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.search_workspace_templates(p_query text DEFAULT ''::text, p_required text[] DEFAULT '{}'::text[], p_excluded text[] DEFAULT '{}'::text[], p_limit integer DEFAULT 25, p_cursor text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 25), 1), 100);
  v_words text[];
  v_key jsonb := jsonb_build_object('q', coalesce(p_query, ''), 'r', to_jsonb(coalesce(p_required, '{}')),
                                    'x', to_jsonb(coalesce(p_excluded, '{}')));
  v_cursor jsonb;
  v_after_name text;
  v_after_id uuid;
  v_rows jsonb;
  v_count integer;
  v_last jsonb;
  v_flag text;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  foreach v_flag in array coalesce(p_required, '{}') || coalesce(p_excluded, '{}') loop
    if v_flag !~ '^[a-zA-Z][a-zA-Z0-9]{0,63}$' then
      raise exception using errcode = '22023', message = 'feature name';
    end if;
  end loop;
  if p_cursor is not null then
    begin
      v_cursor := convert_from(decode(p_cursor, 'base64'), 'UTF8')::jsonb;
    exception when others then
      raise exception using errcode = '22023', message = 'cursor';
    end;
    if v_cursor->'k' is distinct from v_key then
      raise exception using errcode = '22023', message = 'cursor';
    end if;
    v_after_name := v_cursor->>'n';
    v_after_id := (v_cursor->>'i')::uuid;
  end if;
  v_words := array(select w from regexp_split_to_table(public.template_search_fold(p_query), '\s+') w where w <> '');
  select coalesce(jsonb_agg(c order by c->>'sort', c->>'id'), '[]'::jsonb) into v_rows from (
    select jsonb_build_object(
             'id', t.id, 'key', t.key, 'name', t.name, 'description', t.description,
             'visibility', t.visibility, 'owner_workspace_id', t.owner_workspace_id,
             'tags', to_jsonb(t.tags), 'entities', to_jsonb(t.entities),
             'schema_version', t.schema_version, 'template_version', t.template_version,
             'regional', t.regional, 'kinds', to_jsonb(t.kinds),
             -- the name and the description in the other languages; the English ones are above
             'words', jsonb_build_object('name', coalesce(t.words -> t.name, '{}'::jsonb), 'description', coalesce(t.words -> t.description, '{}'::jsonb)),
             'holds', public.workspace_template_holds(t.configuration, t.floor_plan),
             'sort', public.template_search_fold(t.name)) as c
      from public.workspace_templates t
     where public.workspace_template_readable(t.id)
       and (select bool_and(position(w in
                    public.template_search_fold(t.name || ' ' || t.description || ' ' || array_to_string(t.tags, ' ') || ' ' ||
                      coalesce((select string_agg(x.value, ' ') from jsonb_each_text(t.words -> t.name) x), ''))) > 0)
              from unnest(v_words) w) is not false
       and not exists (select 1 from unnest(coalesce(p_required, '{}')) f
                        where (t.configuration->'workspace'->'feature_flags'->>f) = 'false')
       and not exists (select 1 from unnest(coalesce(p_excluded, '{}')) f
                        where (t.configuration->'workspace'->'feature_flags'->>f) = 'true')
       and (v_after_id is null
            or (public.template_search_fold(t.name), t.id::text) > (v_after_name, v_after_id::text))
     order by public.template_search_fold(t.name), t.id::text
     limit v_limit + 1) q;
  v_count := jsonb_array_length(v_rows);
  if v_count > v_limit then
    v_rows := v_rows - v_limit;
    v_last := v_rows->(v_limit - 1);
    return jsonb_build_object('items', v_rows, 'next_cursor',
      translate(encode(convert_to(jsonb_build_object('k', v_key, 'n', v_last->>'sort', 'i', v_last->>'id')::text, 'UTF8'),
                       'base64'), E'\n', ''));
  end if;
  return jsonb_build_object('items', v_rows, 'next_cursor', null);
end;
$function$
