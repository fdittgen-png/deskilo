-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.review_bank_line_v1(p_line_id uuid, p_duplicate boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_line public.bank_statement_lines;
  v_me uuid;
begin
  -- Authorised first, locked after: an unknown line reads as one the
  -- caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = '42501'; end if;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  if v_line.state <> 'review' then
    raise exception 'this movement is not waiting for a review' using errcode = 'DKB01';
  end if;
  update public.bank_statement_lines
     set state = case when p_duplicate then 'duplicate' else 'open' end,
         reviewed_by_member_id = v_me, reviewed_at = public.business_now(v_ws)
   where id = p_line_id
  returning * into v_line;
  return jsonb_build_object('id', v_line.id, 'status', public.bank_line_status(v_line));
end;
$function$
