-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_design_held(p_designs jsonb, p_part text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_part jsonb := public.document_design_part(p_part);
  v_name text := v_part ->> 'name';
  v_own jsonb;
  v_bands jsonb;
begin
  if v_part ->> 'sort' = 'address_window' then
    return public.document_design_plain(p_part, p_designs -> 'address_window');
  end if;
  v_own := case when v_part ->> 'lang' = '' then p_designs else p_designs -> 'i18n' -> (v_part ->> 'lang') end;
  if v_part ->> 'sort' = 'text' then
    return public.document_design_plain(p_part, v_own -> 'texts' -> v_name);
  end if;
  v_bands := case v_part ->> 'place'
    when 'root' then case when jsonb_typeof(v_own -> 'header') = 'string' then v_own
                          else v_own || jsonb_build_object('header', v_own -> 'intro') end
    when 'reminders' then v_own -> 'reminders' -> (substr(v_name, 2)::integer - 1)
    when 'docs' then v_own -> 'docs' -> v_name
    else v_own -> (v_part ->> 'place') end;
  return public.document_design_plain(p_part,
    case when jsonb_typeof(v_bands) = 'object' then v_bands else '{}'::jsonb end || jsonb_build_object('layout', v_own -> 'layouts' -> v_name));
end;
$function$
