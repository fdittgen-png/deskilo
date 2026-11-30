-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_quote_lines_clean(p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '[]'::jsonb;
  v_missing text[] := '{}';
  v_idx integer := 0;
  v_one jsonb;
  v_ids uuid[] := '{}';
begin
  if p_lines is null or jsonb_typeof(p_lines) <> 'array' then
    raise exception 'a quote needs its lines' using errcode = 'DKQ06', detail = 'lines';
  end if;
  if jsonb_array_length(p_lines) = 0 then v_missing := v_missing || 'lines'; end if;
  if jsonb_array_length(p_lines) > 100 then v_missing := v_missing || 'lines_too_many'; end if;
  if cardinality(v_missing) = 0 then
    for v_one in select e from jsonb_array_elements(p_lines) e loop
      v_idx := v_idx + 1;
      v_one := public.customer_quote_line_clean(v_one, v_idx);
      if jsonb_array_length(v_one -> 'missing') > 0 then
        v_missing := v_missing || array(select jsonb_array_elements_text(v_one -> 'missing'));
      else
        if (v_one #>> '{line,line_id}')::uuid = any (v_ids) then
          v_missing := v_missing || ('line_' || v_idx || '_line_id');
        end if;
        v_ids := v_ids || (v_one #>> '{line,line_id}')::uuid;
        v_out := v_out || jsonb_build_array(v_one -> 'line');
      end if;
    end loop;
  end if;
  if cardinality(v_missing) > 0 then
    raise exception 'the quote is not complete' using errcode = 'DKQ06', detail = array_to_string(v_missing, ',');
  end if;
  return v_out;
end
$function$
