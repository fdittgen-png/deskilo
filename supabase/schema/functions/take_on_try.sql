-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_try(p_row take_on_rows)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_written boolean := false;
  v_code text;
  v_message text;
  v_detail text;
begin
  begin
    perform public.take_on_write(p_row);
    -- what the tables ask at the end of a transaction is asked here: the line is taken back before that end comes
    set constraints all immediate;
    v_written := true;
    raise exception 'taken back' using errcode = 'DKI02';
  exception
    -- A state that ends in 000 stands for its whole class: every DK code, every refusal in words alone (P0), a value a
    -- column or a table does not take (22, 23), one too long for an index (54), and a right the writer asks for.
    when sqlstate 'DK000' or sqlstate 'P0000' or sqlstate '22000' or sqlstate '23000' or sqlstate '54000'
      or sqlstate '28000' or insufficient_privilege then
      -- a variable keeps its value when the block is taken back: only the raise above comes with v_written set
      if v_written then return null; end if;
      get stacked diagnostics v_code = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail;
      return public.take_on_refusal(v_code, v_message, v_detail);
  end;
end;
$function$
