-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.is_publishable_backend_key(p_key text)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_part text;
  v_claims jsonb;
begin
  if p_key is null or length(p_key) > 4096 or p_key ~ '\s' then return false; end if;
  if left(p_key, 15) = 'sb_publishable_' then return length(p_key) > 20; end if;
  if p_key !~ '^eyJ[A-Za-z0-9_-]*\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*$' then return false; end if;
  v_part := translate(split_part(p_key, '.', 2), '-_', '+/');
  v_part := v_part || repeat('=', (4 - length(v_part) % 4) % 4);
  begin
    v_claims := convert_from(decode(v_part, 'base64'), 'UTF8')::jsonb;
  exception when others then
    return false;
  end;
  return jsonb_typeof(v_claims) = 'object'
     and v_claims->>'role' = 'anon'
     and not (v_claims ? 'sub');
end;
$function$
