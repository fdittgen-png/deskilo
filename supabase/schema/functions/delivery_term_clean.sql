-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.delivery_term_clean(p_header jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_term jsonb := nullif(p_header -> 'delivery_term', 'null'::jsonb);
  v_place text := btrim(coalesce(v_term ->> 'place', ''));
begin
  if v_term is null then return p_header; end if;
  if jsonb_typeof(v_term) <> 'object' or v_term - 'code' - 'place' <> '{}'::jsonb then
    raise exception 'a delivery term is a code and its place' using errcode = 'DKQ06', detail = 'delivery_term';
  end if;
  if not public.delivery_terms() ? coalesce(v_term ->> 'code', '') then
    raise exception 'a delivery term has a code of the list' using errcode = 'DKQ06', detail = 'delivery_term_code';
  end if;
  if jsonb_typeof(v_term -> 'place') is distinct from 'string' or char_length(v_place) not between 1 and 80 or v_place ~ '[[:cntrl:]]' then
    raise exception 'a delivery term names its place, on one line' using errcode = 'DKQ06', detail = 'delivery_term_place';
  end if;
  return p_header || jsonb_build_object('delivery_term', jsonb_build_object('code', v_term ->> 'code', 'place', v_place));
end
$function$
