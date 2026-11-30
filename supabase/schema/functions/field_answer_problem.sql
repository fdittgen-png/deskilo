-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.field_answer_problem(p_definition_id uuid, p_answer jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d public.workspace_field_definitions;
  v jsonb := coalesce(p_answer, 'null'::jsonb);
  v_text text;
  v_num numeric;
  v_date date;
  v_rule jsonb;
  v_option text;
begin
  select * into d from public.workspace_field_definitions
   where id = p_definition_id;
  if not found then return 'no such question'; end if;
  v_rule := d.validation;

  if jsonb_typeof(v) = 'null' then
    return case when d.required then 'this question must be answered' end;
  end if;

  case d.type
    when 'text', 'long_text' then
      if jsonb_typeof(v) <> 'string' then return 'expected text'; end if;
      v_text := btrim(v #>> '{}');
      if d.required and v_text = '' then
        return 'this question must be answered';
      end if;
      if v_rule ? 'min_length'
         and length(v_text) < (v_rule->>'min_length')::int then
        return format('at least %s characters', v_rule->>'min_length');
      end if;
      if v_rule ? 'max_length'
         and length(v_text) > (v_rule->>'max_length')::int then
        return format('at most %s characters', v_rule->>'max_length');
      end if;
      if v_rule ? 'named' and v_text <> '' then
        if v_rule->>'named' = 'email'
           and v_text !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
          return 'not an e-mail address';
        end if;
        if v_rule->>'named' = 'phone' and v_text !~ '^[+0-9][0-9 ()./-]{4,}$' then
          return 'not a telephone number';
        end if;
        if v_rule->>'named' = 'url' and v_text !~ '^https?://[^[:space:]]+$' then
          return 'not a web address';
        end if;
      end if;
    when 'integer', 'decimal' then
      if jsonb_typeof(v) <> 'number' then return 'expected a number'; end if;
      v_num := (v #>> '{}')::numeric;
      if d.type = 'integer' and v_num <> trunc(v_num) then
        return 'expected a whole number';
      end if;
      if v_rule ? 'min' and v_num < (v_rule->>'min')::numeric then
        return format('at least %s', v_rule->>'min');
      end if;
      if v_rule ? 'max' and v_num > (v_rule->>'max')::numeric then
        return format('at most %s', v_rule->>'max');
      end if;
    when 'date' then
      if jsonb_typeof(v) <> 'string' then return 'expected a date'; end if;
      begin
        v_date := (v #>> '{}')::date;
      exception when others then return 'expected a date'; end;
      if v_rule ? 'min_date' and v_date < (v_rule->>'min_date')::date then
        return format('not before %s', v_rule->>'min_date');
      end if;
      if v_rule ? 'max_date' and v_date > (v_rule->>'max_date')::date then
        return format('not after %s', v_rule->>'max_date');
      end if;
    when 'boolean' then
      if jsonb_typeof(v) <> 'boolean' then return 'expected yes or no'; end if;
    when 'single_choice' then
      if jsonb_typeof(v) <> 'string' then return 'expected one choice'; end if;
      if not exists (select 1 from public.workspace_field_options o
                      where o.definition_id = d.id and o.active
                        and o.key = v #>> '{}') then
        return 'not one of the choices';
      end if;
    when 'multi_choice' then
      if jsonb_typeof(v) <> 'array' then return 'expected a list of choices'; end if;
      if d.required and jsonb_array_length(v) = 0 then
        return 'this question must be answered';
      end if;
      for v_option in select jsonb_array_elements_text(v) loop
        if not exists (select 1 from public.workspace_field_options o
                        where o.definition_id = d.id and o.active
                          and o.key = v_option) then
          return format('%s is not one of the choices', v_option);
        end if;
      end loop;
  end case;
  return null;
end $function$
