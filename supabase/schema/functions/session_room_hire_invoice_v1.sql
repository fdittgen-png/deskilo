-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_invoice_v1(p_workspace_id uuid, p_reservation_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_c public.session_room_hire_charges;
  v_draft public.standalone_invoice_drafts;
  v_done jsonb;
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'sessionRoomHire',
                               'the hire of a room is invoiced by whoever issues invoices', 'hiring out rooms is not switched on');
  if not exists (select 1 from public.session_room_reservations x where x.workspace_id = p_workspace_id and x.id = p_reservation_id) then
    perform public.refuse('DKO17', '{"reason": "unknown"}'::jsonb, 'no such reservation');
  end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  perform public.session_room_hire_charge_due(p_workspace_id, p_reservation_id);
  perform public.session_room_hire_charges_ready(p_workspace_id);
  select * into v_c from public.session_room_hire_charges c where c.workspace_id = p_workspace_id and c.reservation_id = p_reservation_id;
  if v_c.id is null then
    perform public.refuse('DKO17', '{"reason": "hire_not_due"}'::jsonb, 'nothing is owed for this reservation, or not yet');
  elsif v_c.invoice_id is not null then
    return (select jsonb_build_object('invoice_id', i.id, 'number', i.number, 'replayed', true)
              from public.invoices i where i.id = v_c.invoice_id);
  elsif v_c.held_reason in ('unknown_subject', 'currency', 'no_hire_service') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = v_c.held_reason;
  end if;
  v_draft := public.session_room_hire_draft(p_workspace_id, v_c.customer_member_id, array[v_c.id]);
  v_done := public.issue_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision, p_request_id);
  update public.session_room_hire_charges c set invoice_id = (v_done ->> 'invoice_id')::uuid, held_reason = null where c.id = v_c.id;
  return v_done;
end;
$function$
