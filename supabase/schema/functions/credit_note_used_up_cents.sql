-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_used_up_cents(p_credit_note_id uuid, p_cutoff timestamp with time zone)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with credited as (
    select o.id, o.workspace_id, o.currency, greatest(o.total_cents - m.paid_cents, 0)::bigint as unpaid
      from public.invoices n
      join public.invoices o on o.id = n.credit_of_invoice_id
      -- asked first: only few invoices are written off, and reading the past of a customer's matches is work
      join public.invoice_matches w on w.invoice_id = o.id and w.writeoff_at < p_cutoff
      cross join lateral public.invoice_member_matches_at(o.workspace_id, o.member_id, p_cutoff) m
     where m.invoice_id = o.id and m.status = 'confirmed' and m.writeoff_at < p_cutoff and n.id = p_credit_note_id and n.total_cents < 0
  ), notes as (
    -- the credit notes of that invoice that counted at p_cutoff, each with what was not paid back on it
    select c.id, c.issued_at, d.unpaid,
           greatest(-c.total_cents - case when r.invoice_id is null then 0 when r.resolution = 'refunded' then abs(r.paid_cents)
                                          else -c.total_cents end, 0)::bigint as open_cents
      from credited d
      join public.invoices c on c.workspace_id = d.workspace_id and c.credit_of_invoice_id = d.id and c.currency = d.currency
       and c.total_cents < 0 and c.issued_at < p_cutoff and (c.voided_at is null or c.voided_at >= p_cutoff)
       and not exists (select 1 from public.invoices s where s.id = c.settled_by_invoice_id and s.issued_at < p_cutoff)
      left join public.invoice_matches r on r.invoice_id = c.id and r.status = 'confirmed' and r.matched_at < p_cutoff
  )
  select coalesce((
    select least(n.open_cents, greatest(n.unpaid - coalesce((select sum(o.open_cents) from notes o
                                                              where (o.issued_at, o.id) < (n.issued_at, n.id)), 0), 0))
      from notes n where n.id = p_credit_note_id), 0)::bigint;
$function$
