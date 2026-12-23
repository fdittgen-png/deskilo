-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.period_check_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_tz text, p_utc_days datemultirange)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_books jsonb[] := '{}';
  v_from date := p_from;
  v_to date;
  v_closed jsonb;
  v_unassigned boolean := public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
begin
  -- The books are read in runs of days of about 250 documents and payments each. Every entry belongs to one day, so the
  -- runs together hold what one reading of the whole period holds; one reading of thousands of entries takes far longer,
  -- as its time grows with the square of their number. The last run goes to the end of the period.
  for v_to in
    with days as (
      select x.day, count(*) as n from (
        select public.posting_day(i.issued_at, p_tz, p_utc_days) as day from public.invoices i where i.workspace_id = p_workspace_id
        union all
        select public.posting_day(m.matched_at, p_tz, p_utc_days) from public.invoice_matches m where m.workspace_id = p_workspace_id) x
       where x.day between p_from and p_to group by 1
    ), runs as (
      select d.day, (sum(d.n) over (order by d.day) - 1) / 250 as run from days d
    )
    select x.last from (select max(r.day) as last from runs r group by r.run) x where x.last < p_to
    union select p_to order by 1
  loop
    v_books := v_books || public.compute_postings(p_workspace_id, p_issuer_site_id, v_from, v_to);
    v_from := v_to + 1;
  end loop;

  -- Whole closed periods are compared, also where the days asked for cover a part of one.
  select jsonb_agg(jsonb_build_object('document_id', y.id, 'number', y.number, 'currency', y.currency, 'day', y.day,
                                      'period_from', y.period_from, 'period_to', y.period_to,
                                      'booked_cents', y.booked, 'paid_cents', y.own, 'difference_cents', y.booked - y.own)
                   order by y.period_from, y.day, y.number, y.id)
    into v_closed
    from (select i.id, i.number, i.currency, bp.period_from, bp.period_to, sum(r.cents)::bigint as booked, sum(r.own_cents)::bigint as own,
                 -- the day of the entry; without one, the day of the last payment it lacks
                 coalesce(max(r.day) filter (where r.cents <> 0), max(r.day)) as day
            from public.book_periods bp
            cross join lateral public.invoice_receipts(p_workspace_id, bp.period_from, bp.period_to) r
            join public.invoices i on i.id = r.invoice_id
           where bp.workspace_id = p_workspace_id and bp.receipts_summed and bp.reopened_at is null
             and bp.period_from <= p_to and bp.period_to >= p_from and r.period_id = bp.id
             and (r.grouped or (i.total_cents >= 0 and (i.site_id = p_issuer_site_id or (i.site_id is null and v_unassigned))))
           group by 1, 2, 3, 4, 5) y
   where y.booked <> y.own;

  return (with entries as materialized (
    select x.* from unnest(v_books) b cross join lateral jsonb_to_recordset(b -> 'postings') x(kind text, document_id uuid, lines jsonb)
  ), blockers as materialized (
    select distinct x.block, x.subject from unnest(v_books) b cross join lateral jsonb_to_recordset(b -> 'blockers') x(block text, subject text)
  ), docs as materialized (
    select i.id, i.number, i.issued_at, i.currency, i.total_cents, i.site_id is not distinct from p_issuer_site_id or (i.site_id is null and v_unassigned) as own
      from public.invoices i
     where i.workspace_id = p_workspace_id and i.voided_at is null and coalesce(i.kind, '') <> 'settlement' and i.total_cents <> 0
       and public.posting_day(i.issued_at, p_tz, p_utc_days) between p_from and p_to
  ), missing as materialized (
    -- a missing rate is named with the currency behind the number
    select d.*, (select b.block from blockers b where b.subject = d.number or b.subject = d.number || ' (' || d.currency || ')' limit 1) as block
      from docs d
     where d.own and not exists (select 1 from entries e where e.document_id = d.id and e.kind in ('invoice', 'credit_note'))
  ), differences (rank, at, entry) as (
    select 1, d.issued_at, jsonb_build_object('reason', 'no_posting', 'document_id', d.id, 'number', d.number, 'currency', d.currency,
                                              'total_cents', d.total_cents, 'block', coalesce(d.block, ''))
      from missing d
    union all
    select 2, null, jsonb_build_object('reason', 'blocked', 'block', b.block, 'subject', b.subject) from blockers b
     where not exists (select 1 from missing d where b.subject = d.number or b.subject = d.number || ' (' || d.currency || ')')
  ), waiting as (
    -- tax that a document of the period leaves waiting for a later month, or that an earlier document releases in this one
    select e.document_id, sum((l ->> 'credit_cents')::bigint - (l ->> 'debit_cents')::bigint) as cents
      from entries e cross join lateral jsonb_array_elements(e.lines) l
     where l ->> 'role' = 'vat_pending' group by 1
  ), late as (
    select v.invoice_id, sum(v.gross_cents - v.net_cents) as cents from public.vat_return_lines(p_workspace_id, p_from, p_to) v
     where v.correction group by 1
  ), known (rank, at, entry) as (
    select 1, d.issued_at, jsonb_build_object('reason', 'other_site', 'document_id', d.id, 'number', d.number, 'currency', d.currency, 'total_cents', d.total_cents)
      from docs d where not d.own
    union all
    select 2, i.issued_at, jsonb_build_object('reason', 'tax_point_other_month', 'document_id', i.id, 'number', i.number, 'currency', i.currency, 'tax_cents', w.cents)
      from waiting w join public.invoices i on i.id = w.document_id where w.cents <> 0
    union all
    -- a purchase has no number of ours
    select 3, i.issued_at, jsonb_build_object('reason', 'late_vat_correction', 'document_id', l.invoice_id, 'number', coalesce(i.number, ''), 'tax_cents', l.cents)
      from late l left join public.invoices i on i.id = l.invoice_id
  )
  select jsonb_build_object('state', case when exists (select 1 from differences) then 'differences' else 'clean' end,
    'differences', coalesce((select jsonb_agg(d.entry order by d.rank, d.at, d.entry ->> 'number', d.entry ->> 'subject') from differences d), '[]'::jsonb),
    'known', coalesce((select jsonb_agg(k.entry order by k.rank, k.at, k.entry ->> 'number', k.entry ->> 'document_id') from known k), '[]'::jsonb))
    || case when v_closed is null then '{}'::jsonb else jsonb_build_object('closed_receipts', v_closed) end);
end
$function$
