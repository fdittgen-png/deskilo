-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_receipt_lists(p_workspace_id uuid)
 RETURNS TABLE(payer_id uuid, receipts jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'you may not read the books' using errcode = '42501';
  end if;
  return query
  select s.invoice_id, coalesce(r.list, '[]'::jsonb)
    from (select x.invoice_id, count(*) as n, bool_and(x.moved_money) as moved, sum(x.cents) as cents, max(x.paid_at) as paid_at
            from public.invoice_standing_payments(p_workspace_id) x group by 1) s
    join public.invoices i on i.id = s.invoice_id and i.voided_at is null
    join public.invoice_matches m on m.invoice_id = s.invoice_id
    left join (select q.payer_id, sum(q.cents) as cents, sum(q.over_cents) as over_cents, bool_or(q.facts ? 'received_on') as other_day,
                      jsonb_agg(jsonb_strip_nulls(jsonb_build_object('invoice_id', q.invoice_id, 'day', q.day, 'paid_at', q.paid_at, 'cents', q.cents,
                                  'part', case when q.part > 1 then q.part end, 'clearing', nullif(q.clearing, '[]'::jsonb)) || q.facts)
                                order by q.paid_at, q.part, src.issued_at, src.number, src.id) filter (where q.cents <> 0) as list
                 from public.invoice_receipts(p_workspace_id, '1900-01-01', '9999-12-31') q join public.invoices src on src.id = q.invoice_id
                group by 1) r on r.payer_id = s.invoice_id
   -- a credit note is paid out, never received
   where (i.kind = 'settlement' or i.total_cents >= 0)
     and not (s.n = 1 and s.moved and s.paid_at = m.matched_at and coalesce(r.cents, 0) = s.cents and coalesce(r.over_cents, 0) = 0
              and not coalesce(r.other_day, false));
end
$function$
