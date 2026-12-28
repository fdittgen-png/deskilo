-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new keys beside the old ones and one new reading function; an app of the last release shows what it showed before)
--
-- Payments on orders that have no document.
--
--   * The form that records a payment on an order is told why no deposit invoice is made: the country knows none.
--   * The check before a VAT return lists the confirmed payments on orders that have neither an invoice nor a deposit invoice.
--   * A final invoice that is refused because the rate of the VAT changed since the deposit says that this is why.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- Restates the function [p_function] with [p_old] replaced by [p_new]; an anchor that is not there exactly once stops the file.
create or replace function pg_temp.patch(p_function text, p_old text, p_new text) returns void language plpgsql as $fn$
declare
  v text := pg_temp.anchor_replace(pg_get_functiondef(p_function::regprocedure), p_old, p_new);
begin
  if v is null then raise exception '%: its anchor is not there exactly once', p_function using errcode = 'DK409'; end if;
  execute v;
end
$fn$;

-- Why money that comes in on day [p_day] for an order has no deposit invoice: 'country' where none is known for the country,
-- 'switched_off' where standalone invoices are. Null where the app makes one, and for a business that owes no VAT on it.
create or replace function public.order_deposit_none_reason(p_workspace_id uuid, p_day date) returns text
language sql stable security definer set search_path = public as $$
  select case when not public.workspace_charges_vat_on(w.id, p_day)
                or public.issuing_gate_on(w.country_code, public.workspace_today(w.id)) ->> 'tax_system' = 'sales_tax' then null
              when not public.quote_deposit_supported(w.id) then 'country'
              when not public.feature_effective(w.id, 'standaloneInvoicing') then 'switched_off' end
    from public.workspaces w where w.id = p_workspace_id
$$;
revoke execute on function public.order_deposit_none_reason(uuid, date) from public, anon, authenticated;

-- the answer to the form carries the reason; without one the key is not there
select pg_temp.patch('public.order_deposit_worked(public.customer_orders,bigint,uuid,date)',
  $a$return jsonb_build_object('state', 'none', 'amount_minor', p_amount, 'vat_minor', 0, 'missing', '[]'::jsonb);$a$,
  $a$return jsonb_strip_nulls(jsonb_build_object('state', 'none', 'amount_minor', p_amount, 'vat_minor', 0, 'missing', '[]'::jsonb,
      'reason', public.order_deposit_none_reason(p_order.workspace_id, coalesce(p_day, public.workspace_today(p_order.workspace_id)))));$a$);

-- The confirmed payments on orders that have no document: neither the order's invoice nor a deposit invoice. By the day the
-- money came in, up to the end of the period; one of before the period is listed for as long as it has no document, because
-- nothing says that an earlier return stated it. What an invoice used, what was moved or taken back, an order that has its
-- invoice and a cancelled one are not there. The reason is 'country', 'switched_off', 'missing' (what the issuer missed is
-- named), 'part_used' (a part of the money went to another invoice) or 'not_made' (the deposit invoice can be made now).
create or replace function public.order_payments_left_out_v1(p_workspace_id uuid, p_start date, p_end date)
returns table(order_id uuid, order_reference text, payment_id uuid, customer text, day date, amount_cents bigint, currency text,
              reason text, missing text[], earlier boolean)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  perform public.command_actor(p_workspace_id, 'viewFinances', null, 'you may not read the books');
  if p_start is null or p_end is null or p_end < p_start then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  return query
    select o.id, o.reference, a.payment_id, public.billing_customer_name(o.subject_member_id), le.occurred_on, a.left_minor, w.currency_code,
           coalesce(public.order_deposit_none_reason(w.id, le.occurred_on),
                    case when a.left_minor < le.amount_cents then 'part_used' when p.deposit_missing is not null then 'missing' else 'not_made' end),
           string_to_array(p.deposit_missing, ','), le.occurred_on < p_start
      from public.customer_orders o
      join public.workspaces w on w.id = o.workspace_id
     cross join lateral public.customer_order_advances(o) a
      join public.customer_order_payments p on p.event_id = a.event_id
      join public.ledger_entries le on le.id = a.payment_id
     where o.workspace_id = p_workspace_id and o.status = 'confirmed' and o.order_type <> 'return'
       and not exists (select 1 from public.customer_order_invoicings i where i.order_id = o.id)
       and a.left_minor > 0 and le.occurred_on <= p_end
       and public.workspace_charges_vat_on(w.id, le.occurred_on)
       and public.issuing_gate_on(w.country_code, public.workspace_today(w.id)) ->> 'tax_system' is distinct from 'sales_tax'
     order by le.occurred_on, o.reference, a.payment_id;
end
$$;
revoke execute on function public.order_payments_left_out_v1(uuid, date, date) from public, anon;
grant execute on function public.order_payments_left_out_v1(uuid, date, date) to authenticated;

-- Whether the final invoice of [p_draft] is refused because a rate of the VAT changed since its deposit: [p_preview] says that
-- the deposit takes off more than there is, and a deposit that stands has a percentage which none of the draft's lines has on
-- the day of the invoice, but which the rate of one of them had before.
create or replace function public.deposit_rate_changed(p_draft public.standalone_invoice_drafts, p_preview jsonb) returns boolean
language sql stable security definer set search_path = public as $$
  with line as (
    select r.id, public.vat_rate_percent_at(r.id, least(p_draft.service_date, public.workspace_today(p_draft.workspace_id))) as percent
      from jsonb_array_elements(p_draft.lines) l
     cross join lateral (select coalesce(nullif(l ->> 'vat_rate_id', '')::uuid, public.workspace_default_vat_rate_id(p_draft.workspace_id)) as id) r)
  select coalesce(p_preview -> 'missing' ? 'deposit_exceeds', false) and exists (
    select 1
      from public.order_deposits_standing(p_draft.origin_order_id, coalesce(p_draft.origin_quote_id,
             (select o.origin_quote_id from public.customer_orders o where o.id = p_draft.origin_order_id))) d
      join public.invoices i on i.id = d.invoice_id
     cross join lateral jsonb_array_elements(i.lines) t
     where not exists (select 1 from line x where x.percent = (t ->> 'vat_percent')::numeric)
       and exists (select 1 from line x cross join lateral public.vat_rate_family(x.id) f where f.percent = (t ->> 'vat_percent')::numeric))
$$;
revoke execute on function public.deposit_rate_changed(public.standalone_invoice_drafts, jsonb) from public, anon, authenticated;

-- the check of a final invoice says it beside what is missing: an app that does not know the key shows the words it knows
select pg_temp.patch('public.prepare_order_invoice_v1(uuid,uuid,date,date)', $a$'preview', v_preview, 'deposit',$a$,
  $a$'preview', v_preview, 'deposit_rate_changed', public.deposit_rate_changed(v_draft, v_preview), 'deposit',$a$);
select pg_temp.patch('public.prepare_quote_conversion_v1(uuid,uuid,date,date)', $a$'preview', v_preview, 'deposit',$a$,
  $a$'preview', v_preview, 'deposit_rate_changed', public.deposit_rate_changed(v_draft, v_preview), 'deposit',$a$);

select public.set_deskilo_schema_version(1470);
