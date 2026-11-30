-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_read_distinct(p_codes text[], p_limit integer, OUT p_distinct text[], OUT p_more boolean)
 RETURNS record
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_raw text;
  v_code text;
  v_key text;
  v_keys jsonb := '{}'::jsonb;
  v_n int := 0;
begin
  p_distinct := array[]::text[];
  p_more := false;
  foreach v_raw in array coalesce(p_codes, array[]::text[]) loop
    -- the length is read on the raw text, before any trimming; what cannot be read is told by stock_read_invalid
    if v_raw is null or char_length(v_raw) > 200 or btrim(v_raw) = '' then
      continue;
    end if;
    v_code := btrim(v_raw);
    v_key := coalesce(public.stock_tag_normalize(v_code), v_code);
    if v_keys ? v_key then
      continue;
    end if;
    if v_n >= p_limit then
      p_more := true;
      exit;
    end if;
    v_keys := v_keys || jsonb_build_object(v_key, true);
    v_n := v_n + 1;
    p_distinct := p_distinct || v_code;
  end loop;
end;
$function$
