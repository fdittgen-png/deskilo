-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_read_invalid(p_codes text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_raw text;
  v_out jsonb := '[]'::jsonb;
begin
  foreach v_raw in array coalesce(p_codes, array[]::text[]) loop
    if (v_raw is null or char_length(v_raw) > 200 or btrim(v_raw) = '') and jsonb_array_length(v_out) < 50 then
      v_out := v_out || jsonb_build_array(jsonb_build_object('code', left(coalesce(v_raw, ''), 60), 'reason', 'invalid'));
    end if;
  end loop;
  return v_out;
end;
$function$
