-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one column on book_periods; two indexes on counter_receipts; one new function for apps, till_sales_not_in_books_v1; helpers; compute_postings,
--  invoice_receipts, invoice_standing_payments, record_accounting_delivery, provider_clearing_lines, period_check_v1, posting_account,
--  save_book_mapping and book_role_account_type patched)
-- An app of the last release does not know the entries of the till: it refuses the export of a period that holds one and names the document, until it
-- is updated.
--
-- What is sold at the till stands in the books.
--   * A closed day at the till is one entry per day it holds receipts of, numbered with the day close. A till without
--     sessions has no close: its sales are posted once the day is over in the business's own time.
--   * A correction and money given back another way than cash are entries of their own, on the day they were made.
--   * The cash of an invoice paid at the till is posted to cash and the rest to the card receipts, no longer to the bank.
--   * Three roles: cash, card_receipts and cash_difference. Each is asked for only by an entry that needs it.
--   * A reason of cash put in or taken out can name an account of its own (role cash_reason with the reason's code), of any
--     type but revenue. Without one its money stays on money in transit, and the check of the period says how much waits.
--   * A connection to an accounting system whose server part does not know these entries yet leaves them, with the reason
--     on the delivery; the updated one sends them.
--   * A period that is closed when this file runs keeps what was filed: no till in it, and its invoices on the bank.
-- compute_postings: 1 declaration and 2 statements are added around the block of the documents without an issuer,
-- and the last sort key of the answer is the order the entries were booked in, so that equal ones never change places.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) <> length(p_old) then
    raise exception 'anchor not found once: %', left(p_old, 80) using errcode = 'DKN02';
  end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;

-- ── the mark on the periods closed before the till stood in the books ────
do $mark$
begin
  if not exists (select 1 from information_schema.columns c
                  where c.table_schema = 'public' and c.table_name = 'book_periods' and c.column_name = 'till_left_out') then
    -- audience: all row readers (what a closed period leaves out is as readable as the period)
    alter table public.book_periods add column till_left_out boolean not null default false;
    -- The stamp of the system columns rests meanwhile: nobody changed these periods.
    alter table public.book_periods disable trigger zz_system_columns_stamp;
    update public.book_periods set till_left_out = true where reopened_at is null;
    alter table public.book_periods enable trigger zz_system_columns_stamp;
  end if;
end
$mark$;
comment on column public.book_periods.till_left_out is
  'True for a period closed while the books knew nothing of the till: its sales stay out of the books and its invoices paid in cash stay on the bank, until it is reopened. Never set on a period closed later.';

-- ── the three roles ──────────────────────────────────────────────────────
alter table public.book_mappings drop constraint book_mappings_role_check;
alter table public.book_mappings add constraint book_mappings_role_check check (role ~
  '^(customers|suppliers|revenue|revenue_goods|other_income|bank|cash|card_receipts|cash_difference|vat_output|vat_input|vat_pending|expenses|purchases_goods|write_off|cash_discount|clearing|fees|fixed_assets|stock|prepayments|deposits)(:[A-Za-z0-9_.-]{1,40})?$'
  or role ~ '^cash_reason:[A-Za-z0-9_.-]{1,40}$');
do $patch$
begin
  execute pg_temp.anchor_replace(pg_get_functiondef('public.book_role_account_type(text)'::regprocedure),
    $a$      when 'bank' then 'asset'
$a$, $n$      when 'bank' then 'asset'
      when 'cash' then 'asset'
      when 'card_receipts' then 'asset'
      when 'cash_difference' then 'expense'
$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.posting_account(uuid, text, text, date)'::regprocedure),
    $a$or a.account_type <> public.book_role_account_type(p_role) then$a$, $n$or not coalesce(public.book_role_takes(p_role || ':-', a.account_type), false) then$n$);
end
$patch$;

-- ── the account of a cash reason ─────────────────────────────────────────
-- Whether the entry kind takes an account of a type; null for a kind nobody knows. Every kind has one type, but for the
-- reasons of cash put in or taken out: an owner's withdrawal is equity, a purchase is a cost. None of them is revenue.
create or replace function public.book_role_takes(p_role text, p_type text)
returns boolean language sql immutable set search_path = public as $fn$
  select case when p_role ~ '^cash_reason:[A-Za-z0-9_.-]{1,40}$' then p_type <> 'income' else p_type = public.book_role_account_type(p_role) end;
$fn$;

-- Refuses an account a cash reason cannot have: of a reason the business does not have, a revenue account, or one from a day
-- a closed period reaches. Any other entry kind passes.
create or replace function public.cash_reason_account_check(p_workspace_id uuid, p_role text, p_type text, p_from date)
returns void language plpgsql stable security definer set search_path = public as $fn$
begin
  if split_part(p_role, ':', 1) <> 'cash_reason' then return; end if;
  if not exists (select 1 from public.counter_cash_reasons r where r.workspace_id = p_workspace_id and 'cash_reason:' || r.code = p_role) then
    perform public.refuse('DKL13', '{"reason": "reason_unknown"}'::jsonb, 'no such reason in this business');
  end if;
  if p_type = 'income' then
    perform public.refuse('DKL13', '{"reason": "reason_account_income"}'::jsonb,
      'money put into or taken out of the drawer is no sale: a cash reason takes no revenue account');
  end if;
  if exists (select 1 from public.book_periods bp where bp.workspace_id = p_workspace_id and bp.reopened_at is null and bp.period_to >= p_from) then
    perform public.refuse('DKL13', '{"reason": "reason_account_closed"}'::jsonb,
      'the account of a cash reason holds from a day after the closed periods: what was filed does not change');
  end if;
end;
$fn$;
do $patch$
declare
  v_p record;
  v_def text := pg_get_functiondef('public.save_book_mapping(uuid, uuid, text, uuid, date, integer)'::regprocedure);
begin
  -- by place, not by line: the function is older than the text it is kept as
  for v_p in select * from (values
    ($p$if v_type is null then$p$, $n$if public.book_role_takes(p_role, 'asset') is null then$n$),
    ($p$if a\.account_type <> v_type then$p$,
     $n$perform public.cash_reason_account_check(p_workspace_id, p_role, a.account_type, p_effective_from);
  if not public.book_role_takes(p_role, a.account_type) then$n$)) v(pattern, new) loop
    v_def := pg_temp.place_replace(v_def, v_p.pattern, v_p.new);
    if v_def is null then raise exception 'place not found once: %', v_p.pattern using errcode = 'DKN02'; end if;
  end loop;
  execute v_def;
end
$patch$;

-- ── days ─────────────────────────────────────────────────────────────────
-- Whether a day lies in a period that was closed before the till stood in the books and was not reopened since.
create or replace function public.till_day_left_out(p_workspace_id uuid, p_day date)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.book_periods bp
                  where bp.workspace_id = p_workspace_id and bp.till_left_out and bp.reopened_at is null
                    and p_day between bp.period_from and bp.period_to);
$fn$;

-- The day an entry of the till is booked on: its own day, or, where the books of that day were closed before the entry
-- became final, the day it became final. A closed period never changes, and a later closing moves nothing.
create or replace function public.till_book_day(p_workspace_id uuid, p_day date, p_final_at timestamptz, p_tz text)
returns date language sql stable security definer set search_path = public as $fn$
  with shut as (
    select bp.period_from, bp.period_to from public.book_periods bp
     where bp.workspace_id = p_workspace_id and bp.reopened_at is null and bp.closed_at < p_final_at
  ), late as (select greatest((p_final_at at time zone p_tz)::date, p_day) as day)
  select case when not exists (select 1 from shut where p_day between period_from and period_to) then p_day
              else coalesce((select max(s.period_to) + 1 from shut s where late.day between s.period_from and s.period_to), late.day) end
    from late;
$fn$;

create index if not exists counter_receipts_finalized on public.counter_receipts (workspace_id, finalized_at) where state = 'finalized';
-- the receipt of a payment, looked up by the invoice it pays
create index if not exists counter_receipts_payment_of on public.counter_receipts (workspace_id, source_ref) where kind = 'payment' and state = 'finalized';

-- The sales and corrections of the till for the books of some days, each with its own day, the till it belongs to and the
-- moment it became final for the books: the close of its day, or the end of the day for a till without sessions. No
-- moment: not final yet. Given are the receipts of those days, the whole of every close that reaches into them (an entry
-- knows which part of its close it is), and those of earlier closed periods that became final after the closing: they may
-- be booked in these days. More may come than is booked there; till_book_day decides.
create or replace function public.till_book_receipts(p_workspace_id uuid, p_tz text, p_from date, p_to date)
returns table (id uuid, kind text, number text, currency text, finalized_at timestamptz, day date, total_minor bigint, sale_id uuid,
               session_id uuid, till_name text, site_id uuid, close_id uuid, final_at timestamptz, left_out boolean)
language sql stable security definer set search_path = public as $fn$
  with span as (
    select p_from::timestamp at time zone p_tz as since, (p_to + 1)::timestamp at time zone p_tz as until
  ), shut as materialized (
    select bp.period_from, bp.period_to, bp.closed_at, (bp.period_to + 1)::timestamp at time zone p_tz as over from public.book_periods bp
     where bp.workspace_id = p_workspace_id and bp.reopened_at is null and not bp.till_left_out and bp.period_from < p_from
  ), dated as materialized (
    select r.id, r.till_session_id from span, public.counter_receipts r
     where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.finalized_at >= span.since and r.finalized_at < span.until
    union
    -- a period closed before its last days were over: two days cover every change of the clock
    select r.id, r.till_session_id from shut p join public.counter_receipts r
        on r.workspace_id = p_workspace_id and r.state = 'finalized' and r.finalized_at >= p.closed_at - make_interval(days => 2) and r.finalized_at < p.over
  ), ran as materialized (
    -- the days a session can hold entries of
    select s.id, s.day_close_id, least((s.opened_at at time zone p_tz)::date, c.business_date) as first_day,
           greatest((c.created_datetime at time zone p_tz)::date, c.business_date) as last_day, c.created_datetime as closed_at
      from public.counter_till_sessions s join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
     where s.workspace_id = p_workspace_id
  ), closes as materialized (
    select n.day_close_id as id from ran n where n.first_day <= p_to and n.last_day >= p_from
    union select n.day_close_id from ran n join shut p on n.closed_at > p.closed_at and n.first_day <= p.period_to and n.last_day >= p.period_from
    union select n.day_close_id from ran n join dated d on d.till_session_id = n.id
  ), closed as materialized (
    select r.id from closes k join ran n on n.day_close_id = k.id
      join public.counter_receipts r on r.till_session_id = n.id and r.workspace_id = p_workspace_id and r.state = 'finalized'
  ), wanted as (
    select d.id from dated d union select c.id from closed c
    union select k.id from closed c join public.counter_receipts k on k.workspace_id = p_workspace_id and k.corrects_receipt_id = c.id and k.state = 'finalized'
  )
  select r.id, r.kind, r.number, r.currency, r.finalized_at, d.day, r.total_minor, coalesce(o.id, r.id), s.id, t.name, t.site_id, c.id,
         case when f.at is not null then greatest(f.at, r.finalized_at) end,
         f.at is null or public.till_day_left_out(p_workspace_id, d.day)
    from wanted w
    join public.counter_receipts r on r.id = w.id
    left join public.counter_receipts o on o.workspace_id = r.workspace_id and o.id = r.corrects_receipt_id
    left join public.counter_till_sessions s on s.workspace_id = r.workspace_id and s.id = coalesce(r.till_session_id, o.till_session_id)
    left join public.counter_tills t on t.workspace_id = r.workspace_id and t.id = s.till_id
    left join public.counter_day_closes c on c.workspace_id = r.workspace_id and c.id = s.day_close_id
    cross join lateral (select (r.finalized_at at time zone p_tz)::date as day,
                               ((coalesce(o.finalized_at, r.finalized_at) at time zone p_tz)::date + 1)::timestamp at time zone p_tz as over) d
    cross join lateral (select case when s.id is not null then c.created_datetime when d.over <= now() then d.over end as at) f
   where r.kind in ('sale', 'correction');
$fn$;

-- ── an invoice paid at the till ──────────────────────────────────────────
-- What of one share of a payment was cash and what came another way, as parts provider_clearing_lines takes. The tenders
-- are laid end to end and the share takes its stretch of them, so the shares of a grouping add up to the cent.
create or replace function public.till_receipt_split(p_workspace_id uuid, p_payer_id uuid, p_ledger_id uuid, p_day date, p_from bigint, p_cents bigint)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('role', case when x.kind = 'cash' then 'cash' else 'card_receipts' end,
                                               'provider', x.qualifier, 'cents', x.cents) order by x.part), '[]'::jsonb)
    from (select t.part, t.kind, case when t.kind = 'other' then 'other' end as qualifier,
                 least(p_from + p_cents, sum(t.amount_minor) over w) - greatest(p_from, sum(t.amount_minor) over w - t.amount_minor) as cents
            from public.counter_receipts r
            join public.counter_tenders t on t.workspace_id = r.workspace_id and t.receipt_id = r.id and t.state = 'accepted'
           where r.workspace_id = p_workspace_id and r.kind = 'payment' and r.state = 'finalized' and r.corrects_receipt_id is null
             and r.source_ref = p_payer_id::text and r.frozen #>> '{settles,ledger_id}' = p_ledger_id::text
          window w as (order by t.part)) x
   where x.cents > 0 and not public.till_day_left_out(p_workspace_id, p_day);
$fn$;

do $patch$
begin
  execute pg_temp.anchor_replace(pg_get_functiondef('public.provider_clearing_lines(uuid, date, bigint, jsonb)'::regprocedure),
    $a$public.posting_line(p_issuer_site_id, 'clearing', e ->> 'provider'$a$,
    $n$public.posting_line(p_issuer_site_id, coalesce(e ->> 'role', 'clearing'), e ->> 'provider'$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.invoice_receipts(uuid, date, date)'::regprocedure),
    $a$'cents', h.cents)) else '[]'::jsonb end as clearing,$a$,
    $n$'cents', h.cents))
                -- paid at the till: the cash and the card receipts, also for a grouping
                when s.payment_ledger_id is not null then public.till_receipt_split(p_workspace_id, h.payer_id, s.payment_ledger_id, s.day,
                  (sum(h.cents + h.over_cents) over (partition by h.payer_id, h."position" order by h.invoice_id) - h.cents - h.over_cents)::bigint,
                  h.cents + h.over_cents)
                else '[]'::jsonb end as clearing,$n$);
end
$patch$;

-- ── the money of the drawer beside the sales ─────────────────────────────
-- What moved in the drawers of the closed sessions beside the sales, each with its other side in the drawer: debit above
-- zero. [n] is its place in the entry of the day, [reason] the code of the cash reason a person gave: such a movement
-- goes to the account of the reason where it has one, else where role and qualifier say.
create or replace function public.till_session_moves(p_workspace_id uuid, p_issuer_site_id uuid, p_tz text, p_unassigned boolean)
returns table (close_id uuid, number text, final_at timestamptz, loose boolean, day date, n integer, role text, qualifier text, reason text, amount bigint)
language sql stable security definer set search_path = public as $fn$
  select c.id, c.number, c.created_datetime, t.site_id is null, m.day, m.n, v.role, v.qualifier, v.reason, v.amount
    from public.counter_till_sessions s
    join public.counter_tills t on t.workspace_id = s.workspace_id and t.id = s.till_id
    join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
    cross join lateral (
      select (f.created_datetime at time zone p_tz)::date as day, 4 as n, 'customers' as role, null::text as qualifier, null::text as reason, f.amount_minor as amount
        from public.counter_refunds f where f.workspace_id = p_workspace_id and f.till_session_id = s.id and f.kind = 'cash'
      union all
      select (k.created_datetime at time zone p_tz)::date, 5,
             -- The drawer does not settle the bill, so its payment may be recorded as well: the creditor is not
             -- debited here, the money waits until the two are linked.
             case when k.kind = 'paid_out' and k.reason = 'expense' and k.purchase_document_id is null then 'expenses' else 'clearing' end,
             case when k.purchase_document_id is not null then 'supplier_bill' when not (k.kind = 'paid_out' and k.reason = 'expense') then k.reason end,
             case when k.purchase_document_id is null then k.reason end,
             case when k.kind = 'paid_out' then k.amount_minor else -k.amount_minor end
        from public.counter_cash_entries k where k.workspace_id = p_workspace_id and k.session_id = s.id
      union all
      select c.business_date, 6, 'clearing', 'refused_sale', null, -(o.cash_given_minor - o.change_minor)
        from public.counter_offline_sales o where o.workspace_id = p_workspace_id and o.till_session_id = s.id and o.state = 'refused'
      union all select c.business_date, 7, 'cash_difference', null, null, -s.difference_minor
      union all select c.business_date, 8, 'clearing', 'cash_deposit', null, s.banked_minor) m
    cross join lateral (values (m.role, m.qualifier, m.reason, m.amount), ('cash', null, null, -m.amount)) v(role, qualifier, reason, amount)
   where s.workspace_id = p_workspace_id and m.amount <> 0 and (t.site_id = p_issuer_site_id or (t.site_id is null and p_unassigned));
$fn$;

-- Whether a cash reason has an account of its own on a day. One that names the account its money goes to anyway has none.
create or replace function public.till_reason_has_account(p_issuer_site_id uuid, p_reason text, p_role text, p_qualifier text, p_day date)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (
    select 1 from (select m.account_id from public.book_mappings m
                    where m.issuer_site_id = p_issuer_site_id and m.role = 'cash_reason:' || p_reason and m.effective_from <= p_day
                    order by m.effective_from desc limit 1) own
     where own.account_id is distinct from (
       select m.account_id from public.book_mappings m
        where m.issuer_site_id = p_issuer_site_id and m.effective_from <= p_day and m.role in (p_role, p_role || ':' || p_qualifier)
        order by (m.role = p_role) asc, m.effective_from desc limit 1));
$fn$;

-- ── the entries of the till ──────────────────────────────────────────────
-- The entries of one issuer between two days. 'entries' are the issuer's own; 'unissued' are those of a till without a
-- site on the days on which nobody answers for documents without one: compute_postings counts and names them.
create or replace function public.till_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_country text,
                                                p_tz text, p_currency text, p_unassigned boolean, p_unissued datemultirange)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  e record;
  a record;
  v_lines jsonb;
  v_entry jsonb;
  v_grp text;
  v_entries jsonb[] := '{}';
  v_loose jsonb[] := '{}';
begin
  if not exists (select 1 from public.counter_receipts r where r.workspace_id = p_workspace_id)
     and not exists (select 1 from public.counter_day_closes c where c.workspace_id = p_workspace_id) then
    return '{"entries": [], "unissued": []}'::jsonb;
  end if;
  for e in
    with receipts as materialized (
      select r.*, r.site_id is null as loose from public.till_book_receipts(p_workspace_id, p_tz, p_from, p_to) r
       where not r.left_out and (r.site_id = p_issuer_site_id or (r.site_id is null and p_unassigned))
    ), sales as materialized (
      -- the document of a till without sessions is the first receipt of its day
      select r.*, coalesce(r.close_id, first_value(r.id) over (partition by r.close_id, r.day, r.currency order by r.finalized_at, r.number)) as doc,
             coalesce(c.number, first_value(r.number) over (partition by r.close_id, r.day, r.currency order by r.finalized_at, r.number)) as doc_number,
             max(r.final_at) over (partition by r.close_id, r.day, r.currency) as doc_final_at
        from receipts r left join public.counter_day_closes c on c.id = r.close_id where r.kind = 'sale'
    ), moves (doc, number, final_at, loose, day, currency, n, role, qualifier, reason, amount) as (
      -- Money of the drawer: debit above zero. The key a card payment bears is the reference of that one payment, typed
      -- in at the terminal: it names no provider, so the card receipts are one sum.
      select x.doc, x.doc_number, x.doc_final_at, x.loose, x.day, x.currency, case when t.kind = 'cash' then 1 else 2 end,
             case when t.kind = 'cash' then 'cash' else 'card_receipts' end, case when t.kind = 'other' then 'other' end, null, t.amount_minor
        from sales x join public.counter_tenders t on t.workspace_id = p_workspace_id and t.receipt_id = x.id and t.state = 'accepted'
      union all
      select s.close_id, s.number, s.final_at, s.loose, s.day, p_currency, s.n, s.role, s.qualifier, s.reason, s.amount
        from public.till_session_moves(p_workspace_id, p_issuer_site_id, p_tz, p_unassigned) s
    ), sold as (
      select x.doc, x.doc_number as number, x.doc_final_at as final_at, x.loose, x.day, x.currency, (l.frozen ->> 'vat_percent')::numeric as percent,
             coalesce(nullif(l.frozen ->> 'vat_category', ''), 'S') as category, l.net_minor as net, l.tax_minor as vat,
             coalesce(l.frozen #>> '{commercial,supply}', l.frozen ->> 'supply') = 'goods' as goods
        from sales x join public.counter_receipt_lines l on l.workspace_id = p_workspace_id and l.receipt_id = x.id
    ), parts (doc, number, final_at, loose, day, currency, part) as (
      select g.doc, g.number, g.final_at, g.loose, g.day, g.currency,
             jsonb_build_object('n', g.n, 'role', g.role, 'qualifier', g.qualifier, 'reason', g.reason, 'amount', sum(g.amount))
        from moves g group by g.doc, g.number, g.final_at, g.loose, g.day, g.currency, g.n, g.role, g.qualifier, g.reason having sum(g.amount) <> 0
      union all
      select g.doc, g.number, g.final_at, g.loose, g.day, g.currency,
             jsonb_build_object('n', 3, 'percent', g.percent, 'category', g.category, 'net', sum(g.net), 'vat', sum(g.vat),
                                'goods_net', coalesce(sum(g.net) filter (where g.goods), 0), 'goods_vat', coalesce(sum(g.vat) filter (where g.goods), 0))
        from sold g group by g.doc, g.number, g.final_at, g.loose, g.day, g.currency, g.percent, g.category
      union all
      -- a sale whose tenders do not reach its total leaves the rest owed
      select g.doc, g.number, g.final_at, g.loose, g.day, g.currency, jsonb_build_object('n', 9, 'role', 'customers', 'amount', sum(g.amount))
        from (select s.doc, s.number, s.final_at, s.loose, s.day, s.currency, s.net + s.vat as amount from sold s
              union all select m.doc, m.number, m.final_at, m.loose, m.day, m.currency, -m.amount from moves m) g
       group by g.doc, g.number, g.final_at, g.loose, g.day, g.currency having sum(g.amount) <> 0
    ), days as (
      select p.doc, p.number, p.loose, p.day, p.currency, max(p.final_at) as final_at,
             jsonb_agg(p.part order by (p.part ->> 'n')::int, (p.part ->> 'percent')::numeric desc nulls last, p.part ->> 'category' collate "C",
                       p.part ->> 'role' collate "C" = 'cash', p.part ->> 'role' collate "C", p.part ->> 'qualifier' collate "C") as parts
        from parts p group by p.doc, p.number, p.loose, p.day, p.currency
    )
    select 'till_day' as kind, d.doc, d.number, d.loose, d.day, public.till_book_day(p_workspace_id, d.day, d.final_at, p_tz) as book_day, d.currency, d.parts,
           row_number() over (partition by d.doc order by d.day, d.currency, d.loose) as part,
           (select jsonb_build_object('first', (array_agg(x.number order by x.finalized_at, x.number collate "C"))[1],
                                      'last', (array_agg(x.number order by x.finalized_at desc, x.number collate "C" desc))[1], 'count', count(*))
              from sales x where x.doc = d.doc and x.day = d.day and x.currency = d.currency and x.loose = d.loose having count(*) > 0) as receipts
      from days d
    union all
    -- a correction lowers revenue and tax and leaves the money owed, on the day it was made
    select 'till_correction', r.id, r.number, r.loose, r.day, public.till_book_day(p_workspace_id, r.day, r.final_at, p_tz), r.currency,
           (select jsonb_agg(g.part order by g.percent desc nulls last, g.category collate "C")
              from (select (l.frozen ->> 'vat_percent')::numeric as percent, coalesce(nullif(l.frozen ->> 'vat_category', ''), 'S') as category,
                           jsonb_build_object('percent', (l.frozen ->> 'vat_percent')::numeric, 'category', coalesce(nullif(l.frozen ->> 'vat_category', ''), 'S'),
                             'net', -sum(l.net_minor), 'vat', -sum(l.tax_minor),
                             'goods_net', -coalesce(sum(l.net_minor) filter (where coalesce(l.frozen #>> '{commercial,supply}', l.frozen ->> 'supply') = 'goods'), 0),
                             'goods_vat', -coalesce(sum(l.tax_minor) filter (where coalesce(l.frozen #>> '{commercial,supply}', l.frozen ->> 'supply') = 'goods'), 0)) as part
                      from public.counter_receipt_lines l where l.workspace_id = p_workspace_id and l.receipt_id = r.id group by 1, 2) g)
             || jsonb_build_array(jsonb_build_object('role', 'customers', 'amount', -r.total_minor)), 1, null
      from receipts r where r.kind = 'correction'
    union all
    -- money given back outside a session: another way than cash, or from a drawer that is not counted
    select 'till_refund', f.id, k.number, t.site_id is null, y.day, public.till_book_day(p_workspace_id, y.day, f.created_datetime, p_tz), k.currency,
           jsonb_build_array(jsonb_build_object('role', 'customers', 'amount', f.amount_minor),
             jsonb_build_object('role', case when f.kind = 'cash' then 'cash' else 'card_receipts' end, 'amount', -f.amount_minor,
               'qualifier', case when f.kind <> 'cash' and not exists (select 1 from public.counter_tenders x
                  where x.workspace_id = p_workspace_id and x.receipt_id = o.id and x.state = 'accepted' and x.kind = 'card') then 'other' end)),
           -- all of them bear the number of their correction
           row_number() over (partition by f.receipt_id order by f.created_datetime, f.id), null
      from public.counter_refunds f
      join public.counter_receipts k on k.workspace_id = f.workspace_id and k.id = f.receipt_id
      join public.counter_receipts o on o.workspace_id = k.workspace_id and o.id = k.corrects_receipt_id
      left join public.counter_till_sessions s on s.workspace_id = o.workspace_id and s.id = o.till_session_id
      left join public.counter_tills t on t.workspace_id = s.workspace_id and t.id = s.till_id
      cross join lateral (select (f.created_datetime at time zone p_tz)::date as day) y
     where f.workspace_id = p_workspace_id and (f.kind <> 'cash' or f.till_session_id is null)
       and (t.site_id = p_issuer_site_id or (t.site_id is null and p_unassigned))
    union all
    -- An invoice paid at the till and paid back there stands nowhere among the payments any more: the money came in on
    -- the one day and left on the other. A payment that stands is an entry of the invoice's receipts.
    select case when y.back then 'till_payment_reversed' else 'till_payment' end, i.id, y.number, i.site_id is null, y.day, y.day, i.currency,
           (select jsonb_agg(jsonb_build_object('role', case when x.kind = 'cash' then 'cash' else 'card_receipts' end, 'qualifier',
                               case when x.kind = 'other' then 'other' end, 'amount', case when y.back then -x.amount_minor else x.amount_minor end) order by x.part)
              from public.counter_tenders x where x.workspace_id = p_workspace_id and x.receipt_id = v.payment_receipt_id and x.state = 'accepted')
             || jsonb_build_array(jsonb_build_object('role', 'customers', 'amount', case when y.back then v.amount_minor else -v.amount_minor end)), 1, null
      from public.counter_payment_reversals v
      join public.invoices i on i.id = v.invoice_id
      join public.counter_receipts p on p.id = v.payment_receipt_id
      join public.counter_receipts b on b.id = v.reversal_receipt_id
      cross join lateral (values (false, p.number, (p.finalized_at at time zone p_tz)::date), (true, b.number, (b.finalized_at at time zone p_tz)::date)) y(back, number, day)
     where v.workspace_id = p_workspace_id and i.voided_at is null and (i.site_id = p_issuer_site_id or (i.site_id is null and p_unassigned))
       and not public.till_day_left_out(p_workspace_id, (p.finalized_at at time zone p_tz)::date)
     order by 6, 1, 3, 9
  loop
    if e.book_day not between p_from and p_to or public.till_day_left_out(p_workspace_id, e.day) then continue; end if;
    v_lines := '[]'::jsonb;
    for a in select x.p from jsonb_array_elements(e.parts) with ordinality x(p, n) order by x.n loop
      if a.p ? 'net' then
        v_grp := nullif(public.posting_rate_group(p_country, (a.p ->> 'percent')::numeric, a.p ->> 'category', e.day), '');
        v_lines := v_lines || public.posting_sale_lines(p_issuer_site_id, e.book_day, v_grp, (a.p ->> 'net')::bigint, (a.p ->> 'vat')::bigint, 'vat_output',
          jsonb_build_object('net', a.p -> 'goods_net', 'vat', a.p -> 'goods_vat'));
      elsif a.p ->> 'reason' is not null and public.till_reason_has_account(p_issuer_site_id, a.p ->> 'reason', a.p ->> 'role', a.p ->> 'qualifier', e.book_day) then
        v_lines := v_lines || public.posting_line(p_issuer_site_id, 'cash_reason', a.p ->> 'reason', e.book_day, (a.p ->> 'amount')::bigint, true);
      else
        v_lines := v_lines || public.posting_line(p_issuer_site_id, a.p ->> 'role', a.p ->> 'qualifier', e.book_day, (a.p ->> 'amount')::bigint, true);
      end if;
    end loop;
    if v_lines = '[]'::jsonb then continue; end if;
    v_entry := public.posting_entry(case when e.kind like 'till_payment%' then 'bank' else 'other' end, e.kind, e.book_day, e.doc, e.number, e.currency, v_lines) -> 0;
    if e.part > 1 then v_entry := v_entry || jsonb_build_object('part', e.part); end if;
    if e.receipts is not null then v_entry := v_entry || jsonb_build_object('receipts', e.receipts); end if;
    -- booked later than it was sold: the entry says when that was
    if e.book_day <> e.day then v_entry := v_entry || jsonb_build_object('sold_on', e.day); end if;
    if e.loose and e.book_day <@ p_unissued then v_loose := array_append(v_loose, v_entry); else v_entries := array_append(v_entries, v_entry); end if;
  end loop;
  return jsonb_build_object('entries', to_jsonb(v_entries), 'unissued', to_jsonb(v_loose));
end;
$fn$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.compute_postings(uuid, uuid, date, date)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$  v_unissued datemultirange := '{}';
begin$a$, $n$  v_unissued datemultirange := '{}';
  v_till jsonb; -- the entries of the till, the issuer's own and those without an issuer
begin$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$  if not isempty(v_unissued) then
    select coalesce(array_agg(e.p$a$, $n$  v_till := public.till_postings(p_workspace_id, p_issuer_site_id, p_from, p_to, v_country, v_tz, v_space, v_default, v_unissued);
  v_postings := v_postings || array(select x.e from jsonb_array_elements(v_till -> 'unissued') with ordinality x(e, n) order by x.n);
  if not isempty(v_unissued) then
    select coalesce(array_agg(e.p$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$  v_converted := '{}';
  for v_entry in$a$, $n$  v_postings := v_postings || array(select x.e from jsonb_array_elements(v_till -> 'entries') with ordinality x(e, n) order by x.n);
  v_converted := '{}';
  for v_entry in$n$);
  -- a correction and its refund on one day bear one number: what is left equal keeps the order it was booked in
  v_def := pg_temp.anchor_replace(v_def, $a$coalesce((p ->> 'part')::bigint, 1))
        from unnest(v_postings) p)$a$, $n$coalesce((p ->> 'part')::bigint, 1), z.k)
        from unnest(v_postings) with ordinality z(p, k))$n$);
  execute v_def;
end
$patch$;

-- ── what the books still leave out ───────────────────────────────────────
-- The till's sales and corrections of a period that stand in no entry: days not closed yet, and periods closed before the
-- till stood in the books. till_sales_left_out_v1 goes on counting all of them, for the returns and for installed apps.
create or replace function public.till_sales_not_in_books_v1(p_workspace_id uuid, p_from date, p_to date, p_issuer_site_id uuid default null)
returns table (currency text, sale_count bigint, sale_minor bigint, correction_count bigint, correction_minor bigint)
language plpgsql stable security definer set search_path = public as $fn$
#variable_conflict use_column
declare
  v_tz text;
  v_unassigned boolean;
begin
  -- one of the two rights is enough; without the one, the refusal is about the other
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'exportData') then 'exportData' else 'viewFinances' end,
    null, 'you may not read the books');
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  if p_issuer_site_id is not null and not exists (select 1 from public.sites s where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'unknown issuer' using errcode = 'DKA03', detail = 'issuer_unknown';
  end if;
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  v_unassigned := p_issuer_site_id is not null and public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
  return query
    select r.currency,
           count(*) filter (where r.kind = 'sale'), coalesce(sum(r.total_minor) filter (where r.kind = 'sale'), 0)::bigint,
           count(*) filter (where r.kind = 'correction'), coalesce(sum(r.total_minor) filter (where r.kind = 'correction'), 0)::bigint
      from public.till_book_receipts(p_workspace_id, v_tz, p_from, p_to) r
     where r.left_out and r.day between p_from and p_to
       and (p_issuer_site_id is null or r.site_id = p_issuer_site_id or (r.site_id is null and v_unassigned))
     group by r.currency
     order by r.currency;
end;
$fn$;

-- ── the check of a period ────────────────────────────────────────────────
-- The days at a till that are not closed, as differences, and the entries of a session over midnight, whose close bears
-- another date than their sales, as known points. And what is left on money in transit at the end of the period, from the
-- first day of the till on: by the cash reason without an account, or by what else sent it there.
create or replace function public.period_check_till(p_section jsonb, p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_tz text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_unassigned boolean := public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
  v_open jsonb;
  v_two jsonb;
  v_transit jsonb;
begin
  with mine as materialized (
    select r.* from public.till_book_receipts(p_workspace_id, p_tz, p_from, p_to) r
     where r.kind = 'sale' and r.session_id is not null and r.day between p_from and p_to
       and (r.site_id = p_issuer_site_id or (r.site_id is null and v_unassigned))
  )
  select (select jsonb_agg(jsonb_build_object('reason', 'till_day_open', 'day', g.day, 'till', g.till_name, 'count', g.n, 'currency', g.currency, 'total_cents', g.total)
                           order by g.day, g.till_name collate "C", g.currency)
            from (select m.day, m.till_name, m.currency, count(*) as n, sum(m.total_minor)::bigint as total from mine m
                   where m.close_id is null and not public.till_day_left_out(p_workspace_id, m.day) group by 1, 2, 3) g),
         (select jsonb_agg(jsonb_build_object('reason', 'till_day_other_date', 'number', g.number, 'day', g.day, 'close_day', g.business_date) order by g.day, g.number collate "C")
            from (select distinct c.number, m.day, c.business_date from mine m join public.counter_day_closes c on c.id = m.close_id
                   where c.business_date <> m.day and not m.left_out) g)
    into v_open, v_two;
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('reason', 'till_in_transit', 'cash_reason', g.reason, 'name', r.name, 'waiting', case when g.reason is null then g.qualifier end,
                     'currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id), 'total_cents', g.total))
                   order by g.reason is null, coalesce(g.reason, g.qualifier) collate "C")
    into v_transit
    from (select m.reason, m.qualifier, sum(m.amount)::bigint as total
            from public.till_session_moves(p_workspace_id, p_issuer_site_id, p_tz, v_unassigned) m
           where m.role = 'clearing' and m.day <= p_to and not public.till_day_left_out(p_workspace_id, m.day)
             and public.till_book_day(p_workspace_id, m.day, m.final_at, p_tz) <= p_to
             and (m.reason is null or not public.till_reason_has_account(p_issuer_site_id, m.reason, m.role, m.qualifier,
                                                                         public.till_book_day(p_workspace_id, m.day, m.final_at, p_tz)))
           group by 1, 2 having sum(m.amount) <> 0) g
    left join public.counter_cash_reasons r on r.workspace_id = p_workspace_id and r.code = g.reason and not r.builtin;
  if v_open is not null then
    p_section := p_section || jsonb_build_object('state', 'differences', 'differences', (p_section -> 'differences') || v_open);
  end if;
  if v_two is not null or v_transit is not null then
    p_section := p_section || jsonb_build_object('known', (p_section -> 'known') || coalesce(v_two, '[]') || coalesce(v_transit, '[]'));
  end if;
  return p_section;
end;
$fn$;
do $patch$
begin
  execute pg_temp.anchor_replace(pg_get_functiondef('public.period_check_v1(uuid, uuid, date, date)'::regprocedure),
    $a$public.period_check_postings(p_workspace_id, p_issuer_site_id, p_from, p_to, v_tz, v_utc_days)$a$,
    $n$public.period_check_till(public.period_check_postings(p_workspace_id, p_issuer_site_id, p_from, p_to, v_tz, v_utc_days),
                                                          p_workspace_id, p_issuer_site_id, p_from, p_to, v_tz)$n$);
end
$patch$;

-- ── a connection whose server part was not updated yet ───────────────────
-- Every server applies this file by itself, and its functions are delivered by hand. An accounting-connect from before
-- would send an invoice paid at the till as nothing, or in part. The one that knows the entries says so with every call.

-- The payments that stand on some invoices, or on all of them for null: invoice_standing_payments, which asks it for all,
-- with one more argument, so that one entry does not compute the payments of the whole business.
do $patch$
declare
  v_p record;
  v_def text := pg_get_functiondef('public.invoice_standing_payments(uuid)'::regprocedure);
begin
  for v_p in select * from (values
    ($p$function public\.invoice_standing_payments\(p_workspace_id uuid\)$p$, $n$FUNCTION public.invoice_payments_standing(p_workspace_id uuid, p_payer_ids uuid[])$n$),
    ($p$where m\.workspace_id = p_workspace_id and m\.status <> 'pending'$p$,
     $n$where (p_payer_ids is null or m.invoice_id = any(p_payer_ids)) and m.workspace_id = p_workspace_id and m.status <> 'pending'$n$),
    ($p$where p\.workspace_id = p_workspace_id(\s+\), listed as)$p$,
     $n$where (p_payer_ids is null or p.invoice_id = any(p_payer_ids)) and p.workspace_id = p_workspace_id\1$n$)) v(pattern, new) loop
    v_def := pg_temp.place_replace(v_def, v_p.pattern, v_p.new);
    if v_def is null then raise exception 'place not found once: %', v_p.pattern using errcode = 'DKN02'; end if;
  end loop;
  execute v_def;
end
$patch$;
-- restates 1317
create or replace function public.invoice_standing_payments(p_workspace_id uuid)
returns table(invoice_id uuid, "position" bigint, cents bigint, paid_at timestamptz, moved_money boolean, from_note boolean,
              payment_ledger_id uuid, from_cents bigint, to_cents bigint, received_on date)
language sql stable security definer set search_path = public as $fn$
  select * from public.invoice_payments_standing(p_workspace_id, null);
$fn$;

-- Whether the money of an entry lies elsewhere than on the bank, in whole or in part: every entry of the till, and a
-- receipt of an invoice paid at the till or through a provider. Asked with what a delivery names, the number and the day:
-- where one day holds a payment on the bank and another one, the answer is yes for both. A refund always leaves the bank.
create or replace function public.accounting_entry_off_bank(p_workspace_id uuid, p_kind text, p_number text, p_day date)
returns boolean language sql stable security definer set search_path = public as $fn$
  select p_kind like 'till\_%' or (p_kind = 'receipt' and exists (
    select 1
      from public.invoices i
      join public.workspaces w on w.id = i.workspace_id
      cross join lateral (
        select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')) filter (where bp.days_in_utc), '{}') as utc_days,
               coalesce(bool_or(bp.receipts_summed and bp.reopened_at is null and p_day between bp.period_from and bp.period_to), false) as summed
          from public.book_periods bp where bp.workspace_id = p_workspace_id) b
      cross join lateral public.invoice_payments_standing(p_workspace_id, array[i.id, i.settled_by_invoice_id]) s
      cross join lateral (select public.posting_day(s.paid_at, coalesce(nullif(w.timezone, ''), 'UTC'), b.utc_days) as day) d
     where i.workspace_id = p_workspace_id and i.number = p_number and s.moved_money
       and ((d.day = p_day and public.till_receipt_split(p_workspace_id, s.invoice_id, s.payment_ledger_id, p_day, 0, s.cents) <> '[]'::jsonb)
         -- One entry can hold several payments through a provider: a credit note's, and those of a period filed as one sum.
         or ((d.day = p_day or i.total_cents < 0 or (b.summed and d.day <= p_day)) and s.invoice_id = i.id
             and exists (select 1 from public.payment_intents pi
                          where pi.ledger_entry_id = s.payment_ledger_id and pi.status in ('captured', 'reversed'))))));
$fn$;

-- record_accounting_delivery: a caller that does not say it sends a payment whole to the account of its money is told that
-- somebody else has such an entry in hand, the one answer after which it neither reads back nor sends. The row says why.
do $patch$
declare
  v_p record;
  v_def text := pg_get_functiondef('public.record_accounting_delivery(uuid, text, uuid, date, text, date, date, text, text, jsonb, text, integer)'::regprocedure);
begin
  for v_p in select * from (values
    ($p$v_corr boolean := false;$p$, $n$v_corr boolean := false;
  -- An app from before shows this text as it is, a newer one knows it by the word at its end.
  v_waits constant text := 'This entry waits until the server part of this connection (accounting-connect) has been updated. Nothing was sent. After that, deliver the period again. [older_accounting_connect]';$n$),
    ($p$if d\.id is null then\s+if c\.revoked_at is not null$p$, $n$if d.status is distinct from 'acknowledged'
     and not coalesce(p_remote @> '{"payment_accounts": true}'::jsonb, false)
     and public.accounting_entry_off_bank(c.workspace_id, btrim(p_document_kind), p_document_number, p_event_date) then
    -- A second lock: whoever comes this far without having prepared the entry must not find its send recorded.
    if p_status <> 'generated' then
      raise exception 'this accounting-connect cannot send this entry whole: it has to be updated first'
        using errcode = 'DKA03', detail = 'older_accounting_connect';
    end if;
    if d.id is null then
      d.id := (public.record_accounting_delivery(p_connection_id, p_document_kind, p_document_id, p_event_date, p_document_number, p_period_from,
                 p_period_to, p_payload_sha256, p_status, '{"payment_accounts": true}'::jsonb, '') ->> 'id')::uuid;
    end if;
    -- An outcome nobody knows stays unknown until a readback.
    update public.accounting_deliveries set status = 'failed', error = v_waits
     where id = d.id and status in ('generated', 'failed');
    select * into d from public.accounting_deliveries where id = d.id;
    return public.accounting_delivery_json(d) || jsonb_build_object('outcome', 'in_flight');
  end if;
  if d.id is null then
    if c.revoked_at is not null$n$),
    -- An entry that waited was not sent before.
    ($p$when v_status = 'sent' and d\.status <> 'generated' then 1$p$, $n$when v_status = 'sent' and d.status <> 'generated' and d.error <> v_waits then 1$n$)) v(pattern, new) loop
    v_def := pg_temp.place_replace(v_def, v_p.pattern, v_p.new);
    if v_def is null then raise exception 'place not found once: %', v_p.pattern using errcode = 'DKN02'; end if;
  end loop;
  execute v_def;
end
$patch$;

-- ── the suggested charts ─────────────────────────────────────────────────
-- An account for the cash, the card takings, a difference in the drawer and the cash on its way to the bank, where the
-- usual chart of the country has a number for it. Where the sources agree on none there is no row: the person chooses.
-- And the account a SAF-T file states for the cash, the card takings and the difference, from the official list the other
-- rows of the country come from. Luxembourg's list has one for the cash alone.
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('account_map', '*', 'coa/30-cash', '1900-01-01', '{"format":"coa","role":"cash","account":"1010","label":"Cash in till"}'::jsonb, 'a generic chart numbering, free beside the accounts the shared chart already names: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', '*', 'coa/31-card_receipts', '1900-01-01', '{"format":"coa","role":"card_receipts","account":"1260","label":"Card takings receivable"}'::jsonb, 'a generic chart numbering, free beside the accounts the shared chart already names: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', '*', 'coa/32-cash_difference', '1900-01-01', '{"format":"coa","role":"cash_difference","account":"6910","label":"Cash differences"}'::jsonb, 'a generic chart numbering, free beside the accounts the shared chart already names: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', '*', 'coa/33-clearing_cash_deposit', '1900-01-01', '{"format":"coa","role":"clearing:cash_deposit","account":"1020","label":"Cash in transit"}'::jsonb, 'a generic chart numbering, free beside the accounts the shared chart already names: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'AT', 'coa/30-cash', '1900-01-01', '{"format":"coa","role":"cash","account":"1000","label":"Kasse"}'::jsonb, 'the chart suggested in Austria is the SKR03: DATEV SKR03 2026, 1000 Kasse: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'AT', 'coa/31-card_receipts', '1900-01-01', '{"format":"coa","role":"card_receipts","account":"1363","label":"Geldtransit Kartenzahlungen"}'::jsonb, 'the chart suggested in Austria is the SKR03: DATEV SKR03 2026, 1360 Geldtransit: 1363 is a sub-account of it, as 1360 to 1362 are for the payment providers: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'AT', 'coa/32-cash_difference', '1900-01-01', '{"format":"coa","role":"cash_difference","account":"2300","label":"Sonstige Aufwendungen"}'::jsonb, 'the chart suggested in Austria is the SKR03: DATEV SKR03 2026, 2300 Sonstige Aufwendungen: its use for a difference in the drawer is a suggestion: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'AT', 'coa/33-clearing_cash_deposit', '1900-01-01', '{"format":"coa","role":"clearing:cash_deposit","account":"1364","label":"Geldtransit Kasse und Bank"}'::jsonb, 'the chart suggested in Austria is the SKR03: DATEV SKR03 2026, 1360 Geldtransit: 1364 is a sub-account of it, as 1360 to 1362 are for the payment providers: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'AT', 'saf_t/card_receipts', '1900-01-01', '{"format":"saf_t","role":"card_receipts","account":"2885","label":"Schwebende Geldbewegungen"}'::jsonb, 'BMF Kontenrahmen für SAF-T (EKR_fuer_SAF-T.csv, bmf.gv.at Standard Audit File-Tax, downloaded 2026-11-04): the account of the österreichischer Einheitskontenrahmen a SAF-T AT file states (AccountID_oeEKR) for the accounts of this role (2885 Schwebende Geldbewegungen)', false),
('account_map', 'AT', 'saf_t/cash', '1900-01-01', '{"format":"saf_t","role":"cash","account":"2700","label":"Kassa"}'::jsonb, 'BMF Kontenrahmen für SAF-T (EKR_fuer_SAF-T.csv, bmf.gv.at Standard Audit File-Tax, downloaded 2026-11-04): the account of the österreichischer Einheitskontenrahmen a SAF-T AT file states (AccountID_oeEKR) for the accounts of this role (2700 Kassa)', false),
('account_map', 'AT', 'saf_t/cash_difference', '1900-01-01', '{"format":"saf_t","role":"cash_difference","account":"7840","label":"Verschiedene betriebliche Aufwendungen"}'::jsonb, 'BMF Kontenrahmen für SAF-T (EKR_fuer_SAF-T.csv, bmf.gv.at Standard Audit File-Tax, downloaded 2026-11-04): the account of the österreichischer Einheitskontenrahmen a SAF-T AT file states (AccountID_oeEKR) for the accounts of this role (7840 Verschiedene betriebliche Aufwendungen)', false),
('account_map', 'BE', 'coa/30-cash', '1900-01-01', '{"format":"coa","role":"cash","account":"570","label":"Caisses-espèces"}'::jsonb, 'CNC, annexe 1 of the plan comptable minimum normalisé, 570 Caisses-espèces: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'BE', 'coa/31-card_receipts', '1900-01-01', '{"format":"coa","role":"card_receipts","account":"580002","label":"Virements internes (cartes)"}'::jsonb, 'CNC, annexe 1 of the plan comptable minimum normalisé, 58 Virements internes: the sub-account for cards is practice: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'BE', 'coa/33-clearing_cash_deposit', '1900-01-01', '{"format":"coa","role":"clearing:cash_deposit","account":"580","label":"Virements internes"}'::jsonb, 'CNC, annexe 1 of the plan comptable minimum normalisé, 58 Virements internes: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'CH', 'coa/30-cash', '1900-01-01', '{"format":"coa","role":"cash","account":"1000","label":"Kasse"}'::jsonb, 'Schweizer Kontenrahmen KMU, 1000 Kasse: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'CH', 'coa/31-card_receipts', '1900-01-01', '{"format":"coa","role":"card_receipts","account":"1045","label":"Kreditkarten/Debitkarten"}'::jsonb, 'Schweizer Kontenrahmen KMU, 1045 Kreditkarten/Debitkarten: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'CH', 'coa/32-cash_difference', '1900-01-01', '{"format":"coa","role":"cash_difference","account":"6590","label":"Übriger Verwaltungsaufwand"}'::jsonb, 'Schweizer Kontenrahmen KMU, 6590 Übriger Verwaltungsaufwand, where the posting guide of the chart puts a missing amount in the drawer: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'CH', 'coa/33-clearing_cash_deposit', '1900-01-01', '{"format":"coa","role":"clearing:cash_deposit","account":"1093","label":"Durchlaufkonto Kasse und Bank"}'::jsonb, 'Schweizer Kontenrahmen KMU, 1090 Durchlaufkonto: 1093 is a sub-account of it, as 1090 to 1092 are for the payment providers: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'DE', 'coa/30-cash', '1900-01-01', '{"format":"coa","role":"cash","account":"1000","label":"Kasse"}'::jsonb, 'DATEV SKR03 2026, 1000 Kasse: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'DE', 'coa/31-card_receipts', '1900-01-01', '{"format":"coa","role":"card_receipts","account":"1363","label":"Geldtransit Kartenzahlungen"}'::jsonb, 'DATEV SKR03 2026, 1360 Geldtransit: 1363 is a sub-account of it, as 1360 to 1362 are for the payment providers: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'DE', 'coa/32-cash_difference', '1900-01-01', '{"format":"coa","role":"cash_difference","account":"2300","label":"Sonstige Aufwendungen"}'::jsonb, 'DATEV SKR03 2026, 2300 Sonstige Aufwendungen: its use for a difference in the drawer is a suggestion: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'DE', 'coa/33-clearing_cash_deposit', '1900-01-01', '{"format":"coa","role":"clearing:cash_deposit","account":"1364","label":"Geldtransit Kasse und Bank"}'::jsonb, 'DATEV SKR03 2026, 1360 Geldtransit: 1364 is a sub-account of it, as 1360 to 1362 are for the payment providers: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'ES', 'coa/30-cash', '1900-01-01', '{"format":"coa","role":"cash","account":"570","label":"Caja, euros"}'::jsonb, 'PGC, Real Decreto 1514/2007, 570 Caja, euros: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'ES', 'coa/32-cash_difference', '1900-01-01', '{"format":"coa","role":"cash_difference","account":"659","label":"Otras pérdidas en gestión corriente"}'::jsonb, 'PGC, Real Decreto 1514/2007, 659 Otras pérdidas en gestión corriente: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'FR', 'coa/30-cash', '1900-01-01', '{"format":"coa","role":"cash","account":"531000","label":"Caisse"}'::jsonb, 'Plan de comptes ANC 2026, 53 Caisse: the sub-account is practice: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'FR', 'coa/31-card_receipts', '1900-01-01', '{"format":"coa","role":"card_receipts","account":"511500","label":"Cartes bancaires à encaisser"}'::jsonb, 'Plan de comptes ANC 2026, 511 Valeurs à l''encaissement: the sub-account for cards is practice: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'FR', 'coa/32-cash_difference', '1900-01-01', '{"format":"coa","role":"cash_difference","account":"658000","label":"Pénalités et autres charges"}'::jsonb, 'Plan de comptes ANC 2026, 658 Pénalités et autres charges: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'FR', 'coa/33-clearing_cash_deposit', '1900-01-01', '{"format":"coa","role":"clearing:cash_deposit","account":"580000","label":"Virements internes"}'::jsonb, 'Plan de comptes ANC 2026, 58 Virements internes: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'GB', 'coa/30-cash', '1900-01-01', '{"format":"coa","role":"cash","account":"1235","label":"Cash Register"}'::jsonb, 'Sage 50 standard nominal codes: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'GB', 'coa/31-card_receipts', '1900-01-01', '{"format":"coa","role":"card_receipts","account":"1250","label":"Credit Card Receipts"}'::jsonb, 'Sage 50 standard nominal codes: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'GB', 'coa/32-cash_difference', '1900-01-01', '{"format":"coa","role":"cash_difference","account":"8206","label":"Cash Register Discrepancies"}'::jsonb, 'Sage 50 standard nominal codes: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'IE', 'coa/30-cash', '1900-01-01', '{"format":"coa","role":"cash","account":"1235","label":"Cash Register"}'::jsonb, 'Sage 50 standard nominal codes: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'IE', 'coa/31-card_receipts', '1900-01-01', '{"format":"coa","role":"card_receipts","account":"1250","label":"Credit Card Receipts"}'::jsonb, 'Sage 50 standard nominal codes: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'IE', 'coa/32-cash_difference', '1900-01-01', '{"format":"coa","role":"cash_difference","account":"8206","label":"Cash Register Discrepancies"}'::jsonb, 'Sage 50 standard nominal codes: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'LU', 'coa/30-cash', '1900-01-01', '{"format":"coa","role":"cash","account":"516","label":"Caisse"}'::jsonb, 'Plan comptable normalisé 2020, 516 Caisse: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'LU', 'coa/33-clearing_cash_deposit', '1900-01-01', '{"format":"coa","role":"clearing:cash_deposit","account":"517","label":"Virements internes"}'::jsonb, 'Plan comptable normalisé 2020, 517 Virements internes: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'LU', 'saf_t/cash', '1900-01-01', '{"format":"saf_t","role":"cash","account":"516","label":"Caisse"}'::jsonb, 'Plan comptable normalisé (PCN 2020, Luxembourg): the StandardAccountID a FAIA file states for the accounts of this role; not yet confirmed by an accountant', false),
('account_map', 'NL', 'coa/30-cash', '1900-01-01', '{"format":"coa","role":"cash","account":"1000","label":"Kas"}'::jsonb, 'the common decimal chart, 1000 Kas: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'NL', 'coa/32-cash_difference', '1900-01-01', '{"format":"coa","role":"cash_difference","account":"4920","label":"Kasverschillen"}'::jsonb, 'the common decimal chart, 4920 Kasverschillen: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'NO', 'saf_t/card_receipts', '1900-01-01', '{"format":"saf_t","role":"card_receipts","account":"1570","label":"balanseverdiForOmloepsmiddel"}'::jsonb, 'Skatteetaten SAF-T Financial 1.30, grouping code list næringsspesifikasjon 2025-2026 (github.com/Skatteetaten/saf-t, Grouping Category Code 2025-2026): 1570 Andre kortsiktige krav/fordringer; not yet confirmed by an accountant', false),
('account_map', 'NO', 'saf_t/cash', '1900-01-01', '{"format":"saf_t","role":"cash","account":"1900","label":"balanseverdiForOmloepsmiddel"}'::jsonb, 'Skatteetaten SAF-T Financial 1.30, grouping code list næringsspesifikasjon 2025-2026 (github.com/Skatteetaten/saf-t, Grouping Category Code 2025-2026): 1900 Kontanter; not yet confirmed by an accountant', false),
('account_map', 'NO', 'saf_t/cash_difference', '1900-01-01', '{"format":"saf_t","role":"cash_difference","account":"7700","label":"annenDriftskostnad"}'::jsonb, 'Skatteetaten SAF-T Financial 1.30, grouping code list næringsspesifikasjon 2025-2026 (github.com/Skatteetaten/saf-t, Grouping Category Code 2025-2026): 7700 Andre kostnader; not yet confirmed by an accountant', false),
('account_map', 'PT', 'coa/30-cash', '1900-01-01', '{"format":"coa","role":"cash","account":"11","label":"Caixa"}'::jsonb, 'SNC, Portaria 218/2015, 11 Caixa: the suggested chart names an account for the money of the till; not yet confirmed by an accountant', false),
('account_map', 'RO', 'saf_t/card_receipts', '1900-01-01', '{"format":"saf_t","role":"card_receipts","account":"5125","label":"Activ"}'::jsonb, 'OMFP 1802/2014 chart of accounts as ANAF lists it for D406 (RO_SAFT_SchemaDefCod 16.02.2026, sheet PlanConturiBalSocCom): the synthetic account and its function (Activ, Pasiv, Bifunctional) a D406 file states for the accounts of this role (5125 Sume în curs de decontare)', false),
('account_map', 'RO', 'saf_t/cash', '1900-01-01', '{"format":"saf_t","role":"cash","account":"5311","label":"Activ"}'::jsonb, 'OMFP 1802/2014 chart of accounts as ANAF lists it for D406 (RO_SAFT_SchemaDefCod 16.02.2026, sheet PlanConturiBalSocCom): the synthetic account and its function (Activ, Pasiv, Bifunctional) a D406 file states for the accounts of this role (5311 Casa în lei)', false),
('account_map', 'RO', 'saf_t/cash_difference', '1900-01-01', '{"format":"saf_t","role":"cash_difference","account":"6588","label":"Activ"}'::jsonb, 'OMFP 1802/2014 chart of accounts as ANAF lists it for D406 (RO_SAFT_SchemaDefCod 16.02.2026, sheet PlanConturiBalSocCom): the synthetic account and its function (Activ, Pasiv, Bifunctional) a D406 file states for the accounts of this role (6588 Alte cheltuieli de exploatare)', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

revoke execute on function public.book_role_takes(text, text) from public, anon, authenticated;
revoke execute on function public.cash_reason_account_check(uuid, text, text, date) from public, anon, authenticated;
revoke execute on function public.till_session_moves(uuid, uuid, text, boolean) from public, anon, authenticated;
revoke execute on function public.till_reason_has_account(uuid, text, text, text, date) from public, anon, authenticated;
revoke execute on function public.till_day_left_out(uuid, date) from public, anon, authenticated;
revoke execute on function public.till_book_day(uuid, date, timestamptz, text) from public, anon, authenticated;
revoke execute on function public.till_book_receipts(uuid, text, date, date) from public, anon, authenticated;
revoke execute on function public.till_receipt_split(uuid, uuid, uuid, date, bigint, bigint) from public, anon, authenticated;
revoke execute on function public.till_postings(uuid, uuid, date, date, text, text, text, boolean, datemultirange) from public, anon, authenticated;
revoke execute on function public.invoice_payments_standing(uuid, uuid[]) from public, anon, authenticated;
revoke execute on function public.invoice_standing_payments(uuid) from public, anon, authenticated;
revoke execute on function public.accounting_entry_off_bank(uuid, text, text, date) from public, anon, authenticated;
revoke execute on function public.period_check_till(jsonb, uuid, uuid, date, date, text) from public, anon, authenticated;
revoke execute on function public.till_sales_not_in_books_v1(uuid, date, date, uuid) from public, anon;
grant execute on function public.till_sales_not_in_books_v1(uuid, date, date, uuid) to authenticated;

select public.set_deskilo_schema_version(1495);
