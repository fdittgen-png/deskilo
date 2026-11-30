-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.verifactu_timestamp(p_at timestamp with time zone, p_tz text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_local timestamp := p_at at time zone p_tz;
  v_offset interval := v_local - (p_at at time zone 'UTC');
  v_minutes int := (extract(epoch from v_offset) / 60)::int;
begin
  return to_char(v_local, 'YYYY-MM-DD"T"HH24:MI:SS')
      || case when v_minutes < 0 then '-' else '+' end
      || lpad((abs(v_minutes) / 60)::text, 2, '0') || ':'
      || lpad((abs(v_minutes) % 60)::text, 2, '0');
end;
$function$
