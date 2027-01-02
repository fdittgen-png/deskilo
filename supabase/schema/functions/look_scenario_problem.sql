-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.look_scenario_problem(p_file jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  c_languages constant text[] := array['en', 'de', 'fr', 'es', 'it'];
  v_entry jsonb;
  v_first date;
  v_last date;
begin
  if p_file ->> 'format' is distinct from 'deskilo.scenario' or p_file ->> 'version' is distinct from '1' then return 'format'; end if;
  if coalesce(p_file ->> 'key', '') !~ '^[a-z0-9][a-z0-9-]{1,39}$' then return 'key'; end if;
  if not coalesce(public.country_known(p_file ->> 'country', 'postal'), false) then return 'country'; end if;
  if not exists (select 1 from public.currency_reference c where c.code = p_file ->> 'currency') then return 'currency'; end if;
  if not exists (select 1 from pg_timezone_names z where z.name = p_file ->> 'time_zone') then return 'time_zone'; end if;
  if coalesce(p_file ->> 'language', '') !~ '^[a-z]{2}$' then return 'language'; end if;
  begin
    v_first := (p_file ->> 'first_day')::date;
    v_last := (p_file ->> 'last_day')::date;
  exception when data_exception then return 'days';
  end;
  if v_first is null or v_last is null or v_last < v_first then return 'days'; end if;
  if jsonb_typeof(p_file -> 'businesses') is distinct from 'array' or jsonb_array_length(p_file -> 'businesses') not between 1 and 200 then
    return 'businesses';
  end if;
  for v_entry in select jsonb_build_object('name', p_file -> 'name') union all select jsonb_build_object('about', p_file -> 'about')
                 union all select jsonb_build_object('about', b -> 'about') from jsonb_array_elements(p_file -> 'businesses') b loop
    declare
      v_words jsonb := coalesce(v_entry -> 'name', v_entry -> 'about');
    begin
      -- English is there for every language that is missing
      if jsonb_typeof(v_words) is distinct from 'object' or btrim(coalesce(v_words ->> 'en', '')) = ''
         or exists (select 1 from jsonb_each(v_words) w where w.key <> all (c_languages) or jsonb_typeof(w.value) <> 'string'
                                                            or char_length(w.value #>> '{}') > 600) then
        return 'words';
      end if;
    end;
  end loop;
  if (select count(distinct b ->> 'name') filter (where btrim(b ->> 'name') <> '') from jsonb_array_elements(p_file -> 'businesses') b)
     <> jsonb_array_length(p_file -> 'businesses') then return 'business_names'; end if;
  return null;
end
$function$
