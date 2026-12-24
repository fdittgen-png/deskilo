-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (a column on the lines of a purchase, an event type, two new commands and internal functions; an app of the last
--  release sends no is_service and reads the return as before; a bill it sends without a date is refused by name)
--
-- The VAT of a supplier's bill is in the return and in the books, on the same day and to the same cent.
--   * purchase_tax_lines reads every taxed line of the approved bills and credit notes: its day, its deductible tax in
--     the currency of the business, and what keeps it out of the return, if anything does.
--   * purchase_tax_points gives each part of that tax the day it counts. Goods count on the day of the bill. A bought
--     service (purchase_lines.is_service) whose supplier's country makes the tax due with the money counts by the share
--     of each settlement: a payment, or a credit note set against the bill.
--   * vat_input_amounts adds those parts; compute_postings keeps the tax of such a service on vat_pending and releases
--     it on the same days.
--   * vat_input_left_out_v1 names the bills whose tax is not in the return, and why.
--   * qualify_purchase_tax_v1 states the tax of an approved bill; its amount and everything else stay frozen.
--
-- A document that a confirmed expense carries stays with the expense: its tax is counted there, once.
--
-- Refusals: DKG11 (a field, named), DKG30 (a request id used for another request), DKN01 (no right), DKD01 (not approved),
-- DKX11 (one's own bill, while a second person can state its tax).

-- ── the bought service ──────────────────────────────────────────────────────
-- audience: all row readers (whether the line is a service, read by whoever reads the line)
alter table public.purchase_lines
  add column is_service boolean not null default false;
alter table public.purchase_lines
  add constraint purchase_lines_service_operating check (not is_service or recognition_kind = 'operating');

-- ── the event type ──────────────────────────────────────────────────────────
do $types$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    select pg_get_constraintdef(oid) into v_def from pg_constraint
     where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
    if v_def is null or position('CHECK (' in v_def) <> 1 then
      raise exception 'the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
    end if;
    if position(quote_literal('purchase_tax_qualified') in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'purchase_tax_qualified'));
    end if;
  end loop;
end
$types$;

-- recorded once it is done, never waiting; read by whoever reads the money or approves the bills
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('purchase_tax_qualified', false, '{viewFinances,approveExpenses}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- ── the day and the tax of a purchase ───────────────────────────────────────
-- The day a purchase is booked: the document's own date, else the day it came in. A bill or a credit note without
-- either counts on the day it was approved, in the time zone given; a member's receipt has no such day.
create or replace function public.purchase_day(d public.purchase_documents, p_tz text)
returns date language sql stable set search_path to 'public' as $function$
  select coalesce(d.original_date, d.received_on,
                  case when d.kind <> 'member_receipt'
                       then (coalesce(d.decided_at, d.legacy_decided_at) at time zone p_tz)::date end);
$function$;
revoke execute on function public.purchase_day(public.purchase_documents, text) from public, anon, authenticated;
-- audience: all row readers (it reads nothing but the row it is given; the books of an export call it as the reader)
grant execute on function public.purchase_day(public.purchase_documents, text) to authenticated;

-- Whether a tax is more than one cent away from what the rate gives: a supplier rounds in a way of its own.
create or replace function public.purchase_tax_off_rate(p_gross bigint, p_rate numeric, p_tax bigint)
returns boolean language sql immutable set search_path to 'public' as $function$
  select abs(p_tax - (p_gross - public.vat_split_net(p_gross, p_rate))) > 1;
$function$;
revoke execute on function public.purchase_tax_off_rate(bigint, numeric, bigint) from public, anon, authenticated;

-- Refuses a supplier's document with a line whose tax does not follow from its rate, naming the first such line. A line
-- without a rate says nothing here: it is stated later.
create or replace function public.purchase_check_rates(p_purchase_id uuid)
returns void language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_line int;
begin
  select min(l.line_no) into v_line from public.purchase_lines l
   where l.purchase_id = p_purchase_id and public.purchase_tax_off_rate(l.gross_cents, l.tax_rate_percent, l.tax_cents);
  if v_line is not null then
    perform public.refuse('DKG11', jsonb_build_object('field', format('lines[%s].tax_cents', v_line - 1), 'line_no', v_line,
      'reason', 'not_the_rate'), 'the tax of a line does not follow from its rate');
  end if;
end;
$function$;
revoke execute on function public.purchase_check_rates(uuid) from public, anon, authenticated;

-- The country whose rule says when the tax of a bill is due: the supplier's as it was at the approval, else as it is now,
-- else the business's own.
create or replace function public.purchase_tax_country(p_supplier_snapshot jsonb, p_supplier text, p_business text)
returns text language sql immutable set search_path to 'public' as $function$
  select upper(btrim(coalesce(nullif(btrim(p_supplier_snapshot ->> 'country_code'), ''), nullif(btrim(p_supplier), ''), p_business, '')));
$function$;
revoke execute on function public.purchase_tax_country(jsonb, text, text) from public, anon, authenticated;

-- The taxed lines of the approved bills and credit notes of [p_workspace_id] that no expense carries. tax_cents is what
-- the document says, in its currency; net_cents and deductible_cents are in the currency of the business at the rate
-- recorded with the document. All three are negative on a credit note. reason is empty for a bill the return counts.
-- waits: the tax comes due with the money.
create or replace function public.purchase_tax_lines(p_workspace_id uuid)
returns table(purchase_id uuid, line_id uuid, day date, dated boolean, percent numeric, category text,
              tax_cents bigint, net_cents bigint, deductible_cents bigint, waits boolean, reason text)
language sql stable security definer set search_path to 'public' as $function$
  with ws as (
    select w.id, w.currency_code, w.country_code, coalesce(nullif(w.timezone, ''), 'UTC') as tz
      from public.workspaces w where w.id = p_workspace_id
  ), docs as materialized (
    select d.id, public.purchase_day(d, ws.tz) as day,
           d.original_date is not null or d.received_on is not null as dated,
           case when d.kind = 'credit_note' then -1 else 1 end as sign,
           public.purchase_tax_country(d.supplier_snapshot, s.country_code, ws.country_code) as country,
           -- from the document's cents to those of the business; empty where no rate was recorded
           case when d.currency = ws.currency_code then 1::numeric
                else x.rate * power(10::numeric, public.currency_minor_digits(ws.currency_code)
                                                 - public.currency_minor_digits(d.currency)) end as factor
      from ws
      join public.purchase_documents d on d.workspace_id = ws.id
      left join public.suppliers s on s.workspace_id = d.workspace_id and s.id = d.supplier_id
      left join public.document_exchange_rates x
        on x.workspace_id = d.workspace_id and x.document_kind = 'purchase' and x.document_id = d.id
       and x.currency = d.currency and x.functional_currency = ws.currency_code
     where d.state = 'approved' and d.kind in ('bill', 'credit_note')
       and not exists (select 1 from public.purchase_sources o
                        where o.workspace_id = d.workspace_id and o.purchase_id = d.id
                          and o.source_kind = 'expense_event' and o.role = 'origin')
  ), policies as materialized (
    select c.country, p.standard
      from (select distinct docs.country from docs) c
      cross join lateral public.vat_tax_point_policy(c.country) p
  ), taxed as (
    -- one line that cannot be counted keeps the whole document out, as an entry of the books is whole or not at all
    select l.*, bool_or(coalesce(l.tax_rate_percent, 0) <= 0) over w as unrated,
           bool_or(l.recoverable_tax_cents is null) over w as unshared,
           bool_or(coalesce(public.purchase_tax_off_rate(l.gross_cents, l.tax_rate_percent, l.tax_cents), false)) over w as off_rate
      from public.purchase_lines l
     where l.workspace_id = p_workspace_id and l.tax_cents > 0
    window w as (partition by l.purchase_id)
  )
  select docs.id, t.id, docs.day, docs.dated, trim_scale(t.tax_rate_percent),
         case when t.recognition_kind = 'asset' then 'asset' else 'S' end,
         docs.sign * t.tax_cents,
         docs.sign * round(t.net_cents * docs.factor)::bigint,
         docs.sign * round(t.recoverable_tax_cents * docs.factor)::bigint,
         t.is_service and policies.standard is not distinct from 'receipt',
         case when t.unrated then 'no_rate'
              when t.unshared then 'no_share'
              when t.off_rate then 'tax_not_rate'
              when docs.factor is null then 'no_exchange_rate' end
    from docs
    join taxed t on t.purchase_id = docs.id
    left join policies on policies.country = docs.country;
$function$;
revoke execute on function public.purchase_tax_lines(uuid) from public, anon, authenticated;

-- What settled the bills and credit notes of [p_workspace_id], or [p_purchase_id] alone, and was not reversed: the payments
-- and credit notes of a bill, and for a credit note each time it was set against a bill. day is the day the payment is
-- reported for, else the local day it was recorded; recorded and allocation_id give the order.
create or replace function public.purchase_settlements(p_workspace_id uuid, p_purchase_id uuid default null)
returns table(purchase_id uuid, allocation_id uuid, day date, amount_cents bigint, recorded timestamptz)
language sql stable security definer set search_path to 'public' as $function$
  with ws as (
    select coalesce(nullif(w.timezone, ''), 'UTC') as tz from public.workspaces w where w.id = p_workspace_id
  ), live as (
    select a.id, a.amount_cents, a.created_datetime, o.purchase_id as settles, a.credit_document_id,
           coalesce(p.reported_paid_on, (a.created_datetime at time zone ws.tz)::date) as day
      from ws
      join public.purchase_settlement_allocations a on a.workspace_id = p_workspace_id and a.amount_cents > 0
      join public.purchase_obligations o on o.id = a.obligation_id
      left join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
     where (p_purchase_id is null or o.purchase_id = p_purchase_id or a.credit_document_id = p_purchase_id)
       and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)
  )
  select x.doc, x.id, x.day, x.amount_cents, x.created_datetime
    from (select live.settles as doc, live.* from live
          union all
          select live.credit_document_id, live.* from live where live.credit_document_id is not null) x
   where p_purchase_id is null or x.doc = p_purchase_id;
$function$;
revoke execute on function public.purchase_settlements(uuid, uuid) from public, anon, authenticated;

-- The parts of that tax with the day each counts. A line that waits counts by the share of every settlement of its
-- document, in the order they were recorded and rounded on the sum so far, so that a bill settled whole gives exactly its
-- tax and a later settlement never changes an earlier part. A settlement dated before the document counts on the
-- document's own day: no tax is deducted before the bill is there. part is the lowest number, as recorded, of the
-- settlements that count on that day.
create or replace function public.purchase_tax_points(p_workspace_id uuid)
returns table(purchase_id uuid, tax_point date, percent numeric, category text,
              net_cents bigint, deductible_cents bigint, part bigint, released boolean)
language sql stable security definer set search_path to 'public' as $function$
  with lines as materialized (
    select t.* from public.purchase_tax_lines(p_workspace_id) t where t.reason is null
  ), totals as (
    select l.purchase_id, sum(l.gross_cents)::numeric as gross from public.purchase_lines l
     where l.purchase_id in (select w.purchase_id from lines w where w.waits)
     group by l.purchase_id
  ), settled as (
    select x.purchase_id, x.day, t.gross,
           row_number() over w as part,
           least(sum(x.amount_cents) over w, t.gross) as upto,
           least(sum(x.amount_cents) over w - x.amount_cents, t.gross) as before
      from public.purchase_settlements(p_workspace_id) x
      join totals t on t.purchase_id = x.purchase_id and t.gross > 0
    window w as (partition by x.purchase_id order by x.recorded, x.allocation_id)
  )
  select l.purchase_id, l.day, l.percent, l.category, l.net_cents, l.deductible_cents, 1::bigint, false
    from lines l where not l.waits
  union all
  select l.purchase_id, greatest(s.day, l.day), l.percent, l.category,
         (round(l.net_cents * s.upto / s.gross) - round(l.net_cents * s.before / s.gross))::bigint,
         (round(l.deductible_cents * s.upto / s.gross) - round(l.deductible_cents * s.before / s.gross))::bigint,
         min(s.part) over (partition by l.purchase_id, greatest(s.day, l.day)), true
    from lines l join settled s on s.purchase_id = l.purchase_id
   where l.waits;
$function$;
revoke execute on function public.purchase_tax_points(uuid) from public, anon, authenticated;

-- restates 0605: 12 of 81 lines change
CREATE OR REPLACE FUNCTION public.vat_input_amounts(p_workspace_id uuid, p_start date, p_end date)
 RETURNS TABLE(expense_id uuid, tax_point date, percent numeric, category text, gross_cents bigint, net_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with w as (
    select coalesce(nullif(ws.timezone, ''), 'UTC') as tz
      from public.workspaces ws where ws.id = p_workspace_id
  ), ev as (
    select e.id, e.workspace_id, e.actor_member_id, e.payload,
           (e.decided_at at time zone w.tz)::date as tax_point
      from public.events e cross join w
     where e.workspace_id = p_workspace_id
       and e.type = 'expense' and e.status = 'confirmed'
       and e.decided_at is not null
       and (e.decided_at at time zone w.tz)::date between p_start and p_end
       and public.feature_effective(p_workspace_id, 'inputVat')
  )
  , paid as (
    select ev.*,
           (ev.payload ->> 'amount_cents')::bigint as amount,
           (ev.payload #>> '{vat,percent}')::numeric as rate,
           coalesce((ev.payload #>> '{vat,deductible_pct}')::numeric, 100) as share,
           coalesce((ev.payload #>> '{vat,acquisition}')::boolean, false) as acquisition
      from ev
     where coalesce((ev.payload #>> '{vat,percent}')::numeric, 0) > 0
  )
  -- The deductible tax: of the VAT the amount included, or of the
  -- acquisition tax owed on an amount that is the base.
  select p.id, p.tax_point, trim_scale(p.rate),
         case when coalesce((p.payload #>> '{vat,asset}')::boolean, false)
              then 'asset' else 'S' end,
         s.net_cents + s.deductible_cents, s.net_cents
    from paid p
    cross join lateral (
      select v.net_cents, v.deductible_cents
        from public.vat_input_split(p.amount, p.rate, p.share) v
       where not p.acquisition
      union all
      select p.amount, q.deductible_cents
        from public.vat_acquisition_split(p.amount, p.rate, p.share) q
       where p.acquisition
    ) s
  union all
  -- The acquisition tax owed: the amount is its base (`vat_return_lines`
  -- files it among the tax due).
  select p.id, p.tax_point, trim_scale(p.rate), 'acquisition',
         p.amount + q.tax_cents, p.amount
    from paid p
    cross join lateral public.vat_acquisition_split(p.amount, p.rate, p.share) q
   where p.acquisition
  union all
  -- The receipt's own lines, once: the event that filed it states no rate.
  select ev.id, ev.tax_point, trim_scale(l.tax_rate_percent),
         case when l.recognition_kind = 'asset' then 'asset' else 'S' end,
         sum(l.net_cents + l.recoverable_tax_cents)::bigint, sum(l.net_cents)::bigint
    from ev
    join public.purchase_sources ps
      on ps.workspace_id = ev.workspace_id and ps.source_kind = 'expense_event'
     and ps.source_id = ev.id and ps.role = 'origin'
    join public.purchase_documents d
      on d.workspace_id = ps.workspace_id and d.id = ps.purchase_id
     and d.kind = 'member_receipt' and d.submitter_member_id = ev.actor_member_id
    join public.purchase_lines l on l.workspace_id = d.workspace_id and l.purchase_id = d.id
   where ev.payload #>> '{vat,source}' = 'lines'
     and l.tax_rate_percent > 0 and l.tax_cents > 0 and l.recoverable_tax_cents is not null
   group by ev.id, ev.tax_point, trim_scale(l.tax_rate_percent),
            case when l.recognition_kind = 'asset' then 'asset' else 'S' end
  union all
  -- The approved bills and credit notes of suppliers, a credit note negative,
  -- on the day each part of their tax counts (`purchase_tax_points`).
  -- expense_id is the id of the purchase document here.
  select t.purchase_id, t.tax_point, t.percent, t.category,
         sum(t.net_cents + t.deductible_cents)::bigint, sum(t.net_cents)::bigint
    from public.purchase_tax_points(p_workspace_id) t
   where t.tax_point between p_start and p_end
     and public.feature_effective(p_workspace_id, 'inputVat')
   group by t.purchase_id, t.tax_point, t.percent, t.category
  having sum(t.net_cents) <> 0 or sum(t.deductible_cents) <> 0;
$function$;
revoke execute on function public.vat_input_amounts(uuid, date, date) from public, anon, authenticated;

-- ── the books ───────────────────────────────────────────────────────────────
-- The payments of the invoices named by the keys of [p_invoices], each with its local day and its number, counted as
-- recorded. A payment of a grouping counts for each invoice it pays.
create or replace function public.invoice_payment_numbers(p_workspace_id uuid, p_invoices jsonb)
returns table(invoice_id uuid, day date, part bigint)
language sql stable security definer set search_path to 'public' as $function$
  with ws as (
    select coalesce(nullif(w.timezone, ''), 'UTC') as tz from public.workspaces w where w.id = p_workspace_id
  ), own as materialized (
    select x.invoice_id, x.matched_at as paid_at, x.created_datetime, x.id
      from public.invoice_match_payments x
     where x.workspace_id = p_workspace_id and p_invoices ? x.invoice_id::text
    union all
    select r.invoice_id, r.paid_at, r.created_datetime, r.id
      from public.credit_note_refunds r
     where r.workspace_id = p_workspace_id and r.status = 'confirmed' and p_invoices ? r.invoice_id::text
  ), paid as (
    select own.* from own
    union all
    select h.invoice_id, h.paid_at, p.created_datetime, p.id
      from public.invoice_payment_shares(p_workspace_id) h
      left join public.invoice_match_payments p
        on p.invoice_id = h.payer_id and p.payment_ledger_id = h.payment_ledger_id
     where h.grouped and h.cents > 0 and p_invoices ? h.invoice_id::text
       and not exists (select 1 from own where own.invoice_id = h.invoice_id)
  )
  select paid.invoice_id, (paid.paid_at at time zone ws.tz)::date,
         row_number() over (partition by paid.invoice_id order by paid.created_datetime nulls first, paid.id)
    from paid cross join ws;
$function$;
revoke execute on function public.invoice_payment_numbers(uuid, jsonb) from public, anon, authenticated;

-- restates 1330: 101 of 530 lines change
CREATE OR REPLACE FUNCTION public.compute_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  -- the entries, joined into one value at the end: adding each to one growing jsonb value takes time by their square
  v_postings jsonb[] := '{}';
  v_blockers jsonb := '{}'::jsonb;
  i record;
  m record;
  t record;
  v_lines jsonb;
  v_gross bigint;
  v_paid bigint;
  v_spent bigint;
  v_day date;
  v_rest bigint;
  v_left bigint;
  v_part bigint;
  v_tax bigint;
  v_n int;
  v_k int;
  d record;
  pl record;
  pay record;
  v_sign int;
  v_net bigint;
  v_rec bigint;
  v_grp text;
  v_default boolean;
  v_unqualified boolean;
  v_tz text;
  v_points jsonb;
  v_deferred jsonb; -- {invoice id: true}, the invoices whose tax waits
  v_waiting jsonb; -- {line id: true}, the bought services whose tax waits
  v_out jsonb; -- {purchase id: true}, the bills whose tax is not stated or does not follow from its rate
  v_new jsonb;
  v_vat_role text;
  rel record;
  v_space text;
  v_converted jsonb[];
  v_entry record;
  v_fx public.document_exchange_rates;
  -- the days of the periods closed while the books counted in UTC
  v_utc_days datemultirange;
  -- the days on which documents without a site have no issuer
  v_unissued datemultirange := '{}';
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = 'DKN01'; end if;
  if not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'you may not read the books' using errcode = 'DKN01';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  select s.country_code, s.is_default into v_country, v_default from public.sites s
   where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id;
  if not found then raise exception 'unknown issuer' using errcode = 'DKA03', detail = 'issuer_unknown'; end if;

  -- A document that names no site is the default site's. It has no issuer
  -- where the business has no default site, and in a period that was closed
  -- and exported while it had none. Such documents are computed as if this
  -- issuer answered for them, then taken out again and named (below), so
  -- the rules that find them are written once.
  if v_default then
    select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') into v_unissued
      from public.book_periods bp
     where bp.workspace_id = p_workspace_id and bp.issuer_missing and bp.reopened_at is null;
  elsif (public.default_site(p_workspace_id)).id is null then
    v_default := true;
    v_unissued := '{(,)}';
  end if;

  -- ── the tax points (0521) ─────────────────────────────────────────────
  -- The declaration's own engine (`vat_return_amounts`, 0402) dates the
  -- output tax of every invoice. Tax not exactly due on the invoice day
  -- waits on `vat_pending` and is released to `vat_output:<group>` on each
  -- tax point, as the FEC does it (`fec_writer.dart`).
  select coalesce(nullif(w.timezone, ''), 'UTC'), w.currency_code into v_tz, v_space
    from public.workspaces w where w.id = p_workspace_id;
  -- Reopened periods count too: their documents may not slip into a period
  -- closed since then.
  select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') into v_utc_days
    from public.book_periods bp where bp.workspace_id = p_workspace_id and bp.days_in_utc;
  select coalesce(jsonb_agg(jsonb_build_object('id', a.invoice_id, 'on', a.tax_point, 'percent', a.percent,
                                               'category', a.category, 'vat', a.gross_cents - a.net_cents)), '[]'::jsonb)
    into v_points
    from public.vat_return_amounts(p_workspace_id, '1900-01-01', '9999-12-31') a;
  with pts as (
    select (e ->> 'id')::uuid as id, (e ->> 'on')::date as d, (e ->> 'vat')::bigint as vat
      from jsonb_array_elements(v_points) e
  ), docs as (
    select inv.id, (inv.issued_at at time zone v_tz)::date as issued,
           coalesce((select sum((e ->> 'vat_cents')::bigint)
                       from jsonb_array_elements(coalesce(inv.vat_totals, '[]'::jsonb)) e), 0) as vat
      from public.invoices inv
     where inv.workspace_id = p_workspace_id
       and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
       and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
  ), late as (
    select docs.id
      from docs left join pts on pts.id = docs.id
     where docs.vat <> 0
     group by docs.id, docs.vat
    having coalesce(bool_or(pts.vat <> 0 and pts.d <> docs.issued), false)
        or coalesce(sum(pts.vat) filter (where pts.d = docs.issued), 0) <> docs.vat
  )
  select coalesce(jsonb_object_agg(late.id, true), '{}'::jsonb) into v_deferred from late;

  -- ── the documents of the period ───────────────────────────────────────
  for i in
    select inv.* from public.invoices inv
     where inv.workspace_id = p_workspace_id
       and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
       and inv.voided_at is null
       and coalesce(inv.kind, '') <> 'settlement'
       and public.posting_day(inv.issued_at, v_tz, v_utc_days) between p_from and p_to
     order by inv.issued_at, inv.number
  loop
    v_day := public.posting_day(i.issued_at, v_tz, v_utc_days);
    v_gross := coalesce((select sum((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint)
                           from jsonb_array_elements(coalesce(i.vat_totals, '[]'::jsonb)) e), i.total_cents);
    if jsonb_array_length(coalesce(i.vat_totals, '[]'::jsonb)) = 0 then v_gross := i.total_cents; end if;
    select coalesce(sum(-(l ->> 'amount_cents')::bigint) filter (where l ->> 'kind' = 'payment'), 0),
           coalesce(sum(-(l ->> 'amount_cents')::bigint) filter (where l ->> 'kind' = 'expense'), 0)
      into v_paid, v_spent
      from jsonb_array_elements(coalesce(i.lines, '[]'::jsonb)) l
     where coalesce((l ->> 'vat_percent')::numeric, 0) = 0 and (l ->> 'amount_cents')::bigint < 0;
    if v_gross - v_paid - v_spent <> i.total_cents then
      v_blockers := v_blockers || jsonb_build_object('unbalanced:' || i.number,
        jsonb_build_object('block', 'unbalanced', 'subject', i.number));
      continue;
    end if;
    v_lines := public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_gross, true);
    for t in
      select (e ->> 'net_cents')::bigint as net, (e ->> 'vat_cents')::bigint as vat,
             (e ->> 'percent')::numeric as percent, coalesce(e ->> 'category', 'S') as category,
             nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                              coalesce(e ->> 'category', 'S'), v_day), '') as grp
        from jsonb_array_elements(coalesce(i.vat_totals, '[]'::jsonb)) with ordinality x(e, n)
       order by n
    loop
      v_vat_role := case when v_deferred ? i.id::text then 'vat_pending' else 'vat_output' end;
      v_lines := v_lines || public.posting_sale_lines(p_issuer_site_id, v_day, t.grp, t.net, t.vat, v_vat_role,
        public.posting_goods_part(i.lines, t.percent, t.category));
    end loop;
    if jsonb_array_length(coalesce(i.vat_totals, '[]'::jsonb)) = 0 then
      v_lines := v_lines || public.posting_sale_lines(p_issuer_site_id, v_day, null, i.total_cents, 0, 'vat_output',
        public.posting_goods_part(i.lines, null, null));
    end if;
    v_postings := array_append(v_postings, public.posting_entry('sales',
      case when i.total_cents < 0 then 'credit_note' else 'invoice' end, v_day, i.id, i.number, i.currency, v_lines) -> 0);
    if v_paid <> 0 then
      v_postings := array_append(v_postings, public.posting_entry('bank', 'receipt', v_day, i.id, i.number, i.currency,
        public.posting_line(p_issuer_site_id, 'bank', null, v_day, v_paid, true)
        || public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_paid, false)) -> 0);
    end if;
    -- A netted expense credit (v_spent) books nothing here (0524): the
    -- member's receipt booked the expense against the member's account
    -- when it was approved, and the netting only settles that account.
  end loop;

  -- ── receipts and write-offs dated in the period ───────────────────────
  -- A settlement's payment is allocated to its sources, oldest first and to
  -- the cent (accounting_view.dart); the settlement itself books nothing.
  for m in
    with own as (
      -- A refunded credit note's match holds the amount paid OUT, positive
      -- (0436): it is money leaving the bank, signed as such.
      select inv.id, inv.number, inv.currency, inv.total_cents, inv.vat_totals,
             (case when x.resolution = 'refunded' and inv.total_cents < 0 and x.paid_cents > 0
                   then -x.paid_cents else x.paid_cents end)::bigint as paid,
             (case when x.resolution = 'refunded' and inv.total_cents < 0
                   then least(coalesce((select sum(r.amount_cents) from public.credit_note_refunds r
                                         where r.invoice_id = inv.id and r.status = 'confirmed'), 0) - abs(x.paid_cents), 0)
                   when inv.total_cents < 0 then x.paid_cents - public.invoice_paid_from_kept_credit_cents(inv.id)
                   else 0 end)::bigint as bank, -- its receipts are rows of their own, below
             x.writeoff_cents,
             x.matched_at, x.writeoff_at,
             public.provider_receipt_split(inv.id, x.payment_ledger_id, x.paid_cents) as clearing
        from public.invoices inv
        join public.invoice_matches x on x.invoice_id = inv.id and x.status = 'confirmed'
       where inv.workspace_id = p_workspace_id
         and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
         and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
    ), refunds as (
      select inv.id, inv.number, inv.currency, inv.total_cents, inv.vat_totals, -r.amount_cents::bigint as paid,
             -r.amount_cents::bigint as bank, null::bigint as writeoff_cents,
             r.paid_at as matched_at, null::timestamptz as writeoff_at, '[]'::jsonb as clearing,
             -- numbered as they were recorded, so a later part with an earlier day leaves the others their numbers
             row_number() over (partition by r.invoice_id order by r.created_datetime, r.id) as part,
             -- the movement of the bank that paid this part, not the one that paid another
             public.bank_refund_facts(p_workspace_id, r.invoice_id, r.id) as facts
        from public.credit_note_refunds r
        join public.invoices inv on inv.id = r.invoice_id
        join public.invoice_matches x on x.invoice_id = inv.id and x.status = 'confirmed' and x.resolution = 'refunded'
       where r.workspace_id = p_workspace_id and r.status = 'confirmed' and r.way is distinct from 'credit'
         and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
         and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
    ), alloc as (
      select src.id, src.number, src.currency, src.total_cents, src.vat_totals,
             greatest(least(src.total_cents::bigint,
                            x.paid_cents - coalesce(sum(s.total) over (
                              partition by st.id order by s.n rows between unbounded preceding and 1 preceding), 0)),
                      0)::bigint as paid,
             0::bigint as bank, null::bigint as writeoff_cents,
             x.matched_at, x.writeoff_at, '[]'::jsonb as clearing
        from public.invoices st
        join public.invoice_matches x on x.invoice_id = st.id and x.status = 'confirmed'
        cross join lateral (
          select (e ->> 'invoice_id')::uuid as invoice_id, (e ->> 'total_cents')::bigint as total, n
            from jsonb_array_elements(coalesce(st.settles, '[]'::jsonb)) with ordinality y(e, n)) s
        join public.invoices src on src.id = s.invoice_id
       where st.workspace_id = p_workspace_id and st.kind = 'settlement' and st.voided_at is null
    )
    , receipts as (
      -- one receipt per payment that moved money, on its day; a grouping's are spread over its invoices
      select inv.id, inv.number, inv.currency, inv.total_cents, inv.vat_totals, r.cents as paid, r.cents as bank, 0::bigint as writeoff_cents,
             r.paid_at as matched_at, null::timestamptz as writeoff_at, r.clearing, r.part, r.facts
        from public.invoice_receipts(p_workspace_id, p_from, p_to) r
        join public.invoices inv on inv.id = r.invoice_id
       where r.cents <> 0
         and (r.grouped or (inv.total_cents >= 0 and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))))
    )
    select own.*, 1::bigint as part, null::jsonb as facts from own union all select refunds.* from refunds union all select * from receipts
    union all select alloc.*, 1::bigint, null::jsonb from alloc where paid > 0
  loop
    v_day := public.posting_day(m.matched_at, v_tz, v_utc_days);
    if v_day between p_from and p_to and m.bank <> 0 then
      v_new := public.posting_entry('bank',
        case when m.bank < 0 then 'refund' else 'receipt' end, v_day, m.id, m.number, m.currency,
        public.provider_clearing_lines(p_issuer_site_id, v_day, m.bank, m.clearing)
        || public.posting_line(p_issuer_site_id, 'customers', null, v_day, m.bank, false));
      v_new := case when m.facts is null then public.posting_bank_entry(p_workspace_id, m.id, v_new) -> 0
                    else (v_new -> 0) || m.facts end;
      -- a further part says which one it is; every other entry stays as it was
      if m.part > 1 then v_new := v_new || jsonb_build_object('part', m.part); end if;
      v_postings := array_append(v_postings, v_new);
    end if;
    v_rest := coalesce(m.writeoff_cents, m.total_cents - m.paid);
    v_day := public.posting_day(m.writeoff_at, v_tz, v_utc_days);
    if v_day between p_from and p_to and v_rest > 0 then
      v_lines := '[]'::jsonb;
      v_n := greatest(jsonb_array_length(coalesce(m.vat_totals, '[]'::jsonb)), 1);
      v_gross := coalesce((select sum((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint)
                             from jsonb_array_elements(coalesce(m.vat_totals, '[]'::jsonb)) e), 0);
      v_left := v_rest;
      v_k := 0;
      for t in
        select ((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint) as gross,
               (e ->> 'vat_cents')::bigint as vat,
               nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                                coalesce(e ->> 'category', 'S'), v_day), '') as grp
          from jsonb_array_elements(coalesce(m.vat_totals, '[]'::jsonb)) with ordinality x(e, n)
         order by n
      loop
        v_k := v_k + 1;
        v_part := case when v_k = v_n or v_gross = 0 then v_left else (v_rest * t.gross) / v_gross end;
        v_left := v_left - v_part;
        v_tax := case when t.gross = 0 then 0 else (v_part * t.vat) / t.gross end;
        -- A deferred invoice's unpaid tax never left vat_pending (0526).
        v_lines := v_lines
          || public.posting_line(p_issuer_site_id, 'write_off', null, v_day, v_part - v_tax, true)
          || case when v_deferred ? m.id::text
                  then public.posting_line(p_issuer_site_id, 'vat_pending', null, v_day, v_tax, true)
                  else public.posting_line(p_issuer_site_id, 'vat_output', t.grp, v_day, v_tax, true) end;
      end loop;
      if v_k = 0 then
        v_lines := public.posting_line(p_issuer_site_id, 'write_off', null, v_day, v_rest, true);
      end if;
      v_lines := v_lines || public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_rest, false);
      v_postings := array_append(v_postings, public.posting_entry('other', 'write_off', v_day, m.id, m.number, m.currency, v_lines) -> 0);
    end if;
  end loop;

  -- ── a provider's fee and payout through its clearing account (0698) ──
  if v_default then
    v_postings := v_postings || array(select x.e from jsonb_array_elements(
      public.provider_settlement_postings(p_workspace_id, p_issuer_site_id, p_from, p_to, v_country, v_tz, v_space))
      with ordinality x(e, n) order by x.n);
  end if;

  -- ── the output tax released on its tax points (0521) ──────────────────
  -- An entry of a further payment carries the number of that payment, counted as recorded, like the refunds above: a
  -- payment recorded later with an earlier day leaves the others their numbers. Several payments of one day are one
  -- entry with the lowest number; tax that comes due without a payment follows the payments before it.
  for rel in
    with due as (
    select (e ->> 'id')::uuid as id, (e ->> 'on')::date as d, inv.number, inv.currency,
           nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                            coalesce(e ->> 'category', 'S'), (e ->> 'on')::date), '') as grp,
           sum((e ->> 'vat')::bigint)::bigint as vat
      from jsonb_array_elements(v_points) e
      join public.invoices inv on inv.id = (e ->> 'id')::uuid
     where v_deferred ? (e ->> 'id')
       and (e ->> 'on')::date between p_from and p_to
     group by 1, 2, 3, 4, 5
    having sum((e ->> 'vat')::bigint) <> 0
    )
    select due.id, due.d, due.number, due.currency, due.grp, due.vat,
           coalesce(min(n.part) filter (where n.day = due.d),
                    1 + coalesce(max(n.part) filter (where n.day < due.d), 0)) as part
      from due left join public.invoice_payment_numbers(p_workspace_id, v_deferred) n on n.invoice_id = due.id
     group by 1, 2, 3, 4, 5, 6
     order by 2, 3, 5
  loop
    v_new := public.posting_entry('other', 'vat_release', rel.d, rel.id, rel.number, rel.currency,
      public.posting_line(p_issuer_site_id, 'vat_pending', null, rel.d, rel.vat, true)
      || public.posting_line(p_issuer_site_id, 'vat_output', rel.grp, rel.d, rel.vat, false)) -> 0;
    if rel.part > 1 then v_new := v_new || jsonb_build_object('part', rel.part); end if;
    v_postings := array_append(v_postings, v_new);
  end loop;

  -- ── purchases and the money paid on them (0519, 0524) ─────────────────
  -- A purchase document names no issuer: the workspace's default issuer
  -- books it. A supplier's bill is owed to `suppliers`; a member's receipt
  -- is credited to the member's account (`customers`), which an invoice
  -- later nets or a reimbursement pays.
  -- A bill or credit note without a date is booked on the day it was approved.
  -- The deductible tax of a bought service that comes due with the money
  -- (`purchase_tax_lines`) waits on `vat_pending` until the bill is settled.
  if v_default then
    select coalesce(jsonb_object_agg(tl.line_id, true) filter (where tl.waits and tl.reason is null), '{}'::jsonb),
           coalesce(jsonb_object_agg(tl.purchase_id, true) filter (where tl.reason in ('no_rate', 'no_share', 'tax_not_rate')), '{}'::jsonb)
      into v_waiting, v_out from public.purchase_tax_lines(p_workspace_id) tl;
    for d in
      select pd.*, public.purchase_day(pd, v_tz) as day from public.purchase_documents pd
       where pd.workspace_id = p_workspace_id and pd.state = 'approved'
         and (pd.kind = 'member_receipt'
              or (pd.kind in ('bill', 'credit_note')
                  and exists (select 1 from public.purchase_obligations o
                               where o.purchase_id = pd.id and o.creditor_kind = 'supplier'))
              -- a credit note is not owed: it is set against its bill
              or (pd.kind = 'credit_note'
                  and exists (select 1 from public.purchase_settlement_allocations a
                               where a.credit_document_id = pd.id)))
         and public.purchase_day(pd, v_tz) between p_from and p_to
       order by public.purchase_day(pd, v_tz), pd.original_reference
    loop
      v_day := d.day;
      v_sign := case when d.kind = 'credit_note' then -1 else 1 end;
      v_lines := '[]'::jsonb;
      v_gross := 0;
      -- A taxed line whose deductible share is not qualified yet is never
      -- guessed: the bill waits, named. So does a supplier's bill whose tax
      -- has no rate or does not follow from it, which the return leaves out.
      v_unqualified := v_out ? d.id::text or exists (select 1 from public.purchase_lines q
                                where q.purchase_id = d.id and coalesce(q.tax_cents, 0) <> 0
                                  and q.recoverable_tax_cents is null);
      if v_unqualified then
        v_blockers := v_blockers || jsonb_build_object('unclassifiedTax:' || d.original_reference,
          jsonb_build_object('block', 'unclassifiedTax', 'subject', d.original_reference));
        continue;
      end if;
      for pl in select * from public.purchase_lines where purchase_id = d.id order by line_no loop
        v_tax := coalesce(pl.tax_cents, 0);
        v_rec := coalesce(pl.recoverable_tax_cents, 0);
        v_net := coalesce(pl.net_cents, pl.gross_cents - v_tax);
        v_gross := v_gross + pl.gross_cents;
        v_grp := case when pl.tax_rate_percent is null then null
                      else nullif(public.posting_rate_group(v_country, pl.tax_rate_percent, 'S', v_day), '') end;
        -- What the line is for decides its debit (0587): equipment, stock,
        -- a prepayment or a deposit is not an operating cost; an unmapped
        -- role blocks, named, instead of falling back to `expenses`. Goods
        -- for resale are a purchase of goods where the book maps that kind.
        v_lines := v_lines || public.posting_line(p_issuer_site_id,
          case pl.recognition_kind
            when 'asset' then 'fixed_assets'
            when 'stock' then public.posting_goods_role(p_issuer_site_id, 'purchases_goods', 'stock', null, v_day)
            when 'prepayment' then 'prepayments'
            when 'deposit' then 'deposits'
            else 'expenses' end, null, v_day,
                                                  v_sign * (v_net + v_tax - v_rec), true);
        if v_rec <> 0 and v_waiting ? pl.id::text then
          v_lines := v_lines || public.posting_line(p_issuer_site_id, 'vat_pending', null, v_day, v_sign * v_rec, true);
        elsif v_rec <> 0 then
          v_lines := v_lines || public.posting_line(p_issuer_site_id, 'vat_input', v_grp, v_day, v_sign * v_rec, true);
        end if;
      end loop;
      v_lines := v_lines || public.posting_line(p_issuer_site_id,
        case when d.kind = 'member_receipt' then 'customers' else 'suppliers' end,
        null, v_day, v_sign * v_gross, false);
      v_postings := array_append(v_postings, public.posting_entry('purchases',
        case when d.kind = 'member_receipt' then 'member_receipt'
             when v_sign < 0 then 'supplier_credit_note' else 'supplier_bill' end,
        v_day, d.id, d.original_reference, d.currency, v_lines) -> 0);
    end loop;

    for pay in
      select a.amount_cents::bigint as amount, pd.id, pd.original_reference, pd.currency,
             coalesce(p.reported_paid_on, public.posting_day(a.created_datetime, v_tz, v_utc_days)) as paid_on,
             o.creditor_kind, a.payment_id
        from public.purchase_settlement_allocations a
        join public.purchase_obligations o on o.id = a.obligation_id
        join public.purchase_documents pd on pd.id = o.purchase_id
        left join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
       where a.workspace_id = p_workspace_id and a.kind = 'payment'
         and pd.state = 'approved' and pd.kind in ('bill', 'credit_note', 'member_receipt')
         and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)
       order by 5, a.created_datetime, a.id
    loop
      if pay.paid_on between p_from and p_to then
        v_postings := array_append(v_postings, (public.posting_entry('bank',
          case when pay.creditor_kind = 'member' then 'reimbursement' else 'supplier_payment' end,
          pay.paid_on, pay.id, pay.original_reference, pay.currency,
          public.posting_line(p_issuer_site_id,
            case when pay.creditor_kind = 'member' then 'customers' else 'suppliers' end,
            null, pay.paid_on, pay.amount, true)
          || public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, false)) -> 0)
          || public.bank_line_out_facts(p_workspace_id, pay.payment_id));
      end if;
    end loop;

    -- ── the tax of bought services released as the bill is settled ──────
    -- One entry per settlement day and rate group, in the currency of the
    -- business, with the number of the settlement it follows.
    for rel in
      select r.purchase_id as id, r.tax_point as d, pd.original_reference as number, r.part,
             nullif(public.posting_rate_group(v_country, r.percent, 'S', r.tax_point), '') as grp,
             sum(r.deductible_cents)::bigint as vat
        from public.purchase_tax_points(p_workspace_id) r
        join public.purchase_documents pd on pd.id = r.purchase_id
       where r.released and r.tax_point between p_from and p_to
       group by 1, 2, 3, 4, 5
      having sum(r.deductible_cents) <> 0
       order by 2, 3, 1, 5
    loop
      v_new := public.posting_entry('other', 'vat_release', rel.d, rel.id, rel.number, v_space,
        public.posting_line(p_issuer_site_id, 'vat_input', rel.grp, rel.d, rel.vat, true)
        || public.posting_line(p_issuer_site_id, 'vat_pending', null, rel.d, rel.vat, false)) -> 0;
      if rel.part > 1 then v_new := v_new || jsonb_build_object('part', rel.part); end if;
      v_postings := array_append(v_postings, v_new);
    end loop;
  end if;

  -- ── the acquisition tax of a service bought abroad (0622) ────────────
  -- Dr vat_input (deductible) and Dr expenses (the rest) / Cr vat_output
  -- (the tax owed), on the expense's tax point (#3152).
  if v_default then
    for t in
      select a.expense_id, a.tax_point, a.percent,
             (sum(a.gross_cents - a.net_cents) filter (where a.category = 'acquisition'))::bigint as owed,
             coalesce(sum(a.gross_cents - a.net_cents) filter (where a.category in ('S', 'asset')), 0)::bigint as deductible
        from public.vat_input_amounts(p_workspace_id, p_from, p_to) a
       group by a.expense_id, a.tax_point, a.percent
      having count(*) filter (where a.category = 'acquisition') > 0
       order by a.tax_point, a.expense_id
    loop
      v_grp := public.posting_rate_group(v_country, t.percent, 'S', t.tax_point);
      v_postings := array_append(v_postings, public.posting_entry('purchases', 'acquisition_tax', t.tax_point,
        t.expense_id, left(t.expense_id::text, 8),
        (select ws.currency_code from public.workspaces ws where ws.id = p_workspace_id),
        public.posting_line(p_issuer_site_id, 'vat_input', v_grp, t.tax_point, t.deductible, true)
        || public.posting_line(p_issuer_site_id, 'expenses', null, t.tax_point, t.owed - t.deductible, true)
        || public.posting_line(p_issuer_site_id, 'vat_output', v_grp, t.tax_point, t.owed, false)) -> 0);
    end loop;
  end if;

  -- ── what no issuer answers for: taken out, counted and named ──────────
  if not isempty(v_unissued) then
    select coalesce(array_agg(e.p order by e.n) filter (where not e.left_out), '{}'),
           count(distinct e.p ->> 'document_id') filter (where e.left_out),
           (array_agg(coalesce(nullif(e.p ->> 'document_number', ''), e.p ->> 'document_id')
                      order by e.p ->> 'date', e.n) filter (where e.left_out))[1]
      into v_postings, v_n, v_grp
      from (select x.p, x.n,
                   (x.p ->> 'date')::date <@ v_unissued
                   and not exists (select 1 from public.invoices inv
                                    where inv.id = (x.p ->> 'document_id')::uuid
                                      and inv.site_id = p_issuer_site_id) as left_out
              from unnest(v_postings) with ordinality x(p, n)) e;
    if v_n > 0 then
      v_blockers := v_blockers || jsonb_build_object('documents_without_issuer',
        jsonb_build_object('block', 'documents_without_issuer', 'subject', v_grp, 'count', v_n));
    end if;
  end if;

  -- ── a purchase in another currency, at its recorded rate ──────────────
  -- A purchase document in another currency than the space's is booked,
  -- with its payments, in the space's currency at the rate recorded with it
  -- (`posting_at_rate`); each line keeps its original amount and the entry
  -- names its original currency and rate. Without a recorded rate the
  -- entry blocks, named `reference (currency)`. An invoice is issued in the
  -- space's currency and passes as it is.
  v_converted := '{}';
  for v_entry in select x.p from unnest(v_postings) with ordinality x(p, n) order by x.n loop
    if v_entry.p ->> 'currency' = v_space
       or v_entry.p ->> 'kind' not in ('supplier_bill', 'supplier_credit_note', 'member_receipt',
                                 'supplier_payment', 'reimbursement') then
      v_converted := array_append(v_converted, v_entry.p);
      continue;
    end if;
    select * into v_fx from public.document_exchange_rates x
     where x.workspace_id = p_workspace_id and x.document_kind = 'purchase'
       and x.document_id = (v_entry.p ->> 'document_id')::uuid
       and x.currency = v_entry.p ->> 'currency' and x.functional_currency = v_space;
    if v_fx.id is null then
      v_grp := coalesce(nullif(v_entry.p ->> 'document_number', ''), v_entry.p ->> 'document_id')
               || ' (' || (v_entry.p ->> 'currency') || ')';
      v_blockers := v_blockers || jsonb_build_object('missingRate:' || v_grp,
        jsonb_build_object('block', 'missingRate', 'subject', v_grp));
      continue;
    end if;
    v_converted := array_append(v_converted,
      public.posting_at_rate(v_entry.p, v_space, v_fx.rate, v_fx.rate_date, v_fx.source));
  end loop;
  v_postings := v_converted;

  -- ── what blocks, each named once ──────────────────────────────────────
  select v_blockers || coalesce(jsonb_object_agg(b ->> 'block' || ':' || (b ->> 'subject'), b), '{}'::jsonb)
    into v_blockers
    from unnest(v_postings) p, jsonb_array_elements(p -> 'lines') l,
         lateral (select l -> 'blocked' as b) q
   where l ? 'blocked';

  return jsonb_build_object(
    'period', jsonb_build_object('from', p_from, 'to', p_to),
    'postings', coalesce((
      select jsonb_agg(jsonb_set(p, '{lines}', coalesce((
               select jsonb_agg(l order by n) from jsonb_array_elements(p -> 'lines') with ordinality z(l, n)
                where not l ? 'blocked'), '[]'::jsonb))
             order by (p ->> 'date'), array_position(array['sales', 'bank', 'purchases', 'other'], p ->> 'journal'),
                      (p ->> 'document_number'), coalesce((p ->> 'part')::bigint, 1))
        from unnest(v_postings) p), '[]'::jsonb),
    'blockers', coalesce((select jsonb_agg(v order by k) from jsonb_each(v_blockers) e(k, v)), '[]'::jsonb));
end;
$function$;
revoke execute on function public.compute_postings(uuid, uuid, date, date) from public, anon;
grant execute on function public.compute_postings(uuid, uuid, date, date) to authenticated;

-- The account of a role is looked up for every line of the books, so its query is planned once and kept (plpgsql); a
-- function in plain SQL is planned again at each call. The answer is the same.
-- restates 0518
create or replace function public.posting_account(p_issuer_site_id uuid, p_role text, p_qualifier text, p_day date)
returns table (code text, problem text) language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_account uuid;
begin
  select m.account_id into v_account
    from public.book_mappings m
   where m.issuer_site_id = p_issuer_site_id
     and m.effective_from <= p_day
     and (m.role = p_role || ':' || coalesce(nullif(p_qualifier, ''), '-') or m.role = p_role)
   order by (m.role = p_role) asc, m.effective_from desc
   limit 1;
  return query
    select a.code,
           case when v_account is null then 'unmappedRole'
                when a.id is null or a.issuer_site_id <> p_issuer_site_id or not a.is_posting
                     or a.account_type <> public.book_role_account_type(p_role) then 'badAccount'
           end
      from (select 1) one
      left join public.book_accounts a on a.id = v_account;
end;
$function$;
revoke execute on function public.posting_account(uuid, text, text, date) from public, anon, authenticated;

-- The kind of account a role takes is asked for with every line as well. The answer is the same.
-- restates 1298
create or replace function public.book_role_account_type(p_role text)
returns text language plpgsql immutable set search_path to 'public' as $function$
begin
  if p_role !~ '^[a-z_]+(:[A-Za-z0-9_.-]{1,40})?$' then return null; end if;
  return case split_part(p_role, ':', 1)
      when 'customers' then 'asset'
      when 'bank' then 'asset'
      when 'vat_input' then 'asset'
      when 'clearing' then 'asset'
      when 'fixed_assets' then 'asset'
      when 'stock' then 'asset'
      when 'prepayments' then 'asset'
      when 'deposits' then 'asset'
      when 'suppliers' then 'liability'
      when 'vat_output' then 'liability'
      when 'vat_pending' then 'liability'
      when 'revenue' then 'income'
      when 'revenue_goods' then 'income'
      when 'expenses' then 'expense'
      when 'purchases_goods' then 'expense'
      when 'write_off' then 'expense'
      when 'cash_discount' then 'expense'
      when 'fees' then 'expense'
    end;
end;
$function$;
revoke execute on function public.book_role_account_type(text) from public, anon;
grant execute on function public.book_role_account_type(text) to authenticated;

-- The check of a period reads the books of the period in one go.
-- restates 1307
CREATE OR REPLACE FUNCTION public.period_check_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_tz text, p_utc_days datemultirange)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_books jsonb := public.compute_postings(p_workspace_id, p_issuer_site_id, p_from, p_to);
  v_closed jsonb;
  v_unassigned boolean := public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
begin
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
    select x.* from jsonb_to_recordset(v_books -> 'postings') x(kind text, document_id uuid, lines jsonb)
  ), blockers as materialized (
    select distinct x.block, x.subject from jsonb_to_recordset(v_books -> 'blockers') x(block text, subject text)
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
$function$;
revoke execute on function public.period_check_postings(uuid, uuid, date, date, text, datemultirange) from public, anon, authenticated;

-- ── what a bill may still change ────────────────────────────────────────────
-- The lines of a submitted purchase are frozen. Only qualify_purchase_tax_v1 names the document it states the tax of,
-- and then nothing but the tax of an approved line and whether it is a service may differ.
-- restates 0461
create or replace function public.purchase_lines_guard()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
declare
  v_state text;
  v_open text[] := public.system_column_names() || array['net_cents', 'tax_cents', 'tax_rate_percent',
    'recoverable_tax_cents', 'nonrecoverable_tax_cents', 'is_service'];
begin
  select d.state into v_state from public.purchase_documents d
   where d.id = coalesce(new.purchase_id, old.purchase_id);
  -- No parent left: the document is being deleted with its workspace.
  if v_state is not null and v_state <> 'draft' then
    if tg_op = 'UPDATE' and v_state = 'approved'
       and coalesce(current_setting('deskilo.purchase_tax', true), '') = old.purchase_id::text
       and to_jsonb(old) - v_open = to_jsonb(new) - v_open then
      return new;
    end if;
    perform public.refuse('DKD01', jsonb_build_object('state', v_state), 'the lines of a submitted purchase are frozen');
  end if;
  return coalesce(new, old);
end;
$function$;

revoke execute on function public.purchase_lines_guard() from public, anon;

-- A decided purchase is frozen. The one thing an approved one may still receive is the date it never had, from
-- qualify_purchase_tax_v1.
-- restates 0468
create or replace function public.purchase_documents_guard()
returns trigger language plpgsql as $function$
declare
  o jsonb := to_jsonb(old) - public.system_column_names();
  n jsonb := to_jsonb(new) - public.system_column_names();
  v_open text[] := array['state', 'approved_event_id', 'recipient_snapshot',
                         'supplier_snapshot', 'legacy_decided_at',
                         'decided_by_member_id', 'decided_at', 'decision_reason'];
begin
  if old.state in ('approved', 'rejected', 'cancelled') then
    if o is distinct from n
       and not (old.state = 'approved' and old.original_date is null
                and coalesce(current_setting('deskilo.purchase_tax', true), '') = old.id::text
                and o - 'original_date' = n - 'original_date') then
      raise exception 'a decided purchase is frozen, correct it with a linked reversal'
        using errcode = 'DKD01', detail = jsonb_build_object('state', old.state)::text;
    end if;
    return new;
  end if;
  if old.state = 'pending' then
    if (o - v_open) is distinct from (n - v_open) then
      raise exception 'a purchase awaiting approval cannot be edited'
        using errcode = 'DKD01', detail = jsonb_build_object('state', old.state)::text;
    end if;
    if new.state = 'draft' then
      raise exception 'a submitted purchase does not go back to draft'
        using errcode = 'DKD01', detail = jsonb_build_object('state', old.state)::text;
    end if;
  end if;
  return new;
end;
$function$;

revoke execute on function public.purchase_documents_guard() from public, anon;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text
language sql as $$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) = 1
              then replace(p_def, p_old, p_new) end;
$$;

do $patch$
declare
  v_new text;
begin
  -- a supplier's bill is sent with its date, and its tax follows from its rates to the cent
  v_new := pg_temp.anchor_replace(pg_get_functiondef('public.submit_purchase_v1(uuid, uuid, integer, uuid)'::regprocedure),
    $a$    select count(*), coalesce(sum(gross_cents), 0) into v_lines, v_gross
      from public.purchase_lines where purchase_id = v_doc.id;$a$,
    $b$    if v_doc.original_date is null then
      perform public.refuse('DKG11', '{"field": "original_date", "reason": "missing"}'::jsonb, 'a bill needs its date');
    end if;
    perform public.purchase_check_rates(v_doc.id);
    select count(*), coalesce(sum(gross_cents), 0) into v_lines, v_gross
      from public.purchase_lines where purchase_id = v_doc.id;$b$);
  if v_new is null then
    raise exception 'submit_purchase_v1 is not the function this patch was written for' using errcode = 'P0001';
  end if;
  execute v_new;

  -- a line of a draft says whether it is a bought service
  v_new := pg_temp.anchor_replace(pg_get_functiondef('public.purchase_write_lines(uuid, uuid, jsonb)'::regprocedure),
    $a$    v_kind := coalesce(nullif(e ->> 'recognition_kind', ''), 'unresolved');$a$,
    $b$    v_kind := coalesce(nullif(e ->> 'recognition_kind', ''), 'unresolved');
    if coalesce((e ->> 'is_service')::boolean, false) and v_kind <> 'operating' then
      perform public.refuse('DKG11', jsonb_build_object('field', format('lines[%s].is_service', n - 1), 'reason', 'not_operating'),
        'a bought service is a day-to-day cost');
    end if;$b$);
  v_new := pg_temp.anchor_replace(v_new, $a$cost_site_id, resource_kind, resource_id, service_id)$a$,
    $b$cost_site_id, resource_kind, resource_id, service_id, is_service)$b$);
  v_new := pg_temp.anchor_replace(v_new, $a$v_kind, v_site, v_rkind, v_rid, v_item);$a$,
    $b$v_kind, v_site, v_rkind, v_rid, v_item, coalesce((e ->> 'is_service')::boolean, false));$b$);
  if v_new is null then
    raise exception 'purchase_write_lines is not the function this patch was written for' using errcode = 'P0001';
  end if;
  execute v_new;

  -- the document the business writes for a trainer's fees is dated the day it is written
  v_new := pg_temp.anchor_replace((select pg_get_functiondef(p.oid) from pg_proc p
                                    where p.pronamespace = 'public'::regnamespace and p.proname = 'session_fee_document_make'),
    $a$'received_on', public.workspace_today(t.workspace_id), $a$,
    $b$'original_date', public.workspace_today(t.workspace_id), 'received_on', public.workspace_today(t.workspace_id), $b$);
  if v_new is null then
    raise exception 'session_fee_document_make is not the function this patch was written for' using errcode = 'P0001';
  end if;
  execute v_new;

end
$patch$;

-- The books of an export take a purchase by the day the ledger books it (`booked_on`), so both name the same documents.
-- restates 0641: 6 of 231 lines change
CREATE OR REPLACE FUNCTION public.accounting_source_snapshot_v1(p_workspace_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  -- a technical bound on one response, not a business value: the producer
  -- refuses beyond it so no consumer can mistake a cut set for a whole one.
  c_max_rows constant int := 20000;
  v_out jsonb;
begin
  if auth.uid() is null
     or p_workspace_id is null
     or not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'accounting_source_snapshot_v1: not allowed'
      using errcode = 'DKN01';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then
    raise exception 'accounting_source_snapshot_v1: the period must be at most one year'
      using errcode = 'DKN02', detail = 'period';
  end if;

  -- ONE statement: every CTE below reads the same snapshot.
  with ws as (
    select w.id, coalesce(nullif(w.timezone, ''), 'UTC') as tz
      from public.workspaces w
     where w.id = p_workspace_id
  ), inv as (
    select i.* from public.invoices i, ws
     where i.workspace_id = ws.id
       and (i.issued_at at time zone ws.tz)::date between p_from and p_to
  ), mat as (
    -- 9999: the matches of the in-scope invoices AND of the settlements
    -- that regroup them (the export allocates a settlement's payment to
    -- its sources, #831), so no export reads them a second time.
    select m.* from public.invoice_matches m
     where m.workspace_id = p_workspace_id
       and (m.invoice_id in (select id from inv)
            or m.invoice_id in (select settled_by_invoice_id from inv
                                 where settled_by_invoice_id is not null))
  ), rec as materialized (
    -- the receipts of a match, where the match alone does not tell them
    select x.payer_id, x.receipts from public.invoice_receipt_lists(p_workspace_id) x
  ), ins as (
    -- 9999: the instalments of the in-scope invoices (#2355), from which
    -- an export dates each invoice's tax points.
    select p.id, p.invoice_id, p.amount_cents, p.matched_at
      from public.invoice_match_payments p
     where p.workspace_id = p_workspace_id
       and (p.invoice_id in (select id from inv)
            or p.invoice_id in (select settled_by_invoice_id from inv
                                 where settled_by_invoice_id is not null))
  ), ref as (
    -- the parts in which the in-scope credit notes were paid back, each with its day, its way and when it was recorded:
    -- the export numbers them in that order
    select r.id, r.invoice_id, r.amount_cents, r.paid_at, r.way, r.created_datetime
      from public.credit_note_refunds r
     where r.workspace_id = p_workspace_id and r.status = 'confirmed'
       and r.invoice_id in (select id from inv)
  ), led as (
    select l.* from public.ledger_entries l, ws
     where l.workspace_id = ws.id
       and coalesce(l.occurred_on, (l.created_at at time zone ws.tz)::date)
           between p_from and p_to
  ), rep as (
    select r.* from public.expense_repartitions r, ws
     where r.workspace_id = ws.id
       and (coalesce(r.applied_at, r.created_at) at time zone ws.tz)::date
           between p_from and p_to
  ), pur as (
    -- #2573/#2587: the approved purchase documents of the period, by the
    -- date the document bears (the only date it knows), in the same
    -- snapshot as the sales side.
    select d.*, public.purchase_day(d, ws.tz) as booked_on from ws, public.purchase_documents d
     where d.workspace_id = p_workspace_id and d.state = 'approved'
       and public.purchase_day(d, ws.tz) between p_from and p_to
  ), pln as (
    select l.* from public.purchase_lines l
     where l.workspace_id = p_workspace_id
       and l.purchase_id in (select id from pur)
  ), prof as (
    select e as p
      from jsonb_array_elements(public.book_profiles(p_workspace_id)) e
  ), rev_settings as (
    -- #2564: the registry's meaning and bounds, and the versions in force
    -- for this workspace (the platform's and its own), as setting_value()
    -- resolves them. Data only: no id, no validity instant, no note.
    select md5(coalesce(string_agg(x.line, '|' order by x.ord, x.line), '')) as token
      from (
        select 0 as ord,
               jsonb_build_object('key', d.key, 'type', d.type,
                 'default', d.default_value, 'min', d.min_value, 'max', d.max_value,
                 'unit', d.unit, 'floor', d.floor_value, 'choices', d.choices,
                 'scopes', to_jsonb(d.scopes))::text as line
          from public.setting_definitions d
        union all
        select 1,
               jsonb_build_object('scope', s.scope, 'workspace_id', s.workspace_id,
                 'key', s.key, 'value', s.value)::text
          from public.setting_values s
         where s.valid_to is null
           and (s.scope = 'platform' or s.workspace_id = p_workspace_id)
      ) x
  ), rev_tax as (
    -- #2564: the version of the whole reference dataset (see the header).
    select md5(coalesce(string_agg(
             jsonb_build_object('domain', t.domain, 'country', t.country, 'key', t.key,
               'valid_from', t.valid_from, 'valid_to', t.valid_to, 'value', t.value,
               'source', t.source, 'confirmed', t.confirmed)::text,
             '|' order by t.domain, t.country, t.key, t.valid_from), '')) as token
      from public.tax_reference t
  ), rev_prof as (
    -- #2564: the delivered profile rows, id aside, in their delivered order.
    select md5(coalesce(string_agg((p - 'id')::text, '|'
             order by p->>'issuer_site_id', p->>'effective_from', (p->>'revision')::int), '')) as token
      from prof
  ), rev_cal as (
    -- #2564: the workspace calendar an export cuts and counts on, as
    -- stored: a rule the workspace never stated is null here, and the
    -- server default that then applies belongs to the schema version, not
    -- to the workspace's data.
    select md5(jsonb_build_object(
             'timezone', ws.tz,
             'country', w.country_code,
             'open_weekdays', w.booking_rules -> 'open_weekdays',
             'work_start_minutes', w.booking_rules -> 'work_start_minutes',
             'work_end_minutes', w.booking_rules -> 'work_end_minutes',
             'closures', coalesce((select jsonb_agg(jsonb_build_object('day', c.day, 'reason', c.reason)
                                                   order by c.day)
                                     from public.closure_days c
                                    where c.workspace_id = w.id), '[]'::jsonb))::text) as token
      from public.workspaces w, ws
     where w.id = ws.id
  ), n as (
    select (select count(*) from inv) as inv_n,
           (select count(*) from mat) + (select count(*) from ins) + (select count(*) from ref) as mat_n,
           (select count(*) from led) as led_n,
           (select count(*) from rep) as rep_n,
           (select count(*) from pur) + (select count(*) from pln) as pur_n
  )
  select jsonb_build_object(
      'version', 1,
      'status', case when n.inv_n + n.mat_n + n.led_n + n.rep_n + n.pur_n > c_max_rows
                     then 'refused' else 'ok' end,
      'workspace_id', p_workspace_id,
      'from', p_from,
      'to', p_to,
      'timezone', ws.tz,
      'principal', auth.uid(),
      'cutoff', pg_current_snapshot()::text,
      'revisions', jsonb_build_object(
        'settings', rev_settings.token,
        'tax_reference', rev_tax.token,
        'book_profile', rev_prof.token,
        'calendar', rev_cal.token),
      'at', transaction_timestamp()
    ) || case
      when n.inv_n + n.mat_n + n.led_n + n.rep_n + n.pur_n > c_max_rows then
        jsonb_build_object(
          'reason', 'over_budget',
          'action', 'narrow_period',
          'rows', n.inv_n + n.mat_n + n.led_n + n.rep_n + n.pur_n,
          'max_rows', c_max_rows)
      else
        jsonb_build_object(
          'invoices', coalesce((select jsonb_agg(jsonb_build_object(
              'id', i.id, 'workspace_id', i.workspace_id, 'number', i.number,
              'issued_at', i.issued_at, 'total_cents', i.total_cents,
              'currency', i.currency, 'kind', i.kind, 'voided_at', i.voided_at,
              'member_id', i.member_id, 'issuer_member_id', i.issuer_member_id)
              order by i.id) from inv i), '[]'::jsonb),
          -- 0641: a match row gains its invoice's reconciled bank line facts
          -- (value_date, bank_reference) under 0635's rule; '{}' otherwise,
          -- and `|| '{}'` leaves the row byte for byte what it was.
          'matches', coalesce((select jsonb_agg(to_jsonb(m) || jsonb_strip_nulls(jsonb_build_object(
                                                     'kept_credit_cents', nullif(public.invoice_paid_from_kept_credit_cents(m.invoice_id), 0),
                                                     'receipts', (select rec.receipts from rec where rec.payer_id = m.invoice_id)))
                                                || public.bank_line_facts(p_workspace_id, m.invoice_id)
                                                order by m.id) from mat m), '[]'::jsonb),
          'instalments', coalesce((select jsonb_agg(to_jsonb(p) order by p.id) from ins p), '[]'::jsonb),
          'credit_note_refunds', coalesce((select jsonb_agg(to_jsonb(r) order by r.paid_at, r.id) from ref r), '[]'::jsonb),
          'ledger', coalesce((select jsonb_agg(to_jsonb(l) order by l.id) from led l), '[]'::jsonb),
          'repartitions', coalesce((select jsonb_agg(to_jsonb(r) order by r.id) from rep r), '[]'::jsonb),
          'book_profiles', coalesce((select jsonb_agg(p order by p->>'issuer_site_id', p->>'effective_from') from prof), '[]'::jsonb),
          'purchases', coalesce((select jsonb_agg(jsonb_build_object(
              'id', d.id, 'kind', d.kind, 'supplier_id', d.supplier_id,
              'original_reference', d.original_reference,
              'original_date', d.original_date, 'received_on', d.received_on, 'booked_on', d.booked_on,
              'due_on', d.due_on, 'currency', d.currency, 'category', d.category,
              'payer_kind', d.payer_kind, 'payer_member_id', d.payer_member_id,
              'original_document_id', d.original_document_id,
              'lines', coalesce((select jsonb_agg(jsonb_build_object(
                  'id', l.id, 'line_no', l.line_no, 'description', l.description,
                  'net_cents', l.net_cents, 'tax_cents', l.tax_cents,
                  'gross_cents', l.gross_cents, 'tax_rate_percent', l.tax_rate_percent,
                  'recoverable_tax_cents', l.recoverable_tax_cents,
                  'nonrecoverable_tax_cents', l.nonrecoverable_tax_cents,
                  'recognition_kind', l.recognition_kind)
                  order by l.line_no) from pln l where l.purchase_id = d.id), '[]'::jsonb))
              order by d.id) from pur d), '[]'::jsonb),
          'totals', jsonb_build_object(
            'invoices', jsonb_build_object('count', n.inv_n,
              'total_cents', (select coalesce(sum(total_cents), 0) from inv)),
            'matches', jsonb_build_object('count', (select count(*) from mat),
              'paid_cents', (select coalesce(sum(paid_cents), 0) from mat)),
            'instalments', jsonb_build_object('count', (select count(*) from ins),
              'amount_cents', (select coalesce(sum(amount_cents), 0) from ins)),
            'ledger', jsonb_build_object('count', n.led_n,
              'sum_cents', (select coalesce(sum(amount_cents), 0) from led),
              'credit_cents', (select coalesce(sum(amount_cents) filter (where kind = 'credit'), 0) from led),
              'charge_cents', (select coalesce(sum(amount_cents) filter (where kind = 'charge'), 0) from led)),
            'repartitions', jsonb_build_object('count', n.rep_n,
              'amount_cents', (select coalesce(sum(amount_cents), 0) from rep)),
            'purchases', jsonb_build_object('count', (select count(*) from pur),
              'line_count', (select count(*) from pln),
              'gross_cents', (select coalesce(sum(gross_cents), 0) from pln)),
            'book_profiles', jsonb_build_object(
              'count', (select count(*) from prof),
              'revision_sum', (select coalesce(sum((p->>'revision')::bigint), 0) from prof))))
    end
    into v_out
    from ws, n, rev_settings, rev_tax, rev_prof, rev_cal;

  if v_out is null then
    raise exception 'accounting_source_snapshot_v1: unknown workspace'
      using errcode = 'DKN01';
  end if;
  return v_out;
end;
$function$;
revoke execute on function public.accounting_source_snapshot_v1(uuid, date, date) from public, anon;
grant execute on function public.accounting_source_snapshot_v1(uuid, date, date) to authenticated;

-- A credit note is held to the same rule of the rates when it is set against its bill.
-- restates 0470: 19 of 101 lines change
CREATE OR REPLACE FUNCTION public.apply_supplier_credit_note_v1(p_workspace_id uuid, p_credit_id uuid, p_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  d public.purchase_documents;
  b public.purchase_documents;
  o public.purchase_obligations;
  v_amount bigint;
  v_paid bigint;
  v_alloc uuid;
  v_result jsonb;
  v_rule text;
begin
  if auth.uid() is null then perform public.refuse('DKN01', null, 'not signed in'); end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then perform public.refuse('DKN01', null, 'not an active member'); end if;
  if not public.feature_effective(p_workspace_id, 'purchases') then
    perform public.refuse('DKN01', null, 'purchases are switched off in this space');
  end if;
  if not public.has_permission(p_workspace_id, 'approveExpenses') then
    perform public.refuse('DKN01', null, 'you may not decide purchases');
  end if;
  v_digest := md5(v_me::text || p_credit_id::text || coalesce(p_revision, 0)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'apply_credit', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into d from public.purchase_documents
   where id = p_credit_id and workspace_id = p_workspace_id for update;
  if d.id is null then perform public.refuse('DKG11', '{"field": "purchase", "reason": "unknown"}'::jsonb, 'unknown purchase'); end if;
  if d.kind <> 'credit_note' then perform public.refuse('DKG11', '{"field": "kind", "reason": "not_a_credit_note"}'::jsonb, 'only a credit note is applied to a bill'); end if;
  if d.state <> 'draft' then raise exception 'this credit note is already decided' using errcode = 'DKD01'; end if;
  if d.revision <> coalesce(p_revision, 0) then
    raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', d.revision)::text;
  end if;
  if d.submitter_member_id = v_me then
    select coalesce(sum(l.gross_cents), 0)::bigint into v_amount from public.purchase_lines l where l.purchase_id = d.id;
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, v_amount, d.currency);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
        'another person must apply a credit note you captured');
    end if;
  end if;
  if d.original_document_id is null then perform public.refuse('DKG11', '{"field": "original_document_id", "reason": "missing"}'::jsonb, 'name the bill this credit note reverses'); end if;
  if d.supplier_id is null then perform public.refuse('DKG11', '{"field": "supplier_id", "reason": "missing"}'::jsonb, 'a credit note needs its supplier'); end if;

  select * into b from public.purchase_documents
   where id = d.original_document_id and workspace_id = p_workspace_id;
  if b.id is null or b.kind <> 'bill' or b.state <> 'approved' then
    perform public.refuse('DKD01', null, 'the bill must be approved first');
  end if;
  if b.supplier_id is distinct from d.supplier_id then
    perform public.refuse('DKG11', '{"field": "supplier_id", "reason": "not_the_bills"}'::jsonb, 'the credit note and its bill have the same supplier');
  end if;
  if b.currency <> d.currency then perform public.refuse('DKG11', '{"field": "currency", "reason": "not_the_bills"}'::jsonb, 'the credit note is in the currency of its bill'); end if;
  select * into o from public.purchase_obligations
   where purchase_id = b.id and workspace_id = p_workspace_id and creditor_kind = 'supplier'
   for update;
  if o.id is null then perform public.refuse('DKG11', '{"field": "original_document_id", "reason": "no_payable"}'::jsonb, 'the bill has no payable'); end if;
  if o.state <> 'open' then perform public.refuse('DKD01', null, 'this payable is not open'); end if;

  select coalesce(sum(gross_cents), 0) into v_amount
    from public.purchase_lines where purchase_id = d.id;
  if v_amount <= 0 then perform public.refuse('DKG11', '{"field": "lines", "reason": "missing"}'::jsonb, 'a credit note needs an amount'); end if;
  perform public.purchase_check_rates(d.id);
  select coalesce(sum(a.amount_cents), 0) into v_paid
    from public.purchase_settlement_allocations a
   where a.workspace_id = o.workspace_id and a.obligation_id = o.id;
  if v_amount > o.amount_cents - v_paid then
    perform public.refuse('DKG11', '{"field": "lines", "reason": "too_much"}'::jsonb, 'the credit note exceeds what remains of the payable');
  end if;

  update public.purchase_documents
     set state = 'approved', decided_by_member_id = v_me, decided_at = now(),
         submitted_by_member_id = d.submitter_member_id,
         supplier_snapshot = b.supplier_snapshot, recipient_snapshot = b.recipient_snapshot
   where id = d.id;
  insert into public.purchase_settlement_allocations
    (workspace_id, obligation_id, kind, amount_cents, credit_document_id,
     request_id, actor_member_id)
  values (o.workspace_id, o.id, 'credit', v_amount, d.id, p_request_id, v_me)
  returning id into v_alloc;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'credit_applied', v_amount, d.currency, d.id);
  end if;

  select public.purchase_obligation_json(po) into v_result
    from public.purchase_obligations po where po.id = o.id;
  v_result := jsonb_build_object('allocation_id', v_alloc, 'purchase_id', d.id,
                                 'state', 'approved', 'obligation', v_result);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'apply_credit', v_digest, v_result);
end;
$function$;
revoke execute on function public.apply_supplier_credit_note_v1(uuid, uuid, integer, uuid) from public, anon;

-- Whoever reads a purchase reads which lines are bought services, and what the books take from it: the day it is booked,
-- whether the tax of its services waits for the money, what settled it, as recorded, and whether a credit note was set
-- against a bill.
-- restates 0587
CREATE OR REPLACE FUNCTION public.purchase_detail_v1(p_workspace_id uuid, p_purchase_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d public.purchase_documents;
  v_wide boolean;
  v_readable boolean;
  v_me uuid;
begin
  select * into d from public.purchase_documents
   where id = p_purchase_id and workspace_id = p_workspace_id;
  if d.id is not null then
    v_wide := public.has_permission(p_workspace_id, 'viewFinances')
      or public.has_permission(p_workspace_id, 'managePurchases');
    select m.id into v_me from public.members m
     where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
    v_readable := v_wide or v_me = d.submitter_member_id;
  end if;
  if d.id is null or not coalesce(v_readable, false) then
    perform public.refuse('DKG11', '{"field": "purchase", "reason": "unknown"}'::jsonb, 'unknown purchase');
  end if;
  return jsonb_build_object(
    'id', d.id, 'kind', d.kind, 'state', d.state, 'revision', d.revision,
    'category', d.category, 'category_id', d.category_id, 'currency', d.currency,
    'original_reference', d.original_reference, 'original_date', d.original_date,
    'received_on', d.received_on, 'service_from', d.service_from, 'service_to', d.service_to,
    'due_on', d.due_on, 'payer_kind', d.payer_kind, 'payer_member_id', d.payer_member_id,
    'submitter_member_id', d.submitter_member_id, 'approved_event_id', d.approved_event_id,
    'classification_status', d.classification_status,
    'legacy_qualification', d.legacy_qualification,
    'supplier', (select jsonb_build_object('id', s.id, 'supplier_number', s.supplier_number,
                                           'name', s.name)
                   from public.suppliers s where s.id = d.supplier_id),
    'supplier_snapshot', d.supplier_snapshot, 'recipient_snapshot', d.recipient_snapshot,
    'lines', coalesce((select jsonb_agg(jsonb_build_object(
        'line_no', l.line_no, 'description', l.description, 'quantity', l.quantity,
        'unit', l.unit, 'service_id', l.service_id, 'gross_cents', l.gross_cents, 'net_cents', l.net_cents,
        'tax_cents', l.tax_cents, 'tax_rate_percent', l.tax_rate_percent,
        'recoverable_tax_cents', l.recoverable_tax_cents,
        'nonrecoverable_tax_cents', l.nonrecoverable_tax_cents,
        'recognition_kind', l.recognition_kind,
        'cost_site_id', l.cost_site_id, 'resource_kind', l.resource_kind,
        'resource_id', l.resource_id, 'place_name', public.purchase_place_name(l), 'is_service', l.is_service)
        order by l.line_no)
        from public.purchase_lines l where l.purchase_id = d.id), '[]'::jsonb),
    'sources', coalesce((select jsonb_agg(jsonb_build_object(
        'source_kind', s.source_kind, 'source_id', s.source_id, 'role', s.role,
        'original_hash', s.original_hash, 'original_reference', s.original_reference)
        order by s.created_datetime)
        from public.purchase_sources s where s.purchase_id = d.id), '[]'::jsonb),
    -- A member reads only their own claim; a manager all of them.
    'obligations', coalesce((select jsonb_agg(public.purchase_obligation_json(o)
                                              order by o.created_datetime, o.id)
        from public.purchase_obligations o
       where o.purchase_id = d.id
         and (v_wide or o.creditor_member_id = v_me)), '[]'::jsonb),
    'booked_on', public.purchase_day(d, (select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w where w.id = d.workspace_id)),
    'service_tax_waits', d.kind in ('bill', 'credit_note') and exists (
        select 1 from public.workspaces w
          left join public.suppliers s on s.workspace_id = w.id and s.id = d.supplier_id
         cross join lateral public.vat_tax_point_policy(public.purchase_tax_country(d.supplier_snapshot, s.country_code, w.country_code)) p
         where w.id = d.workspace_id and p.standard = 'receipt'),
    'credit_applied', d.kind = 'credit_note' and exists (
        select 1 from public.purchase_settlement_allocations a where a.workspace_id = d.workspace_id and a.credit_document_id = d.id),
    'settlements', coalesce((select jsonb_agg(jsonb_build_object('day', x.day, 'amount_cents', x.amount_cents) order by x.recorded, x.allocation_id)
        from public.purchase_settlements(d.workspace_id, d.id) x where v_wide), '[]'::jsonb));
end;
$function$;
revoke execute on function public.purchase_detail_v1(uuid, uuid) from public, anon;

-- ── the tax stated later ────────────────────────────────────────────────────
-- States the tax of an approved bill or credit note. p_lines names lines by line_no, each with tax_rate_percent,
-- tax_cents and recoverable_tax_cents, and is_service where that changes; a line not named stays as it is.
-- p_original_date gives the document the date it never had. The amounts paid and owed never change. One event keeps the
-- lines and the date before and after. As at the approval, a month closed in the books does not stop it: the bill is
-- booked on its own day, and a return already filed is corrected by the next one.
create or replace function public.qualify_purchase_tax_v1(p_workspace_id uuid, p_request_id uuid, p_purchase_id uuid,
  p_lines jsonb, p_original_date date default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  d public.purchase_documents;
  l public.purchase_lines;
  e record;
  v_field text;
  v_rate numeric;
  v_tax bigint;
  v_rec bigint;
  v_service boolean;
  v_before jsonb;
  v_after jsonb;
  v_seen int[] := '{}';
  v_event uuid;
  v_gross bigint;
  v_rule text;
begin
  v_me := public.command_actor(p_workspace_id, 'approveExpenses', 'purchases',
    'you may not state the tax of a purchase', 'purchases are switched off in this space');
  if p_lines is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) > 200
     or (jsonb_array_length(p_lines) = 0 and p_original_date is null) then
    perform public.refuse('DKG11', '{"field": "lines", "reason": "missing"}'::jsonb, 'state the tax of at least one line');
  end if;
  v_digest := md5(auth.uid()::text || p_purchase_id::text || p_lines::text || coalesce(p_original_date::text, '-'));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'qualify_tax', v_digest);
  if v_done is not null then return v_done; end if;

  select * into d from public.purchase_documents
   where id = p_purchase_id and workspace_id = p_workspace_id for update;
  if d.id is null then
    perform public.refuse('DKG11', '{"field": "purchase", "reason": "unknown"}'::jsonb, 'unknown purchase');
  end if;
  if d.kind not in ('bill', 'credit_note') then
    perform public.refuse('DKG11', '{"field": "purchase", "reason": "not_a_bill"}'::jsonb,
      'only the tax of a supplier bill or credit note is stated here');
  end if;
  if d.state <> 'approved' then
    perform public.refuse('DKD01', jsonb_build_object('state', d.state), 'the tax is stated here once the bill is approved');
  end if;
  -- the gate of the approval: whoever typed or sent the document leaves its tax to a second person while there is one
  if d.submitter_member_id = v_me or d.submitted_by_member_id = v_me then
    select coalesce(sum(x.gross_cents), 0)::bigint into v_gross from public.purchase_lines x where x.purchase_id = d.id;
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, v_gross, d.currency);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
        'another person must state the tax of a purchase you submitted');
    end if;
  end if;
  if p_original_date > public.workspace_today(p_workspace_id) then
    perform public.refuse('DKG11', '{"field": "original_date", "reason": "in_future"}'::jsonb,
      'the date of a document is not after today');
  end if;
  if p_original_date is not null and d.original_date is not null and p_original_date <> d.original_date then
    perform public.refuse('DKG11', '{"field": "original_date", "reason": "already_stated"}'::jsonb,
      'the date on the document does not change');
  end if;

  select jsonb_agg(jsonb_build_object('line_no', x.line_no, 'tax_rate_percent', x.tax_rate_percent, 'net_cents', x.net_cents,
           'tax_cents', x.tax_cents, 'recoverable_tax_cents', x.recoverable_tax_cents, 'is_service', x.is_service) order by x.line_no)
    into v_before from public.purchase_lines x where x.purchase_id = d.id;
  perform set_config('deskilo.purchase_tax', d.id::text, true);
  for e in select x.v, x.n - 1 as i from jsonb_array_elements(p_lines) with ordinality x(v, n) order by x.n loop
    v_field := format('lines[%s]', e.i);
    select * into l from public.purchase_lines
     where purchase_id = d.id and line_no = (e.v ->> 'line_no')::int;
    if l.id is null or l.line_no = any(v_seen) then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.line_no', 'reason',
        case when l.id is null then 'unknown' else 'twice' end), 'name each line of the bill once');
    end if;
    v_seen := v_seen || l.line_no;
    v_rate := (e.v ->> 'tax_rate_percent')::numeric;
    v_tax := (e.v ->> 'tax_cents')::bigint;
    v_rec := (e.v ->> 'recoverable_tax_cents')::bigint;
    v_service := coalesce((e.v ->> 'is_service')::boolean, l.is_service);
    if v_tax is null or v_tax < 0 or v_tax > l.gross_cents then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.tax_cents', 'reason', 'out_of_range'),
        'the tax lies between 0 and the amount of the line');
    end if;
    if v_rate is null or v_rate < 0 or v_rate > 100 or (v_tax > 0 and v_rate = 0) then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.tax_rate_percent', 'reason', 'missing'),
        'a taxed line needs its rate');
    end if;
    if public.purchase_tax_off_rate(l.gross_cents, v_rate, v_tax) then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.tax_cents', 'line_no', l.line_no, 'reason', 'not_the_rate'),
        'the tax of a line does not follow from its rate');
    end if;
    if v_rec is null or v_rec < 0 or v_rec > v_tax then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.recoverable_tax_cents', 'reason', 'out_of_range'),
        'the deductible tax lies between 0 and the tax');
    end if;
    if v_service and l.recognition_kind <> 'operating' then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.is_service', 'reason', 'not_operating'),
        'a bought service is a day-to-day cost');
    end if;
    update public.purchase_lines set tax_rate_percent = v_rate, tax_cents = v_tax, net_cents = gross_cents - v_tax,
        recoverable_tax_cents = v_rec, nonrecoverable_tax_cents = v_tax - v_rec, is_service = v_service
     where id = l.id;
  end loop;
  if d.original_date is null and p_original_date is not null then
    update public.purchase_documents set original_date = p_original_date where id = d.id;
  end if;
  perform set_config('deskilo.purchase_tax', '', true);
  select jsonb_agg(jsonb_build_object('line_no', x.line_no, 'tax_rate_percent', x.tax_rate_percent, 'net_cents', x.net_cents,
           'tax_cents', x.tax_cents, 'recoverable_tax_cents', x.recoverable_tax_cents, 'is_service', x.is_service) order by x.line_no)
    into v_after from public.purchase_lines x where x.purchase_id = d.id;

  v_event := public.record_applied_event(p_workspace_id, 'purchase_tax_qualified', v_me, v_me,
    jsonb_build_object('purchase_id', d.id, 'reference', d.original_reference, 'currency', d.currency,
      'before', jsonb_build_object('original_date', d.original_date, 'lines', v_before),
      'after', jsonb_build_object('original_date', coalesce(d.original_date, p_original_date), 'lines', v_after)));
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'bill_tax_stated', v_gross, d.currency, d.id);
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'qualify_tax', v_digest,
    jsonb_build_object('purchase_id', d.id, 'event_id', v_event,
                       'original_date', coalesce(d.original_date, p_original_date), 'lines', v_after));
end;
$function$;
revoke execute on function public.qualify_purchase_tax_v1(uuid, uuid, uuid, jsonb, date) from public, anon;
grant execute on function public.qualify_purchase_tax_v1(uuid, uuid, uuid, jsonb, date) to authenticated;

-- ── what the return leaves out ──────────────────────────────────────────────
-- The approved bills and credit notes with tax that the return of the period does not hold, one row each with the first
-- reason that applies: input_vat_off, no_rate, no_share, tax_not_rate (more than a cent off), no_exchange_rate. A bill
-- without a date is in the return, on the day of its approval, and is named no_date. A bill of an earlier period that was
-- filed belongs to this return, which corrects it, so it is named here too while its tax is out. tax_cents is the tax of the document in its currency, negative
-- on a credit note.
create or replace function public.vat_input_left_out_v1(p_workspace_id uuid, p_start date, p_end date)
returns table(purchase_id uuid, reason text, kind text, number text, supplier text, day date, tax_cents bigint, currency text)
language plpgsql stable security definer set search_path to 'public' as $function$
#variable_conflict use_column
declare
  v_on boolean;
begin
  perform public.command_actor(p_workspace_id, 'viewFinances', null, 'you may not read the books');
  if p_start is null or p_end is null or p_end < p_start then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  v_on := public.feature_effective(p_workspace_id, 'inputVat');
  return query
    with named as (
      select t.purchase_id, t.day, t.tax_cents,
             case when not v_on then 'input_vat_off' else coalesce(t.reason, case when not t.dated then 'no_date' end) end as reason
        from public.purchase_tax_lines(p_workspace_id) t
    ), bills as (
      select n.purchase_id, n.reason, n.day, sum(n.tax_cents)::bigint as tax_cents
        from named n where n.reason is not null group by n.purchase_id, n.reason, n.day
    )
    select b.purchase_id, b.reason, d.kind, d.original_reference,
           coalesce(nullif(d.supplier_snapshot ->> 'name', ''), s.name, ''), b.day, b.tax_cents, d.currency
      from bills b
      join public.purchase_documents d on d.id = b.purchase_id
      left join public.suppliers s on s.workspace_id = d.workspace_id and s.id = d.supplier_id
     where b.day between p_start and p_end
        or (b.reason in ('no_rate', 'no_share', 'tax_not_rate', 'no_exchange_rate') and b.day < p_start
            and exists (select 1 from public.vat_declarations v
                         where v.workspace_id = p_workspace_id and v.status = 'filed' and v.period_end < p_start
                           and b.day between v.period_start and v.period_end))
     order by b.day, d.original_reference, b.purchase_id;
end;
$function$;
revoke execute on function public.vat_input_left_out_v1(uuid, date, date) from public, anon;
grant execute on function public.vat_input_left_out_v1(uuid, date, date) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1334);
