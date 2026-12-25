-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_run(p_row take_on_rows, p_keep boolean, OUT made uuid, OUT refusal jsonb)
 RETURNS record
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
    made := public.take_on_write(p_row);
    -- what the tables ask at the end of a transaction is asked here: a line that is taken back never sees that end, and
    -- of the lines that stay one alone would undo all the others there
    set constraints all immediate;
    if not p_keep then
      v_written := true;
      raise exception 'taken back' using errcode = 'DKI02';
    end if;
    -- the writer of the next line counts on being asked at its end, not at every step
    set constraints all deferred;
  exception
    -- A state that ends in 000 stands for its whole class: every DK code, every refusal in words alone (P0), a value a
    -- column or a table does not take (22, 23), one too long for an index (54), and a right the writer asks for.
    when sqlstate 'DK000' or sqlstate 'P0000' or sqlstate '22000' or sqlstate '23000' or sqlstate '54000'
      or sqlstate '28000' or insufficient_privilege then
      -- a variable keeps its value when the block is taken back: only the raise above comes with v_written set
      made := null;
      if v_written then return; end if;
      get stacked diagnostics v_code = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail;
      refusal := public.take_on_refusal(v_code, v_message, v_detail);
  end;
end;
$function$
