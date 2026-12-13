-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_lines_numbered(p_workspace_id uuid, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_step integer;
  v_seen integer[] := '{}';
  v_max integer := 0;
  v_out jsonb := '[]'::jsonb;
  v_one jsonb;
  v_idx bigint;
  v_no text;
begin
  if p_lines is null or jsonb_typeof(p_lines) <> 'array' then return p_lines; end if;
  for v_one, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    continue when jsonb_typeof(v_one) <> 'object';
    v_no := btrim(coalesce(v_one ->> 'line_no', ''));
    continue when v_no = '';
    if v_no !~ '^[0-9]+$' then
      raise exception 'a line number has digits only' using errcode = 'DKQ06', detail = 'line_' || v_idx || '_line_no_digits';
    end if;
    if char_length(v_no) > 4 or v_no::integer < 1 then
      raise exception 'a line number is 1 to 9999' using errcode = 'DKQ06', detail = 'line_' || v_idx || '_line_no_range';
    end if;
    if v_no::integer = any (v_seen) then
      raise exception 'the line number is taken' using errcode = 'DKQ06', detail = 'line_' || v_idx || '_line_no_taken';
    end if;
    v_seen := v_seen || v_no::integer;
    v_max := greatest(v_max, v_no::integer);
  end loop;
  for v_one, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    if jsonb_typeof(v_one) = 'object' then
      v_no := btrim(coalesce(v_one ->> 'line_no', ''));
      if v_no = '' then
        -- the step is read only for a line that brings no number: a revision whose lines all carry one, or that has
        -- none, reads no setting (setting_value refuses a signed-in caller of another business)
        v_step := coalesce(v_step, (public.setting_value(p_workspace_id, 'quotes.line_number_step') #>> '{}')::integer, 10);
        v_max := v_max + v_step;
        if v_max > 9999 then
          raise exception 'no line number is left' using errcode = 'DKQ06', detail = 'line_' || v_idx || '_line_no_range';
        end if;
        v_no := lpad(v_max::text, 4, '0');
      end if;
      v_one := v_one || jsonb_build_object('line_no', v_no);
    end if;
    v_out := v_out || jsonb_build_array(v_one);
  end loop;
  return (select coalesce(jsonb_agg(e order by coalesce((e ->> 'line_no')::integer, 10000), i), '[]'::jsonb)
            from jsonb_array_elements(v_out) with ordinality t(e, i));
end
$function$
