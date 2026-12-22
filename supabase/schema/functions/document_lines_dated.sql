-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_lines_dated(p_sent jsonb, p_lines jsonb, p_stored jsonb, p_header date, p_from date)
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
  v_day date;
begin
  for v_line, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    v_sent := p_sent -> (v_idx::integer - 1);
    if p_header is not null then
      -- the document's day replaces whatever was sent for its lines
      v_day := p_header;
    elsif jsonb_typeof(v_sent) = 'object' and v_sent ? 'requested_on' then
      -- the cleaner kept a day, or none for a null
      v_day := public.document_day(v_line ->> 'requested_on');
    else
      -- a line that says nothing of its day keeps the stored one, so an app that does not know the key loses none
      v_day := null;
      select public.document_day(s ->> 'requested_on') into v_day
        from jsonb_array_elements(case when jsonb_typeof(p_stored) = 'array' then p_stored else '[]'::jsonb end) s
       where jsonb_typeof(s) = 'object' and s ->> 'line_id' = v_line ->> 'line_id'
       limit 1;
    end if;
    if v_day < p_from then
      v_bad := v_bad || ('line_' || v_idx || '_requested_on');
    end if;
    -- the same for its policies: an app that does not know the key takes no stop away
    if (jsonb_typeof(v_sent) = 'object' and v_sent ? 'policies') is not true then
      v_line := v_line || coalesce((
        select jsonb_build_object('policies', s -> 'policies')
          from jsonb_array_elements(case when jsonb_typeof(p_stored) = 'array' then p_stored else '[]'::jsonb end) s
         where jsonb_typeof(s) = 'object' and s ->> 'line_id' = v_line ->> 'line_id' and s ? 'policies'
         limit 1), '{}'::jsonb);
    end if;
    v_out := v_out || jsonb_build_array(case when v_day is null then v_line - 'requested_on'
                                             else v_line || jsonb_build_object('requested_on', v_day) end);
  end loop;
  if cardinality(v_bad) > 0 then
    raise exception 'a line is wanted on or after the document''s date' using errcode = 'DKQ06',
      detail = array_to_string(v_bad, ',');
  end if;
  return v_out;
end
$function$
