-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_payment_to_invoices(p_workspace_id uuid, p_payment_ledger_id uuid, p_allocations jsonb, p_note text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_payment public.ledger_entries;
  v_currency text;
  v_left bigint;
  v_total bigint := 0;
  v_part record;
  v_invoice public.invoices;
  v_due bigint;
  v_n int := 0;
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'admins may not issue invoices here';
  end if;
  if p_allocations is null or jsonb_typeof(p_allocations) <> 'array'
     or jsonb_array_length(p_allocations) = 0 then
    raise exception 'no invoice to pay';
  end if;
  if (select count(distinct x ->> 'invoice_id') from jsonb_array_elements(p_allocations) x)
     <> jsonb_array_length(p_allocations) then
    raise exception 'an invoice appears twice';
  end if;
  -- The lock order of match_invoice: the invoices by id, then the payment.
  perform 1 from public.invoices
   where workspace_id = p_workspace_id
     and id in (select (x ->> 'invoice_id')::uuid from jsonb_array_elements(p_allocations) x)
   order by id for update;
  select * into v_payment from public.ledger_entries
   where id = p_payment_ledger_id and workspace_id = p_workspace_id
     and kind = 'credit' and category in ('payment', 'adjustment')
   for update;
  if v_payment.id is null then raise exception 'unknown payment'; end if;
  perform public.refuse_waiting_match_credit(p_payment_ledger_id);
  select currency_code into v_currency from public.workspaces where id = p_workspace_id;
  v_left := v_payment.amount_cents - public.payment_used_cents(p_payment_ledger_id);
  for v_part in
    select (x ->> 'invoice_id')::uuid as invoice_id, (x ->> 'amount_cents')::bigint as amount, n
      from jsonb_array_elements(p_allocations) with ordinality as a(x, n)
     order by n
  loop
    if v_part.amount is null or v_part.amount <= 0 then
      raise exception 'each part is a positive amount';
    end if;
    select * into v_invoice from public.invoices
     where id = v_part.invoice_id and workspace_id = p_workspace_id;
    if v_invoice.id is null or v_invoice.member_id <> v_payment.member_id then
      raise exception 'an invoice is not of this payer';
    end if;
    if v_invoice.currency <> v_currency then
      raise exception 'an invoice is not in the business''s currency';
    end if;
    v_due := public.invoice_still_due_cents(v_invoice.id);
    if v_part.amount > v_due then
      raise exception 'a part is more than what is due on its invoice';
    end if;
    v_total := v_total + v_part.amount;
    if v_total > v_left then
      raise exception 'the parts are more than what is left of the payment';
    end if;
    perform public.match_invoice(v_invoice.id, p_payment_ledger_id,
      case when v_part.amount = v_due then 'exact' else 'under_accepted' end,
      p_note, v_part.amount::int);
    v_n := v_n + 1;
  end loop;
  return jsonb_build_object('invoices', v_n, 'left_cents', v_left - v_total);
end;
$function$
