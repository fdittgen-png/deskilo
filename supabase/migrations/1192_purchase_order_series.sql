-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a new nullable column, a new series name and a trigger; an app of the last release keeps showing the order's
-- reference)
--
-- #5002 (Fable's decision) -- a purchase order is numbered by a series of its own when it is sent to its supplier.
--
-- Until now a purchase order showed the counter it was given at creation (`YYYY-NNNN`, no prefix), so a draft
-- already carried a number. The series `purchase_order` (default PO-, yearly, editable like the others) now numbers
-- an order once, when it leaves the draft for its supplier, whichever way it is sent (printed or mailed); a draft or
-- an order cancelled as a draft has none. Orders sent before keep the number they showed. The order keeps its
-- `reference` as its own identity (its receipts link by it). The assistant's set_number_sequence takes the series
-- while the business makes purchase orders.

-- audience: all row readers (the order's number, as its reference was)
alter table public.purchase_orders
  add column document_number text check (document_number is null or char_length(document_number) between 1 and 64);

-- the orders already sent keep the number they showed
update public.purchase_orders set document_number = reference where state <> 'draft' and document_number is null;

-- restates 1115
create or replace function public.number_sequence_defaults(p_journal text)
returns table (prefix text, date_part text, reset text)
language sql immutable as $fn$
  select case p_journal when 'invoice' then 'INV-' when 'credit_note' then 'CN-'
                        when 'vat_declaration' then 'DECL-' when 'member' then 'M-'
                        when 'payment' then 'PAY-' when 'quote' then 'QUO-' when 'order' then 'ORD-'
                        when 'purchase_order' then 'PO-' else '' end,
         case p_journal when 'member' then 'none' else 'year' end,
         case p_journal when 'member' then 'never' else 'yearly' end;
$fn$;
revoke execute on function public.number_sequence_defaults(text) from public, anon;
grant execute on function public.number_sequence_defaults(text) to authenticated, service_role;

create or replace function public.purchase_order_number_at_send()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if old.document_number is not null and new.document_number is distinct from old.document_number then
    perform public.refuse('DKX11', '{"problem": "document_number"}'::jsonb, 'a purchase order keeps the number it was sent with');
  end if;
  if old.state = 'draft' and new.state in ('sent', 'partly_received', 'received') and new.document_number is null then
    new.document_number := public.next_document_number(new.workspace_id, 'purchase_order');
  end if;
  return new;
end;
$fn$;
revoke execute on function public.purchase_order_number_at_send() from public, anon, authenticated;

drop trigger if exists purchase_orders_number_at_send on public.purchase_orders;
create trigger purchase_orders_number_at_send
  before update on public.purchase_orders
  for each row execute function public.purchase_order_number_at_send();

-- an order as the app reads it: with the number it was sent with
-- restates 1152
CREATE OR REPLACE FUNCTION public.purchase_order_json(p_order uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', o.id, 'reference', o.reference, 'year', o.year, 'number', o.number, 'document_number', o.document_number,
    'supplier_id', o.supplier_id, 'supplier_name', s.name, 'state', o.state,
    'currency', o.currency, 'expected_on', o.expected_on, 'note', o.note,
    'recipient_email', o.recipient_email, 'revision', o.revision,
    'sent_at', o.sent_at, 'sent_via', o.sent_via, 'cancelled_at', o.cancelled_at,
    'cancel_reason', o.cancel_reason, 'created_at', o.created_datetime,
    'accepted_cents', public.purchase_order_expected_cents(o.id),
    'lines', coalesce((select jsonb_agg(jsonb_build_object(
               'line_no', l.line_no, 'service_id', l.service_id, 'description', l.description,
               'quantity', l.quantity, 'unit', l.unit, 'unit_price_cents', l.unit_price_cents,
               'vat_rate_percent', l.vat_rate_percent, 'received_quantity', l.received_quantity,
               'rejected_quantity', l.rejected_quantity)
             order by l.line_no) from public.purchase_order_lines l where l.order_id = o.id), '[]'::jsonb))
    from public.purchase_orders o join public.suppliers s on s.id = o.supplier_id
   where o.id = p_order;
$function$;
revoke execute on function public.purchase_order_json(uuid) from public, anon, authenticated;

-- the assistant's numbering knows the series while the business makes purchase orders
-- restates 1189
create or replace function public.setup_numbering_plan(p_workspace_id uuid, p_args jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_seq public.number_sequences;
  v_now jsonb;
  v_new jsonb;
  v_changes jsonb := '[]'::jsonb;
  k text;
begin
  if not (p_args->>'journal' = any (array['invoice', 'credit_note', 'vat_declaration', 'member', 'payment', 'quote', 'order',
                                       'purchase_order'])) then
    perform public.refuse('DKS02', jsonb_build_object('reason', 'journal_unknown', 'journal', p_args->>'journal'), 'unknown journal');
  end if;
  -- the series of quotations and of sales orders exist while the business makes those documents, as on the series page
  if (p_args->>'journal' = 'quote' and not public.feature_effective(p_workspace_id, 'customerQuotes'))
     or (p_args->>'journal' = 'order' and not public.feature_effective(p_workspace_id, 'salesOrders'))
     or (p_args->>'journal' = 'purchase_order' and not public.feature_effective(p_workspace_id, 'purchaseOrders')) then
    perform public.refuse('DKS02', jsonb_build_object('reason', 'journal_off', 'journal', p_args->>'journal'),
      'this business makes no such documents');
  end if;
  select * into v_seq from public.number_sequences
   where workspace_id = p_workspace_id and journal = p_args->>'journal';
  if v_seq.journal is null then
    select p_workspace_id, p_args->>'journal', d.prefix, '', d.date_part, 4, d.reset, true, '', 1
      into v_seq.workspace_id, v_seq.journal, v_seq.prefix, v_seq.suffix, v_seq.date_part, v_seq.digits,
           v_seq.reset, v_seq.gapless, v_seq.period_key, v_seq.next_value
      from public.number_sequence_defaults(p_args->>'journal') d;
  end if;
  v_now := jsonb_build_object('prefix', v_seq.prefix, 'suffix', v_seq.suffix, 'date_part', v_seq.date_part,
    'digits', v_seq.digits, 'reset', v_seq.reset, 'next_value', v_seq.next_value);
  v_new := v_now;
  foreach k in array array['prefix', 'suffix', 'date_part', 'digits', 'reset', 'next_value'] loop
    if p_args ? k then v_new := jsonb_set(v_new, array[k], p_args->k); end if;
  end loop;
  if (v_new->>'next_value')::bigint < v_seq.next_value then
    perform public.refuse('DKS02', '{"reason": "next_value_backwards"}'::jsonb, 'a sequence never goes backwards');
  end if;
  if not public.number_sequence_pair_valid(v_new->>'date_part', v_new->>'reset') then
    perform public.refuse('DKS02', '{"reason": "reset_more_often_than_date"}'::jsonb,
      'a number series cannot restart more often than it prints its date');
  end if;
  if public.number_sequence_date_rank(v_new->>'date_part') < public.number_sequence_date_rank(v_seq.date_part)
     and v_seq.next_value > 1 and v_new->>'prefix' = v_seq.prefix and v_new->>'suffix' = v_seq.suffix then
    perform public.refuse('DKS02', '{"reason": "date_removed_needs_new_affix"}'::jsonb,
      'removing the date from a series that issued numbers needs a new prefix or suffix');
  end if;
  foreach k in array array['prefix', 'suffix', 'date_part', 'digits', 'reset', 'next_value'] loop
    if v_new->k <> v_now->k then
      v_changes := v_changes || jsonb_build_object('field', k, 'from', v_now->k, 'to', v_new->k);
    end if;
  end loop;
  return jsonb_build_object('journal', v_seq.journal, 'changes', v_changes, 'values', v_new,
    'revision', md5(coalesce(to_jsonb(v_seq)::text, '')));
end;
$fn$;
revoke execute on function public.setup_numbering_plan(uuid, jsonb) from public, anon, authenticated;

select public.set_deskilo_schema_version(1192);
