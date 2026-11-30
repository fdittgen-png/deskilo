-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_board_receipt_draft_v1(p_workspace_id uuid, p_till_id uuid, p_request_id uuid, p_receipt_id uuid, p_expected_revision integer, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  if p_till_id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'a board sells on the till of its lease');
  end if;
  if p_receipt_id is not null then
    perform public.counter_board_receipt_of_till(p_workspace_id, p_till_id, p_receipt_id);
  end if;
  return public.counter_receipt_draft_v1(p_workspace_id, p_request_id, p_receipt_id, p_expected_revision,
    jsonb_build_object('lines', p_lines, 'till_id', p_till_id));
end;
$function$
