-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setting_value_problem(p_type text, p_value jsonb, p_min numeric, p_max numeric, p_floor numeric, p_choices jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_n numeric;
begin
  if p_value is null or jsonb_typeof(p_value) = 'null' then return 'a value is required'; end if;
  case p_type
    when 'int', 'duration' then
      if jsonb_typeof(p_value) <> 'number' then return 'a whole number is required'; end if;
      v_n := (p_value #>> '{}')::numeric;
      if v_n <> trunc(v_n) then return 'a whole number is required'; end if;
      if p_floor is not null and v_n < p_floor then return format('below the security floor of %s', p_floor); end if;
      if p_min is not null and v_n < p_min then return format('below the minimum of %s', p_min); end if;
      if p_max is not null and v_n > p_max then return format('above the maximum of %s', p_max); end if;
    when 'bool' then
      if jsonb_typeof(p_value) <> 'boolean' then return 'true or false is required'; end if;
    when 'text' then
      if jsonb_typeof(p_value) <> 'string' then return 'text is required'; end if;
      if p_max is not null and length(p_value #>> '{}') > p_max then
        return format('longer than %s characters', p_max);
      end if;
    when 'enum' then
      if jsonb_typeof(p_value) <> 'string' or p_choices is null or not (p_choices @> to_jsonb(p_value #>> '{}')) then
        return 'not one of the choices';
      end if;
    else
      return 'unknown type';
  end case;
  return null;
end;
$function$
