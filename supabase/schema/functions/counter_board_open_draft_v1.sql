-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_board_open_draft_v1(p_workspace_id uuid, p_till_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_rec public.counter_receipts;
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  select r.* into v_rec from public.counter_receipts r
    join public.counter_till_sessions s on s.workspace_id = r.workspace_id and s.id = r.till_session_id
   where r.workspace_id = p_workspace_id and s.till_id = p_till_id and r.state = 'draft' and r.kind = 'sale'
   order by r.modified_datetime desc, r.id limit 1;
  if v_rec.id is null then return null; end if;
  return jsonb_build_object('id', v_rec.id, 'revision', v_rec.revision, 'currency', v_rec.currency,
    'lines', coalesce((select jsonb_agg(jsonb_build_object('line_no', l.line_no, 'quantity', l.quantity, 'gross_minor', l.gross_minor,
                                                           'label', l.frozen ->> 'label') order by l.line_no)
                         from public.counter_receipt_lines l where l.receipt_id = v_rec.id), '[]'::jsonb));
end;
$function$
