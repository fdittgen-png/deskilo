-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_text_check(p_workspace_id uuid, p_config jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_r record; v_needles text[]; v_low text;
begin
  select array(
    select distinct lower(btrim(n)) from public.workspaces w, unnest(array[w.street, w.address, w.legal_id, w.vat_id, w.whatsapp_group, w.invite_code,
        w.payment_instructions->>'iban']) n where w.id = p_workspace_id and char_length(btrim(coalesce(n, ''))) >= 4
    union
    select lower(k) from public.whatsapp_link_words(p_workspace_id) k
    union
    select distinct lower(btrim(t.display_name)) from public.session_practitioners t where t.workspace_id = p_workspace_id and char_length(btrim(t.display_name)) >= 4
    union
    select distinct lower(btrim(v)) from public.members m left join public.profiles p on p.id = m.user_id left join auth.users u on u.id = m.user_id,
      lateral unnest(array[m.managed_name, p.display_name, u.email::text]) v
     where m.workspace_id = p_workspace_id and char_length(btrim(coalesce(v, ''))) >= 4) into v_needles;
  -- as patterns: the letters around it end the word; the accented ones are named, because not every database knows them
  v_needles := array(select '(^|[^[:alnum:]À-ɏ])' || regexp_replace(n, '([^[:alnum:]\sÀ-ɏ])', '\\\1', 'g') || '($|[^[:alnum:]À-ɏ])' from unnest(v_needles) n);
  -- each text as it is written, never the JSON around it: there a line break is a letter, and hides the word after it
  for v_r in with texts(entity, tab, field, value) as (
      select coalesce(s.value->>'entity', t.key), t.key, f.key, f.value
        from jsonb_each(coalesce(p_config->'tables', '{}'::jsonb)) t
        left join lateral (select e.value from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = t.key) s on true,
        lateral jsonb_array_elements(case when jsonb_typeof(t.value) = 'array' then t.value else '[]'::jsonb end) r,
        lateral jsonb_each(case when jsonb_typeof(r.value) = 'object' then r.value else '{}'::jsonb end) f
       where t.key <> 'floor_plan'
      union all
      select w.key, 'workspace', w.key, w.value from jsonb_each(coalesce(p_config->'workspace', '{}'::jsonb)) w
      union all
      -- the plan is a tree: every level, place and seat of it, field by field
      select 'floor_plan', 'floor_plan', f.key, f.value from jsonb_path_query(coalesce(nullif(p_config->'floor_plan', 'null'), '[]'::jsonb), 'strict $.**') o(value),
        lateral jsonb_each(case when jsonb_typeof(o.value) = 'object' then o.value else '{}'::jsonb end) f where jsonb_typeof(f.value) = 'string')
    select t.entity, t.tab, t.field, x.txt
      from texts t, lateral (select v.value #>> '{}' from jsonb_path_query(t.value, 'strict $.**') v(value) where jsonb_typeof(v.value) = 'string'
                             union all
                             select k from jsonb_path_query(t.value, 'strict $.**') o(value),
                                    jsonb_object_keys(case when jsonb_typeof(o.value) = 'object' then o.value else '{}'::jsonb end) k) x(txt)
     -- a key and the path of a picture are no text a person wrote
     where t.field not in ('row_key', 'activity', 'service', 'activities', 'rooms', 'group', 'parent', 'item', 'values', 'product',
       'class_room', 'dimension', 'background_path', 'storage_path')
    union all
    select 'the configuration', 'template', t.key, t.value from jsonb_each_text(coalesce(p_config->'template', '{}'::jsonb)) t loop
    v_low := lower(v_r.txt);
    if v_low ~ '[^\s@]+@[^\s@]+\.[a-z]{2,}' or v_low ~ '(\+|\m00|\m0)[0-9]([ ./()-]*[0-9]){7,}' or v_low ~ '\m[a-z]{2}[0-9]{2}( ?[a-z0-9]{4}){3,}'
       or exists (select 1 from unnest(v_needles) n where v_low ~ n) then
      perform public.refuse('DKG11', jsonb_build_object('field', v_r.tab || '.' || v_r.field, 'reason', 'names_a_person'),
        format('a text of %s names a person or holds an address, a telephone number or an account; take it out before sharing', v_r.entity));
    end if;
  end loop;
end;
$function$
