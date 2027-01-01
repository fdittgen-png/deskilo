-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_line_price_credit(p_line_id uuid, p_until date, p_tz text)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with amounts as (
    select x.id, x.line_no, x.purchase_id, me.id as me, me.line_no as my_no,
           case when x.net_cents is null then x.gross_cents else x.net_cents + coalesce(x.nonrecoverable_tax_cents, x.tax_cents) end as cost
      from public.purchase_lines me
      join public.purchase_documents d on d.id = me.purchase_id
      join public.purchase_documents k on k.workspace_id = d.workspace_id
       and (k.id = d.id or k.original_document_id = d.id and k.kind = 'credit_note' and k.state = 'approved' and public.purchase_day(k, p_tz) <= p_until)
      join public.purchase_lines x on x.purchase_id = k.id and x.service_id = me.service_id and (k.id = d.id or x.price_only)
     where me.id = p_line_id
  ), sums as (
    select sum(a.cost) filter (where l.id is null) as credited, sum(a.cost) filter (where l.id is not null) as billed,
           sum(a.cost) filter (where l.id is not null and a.line_no < a.my_no) as before, sum(a.cost) filter (where a.id = a.me) as mine
      from amounts a left join public.purchase_lines l on l.id = a.id and l.purchase_id = (select m.purchase_id from public.purchase_lines m where m.id = p_line_id)
  )
  select coalesce((select (round(s.credited * (coalesce(s.before, 0) + s.mine) / nullif(s.billed, 0))
                         - round(s.credited * coalesce(s.before, 0) / nullif(s.billed, 0)))::bigint from sums s), 0);
$function$
