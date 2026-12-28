-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposit_issue(p_order customer_orders, p_actor members, p_amount bigint, p_ledger_id uuid, p_day date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_draft public.standalone_invoice_drafts;
  v_id uuid := gen_random_uuid();
  v_rev public.customer_order_revisions := public.order_revision_confirmed(p_order.id);
  v_today date := public.workspace_today(p_order.workspace_id);
  v_invoice uuid;
begin
  insert into public.standalone_invoice_drafts
    (id, workspace_id, subject_member_id, service_date, due_on, purchase_order, lines, deposit_order_id)
  values (v_id, p_order.workspace_id, p_order.subject_member_id, least(v_today, p_day), v_today, v_rev.buyer_reference,
          (select jsonb_agg(case when p_day < v_today then jsonb_set(l, '{deposit,received_on}', to_jsonb(p_day)) else l end order by o)
             from jsonb_array_elements(public.order_deposit_draft_lines(p_order, v_id, null, p_amount) -> 'lines') with ordinality x (l, o)), p_order.id)
  returning * into v_draft;
  perform pg_advisory_xact_lock(hashtext(p_order.workspace_id::text));
  perform set_config('deskilo.quote_conversion', v_id::text, true);
  v_invoice := public.standalone_invoice_issue_core(p_order.workspace_id, p_actor, v_draft);
  perform set_config('deskilo.quote_conversion', '', true);
  insert into public.customer_quote_deposits (workspace_id, order_id, invoice_id, amount_minor, currency, asked_by_member_id, payment_ledger_id)
  select i.workspace_id, p_order.id, i.id, i.total_cents, i.currency, p_actor.id, p_ledger_id from public.invoices i where i.id = v_invoice;
  return v_invoice;
end
$function$
