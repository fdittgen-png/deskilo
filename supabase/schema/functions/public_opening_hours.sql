-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.public_opening_hours(p_rules jsonb, p_timezone text, p_note text, p_place boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare v_days jsonb; v_start text; v_end text;
begin
 if nullif(p_timezone,'') is null then return null; end if;
 if not p_place then
  if nullif(btrim(p_note),'') is null then return null; end if;
  return jsonb_build_object('note',p_note,'timezone',p_timezone);
 end if;
 v_days := p_rules->'open_weekdays';
 v_start := p_rules->>'work_start_minutes';
 v_end := p_rules->>'work_end_minutes';
 -- Only configured facts are published. Missing rules are not an owner claim
 -- about opening hours, and this projection does not invent product defaults.
 if v_days is null or jsonb_typeof(v_days)<>'array' then return null; end if;
 if jsonb_array_length(v_days)>7 or exists(select 1 from jsonb_array_elements(v_days) d
   where jsonb_typeof(d)<>'number' or d::text !~ '^[1-7]$') then return null; end if;
 if (select count(distinct d) from jsonb_array_elements(v_days) d)<>jsonb_array_length(v_days)
  or v_start is null or v_end is null or v_start !~ '^[0-9]{1,4}$' or v_end !~ '^[0-9]{1,4}$' then return null; end if;
 if v_start::int<0 or v_start::int>=v_end::int or v_end::int>1440 then return null; end if;
 return jsonb_build_object('weekdays',v_days,'start_minutes',v_start::int,
  'end_minutes',v_end::int,'timezone',p_timezone);
end;
$function$
