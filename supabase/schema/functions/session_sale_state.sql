-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_state(p_workspace_id uuid, p_entitlement_id uuid, p_invoice_id uuid, p_until timestamp with time zone DEFAULT 'infinity'::timestamp with time zone)
 RETURNS TABLE(line_minor bigint, credited_minor bigint, allocated_minor bigint, left_minor bigint, currency text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with sale as (
    select e.source_line_id::text as line_id, e.source_invoice_id as invoice_id, e.source_kind, e.source_line_id, e.source_unit, e.state
      from public.session_entitlements e where e.workspace_id = p_workspace_id and e.id = p_entitlement_id
    union all
    select null, p_invoice_id, 'invoice', null, null, null where p_entitlement_id is null
  ), line as (
    select s.line_id, i.id as invoice_id, i.total_cents::bigint as total, i.currency, i.voided_at,
           case when s.line_id is null then i.total_cents::bigint
                else (select public.session_sale_minor(l #>> '{commercial,amounts,gross_minor}') from jsonb_array_elements(i.lines) l
                       where l #>> '{commercial,line_id}' = s.line_id limit 1) end as gross
      from sale s join public.invoices i on i.workspace_id = p_workspace_id and i.id = s.invoice_id
  ), credits as (
    -- a credit note names the lines it credits; one that names none is of the whole invoice
    select coalesce(sum(case when l.line_id is not null and jsonb_path_exists(c.lines, '$[*].commercial.credits_line_id')
        then (select coalesce(-sum(public.session_sale_minor(cl #>> '{commercial,amounts,gross_minor}')), 0) from jsonb_array_elements(c.lines) cl
               where cl #>> '{commercial,credits_line_id}' = l.line_id)
        else round(-c.total_cents::numeric * l.gross / nullif(l.total, 0)) end), 0)::bigint as minor
      from line l join public.invoices c on c.workspace_id = p_workspace_id and c.credit_of_invoice_id = l.invoice_id
       and c.voided_at is null and c.issued_at <= p_until
  ), sold as (
    select l.gross, case when l.voided_at <= p_until then l.gross else c.minor end as credited, l.currency from line l cross join credits c
    union all
    -- pieces of one line at the counter: the last piece takes the rest of the division
    select p.piece, case when s.state = 'revoked' and p_until = 'infinity' then p.piece else 0 end, r.currency
      from sale s join public.counter_receipt_lines cl on cl.workspace_id = p_workspace_id and cl.id = s.source_line_id
      join public.counter_receipts r on r.workspace_id = cl.workspace_id and r.id = cl.receipt_id
      cross join lateral (select floor(cl.gross_minor * s.source_unit / cl.quantity)::bigint
                                 - floor(cl.gross_minor * (s.source_unit - 1) / cl.quantity)::bigint as piece) p
     where s.source_kind = 'counter'
    union all
    select 0, 0, w.currency_code from sale s join public.workspaces w on w.id = p_workspace_id where s.source_kind = 'grant'
  ), used as (
    select coalesce(sum(a.amount_minor), 0)::bigint as minor from public.session_sale_allocations a
     where a.workspace_id = p_workspace_id
       and case when p_entitlement_id is not null then a.entitlement_id = p_entitlement_id
                else a.entitlement_id is null and a.invoice_id = p_invoice_id end
  )
  select s.gross, s.credited, u.minor, s.gross - s.credited - u.minor, upper(s.currency) from sold s cross join used u
$function$
