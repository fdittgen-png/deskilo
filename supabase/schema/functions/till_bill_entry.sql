-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_bill_entry(p_cash_entry_id uuid, p_request_id uuid)
 RETURNS counter_cash_entries
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e public.counter_cash_entries;
begin
  select * into e from public.counter_cash_entries where id = p_cash_entry_id;
  if e.id is null then
    perform public.refuse('DKN01', null, 'you may not record outgoing payments');
  end if;
  perform public.command_actor(e.workspace_id, 'recordOutgoingPayments', 'purchases',
    'you may not record outgoing payments', 'purchases are switched off in this space');
  if p_request_id is null then
    perform public.refuse('DKG11', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into e from public.counter_cash_entries where id = p_cash_entry_id for update;
  if e.purchase_document_id is null then
    perform public.refuse('DKG11', '{"field": "cash_entry", "reason": "no_bill"}'::jsonb, 'this paid-out names no bill');
  end if;
  return e;
end;
$function$
