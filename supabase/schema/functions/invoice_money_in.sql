-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_money_in(p_workspace_id uuid)
 RETURNS TABLE(invoice_id uuid, n bigint, paid_at timestamp with time zone, cents bigint, by_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with settled as materialized (
    select s.id as sid, s.issued_at, m.matched_at, e.n, nullif(e.v ->> 'invoice_id', '')::uuid as src,
           coalesce((e.v ->> 'total_cents')::numeric::bigint, 0) as owed, m.paid_cents
      from public.invoices s
      join public.invoice_matches m on m.invoice_id = s.id and m.status <> 'pending'
      cross join lateral jsonb_array_elements(case when jsonb_typeof(s.settles) = 'array' then s.settles else '[]'::jsonb end) with ordinality e(v, n)
     where s.workspace_id = p_workspace_id and s.kind = 'settlement' and s.voided_at is null
  ), allocated as (
    select st.*, least(st.owed, st.paid_cents - coalesce(sum(greatest(st.owed, 0))
             over (partition by st.sid order by st.n rows between unbounded preceding and 1 preceding), 0)) as take
      from settled st
  ), alloc as materialized (
    -- the oldest grouping wins an invoice two of them name
    select distinct on (a.src) a.src, a.take, a.matched_at, a.sid from allocated a
     where a.src is not null and a.owed > 0 and a.take > 0 order by a.src, a.issued_at, a.sid desc
  ), shares as materialized (
    -- of the groupings alone: over every payment of a large business it takes minutes
    select h.payer_id, h.invoice_id, h."position" as n, h.paid_at, h.cents
      from (select array_agg(distinct a.sid) as ids from alloc a) x cross join lateral public.invoice_payment_shares_of(p_workspace_id, x.ids) h
     where x.ids is not null and h.grouped and h.cents > 0
  ), paid as materialized (
    select i.id as invoice_id, coalesce(al.take, m.paid_cents)::bigint as cents, coalesce(al.matched_at, m.matched_at) as matched_at, al.sid
      from public.invoices i
      left join public.invoice_matches m on m.invoice_id = i.id
      left join alloc al on al.src = i.id
     where i.workspace_id = p_workspace_id and i.kind <> 'settlement' and i.voided_at is null and (al.src is not null or m.status <> 'pending')
  ), recorded as materialized (
    select r.*, coalesce(sum(r.cents) over (partition by r.invoice_id order by r.paid_at, r.id rows between unbounded preceding and 1 preceding), 0) as before,
           row_number() over (partition by r.invoice_id order by r.paid_at, r.id) as n
      from (select x.invoice_id, x.matched_at as paid_at, x.amount_cents::bigint as cents, x.id from public.invoice_match_payments x where x.workspace_id = p_workspace_id
            union all
            select c.invoice_id, c.paid_at, c.amount_cents::bigint, c.id from public.credit_note_refunds c where c.workspace_id = p_workspace_id and c.status = 'confirmed') r
  ), dated as materialized (
    select p.invoice_id, r.n, r.paid_at, least(r.cents, p.cents - r.before)::bigint as cents from paid p join recorded r on r.invoice_id = p.invoice_id where p.cents > r.before
    union all
    select p.invoice_id, h.n, h.paid_at, h.cents from paid p join shares h on h.payer_id = p.sid and h.invoice_id = p.invoice_id
     where not exists (select 1 from recorded r where r.invoice_id = p.invoice_id)
    union all
    select p.invoice_id, 1, p.matched_at, p.cents from paid p
     where p.cents > 0 and not exists (select 1 from recorded r where r.invoice_id = p.invoice_id)
       and not exists (select 1 from shares h where h.payer_id = p.sid and h.invoice_id = p.invoice_id)
  )
  select d.invoice_id, d.n, d.paid_at, d.cents, d.paid_at from dated d
  union all
  select p.invoice_id, null, null, p.cents - coalesce(d.cents, 0), p.matched_at
    from paid p left join (select x.invoice_id, sum(x.cents)::bigint as cents from dated x group by 1) d on d.invoice_id = p.invoice_id
   where p.cents > coalesce(d.cents, 0);
$function$
