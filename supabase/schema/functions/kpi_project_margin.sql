-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_project_margin(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_project_scope(p_workspace_id,
    public.kpi_overview_scope(p_workspace_id, 'projects.margin', p_from, p_to), p_from, p_to);
  v_money text := v_scope ->> 'currency';
  v_minor numeric := power(10, public.currency_minor_digits(v_money));
  v_first date := (v_scope ->> 'first_day')::date;
  v_last date := (v_scope ->> 'cutoff')::date;
  v_total jsonb;
  v_projects jsonb;
  v_with_vat bigint;
  v_other bigint;
begin
  with named as (
    -- the invoices of the work and of the orders of a project: a draft and an order are of one project, so is their invoice
    select x.project, d.issued_invoice_id as invoice
      from public.project_entries x
      join public.project_entry_state(p_workspace_id) s on s.entry = x.id and s.state = 'invoiced'
      join public.standalone_invoice_drafts d on d.workspace_id = p_workspace_id and d.id = x.invoice
     where x.workspace_id = p_workspace_id
    union
    select o.project_id, i.invoice_id
      from public.customer_orders o join public.customer_order_invoicings i on i.order_id = o.id
     where o.workspace_id = p_workspace_id and o.project_id is not null and o.status in ('confirmed', 'invoiced')
       and public.customer_orders_readable(p_workspace_id)
  ), document as (
    -- a voided invoice was no sale: neither it nor its credit notes count. One in a collective invoice stays the project's sale
    select n.project, i.currency, coalesce(public.kpi_invoice_net(c.vat_totals), c.total_cents) as net,
           to_date(public.invoice_month(c.period, c.credit_of_invoice_id, c.issued_at, v_scope ->> 'timezone'), 'YYYY-MM') as day
      from named n
      join public.invoices i on i.workspace_id = p_workspace_id and i.id = n.invoice
       and i.voided_at is null
      join public.invoices c on c.workspace_id = p_workspace_id and c.voided_at is null
       and (c.id = i.id or c.credit_of_invoice_id = i.id)
  ), bill as (
    -- the bills of the purchase orders of a project, less their credit notes; one that an entry names is in the cost of that entry
    select o.project_id as project, n.with_vat, case when upper(d.currency) = v_money then n.net
             else public.money_at_rate(n.net, d.currency, v_money, (select x.rate from public.document_exchange_rates x
               where x.workspace_id = p_workspace_id and x.document_kind = 'purchase' and x.document_id = d.id
                 and x.currency = d.currency and x.functional_currency = v_money)) end as net
      from public.purchase_orders o
      join public.purchase_documents d on d.workspace_id = p_workspace_id and d.purchase_order_id = o.id
       and d.kind = 'bill' and d.state in ('approved', 'pending')
      cross join lateral (
        -- a line that does not say its amount before VAT stands in no sum
        select public.purchase_billed_net_cents(d.id)
                 - coalesce(sum(case when b.id = d.id then l.gross_cents else -l.gross_cents end), 0)::bigint as net,
               count(l.id) as with_vat
          from public.purchase_documents b
          join public.purchase_lines l on l.purchase_id = b.id and l.net_cents is null
         where b.id = d.id or (b.original_document_id = d.id and b.kind = 'credit_note' and b.state = 'approved')) n
     where public.feature_effective(p_workspace_id, 'purchases') and o.workspace_id = p_workspace_id and o.project_id is not null
       and coalesce(d.original_date, d.received_on) between v_first and v_last
       and not exists (select from public.project_entries x where x.workspace_id = p_workspace_id and x.bill = d.id)
  ), part as (
    select project, case when upper(currency) = v_money then net end as sales, 0::numeric as cost, 0::bigint as with_vat,
           case when upper(currency) = v_money then 0 else 1 end as other
      from document where day between v_first and v_last
    union all
    select project, 0, net, case when net is null then 0 else with_vat end, case when net is null then 1 else 0 end from bill
    union all
    -- rounded once for each entry, as on the page of the project
    select x.project, 0, round((case when x.kind = 'Time' then round(x.minutes / 60.0, 6) else coalesce(x.quantity, 1) end)
             * x.cost_net * v_minor), (x.cost is not null)::int, 0
      from public.project_entries x
     where x.workspace_id = p_workspace_id and x.kind in ('Time', 'Sale', 'Purchase') and x.review is null
       and (x.cost is not null or x.cost_net is not null)
       and x.day between v_first and least(v_last, public.workspace_today(p_workspace_id))
  ), summed as (
    select project, coalesce(sum(sales), 0)::bigint as sales, coalesce(sum(cost), 0)::bigint as cost,
           sum(with_vat)::bigint as with_vat, sum(other)::bigint as other
      from part group by project
  )
  select jsonb_build_object('sales_minor', coalesce(sum(s.sales), 0)::text, 'cost_minor', coalesce(sum(s.cost), 0)::text,
           'margin_minor', case when coalesce(sum(s.with_vat), 0) = 0 then coalesce(sum(s.sales - s.cost), 0)::text end),
         coalesce(jsonb_agg(jsonb_build_object('project_id', s.project, 'title', p.title, 'sales_minor', s.sales::text,
           'cost_minor', s.cost::text, 'margin_minor', case when s.with_vat = 0 then (s.sales - s.cost)::text end,
           'costs_with_vat', s.with_vat, 'other_currency', s.other) order by s.sales - s.cost desc, p.title, s.project), '[]'),
         coalesce(sum(s.with_vat), 0), coalesce(sum(s.other), 0)
    into v_total, v_projects, v_with_vat, v_other
    from summed s join public.freelance_projects p on p.id = s.project;
  return jsonb_build_object('kpi', 'projects.margin') || (v_scope - array['first_day', 'over']) || v_total
    || jsonb_build_object('projects', v_projects, 'costs_with_vat', v_with_vat, 'other_currency', v_other,
      'quality', to_jsonb(array_remove(array[case when v_other > 0 or not (v_scope ->> 'over')::boolean then 'partial' end,
                                             case when v_with_vat > 0 then 'unavailable' end], null)),
      'reasons', to_jsonb(array_remove(array[case when v_with_vat > 0 then 'costs_with_vat' end,
                                             case when v_other > 0 then 'other_currency' end,
                                             case when not (v_scope ->> 'over')::boolean then 'period_not_over' end], null)),
      'computed_at', public.business_now(p_workspace_id));
end
$function$
