-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_board_cash_entry_v1(p_workspace_id uuid, p_till_id uuid, p_request_id uuid, p_session_id uuid, p_kind text, p_amount_minor bigint, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  if p_till_id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'a board acts on the till of its lease');
  end if;
  perform public.counter_board_session_of_till(p_workspace_id, p_till_id, p_session_id);
  return public.counter_cash_entry_v1(p_workspace_id, p_request_id, p_session_id, p_kind, p_amount_minor, p_reason, null);
end;
$function$
