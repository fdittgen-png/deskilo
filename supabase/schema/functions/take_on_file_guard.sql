-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_file_guard(p_workspace uuid, p_kind text, p_rows jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_max int := (public.setting_value(p_workspace, 'take_on.max_rows') #>> '{}')::int;
  v_count int;
  v_line int;
  v_unknown jsonb;
begin
  if coalesce(jsonb_typeof(p_rows), '') <> 'array' then
    perform public.refuse('DKG11', '{"field": "rows", "reason": "malformed"}'::jsonb, 'a file is a list of lines');
  end if;
  v_count := jsonb_array_length(p_rows);
  if v_count = 0 then
    perform public.refuse('DKG11', '{"field": "rows", "reason": "empty"}'::jsonb, 'the file has no lines');
  elsif v_count > v_max then
    perform public.refuse('DKG11', jsonb_build_object('field', 'rows', 'reason', 'too_many', 'rows', v_count, 'max', v_max),
      format('the file has %s lines, at most %s are taken', v_count, v_max));
  end if;
  select min(n) into v_line from jsonb_array_elements(p_rows) with ordinality t(e, n)
   where case when jsonb_typeof(e) = 'object'
              then exists (select 1 from jsonb_each(e) v where jsonb_typeof(v.value) <> 'string') else true end;
  if v_line is not null then
    perform public.refuse('DKG11', jsonb_build_object('field', 'rows', 'reason', 'malformed', 'line', v_line),
      format('line %s is not a line of texts', v_line));
  end if;
  select min(n) into v_line
    from (select n, e ->> 'line' line, lag(e ->> 'line') over (order by n) line_before, bool_or(e ? 'line') over () numbered
            from jsonb_array_elements(p_rows) with ordinality t(e, n)) x
   where numbered and case when line !~ '^[1-9][0-9]{0,6}$' or line is null then true
                           when line_before ~ '^[1-9][0-9]{0,6}$' then line::int <= line_before::int else false end;
  if v_line is not null then
    perform public.refuse('DKG11', jsonb_build_object('field', 'rows', 'reason', 'malformed', 'line', v_line),
      format('line %s has no number above the one before', v_line));
  end if;
  select jsonb_agg(k order by k collate "C") into v_unknown
    from (select distinct k from jsonb_array_elements(p_rows) e, jsonb_object_keys(e) k
           where k <> 'line' and k <> all (public.take_on_columns_v1(p_kind))) x;
  if v_unknown is not null then
    perform public.refuse('DKG11', jsonb_build_object('field', 'rows', 'reason', 'unknown_columns', 'columns', v_unknown),
      'the file has columns that are not known: ' || (select string_agg(c, ', ') from jsonb_array_elements_text(v_unknown) c));
  end if;
end;
$function$
