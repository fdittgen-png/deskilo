-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_place(p_workspace uuid, p_text text, p_field text)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_text text := btrim(coalesce(p_text, ''));
  v_found uuid[];
begin
  if v_text = '' then return null; end if;
  select array_agg(l.id) into v_found from public.stock_locations l
   where l.workspace_id = p_workspace and l.active and l.code = v_text and not public.stock_place_is_virtual(l.id);
  if v_found is null then
    -- a code may hold a "/" itself, so both sides are brought to one spelling instead of taking the text apart
    select array_agg(l.id) into v_found from public.stock_locations l
     where l.workspace_id = p_workspace and l.active and not public.stock_place_is_virtual(l.id)
       and replace(l.address_path, chr(31), '/') = regexp_replace(v_text, '\s*[›/]\s*', '/', 'g');
  end if;
  if v_found is null then
    perform public.refuse('DKG11', jsonb_build_object('field', p_field, 'reason', 'unknown'), 'no place has this code or path');
  elsif cardinality(v_found) > 1 then
    perform public.refuse('DKG11', jsonb_build_object('field', p_field, 'reason', 'ambiguous'),
      'several places have this code: name the whole path');
  end if;
  return v_found[1];
end;
$function$
