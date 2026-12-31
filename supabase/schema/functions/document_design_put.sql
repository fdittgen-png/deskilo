-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_design_put(p_designs jsonb, p_part text, p_value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_part jsonb := public.document_design_part(p_part);
  v_lang text := v_part ->> 'lang';
  v_name text := v_part ->> 'name';
  v_place text := v_part ->> 'place';
  v_own jsonb;
  v_bands jsonb;
  v_held jsonb;
  v_list jsonb;
  -- "texts" or "layouts", with the entry of this part
  v_map text;
  v_entry jsonb;
begin
  if v_part ->> 'sort' = 'address_window' then
    return (p_designs - 'address_window')
      || case when public.document_design_plain(p_part, p_value) is null then '{}'::jsonb else jsonb_build_object('address_window', p_value) end;
  end if;
  v_own := case when v_lang = '' then p_designs else p_designs -> 'i18n' -> v_lang end;
  if jsonb_typeof(v_own) is distinct from 'object' then
    v_own := '{}'::jsonb;
  end if;
  if v_part ->> 'sort' = 'text' then
    v_map := 'texts';
    -- an empty text is a text that was made and says nothing yet
    v_entry := case when jsonb_typeof(p_value) = 'string' then p_value end;
  else
    v_map := 'layouts';
    v_entry := public.document_design_plain(p_part, p_value) -> 'layout';
    select jsonb_object_agg(k, coalesce(p_value ->> k, '')) into v_bands from unnest(array['header', 'body', 'footer', 'continuation']) k;
    if v_place = 'root' then
      v_own := (v_own - 'intro') || v_bands;
    elsif v_place = 'reminders' then
      v_list := case when jsonb_typeof(v_own -> 'reminders') = 'array' then v_own -> 'reminders' else '[]'::jsonb end;
      -- a level may be written before the ones under it
      while jsonb_array_length(v_list) < substr(v_name, 2)::integer loop
        v_list := v_list || jsonb_build_array('{}'::jsonb);
      end loop;
      v_held := v_list -> (substr(v_name, 2)::integer - 1);
      v_own := v_own || jsonb_build_object('reminders', jsonb_set(v_list, array[(substr(v_name, 2)::integer - 1)::text],
        case when jsonb_typeof(v_held) = 'object' then v_held else '{}'::jsonb end || v_bands));
    elsif v_place = 'docs' then
      v_held := v_own -> 'docs' -> v_name;
      v_own := v_own || jsonb_build_object('docs',
        case when jsonb_typeof(v_own -> 'docs') = 'object' then v_own -> 'docs' else '{}'::jsonb end
        || jsonb_build_object(v_name, case when jsonb_typeof(v_held) = 'object' then v_held else '{}'::jsonb end || v_bands));
    else
      v_held := v_own -> v_place;
      v_own := v_own || jsonb_build_object(v_place, case when jsonb_typeof(v_held) = 'object' then v_held else '{}'::jsonb end || v_bands);
    end if;
  end if;
  v_held := case when jsonb_typeof(v_own -> v_map) = 'object' then v_own -> v_map else '{}'::jsonb end;
  v_held := case when v_entry is null then v_held - v_name else v_held || jsonb_build_object(v_name, v_entry) end;
  v_own := case when v_held = '{}'::jsonb then v_own - v_map else v_own || jsonb_build_object(v_map, v_held) end;
  if v_lang = '' then
    return v_own;
  end if;
  return p_designs || jsonb_build_object('i18n',
    case when jsonb_typeof(p_designs -> 'i18n') = 'object' then p_designs -> 'i18n' else '{}'::jsonb end || jsonb_build_object(v_lang, v_own));
end;
$function$
