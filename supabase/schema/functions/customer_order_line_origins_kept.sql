-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_line_origins_kept(p_sent jsonb, p_lines jsonb, p_stored jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '[]'::jsonb;
  v_bad text[] := '{}';
  v_line jsonb;
  v_idx bigint;
  v_sent jsonb;
  v_had jsonb;
begin
  for v_line, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    v_had := null;
    select nullif(s -> 'origin', 'null'::jsonb) into v_had
      from jsonb_array_elements(case when jsonb_typeof(p_stored) = 'array' then p_stored else '[]'::jsonb end) s
     where jsonb_typeof(s) = 'object' and s ->> 'line_id' = v_line ->> 'line_id'
     limit 1;
    v_sent := p_sent -> (v_idx::integer - 1);
    -- a line that says nothing of its origin keeps the stored one, so an app that does not know the key loses no link;
    -- a line that names one must name exactly the stored one: only the order made from a quote writes it
    if jsonb_typeof(v_sent) = 'object' and v_sent ? 'origin'
       and nullif(v_sent -> 'origin', 'null'::jsonb) is distinct from v_had then
      v_bad := v_bad || ('line_' || v_idx || '_origin');
    end if;
    v_out := v_out || jsonb_build_array(case when v_had is null then v_line
                                             else v_line || jsonb_build_object('origin', v_had) end);
  end loop;
  if cardinality(v_bad) > 0 then
    raise exception 'a line keeps the quote line it came from' using errcode = 'DKQ06',
      detail = array_to_string(v_bad, ',');
  end if;
  return v_out;
end
$function$
