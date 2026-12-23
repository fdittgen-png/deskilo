-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
--
-- The bank account shows each receipt once, on its day.
--
--   * An invoice paid in several payments books one receipt per payment, on that payment's day. What is paid from a credit
--     of the customer books no receipt: that money came in earlier, with the payment the credit was kept from.
--   * The payments of invoices grouped into one are spread over them one by one, the oldest invoice first, for the books
--     and for the tax due on payment. What a grouping was paid above its total stands with its last invoice, in the books.
--   * A receipt carries the day and the reference of its own bank line.
--   * A payment approved after its month was closed is booked on the day of the approval, never in the closed month, and
--     its entry names the day the money came in.
--   * A month that is closed when this file runs keeps the amounts its files had; the check of the period names them.

-- ── the mark on the months closed under the former rule ──────────────────
do $mark$
begin
  if not exists (select 1 from information_schema.columns c
                  where c.table_schema = 'public' and c.table_name = 'book_periods' and c.column_name = 'receipts_summed') then
    -- audience: all row readers (how the receipts of a closed period were booked is as readable as the period)
    alter table public.book_periods add column receipts_summed boolean not null default false;
    -- The stamp of the system columns rests meanwhile: nobody changed these periods.
    alter table public.book_periods disable trigger zz_system_columns_stamp;
    update public.book_periods set receipts_summed = true where reopened_at is null;
    alter table public.book_periods enable trigger zz_system_columns_stamp;
  end if;
end
$mark$;
comment on column public.book_periods.receipts_summed is
  'True for a period closed while an invoice booked the sum of its payments on the day of the last one: its receipts keep those amounts. Never set on a period closed later.';

-- ── the payments that stand ──────────────────────────────────────────────
-- The payments of every confirmed match of a workspace in their order, each with its amount (all of them together never
-- more than the match says was paid), its moment, whether money moved, and its window from-to in the sum.
create or replace function public.invoice_standing_payments(p_workspace_id uuid)
returns table(invoice_id uuid, "position" bigint, cents bigint, paid_at timestamptz, moved_money boolean, from_note boolean,
              payment_ledger_id uuid, from_cents bigint, to_cents bigint, received_on date)
language sql stable security definer set search_path to 'public' as $function$
  with matches as materialized (
    select m.invoice_id, m.paid_cents::bigint as paid, m.matched_at, m.payment_ledger_id
      from public.invoice_matches m
     where m.workspace_id = p_workspace_id and m.status <> 'pending' and m.paid_cents <> 0
  ), recorded as materialized (
    select p.id, p.invoice_id, p.payment_ledger_id, p.amount_cents::bigint as amount, p.matched_at,
           -- The first payment is booked on the day it was recorded, unless its month was closed while it waited for the
           -- approval; a later one when it was decided.
           case when row_number() over (partition by p.invoice_id order by p.matched_at, p.id) = 1 and not w.late
                then p.matched_at else coalesce(e.decided_at, p.matched_at) end as moment,
           w.late, coalesce(e.status, '') = 'pending' as waiting
      from public.invoice_match_payments p left join public.events e on e.id = p.event_id
      cross join lateral (
        select exists (select 1 from public.book_periods bp
                        where bp.workspace_id = p_workspace_id and bp.closed_at < e.decided_at
                          and (bp.reopened_at is null or bp.reopened_at > e.decided_at)
                          and public.book_local_day(p_workspace_id, p.matched_at) between bp.period_from and bp.period_to) as late) w
     where p.workspace_id = p_workspace_id
  ), listed as (
    select r.invoice_id, r.payment_ledger_id, r.amount, m.paid, m.matched_at as match_at, r.moment, r.late, 1 as rank, r.matched_at, r.id
      from recorded r join matches m on m.invoice_id = r.invoice_id
     where not r.waiting and m.paid > 0
    union all
    -- What no payment explains, as on old records, comes first, on the day of the match. Without any payment the match
    -- itself names the money.
    select m.invoice_id, case when x.n = 0 then m.payment_ledger_id end, m.paid - x.sum, m.paid, m.matched_at, m.matched_at, false, 0, m.matched_at, null
      from matches m
      cross join lateral (select count(*) as n, case when m.paid > 0 then coalesce(sum(r.amount), 0) else 0 end::bigint as sum
                            from recorded r where r.invoice_id = m.invoice_id and not r.waiting) x
     where (m.paid > 0 and m.paid > x.sum) or m.paid < 0
  ), summed as (
    select l.*, sum(l.amount) over (partition by l.invoice_id order by l.rank, l.moment, l.matched_at, l.id
                                    rows between unbounded preceding and current row)::bigint as upto
      from listed l
  ), capped as (
    select s.*, case when s.paid < 0 then 0 else least(s.paid, s.upto - s.amount) end as a, least(s.paid, s.upto) as b from summed s
  ), standing as (
    select c.*, row_number() over w as pos, count(*) over (partition by c.invoice_id) as n
      from capped c where c.b <> c.a
    window w as (partition by c.invoice_id order by c.rank, c.moment, c.matched_at, c.id)
  )
  select s.invoice_id, s.pos, s.b - s.a,
         -- the match carries the day of its last payment, so an invoice paid once keeps the day it always had
         case when s.pos = s.n and not s.late then s.match_at else s.moment end,
         -- A credit is money that came in before. The credit named on a payment itself is what was kept of it.
         l.category is distinct from 'adjustment'
           and not exists (select 1 from public.invoice_match_payments k
                            where k.workspace_id = p_workspace_id and k.credit_ledger_id = s.payment_ledger_id),
         exists (select 1 from public.credit_note_refunds r where r.ledger_id = s.payment_ledger_id and r.way = 'credit'),
         s.payment_ledger_id, s.a, s.b,
         -- booked on another day than it was recorded, because it waited for its approval: the day the money came in
         case when s.rank = 1 and public.book_local_day(p_workspace_id, s.moment) <> public.book_local_day(p_workspace_id, s.matched_at)
              then coalesce(l.occurred_on, public.book_local_day(p_workspace_id, l.created_at)) end
    from standing s left join public.ledger_entries l on l.id = s.payment_ledger_id;
$function$;
revoke execute on function public.invoice_standing_payments(uuid) from public, anon, authenticated;
comment on function public.invoice_standing_payments(uuid) is
  'The standing payments of every confirmed match of a workspace: order, amount, moment, whether money moved, and the window of each in the sum. Internal: it checks no permission, its callers do.';

-- The invoices a payment pays: an invoice pays itself; a grouping pays its invoices, oldest first, each in its window
-- of the sum. signed_from is where the former books began an invoice, credit notes in the grouping deducted.
create or replace function public.invoice_payment_targets(p_workspace_id uuid)
returns table(payer_id uuid, grouped boolean, invoice_id uuid, owed_cents bigint, from_cents bigint, to_cents bigint, signed_from bigint, is_last boolean)
language sql stable security definer set search_path to 'public' as $function$
  select i.id, false, i.id, i.total_cents::bigint, 0::bigint, null::bigint, 0::bigint, true
    from public.invoices i
   where i.workspace_id = p_workspace_id and coalesce(i.kind, '') <> 'settlement' and i.voided_at is null
  union all
  select y.payer_id, true, y.invoice_id, y.total, y.upto - greatest(y.total, 0), y.upto, y.signed - y.total,
         y.total > 0 and y.n = max(y.n) filter (where y.total > 0) over (partition by y.payer_id)
    from (select st.id as payer_id, x.invoice_id, x.total, x.n,
                 (sum(greatest(x.total, 0)) over w)::bigint as upto, (sum(x.total) over w)::bigint as signed
            from public.invoices st
            cross join lateral (
              select nullif(e ->> 'invoice_id', '')::uuid as invoice_id, coalesce((e ->> 'total_cents')::numeric::bigint, 0) as total, n
                from jsonb_array_elements(case when jsonb_typeof(st.settles) = 'array' then st.settles else '[]'::jsonb end) with ordinality z(e, n)) x
           where st.workspace_id = p_workspace_id and st.kind = 'settlement' and st.voided_at is null and x.invoice_id is not null
          window w as (partition by st.id order by x.n rows between unbounded preceding and current row)) y;
$function$;
revoke execute on function public.invoice_payment_targets(uuid) from public, anon, authenticated;
comment on function public.invoice_payment_targets(uuid) is
  'Which invoices the payments of a match pay, each with its window in the sum: the invoice itself, or the invoices of a grouping, oldest first. Internal: it checks no permission, its callers do.';

-- The part of each standing payment that each invoice gets. over_cents is what a grouping was paid above its total, with
-- its last invoice; the tax never counts it.
create or replace function public.invoice_payment_shares(p_workspace_id uuid)
returns table(payer_id uuid, grouped boolean, invoice_id uuid, "position" bigint, part bigint, cents bigint, over_cents bigint,
              paid_at timestamptz, moved_money boolean, payment_ledger_id uuid)
language sql stable security definer set search_path to 'public' as $function$
  select x.payer_id, x.grouped, x.invoice_id, x.pos,
         row_number() over (partition by x.payer_id, x.invoice_id order by x.pos), x.cents, x.over_cents, x.paid_at, x.moved_money, x.payment_ledger_id
    from (select t.payer_id, t.grouped, t.invoice_id, s."position" as pos, s.paid_at, s.moved_money, s.payment_ledger_id,
                 case when t.grouped then greatest(least(s.to_cents, t.to_cents) - greatest(s.from_cents, t.from_cents), 0) else s.cents end as cents,
                 case when t.grouped and t.is_last then greatest(s.to_cents - greatest(s.from_cents, t.to_cents), 0) else 0 end as over_cents
            from public.invoice_standing_payments(p_workspace_id) s
            join public.invoice_payment_targets(p_workspace_id) t on t.payer_id = s.invoice_id) x
   where x.cents <> 0 or x.over_cents <> 0;
$function$;
revoke execute on function public.invoice_payment_shares(uuid) from public, anon, authenticated;
comment on function public.invoice_payment_shares(uuid) is
  'The payments of a workspace spread over the invoices they pay, one row per payment and invoice, numbered per invoice. Internal: it checks no permission, its callers do.';

-- The day and the reference of the one bank line a payment came in on; nothing where there is none, or more than one.
create or replace function public.payment_bank_facts(p_workspace_id uuid, p_invoice_id uuid, p_payment_ledger_id uuid)
returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select coalesce((
    select jsonb_build_object('value_date', min(l.value_date))
           || case when min(l.reference) <> '' then jsonb_build_object('bank_reference', min(l.reference)) else '{}'::jsonb end
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id and l.payment_ledger_id = p_payment_ledger_id
       -- a payment named only by an old match never carried them
       and exists (select 1 from public.invoice_match_payments p
                    where p.workspace_id = p_workspace_id and p.invoice_id = p_invoice_id and p.payment_ledger_id = p_payment_ledger_id)
    having count(*) = 1), '{}'::jsonb);
$function$;
revoke execute on function public.payment_bank_facts(uuid, uuid, uuid) from public, anon, authenticated;
comment on function public.payment_bank_facts(uuid, uuid, uuid) is
  'Value date and reference of the bank line one payment of an invoice came in on. Internal: it checks no permission, its callers do.';

-- The receipts of the books on the days asked for: cents is what the books show, own_cents what the payment itself is.
-- The two differ only in a period closed under the former rule.
create or replace function public.invoice_receipts(p_workspace_id uuid, p_from date, p_to date)
returns table(payer_id uuid, grouped boolean, invoice_id uuid, part bigint, paid_at timestamptz, day date, cents bigint, own_cents bigint,
              over_cents bigint, clearing jsonb, facts jsonb, period_id uuid)
language sql stable security definer set search_path to 'public' as $function$
  with zone as materialized (
    select coalesce(nullif(w.timezone, ''), 'UTC') as tz,
           (select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') from public.book_periods bp
             where bp.workspace_id = p_workspace_id and bp.days_in_utc) as utc_days
      from public.workspaces w where w.id = p_workspace_id
  ), marked as materialized (
    select bp.id, bp.period_from, bp.period_to, bp.closed_at from public.book_periods bp
     where bp.workspace_id = p_workspace_id and bp.receipts_summed and bp.reopened_at is null
       and bp.period_from <= p_to and bp.period_to >= p_from
  ), standing as materialized (
    select s.*, public.posting_day(s.paid_at, z.tz, z.utc_days) as day, p.provider
      from public.invoice_standing_payments(p_workspace_id) s cross join zone z
      left join lateral (select pi.provider from public.payment_intents pi
                          where pi.ledger_entry_id = s.payment_ledger_id and pi.status in ('captured', 'reversed') limit 1) p on true
  ), own as (
    select h.payer_id, h.grouped, h.invoice_id, h.part, s.paid_at, s.day, h.cents + h.over_cents as cents, h.over_cents,
           -- a grouping paid through a provider is booked on the bank account
           case when s.provider is not null and not h.grouped and h.cents > 0
                then jsonb_build_array(jsonb_build_object('provider', s.provider, 'cents', h.cents)) else '[]'::jsonb end as clearing,
           -- a grouping's receipts name no bank line
           case when h.grouped then '{}'::jsonb else public.payment_bank_facts(p_workspace_id, h.invoice_id, h.payment_ledger_id) end
             || case when s.received_on <> s.day then jsonb_build_object('received_on', s.received_on) else '{}'::jsonb end as facts,
           (select m.id from marked m where s.day between m.period_from and m.period_to) as period_id
      from public.invoice_payment_shares(p_workspace_id) h
      join standing s on s.invoice_id = h.payer_id and s."position" = h."position"
     where h.moved_money and s.day between p_from and p_to
  ), known as (
    -- the last payment the books knew when the period was closed
    select distinct on (m.id, s.invoice_id) m.id as period_id, m.period_from, m.period_to, s.invoice_id as payer_id, s."position" as pos, s.paid_at, s.day, s.to_cents
      from marked m join standing s on s.paid_at <= m.closed_at
     order by m.id, s.invoice_id, s."position" desc
  ), kept as (
    -- Only where that payment lies in the period does the period show the invoice: the sum so far, less what was paid
    -- from a kept credit note, which the former books left out too.
    select k.*, k.to_cents - n.note as sum, n.clearing
      from known k
      cross join lateral (
        select coalesce(sum(s.cents) filter (where s.from_note), 0)::bigint as note,
               coalesce((select jsonb_agg(jsonb_build_object('provider', g.provider, 'cents', g.cents) order by g.provider)
                           from (select q.provider, sum(q.cents)::bigint as cents from standing q
                                  where q.invoice_id = k.payer_id and q."position" <= k.pos and q.provider is not null and q.cents > 0 group by 1) g), '[]'::jsonb) as clearing
          from standing s where s.invoice_id = k.payer_id and s."position" <= k.pos) n
     where k.day between k.period_from and k.period_to and k.day between p_from and p_to
  )
  select o.payer_id, o.grouped, o.invoice_id, o.part, o.paid_at, o.day, case when o.period_id is null then o.cents else 0 end, o.cents,
         o.over_cents, o.clearing, o.facts, o.period_id
    from own o
  union all
  select k.payer_id, t.grouped, t.invoice_id, 1, k.paid_at, k.day, x.cents, 0, 0, case when t.grouped then '[]'::jsonb else k.clearing end,
         -- a sum of payments names the bank line only where the invoice has one, as before
         case when t.grouped then '{}'::jsonb else public.bank_line_facts(p_workspace_id, t.invoice_id) end, k.period_id
    from kept k
    join public.invoice_payment_targets(p_workspace_id) t on t.payer_id = k.payer_id
    cross join lateral (select case when t.grouped then greatest(least(t.owed_cents, k.sum - t.signed_from), 0) else k.sum end as cents) x
   where x.cents <> 0;
$function$;
revoke execute on function public.invoice_receipts(uuid, date, date) from public, anon, authenticated;
comment on function public.invoice_receipts(uuid, date, date) is
  'The receipts of the books between two days: one per payment that moved money, on its day. A period closed while the books summed the payments (book_periods.receipts_summed) keeps the sum of the payments known when it was closed, on the day of the last of them. A file exported before the closing, with a payment recorded between the export and the closing, can differ from it. Internal: it checks no permission, its callers do.';

-- The receipts of the books that an app cannot tell from the match alone, one list per match. No row: the match is
-- one plain payment. An empty list: nothing it was paid with moved money, or a closed period shows none of it.
-- The snapshot reads with the rights of the person who asks, so this one is open to signed-in people and refuses by itself.
create or replace function public.invoice_receipt_lists(p_workspace_id uuid)
returns table(payer_id uuid, receipts jsonb)
language plpgsql stable security definer set search_path to 'public' as $function$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'you may not read the books' using errcode = 'DKN01';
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
$function$;
revoke execute on function public.invoice_receipt_lists(uuid) from public, anon;
grant execute on function public.invoice_receipt_lists(uuid) to authenticated;
comment on function public.invoice_receipt_lists(uuid) is
  'The receipts of each match that is more than one plain payment, for the accounting snapshot. It refuses a person who may not read the books.';

-- The tax due on payment: a grouping's payments are spread over its invoices one by one, each on its own day. Stated whole
-- from its built definition, which carries every change made since.
-- restates 0402: 16 of 326 lines change
CREATE OR REPLACE FUNCTION public.vat_return_amounts(p_workspace_id uuid, p_start date, p_end date)
 RETURNS TABLE(invoice_id uuid, tax_point date, percent numeric, category text, credit_note boolean, gross_cents bigint, net_cents bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
declare
  v_tz text;
  v_country text;
  v_legal jsonb;
  v_zero text;
  v_option text;
  v_ws_rule text;
  v_ws_backstop text;
  v_rule text;
  v_backstop text;
  v_policy record;
  inv record;
  ins record;
  v_rates numeric[];
  v_gross bigint[];
  v_net bigint[];
  v_total bigint;
  v_mag bigint;
  v_issued date;
  v_pay_on date[];
  v_pay_cents bigint[];
  v_want_on date[];
  v_want_cents bigint[];
  v_on date[];
  v_cents bigint[];
  v_left bigint;
  v_take bigint;
  v_stop date;
  v_day date;
  v_month text[];
  v_widest int;
  v_received bigint;
  v_complete boolean;
  v_cum bigint[];
  v_prev_g bigint[];
  v_prev_n bigint[];
  v_placed bigint;
  v_target bigint;
  v_cnet bigint;
  v_g bigint;
  v_n bigint;
  v_frozen text;
  i int;
  k int;
begin
  select coalesce(nullif(w.timezone, ''), 'UTC'),
         upper(btrim(coalesce(w.country_code, ''))),
         coalesce(w.invoice_legal, '{}'::jsonb),
         case w.vat_regime when 'vat_registered' then 'S'
                           when 'exempt' then 'E' else 'O' end
    into v_tz, v_country, v_legal, v_zero
    from public.workspaces w where w.id = p_workspace_id;
  if not found then return; end if;
  -- InvoiceLegal.fromJson: the stored option, else the #896 key.
  v_option := case
    when v_legal ->> 'vat_tax_point' in ('standard', 'invoice', 'cash')
      then v_legal ->> 'vat_tax_point'
    when v_legal ->> 'vat_exigibility' = 'invoice' then 'invoice'
    when v_legal ->> 'vat_exigibility' = 'payment' then 'cash'
  end;
  select b.rule, b.backstop into v_ws_rule, v_ws_backstop
    from public.vat_tax_point_basis(v_country, v_option) b;

  for inv in
    with shares as materialized (
      -- each invoice's part of every payment of its grouping, credits included; never what was paid above the total
      select h.payer_id, h.invoice_id, array_agg(h.paid_at order by h."position") as pay_at, array_agg(h.cents order by h."position") as pay_cents
        from public.invoice_payment_shares(p_workspace_id) h where h.grouped and h.cents > 0 group by 1, 2
    ), settled as (
      -- allocateSettlementPayment: a confirmed settlement payment pays
      -- its sources in the snapshot's order, each up to what it owes.
      select s.id as sid, s.issued_at as s_issued, m.matched_at, e.n,
             nullif(e.v ->> 'invoice_id', '')::uuid as src,
             coalesce((e.v ->> 'total_cents')::numeric::bigint, 0) as owed,
             m.paid_cents
        from public.invoices s
        join public.invoice_matches m on m.invoice_id = s.id
             and m.status <> 'pending'
        cross join lateral jsonb_array_elements(
             case when jsonb_typeof(s.settles) = 'array' then s.settles
                  else '[]'::jsonb end) with ordinality e(v, n)
       where s.workspace_id = p_workspace_id and s.kind = 'settlement'
         and s.voided_at is null
    ), allocated as (
      select st.*,
             least(st.owed, st.paid_cents - coalesce(sum(greatest(st.owed, 0))
               over (partition by st.sid order by st.n
                     rows between unbounded preceding and 1 preceding), 0)) as take
        from settled st
    ), alloc as (
      -- The oldest settlement wins a source two of them name, as the
      -- view's newest-first walk leaves it.
      select distinct on (a.src) a.src, a.take, a.matched_at, a.sid
        from allocated a
       where a.src is not null and a.owed > 0 and a.take > 0
       order by a.src, a.s_issued asc, a.sid desc
    )
    select i.id, i.issued_at, i.period, i.lines, i.total_cents,
           case when jsonb_typeof(i.vat_totals) = 'array' then i.vat_totals
                else '[]'::jsonb end as vat_totals,
           i.legal_snapshot,
           coalesce(al.take, m.paid_cents) as paid,
           coalesce(al.matched_at, m.matched_at) as matched_at,
           shares.pay_at, shares.pay_cents,
           (al.src is not null or (m.id is not null and m.status <> 'pending'))
             as has_payment
      from public.invoices i
      left join public.invoice_matches m on m.invoice_id = i.id
      left join alloc al on al.src = i.id
      left join shares on shares.payer_id = al.sid and shares.invoice_id = al.src
     where i.workspace_id = p_workspace_id
       and i.kind <> 'settlement'
       and i.voided_at is null
     order by i.issued_at, i.id
  loop
    -- Gross and per-line net per rate, the rates highest first.
    select array_agg(x.r order by x.r desc), array_agg(x.g order by x.r desc),
           array_agg(x.n order by x.r desc)
      into v_rates, v_gross, v_net
      from (select coalesce((l ->> 'vat_percent')::numeric, 0) as r,
                   sum((l ->> 'amount_cents')::numeric::bigint)::bigint as g,
                   sum(public.invoice_line_net_cents(l))::bigint as n
              from jsonb_array_elements(
                     case when jsonb_typeof(inv.lines) = 'array' then inv.lines
                          else '[]'::jsonb end) l
             group by 1) x;
    continue when v_rates is null;

    v_total := 0;
    for k in 1 .. array_length(v_rates, 1) loop v_total := v_total + v_gross[k]; end loop;
    v_mag := abs(v_total);
    v_issued := (inv.issued_at at time zone v_tz)::date;

    -- The basis the invoice froze (frozenTaxPointBasis): the printed
    -- exigibility wins over the workspace's current choice.
    v_rule := v_ws_rule;
    v_backstop := v_ws_backstop;
    v_frozen := inv.legal_snapshot ->> 'vat_exigibility';
    select * into v_policy
      from public.vat_tax_point_policy(coalesce(inv.legal_snapshot ->> 'seller_country', ''));
    if v_frozen = 'payment' and v_rule <> 'receipt' then
      v_rule := 'receipt';
      v_backstop := v_policy.cash_backstop;
    elsif v_frozen = 'invoice' and v_rule = 'receipt' then
      v_rule := case when v_policy.standard = 'receipt' then 'invoice'
                     else v_policy.standard end;
      v_backstop := 'none';
    end if;

    -- paymentsOf: the instalments recorded one by one, capped at the
    -- confirmed aggregate; the aggregate alone when there are none.
    v_pay_on := '{}';
    v_pay_cents := '{}';
    if inv.has_payment then
      v_left := inv.paid;
      i := 0;
      for ins in
        select p.matched_at, p.amount_cents::bigint as cents
          from (select x.invoice_id, x.matched_at, x.amount_cents, x.id from public.invoice_match_payments x
                 where x.invoice_id = inv.id
                union all
                select r.invoice_id, r.paid_at, r.amount_cents, r.id from public.credit_note_refunds r
                 where r.invoice_id = inv.id and r.status = 'confirmed') p
         where p.invoice_id = inv.id
         order by p.matched_at, p.id
      loop
        i := i + 1;
        exit when v_left <= 0;
        v_take := least(ins.cents, v_left);
        if v_take > 0 then
          v_pay_on := v_pay_on || (ins.matched_at at time zone v_tz)::date;
          v_pay_cents := v_pay_cents || v_take;
        end if;
        v_left := v_left - v_take;
      end loop;
      if i = 0 and inv.paid > 0 then
        v_pay_on := array[(inv.matched_at at time zone v_tz)::date];
        v_pay_cents := array[inv.paid::bigint];
      end if;
      -- An invoice of a grouping has no payment of its own: its part of each payment of the grouping, on that day.
      if i = 0 and inv.pay_at is not null then
        select array_agg((u.at at time zone v_tz)::date order by u.o), array_agg(u.cents order by u.o)
          into v_pay_on, v_pay_cents
          from unnest(inv.pay_at, inv.pay_cents) with ordinality u(at, cents, o);
      end if;
      -- The payments in day order.
      select coalesce(array_agg(d order by d, o), '{}'),
             coalesce(array_agg(c order by d, o), '{}')
        into v_pay_on, v_pay_cents
        from unnest(v_pay_on, v_pay_cents) with ordinality u(d, c, o);
    end if;

    -- _portions: what each rule asks for, then put() over it.
    v_want_on := '{}';
    v_want_cents := '{}';   -- null = whatever is left
    if inv.total_cents < 0 and v_rule <> 'receipt' then
      v_rule := 'invoice';  -- a credit note is due when issued
    end if;
    if v_mag = 0 then
      v_on := array[v_issued];
      v_cents := array[0::bigint];
    else
      if v_rule = 'invoice' then
        v_want_on := array[v_issued];
        v_want_cents := array[null::bigint];
      elsif v_rule = 'receipt' then
        v_stop := null;
        if inv.total_cents >= 0 and v_backstop = 'end_of_following_year' then
          v_month := regexp_match(coalesce(inv.period, ''), '^(\d{4})-(\d{2})');
          v_day := case when v_month is not null
                         and v_month[2]::int between 1 and 12
                        then (make_date(v_month[1]::int, v_month[2]::int, 1)
                              + make_interval(months => 1) - make_interval(days => 1))::date
                        else v_issued end;
          v_stop := make_date(extract(year from v_day)::int + 1, 12, 31);
        elsif inv.total_cents >= 0 and v_backstop = 'one_year_after_issue' then
          v_stop := make_date(extract(year from v_issued)::int + 1,
                              extract(month from v_issued)::int, 1)
                    + (extract(day from v_issued)::int - 1);
        end if;
        for k in 1 .. coalesce(array_length(v_pay_on, 1), 0) loop
          v_want_on := v_want_on || case when v_stop is not null and v_pay_on[k] > v_stop
                                          then v_stop else v_pay_on[k] end;
          v_want_cents := v_want_cents || v_pay_cents[k];
        end loop;
        if v_stop is not null then
          v_want_on := v_want_on || v_stop;
          v_want_cents := v_want_cents || null::bigint;
        end if;
      elsif v_rule = 'service_period' then
        v_month := regexp_match(coalesce(inv.period, ''), '^(\d{4})-(\d{2})');
        v_stop := case when v_month is not null and v_month[2]::int between 1 and 12
                       then (make_date(v_month[1]::int, v_month[2]::int, 1)
                             + make_interval(months => 1) - make_interval(days => 1))::date
                       else v_issued end;
        for k in 1 .. coalesce(array_length(v_pay_on, 1), 0) loop
          exit when v_pay_on[k] >= v_stop;
          v_want_on := v_want_on || v_pay_on[k];
          v_want_cents := v_want_cents || v_pay_cents[k];
        end loop;
        v_want_on := v_want_on || v_stop;
        v_want_cents := v_want_cents || null::bigint;
      else -- earlier_of
        for k in 1 .. coalesce(array_length(v_pay_on, 1), 0) loop
          exit when v_pay_on[k] >= v_issued;
          v_want_on := v_want_on || v_pay_on[k];
          v_want_cents := v_want_cents || v_pay_cents[k];
        end loop;
        v_want_on := v_want_on || v_issued;
        v_want_cents := v_want_cents || null::bigint;
      end if;
      v_on := '{}';
      v_cents := '{}';
      v_left := v_mag;
      for k in 1 .. coalesce(array_length(v_want_on, 1), 0) loop
        v_take := case when v_want_cents[k] is null then v_left
                       else least(v_want_cents[k], v_left) end;
        continue when v_take <= 0;
        i := coalesce(array_length(v_on, 1), 0);
        if i > 0 and v_on[i] = v_want_on[k] then
          v_cents[i] := v_cents[i] + v_take;
        else
          v_on := v_on || v_want_on[k];
          v_cents := v_cents || v_take;
        end if;
        v_left := v_left - v_take;
      end loop;
    end if;

    -- _slices: each portion over the rates, cumulatively; the rounding
    -- remainder of a step goes to the widest rate.
    v_widest := 1;
    for k in 2 .. array_length(v_rates, 1) loop
      if abs(v_gross[k]) > abs(v_gross[v_widest]) then v_widest := k; end if;
    end loop;
    v_prev_g := array_fill(0::bigint, array[array_length(v_rates, 1)]);
    v_prev_n := v_prev_g;
    v_received := 0;
    for i in 1 .. coalesce(array_length(v_on, 1), 0) loop
      v_received := v_received + v_cents[i];
      v_complete := v_mag = 0 or v_received >= v_mag;
      if v_complete then
        v_cum := v_gross;
      else
        v_cum := v_gross;
        v_placed := 0;
        for k in 1 .. array_length(v_rates, 1) loop
          v_cum[k] := round(v_gross[k]::numeric * v_received / v_mag)::bigint;
          v_placed := v_placed + v_cum[k];
        end loop;
        v_target := round(v_total::numeric * v_received / v_mag)::bigint;
        v_cum[v_widest] := v_cum[v_widest] + (v_target - v_placed);
      end if;
      for k in 1 .. array_length(v_rates, 1) loop
        v_cnet := case when v_complete then v_net[k]
                       else public.vat_split_net(v_cum[k], v_rates[k]) end;
        v_g := v_cum[k] - v_prev_g[k];
        v_n := v_cnet - v_prev_n[k];
        v_prev_g[k] := v_cum[k];
        v_prev_n[k] := v_cnet;
        continue when v_g = 0 and v_n = 0;
        continue when v_on[i] < p_start or v_on[i] > p_end;
        invoice_id := inv.id;
        tax_point := v_on[i];
        percent := trim_scale(v_rates[k]);
        category := coalesce(
          (select t ->> 'category' from jsonb_array_elements(inv.vat_totals) t
            where (t ->> 'percent')::numeric = v_rates[k]
              and coalesce(t ->> 'category', '') <> '' limit 1),
          case when v_rates[k] > 0 then 'S' else v_zero end);
        credit_note := inv.total_cents < 0;
        gross_cents := v_g;
        net_cents := v_n;
        return next;
      end loop;
    end loop;
  end loop;
end;
$function$;
revoke execute on function public.vat_return_amounts(uuid, date, date) from public, anon;

-- ── functions that change at one place ───────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text;
begin
  -- the books: the receipts come from the payments; what is left of the other rows is refunds and write-offs
  v_def := pg_get_functiondef('public.compute_postings(uuid, uuid, date, date)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$                   else x.paid_cents - public.invoice_paid_from_kept_credit_cents(inv.id) end)::bigint as bank,$o$,
    $n$                   when inv.total_cents < 0 then x.paid_cents - public.invoice_paid_from_kept_credit_cents(inv.id)
                   else 0 end)::bigint as bank, -- its receipts are rows of their own, below$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$             greatest(least(src.total_cents::bigint,
                            x.paid_cents - public.invoice_paid_from_kept_credit_cents(st.id) - coalesce(sum(s.total) over (
                              partition by st.id order by s.n rows between unbounded preceding and 1 preceding), 0)),
                      0)::bigint as bank, null::bigint as writeoff_cents,$o$,
    $n$             0::bigint as bank, null::bigint as writeoff_cents,$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    select own.*, 1::bigint as part from own union all select * from refunds$o$,
    $n$    , receipts as (
      -- one receipt per payment that moved money, on its day; a grouping's are spread over its invoices
      select inv.id, inv.number, inv.currency, inv.total_cents, inv.vat_totals, r.cents as paid, r.cents as bank, 0::bigint as writeoff_cents,
             r.paid_at as matched_at, null::timestamptz as writeoff_at, r.clearing, r.part, r.facts
        from public.invoice_receipts(p_workspace_id, p_from, p_to) r
        join public.invoices inv on inv.id = r.invoice_id
       where r.cents <> 0
         and (r.grouped or (inv.total_cents >= 0 and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))))
    )
    select own.*, 1::bigint as part, null::jsonb as facts from own union all select refunds.*, null::jsonb from refunds union all select * from receipts$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    union all select alloc.*, 1::bigint from alloc where paid > 0$o$,
    $n$    union all select alloc.*, 1::bigint, null::jsonb from alloc where paid > 0$n$);
  -- a receipt brings the facts of its own bank line; a refund looks them up by its document
  v_def := pg_temp.anchor_replace(v_def,
    $o$      v_postings := v_postings || public.posting_bank_entry(p_workspace_id, m.id, public.posting_entry('bank',$o$,
    $n$      v_postings := v_postings || (select case when m.facts is null then public.posting_bank_entry(p_workspace_id, m.id, y.entry)
                                               else jsonb_build_array((y.entry -> 0) || m.facts) end from (select public.posting_entry('bank',$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$public.posting_line(p_issuer_site_id, 'customers', null, v_day, m.bank, false)));$o$,
    $n$public.posting_line(p_issuer_site_id, 'customers', null, v_day, m.bank, false)) as entry) y);$n$);
  -- two receipts of one invoice on one day stand in the order of the payments
  v_def := pg_temp.anchor_replace(v_def,
    $o$                      (p ->> 'document_number'))$o$,
    $n$                      (p ->> 'document_number'), coalesce((p ->> 'part')::bigint, 1))$n$);
  if v_def is null then
    raise exception 'an anchor of compute_postings is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- approved after its month was closed, a payment is booked on the day of the approval, like every further payment
  v_def := pg_get_functiondef('public.book_period_match_guard()'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_at := coalesce(new.writeoff_at, new.matched_at);$o$,
    $n$  if tg_op = 'UPDATE' and old.status = 'pending' and new.status = 'confirmed' and new.matched_at = old.matched_at
     and public.book_period_closed(new.workspace_id, public.book_local_day(new.workspace_id, new.matched_at)) then
    new.matched_at := now();
  end if;
  v_at := coalesce(new.writeoff_at, new.matched_at);$n$);
  if v_def is null then
    raise exception 'an anchor of book_period_match_guard is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- the export's source: a match that is more than one plain payment names its receipts
  v_def := pg_get_functiondef('public.accounting_source_snapshot_v1(uuid, date, date)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  ), ins as ($o$,
    $n$  ), rec as materialized (
    -- the receipts of a match, where the match alone does not tell them
    select x.payer_id, x.receipts from public.invoice_receipt_lists(p_workspace_id) x
  ), ins as ($n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$'kept_credit_cents', nullif(public.invoice_paid_from_kept_credit_cents(m.invoice_id), 0)))$o$,
    $n$'kept_credit_cents', nullif(public.invoice_paid_from_kept_credit_cents(m.invoice_id), 0),
                                                     'receipts', (select rec.receipts from rec where rec.payer_id = m.invoice_id)))$n$);
  -- an invoice of a grouping has no payment of its own: the grouping's are sent with it, as its match is
  v_def := pg_temp.anchor_replace(v_def,
    $o$      from public.invoice_match_payments p
     where p.workspace_id = p_workspace_id
       and p.invoice_id in (select id from inv)$o$,
    $n$      from public.invoice_match_payments p
     where p.workspace_id = p_workspace_id
       and (p.invoice_id in (select id from inv)
            or p.invoice_id in (select settled_by_invoice_id from inv
                                 where settled_by_invoice_id is not null))$n$);
  if v_def is null then
    raise exception 'an anchor of accounting_source_snapshot_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- the check of a period names each receipt that a closed period keeps although the payments say otherwise
  v_def := pg_get_functiondef('public.period_check_postings(uuid, uuid, date, date, text, datemultirange)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_to date;$o$,
    $n$  v_to date;
  v_closed jsonb;$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  return (with entries as materialized ($o$,
    $n$  -- Whole closed periods are compared, also where the days asked for cover a part of one.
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

  return (with entries as materialized ($n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$k.entry ->> 'document_id') from known k), '[]'::jsonb)));$o$,
    -- left out where there is none, so the answer and its digest stay what they were
    $n$k.entry ->> 'document_id') from known k), '[]'::jsonb))
    || case when v_closed is null then '{}'::jsonb else jsonb_build_object('closed_receipts', v_closed) end);$n$);
  if v_def is null then
    raise exception 'an anchor of period_check_postings is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1317);
