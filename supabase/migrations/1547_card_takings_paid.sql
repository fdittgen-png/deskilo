-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two keys more in what a movement answers, a new kind of entry in the books and of a line in the month's check; an app
-- of the last release goes on reading the cash of the till alone and never takes a card day for cash)
--
-- What the bank pays for card sales closes the card takings of those days. A terminal's takings stand on the account of
-- the card receipts from the day they were sold; one or two days later the bank pays them, often less its charge. The
-- movement is matched with the days it pays, and the charge is booked in the same step.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text
language sql as $$
  select case when position(p_old in p_def) > 0 then replace(p_def, p_old, p_new) end
$$;

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('bank.card_days_offered', 'int', '62'::jsonb, 7, 400, 'days', 'billing', array['platform', 'workspace'], 'workspaceSettings', null, true, null, 'decided 30 Dec 2026: two months, a bank pays within days and a movement is matched within weeks', 'How many days before a movement of the bank the card takings may lie that it is offered to pay.'),
('bank.card_days_unpaid', 'int', '10'::jsonb, 1, 90, 'days', 'billing', array['platform', 'workspace'], 'workspaceSettings', null, true, null, 'decided 30 Dec 2026: ten days, a bank pays within two or three', 'After how many days the check of a period names card takings of the till that the bank has not paid yet.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── what was matched ──────────────────────────────────────────────────────────────────────────────────────────────
-- What a movement took of the card takings of one day of a till. A day has no row of its own: it is the till and the
-- date. A till that is none is the selling without a till. Taking back is a second row with the opposite amount.
create table public.till_card_matches (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  till_id uuid,
  day date not null,
  line_id uuid not null,
  -- below zero for a day on which more was given back by card than sold
  amount_cents bigint not null check (amount_cents <> 0),
  -- the day the money arrived: the date of the entry in the books
  received_on date not null,
  -- the bank's charge booked in the same step, taken back with it
  fee_entry_id uuid,
  original_match_id uuid,
  reason text not null default '' check (char_length(reason) <= 300),
  request_id uuid not null,
  actor_member_id uuid not null,
  unique (workspace_id, id),
  constraint till_card_matches_once unique (original_match_id),
  foreign key (workspace_id, till_id) references public.counter_tills (workspace_id, id),
  foreign key (workspace_id, line_id) references public.bank_statement_lines (workspace_id, id) on delete cascade,
  foreign key (workspace_id, fee_entry_id) references public.bank_line_entries (workspace_id, id),
  foreign key (workspace_id, original_match_id) references public.till_card_matches (workspace_id, id),
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  check ((original_match_id is null) = (reason = ''))
);
select public.ensure_system_columns('till_card_matches');
select public.ensure_table_guards('public.till_card_matches', array['viewFinances', 'issueInvoices', 'recordOutgoingPayments'], null);
create index till_card_matches_day on public.till_card_matches (workspace_id, day);
create index till_card_matches_line on public.till_card_matches (line_id);
create trigger till_card_matches_kept before update on public.till_card_matches
  for each row execute function public.till_match_never_edited();

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('till_card_matches', null);
-- END EXPORT TABLE ROWS

-- ── the card takings of a day ─────────────────────────────────────────────────────────────────────────────────────
-- What each closed day of each till left on the account of the card receipts: sales and invoices paid by card, less what
-- was given back by card. The day is the one of the closing, as its report prints it; selling without a till closes at
-- midnight, and money given back belongs to the day it was given back. Other ways of paying (a voucher, a transfer) and
-- the online services are no money of the terminal; a day the books hold without the till is left out. Only the days from
-- p_from to p_to are read: three years of sales are summed for each session once, not looked at one by one.
create function public.till_card_days(p_workspace_id uuid, p_from date default '-infinity', p_to date default 'infinity')
returns table (till_id uuid, till text, site_id uuid, day date, cents bigint)
language sql stable security definer set search_path to 'public'
as $$
  with zone as materialized (
    select coalesce(nullif(w.timezone, ''), 'UTC') as tz, upper(w.currency_code) as currency, public.workspace_today(w.id) as today,
           exists (select 1 from public.book_periods b where b.workspace_id = w.id and b.till_left_out and b.reopened_at is null) as left_out
      from public.workspaces w where w.id = p_workspace_id
  ), sessions as materialized (
    select s.id, s.till_id, s.opened_at, s.day_close_id, c.business_date
      from public.counter_till_sessions s
      left join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
     where s.workspace_id = p_workspace_id
  ), moves (session_id, own_day, cents, back) as (
    -- the own day of a sale inside a session matters only where a day was left out of the books
    select r.till_session_id,
           case when r.till_session_id is null or (select z.left_out from zone z) then (r.finalized_at at time zone (select z.tz from zone z))::date end,
           sum(t.amount_minor), false
      from public.counter_tenders t
      join public.counter_receipts r on r.id = t.receipt_id
     where t.workspace_id = p_workspace_id and r.workspace_id = p_workspace_id and t.kind = 'card' and t.state = 'accepted' and r.state = 'finalized'
       and r.kind in ('sale', 'payment') and r.corrects_receipt_id is null and upper(r.currency) = (select z.currency from zone z)
       -- a session belongs to the day of its closing; a day to either side is enough for every time zone
       and (r.till_session_id in (select s.id from sessions s where s.business_date between p_from and p_to)
            or (r.till_session_id is null and r.finalized_at >= p_from - 1 and r.finalized_at < p_to + 2))
     group by 1, 2
    union all
    -- an invoice paid by card at the till and paid back there
    select b.till_session_id, (b.finalized_at at time zone (select z.tz from zone z))::date, -t.amount_minor, false
      from public.counter_payment_reversals v
      join public.counter_receipts b on b.workspace_id = v.workspace_id and b.id = v.reversal_receipt_id
      join public.counter_tenders t on t.workspace_id = v.workspace_id and t.receipt_id = v.payment_receipt_id and t.kind = 'card' and t.state = 'accepted'
     where v.workspace_id = p_workspace_id and upper(b.currency) = (select z.currency from zone z)
    union all
    -- money given back another way than cash is card money where the sale was paid by card, as the books have it
    select o.till_session_id, (coalesce(f.happened_at, f.created_datetime) at time zone (select z.tz from zone z))::date, -f.amount_minor, true
      from public.counter_refunds f
      join public.counter_receipts k on k.workspace_id = f.workspace_id and k.id = f.receipt_id
      join public.counter_receipts o on o.workspace_id = k.workspace_id and o.id = k.corrects_receipt_id
     where f.workspace_id = p_workspace_id and f.kind <> 'cash' and upper(k.currency) = (select z.currency from zone z)
       and exists (select 1 from public.counter_tenders x
                    where x.workspace_id = p_workspace_id and x.receipt_id = o.id and x.state = 'accepted' and x.kind = 'card')
  ), placed as (
    select s.till_id, s.business_date, m.back, m.own_day, s.id is not null as in_session, sum(m.cents) as cents
      from moves m left join sessions s on s.id = m.session_id
     group by 1, 2, 3, 4, 5
  ), closed as (
    select p.till_id, case when p.back then p.own_day else coalesce(p.business_date, p.own_day) end as day, p.own_day, p.cents
      from zone z cross join placed p
     where case when p.in_session and not p.back then p.business_date is not null
                -- what is given back waits for the closing of that day where the till is still open
                else not exists (select 1 from sessions x
                                  where x.till_id = p.till_id and x.day_close_id is null
                                    and (x.opened_at at time zone z.tz)::date <= p.own_day)
                     and (p.own_day < z.today
                          or exists (select 1 from sessions x where x.till_id = p.till_id and x.business_date = p.own_day)) end
  )
  select d.till_id, coalesce(t.name, ''), t.site_id, d.day, sum(d.cents)::bigint
    from closed d left join public.counter_tills t on t.workspace_id = p_workspace_id and t.id = d.till_id
   where d.day between p_from and p_to and not case when (select z.left_out from zone z) then public.till_day_left_out(p_workspace_id, d.own_day) else false end
   group by 1, 2, 3, 4;
$$;

-- The days of which the bank has not paid everything, each with what is left of it: worked out, never kept.
create function public.till_cards_left(p_workspace_id uuid, p_from date default '-infinity', p_to date default 'infinity')
returns table (till_id uuid, till text, site_id uuid, day date, left_cents bigint)
language sql stable security definer set search_path to 'public'
as $$
  with paid as (
    select m.till_id, m.day, sum(m.amount_cents) as cents from public.till_card_matches m
     where m.workspace_id = p_workspace_id and m.day between p_from and p_to group by 1, 2
  )
  select d.till_id, d.till, d.site_id, d.day, (d.cents - coalesce(p.cents, 0))::bigint
    from public.till_card_days(p_workspace_id, p_from, p_to) d
    left join paid p on p.till_id is not distinct from d.till_id and p.day = d.day
   where d.cents <> coalesce(p.cents, 0);
$$;

-- The same as a list, the oldest day first.
create function public.till_cards_open(p_workspace_id uuid, p_from date default '-infinity', p_to date default 'infinity') returns jsonb
language sql stable security definer set search_path to 'public'
as $$
  select coalesce(jsonb_agg(jsonb_build_object('till_id', x.till_id, 'till', x.till, 'day', x.day, 'left_cents', x.left_cents)
                            order by x.day, x.till collate "C", x.till_id), '[]'::jsonb)
    from public.till_cards_left(p_workspace_id, p_from, p_to) x;
$$;

-- What a movement has to do with card takings: the days it paid, and those it could pay. The bank pays within days, so
-- the list goes back p_back days from the movement and no further; without p_back nothing is offered.
create function public.bank_line_till_cards(l public.bank_statement_lines, p_open jsonb, p_back int) returns jsonb
language sql stable security definer set search_path to 'public'
as $$
  with line as (
    select greatest(l.booking_date, l.value_date) as day,
           p_back is not null and p_open <> '[]'::jsonb and l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null
             and public.bank_line_status(l) = 'open' and public.bank_line_refunded_cents(l.id) = 0
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id) as open
  )
  select jsonb_build_object(
    'till_cards', coalesce((
        select jsonb_agg(jsonb_build_object('match_id', m.id, 'till_id', m.till_id, 'till', coalesce(t.name, ''), 'day', m.day, 'amount_cents', m.amount_cents)
                         order by m.day, m.id)
          from public.till_card_matches m left join public.counter_tills t on t.workspace_id = m.workspace_id and t.id = m.till_id
         where m.line_id = l.id and m.original_match_id is null
           and not exists (select 1 from public.till_card_matches b where b.original_match_id = m.id)), '[]'::jsonb),
    'till_card_candidates', coalesce((
        select jsonb_agg(d.v order by d.n)
          from line, jsonb_array_elements(p_open) with ordinality d(v, n)
         where line.open and (d.v ->> 'day') collate "C" between (line.day - p_back)::text and line.day::text), '[]'::jsonb));
$$;

-- restates 1497
create or replace function public.bank_line_deposited_cents(p_line_id uuid) returns bigint
language sql stable security definer set search_path to 'public'
as $$
  -- the money of the till a movement carries: cash brought to the bank and card takings
  select (coalesce((select sum(m.amount_cents) from public.till_deposit_matches m where m.line_id = p_line_id), 0)
          + coalesce((select sum(c.amount_cents) from public.till_card_matches c where c.line_id = p_line_id), 0))::bigint;
$$;

-- restates 1497
create or replace function public.bank_line_till_answer(p_line_id uuid) returns jsonb
language sql stable security definer set search_path to 'public'
as $$
  select jsonb_build_object('id', l.id, 'status', public.bank_line_status(l), 'left_cents', public.bank_line_left_cents(l), 'replayed', false)
         || public.bank_line_till_money(l, '[]'::jsonb, false) || public.bank_line_till_cards(l, '[]'::jsonb, null)
    from public.bank_statement_lines l where l.id = p_line_id;
$$;

-- ── matching and taking back ──────────────────────────────────────────────────────────────────────────────────────
-- A movement is what the bank paid for the card takings of p_days: [{till_id, day, left_cents}], left_cents as the person
-- saw it. What the movement brought less than the days hold is the bank's charge (p_fee_cents) or stays open
-- (p_rest_open); without either the difference is refused, and so is a movement that brought more.
create function public.match_bank_line_till_cards_v1(p_line_id uuid, p_days jsonb, p_fee_cents bigint, p_rest_open boolean, p_request_id uuid)
returns jsonb
language plpgsql security definer set search_path to 'public'
as $$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_digest text;
  v_done jsonb;
  v_open bigint;
  v_rest bigint;
  v_category uuid;
  v_fee uuid;
  v_take bigint;
  d record;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(jsonb_build_object('me', v_me, 'line', p_line_id, 'days', p_days, 'fee', p_fee_cents, 'rest', coalesce(p_rest_open, false))::text);
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'match_till_cards', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;

  if v_line.amount_cents <= 0 then
    perform public.refuse('DKB02', '{"field": "line", "reason": "money_out"}'::jsonb, 'money out is no payment of card takings');
  end if;
  if public.bank_line_refunded_cents(v_line.id) > 0 then
    perform public.refuse('DKB01', '{"field": "line", "reason": "supplier_refund"}'::jsonb, 'this movement carries the refund of a supplier: undo that first');
  end if;
  if v_line.state <> 'open' or v_line.payment_ledger_id is not null or public.bank_line_status(v_line) <> 'open' then
    perform public.refuse('DKB01', '{"field": "line", "reason": "not_open"}'::jsonb, 'this movement is not open');
  end if;
  if v_line.currency is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = v_ws) then
    perform public.refuse('DKB02', '{"field": "currency", "reason": "not_the_tills"}'::jsonb, 'the movement is in another currency than the till');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB08', jsonb_build_object('day', v_line.value_date, 'what', 'till_cards'),
      'this movement is dated inside a closed period of the books');
  end if;
  if jsonb_typeof(p_days) is distinct from 'array' or jsonb_array_length(p_days) = 0 then
    perform public.refuse('DKB02', '{"field": "card_days", "reason": "required"}'::jsonb, 'choose the days whose card takings the bank paid');
  end if;
  -- Two people at once: the days are locked in one order, so the second waits here and then reads what the first left.
  for d in select distinct concat_ws(':', 'till_cards', v_ws, coalesce(x.till_id::text, 'none'), x.day) as key
             from jsonb_to_recordset(p_days) x(till_id uuid, day date) order by 1 loop
    perform pg_advisory_xact_lock(hashtextextended(d.key, 0));
  end loop;
  if exists (select 1 from jsonb_to_recordset(p_days) x(till_id uuid, day date, left_cents bigint)
              left join public.till_cards_left(v_ws, (select min(y.day) from jsonb_to_recordset(p_days) y(day date)),
                                                    (select max(y.day) from jsonb_to_recordset(p_days) y(day date))) o on o.till_id is not distinct from x.till_id and o.day = x.day
              where x.left_cents is distinct from o.left_cents or o.left_cents is null)
     or (select count(*) <> count(distinct (coalesce(x.till_id::text, ''), x.day)) from jsonb_to_recordset(p_days) x(till_id uuid, day date)) then
    perform public.refuse('DKB02', '{"field": "card_days", "reason": "changed"}'::jsonb,
      'the card takings of these days changed meanwhile, or somebody matched them: read the list again');
  end if;
  select sum(x.left_cents) into v_open from jsonb_to_recordset(p_days) x(left_cents bigint);
  v_rest := public.bank_line_left_cents(v_line) + coalesce(p_fee_cents, 0);
  if v_rest > v_open then
    perform public.refuse('DKB02', jsonb_build_object('field', 'card_days', 'reason', 'too_much', 'open_cents', v_open, 'over_cents', v_rest - v_open),
      'the movement brought more than these days hold: choose a further day, or book the movement another way');
  end if;
  if v_rest < v_open and not coalesce(p_rest_open, false) then
    perform public.refuse('DKB02', jsonb_build_object('field', 'card_days', 'reason', 'difference', 'short_cents', v_open - v_rest),
      'the movement brought less than these days hold: say whether the difference is the charge of the bank or is still to come');
  end if;

  if p_fee_cents is not null then
    select c.id into v_category from public.expense_categories c
     where c.workspace_id = v_ws and c.code = 'bank_charges' and c.retired_at is null;
    if v_category is null then
      perform public.refuse('DKB02', '{"field": "fee", "reason": "no_bank_charges"}'::jsonb, 'the category for bank charges is not in use: take it into use first');
    end if;
    v_fee := (public.book_bank_line_v1(v_line.id, v_category, null, '', md5(p_request_id::text || ':fee')::uuid, p_fee_cents) ->> 'entry_id')::uuid;
  end if;
  -- days below zero first and whole, then the oldest: what is not enough for all stays open on the latest
  for d in select x.* from jsonb_to_recordset(p_days) x(till_id uuid, day date, left_cents bigint)
            order by x.left_cents > 0, x.day, x.till_id nulls first loop
    v_take := least(d.left_cents, v_rest);
    if v_take <> 0 then
      insert into public.till_card_matches (workspace_id, till_id, day, line_id, amount_cents, received_on, fee_entry_id, request_id, actor_member_id)
      values (v_ws, d.till_id, d.day, v_line.id, v_take, v_line.value_date, v_fee, p_request_id, v_me);
    end if;
    v_rest := v_rest - v_take;
  end loop;
  return public.purchase_request_end(v_ws, p_request_id, 'match_till_cards', v_digest, public.bank_line_till_answer(v_line.id));
end;
$$;

-- Takes back every card day a movement carries, and the charges booked in the same steps.
create function public.unmatch_bank_line_till_cards_v1(p_line_id uuid, p_reason text, p_request_id uuid)
returns jsonb
language plpgsql security definer set search_path to 'public'
as $$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_digest text;
  v_done jsonb;
  v_ids uuid[];
  v_fee uuid;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(v_me::text || p_line_id::text || v_reason);
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'unmatch_till_cards', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;
  if v_reason = '' then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "required"}'::jsonb, 'state why the match is undone');
  end if;
  if char_length(v_reason) > 300 then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "too_long"}'::jsonb, 'the reason is longer than 300 characters');
  end if;
  v_ids := array(select m.id from public.till_card_matches m
                  where m.line_id = v_line.id and m.original_match_id is null
                    and not exists (select 1 from public.till_card_matches b where b.original_match_id = m.id));
  if cardinality(v_ids) = 0 then
    perform public.refuse('DKB01', '{"field": "line", "reason": "no_card_days"}'::jsonb, 'this movement carries no card takings');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB06', jsonb_build_object('day', v_line.value_date, 'what', 'till_cards'),
      'this movement is dated inside a closed period of the books');
  end if;
  insert into public.till_card_matches (workspace_id, till_id, day, line_id, amount_cents, received_on, fee_entry_id, original_match_id, reason, request_id, actor_member_id)
  select m.workspace_id, m.till_id, m.day, m.line_id, -m.amount_cents, m.received_on, m.fee_entry_id, m.id, v_reason, p_request_id, v_me
    from public.till_card_matches m where m.id = any (v_ids) order by m.day, m.id;
  for v_fee in select distinct m.fee_entry_id from public.till_card_matches m where m.id = any (v_ids) and m.fee_entry_id is not null order by 1 loop
    perform public.unbook_bank_line_v1(v_line.id, v_reason, md5(p_request_id::text || v_fee::text)::uuid, v_fee);
  end loop;
  return public.purchase_request_end(v_ws, p_request_id, 'unmatch_till_cards', v_digest, public.bank_line_till_answer(v_line.id));
end;
$$;

-- ── the books ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- restates 1497
create or replace function public.till_deposit_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_currency text, p_unassigned boolean)
returns table (day date, loose boolean, entry jsonb)
language sql stable security definer set search_path to 'public'
as $$
  with arrived as (
    select m.received_on, m.created_datetime, -- real time: the order in which they were written
           m.original_match_id is not null as back, m.id, m.line_id, m.amount_cents,
           'till_deposit' as kind, 'clearing' as role, 'cash_deposit' as qualifier, c.number, c.business_date as till_day, s.till_id
      from public.till_deposit_matches m
      join public.counter_till_sessions s on s.id = m.session_id
      join public.counter_day_closes c on c.id = s.day_close_id
     where m.workspace_id = p_workspace_id and m.received_on between p_from and p_to
    union all
    -- the whole takings leave the card receipts; the charge the bank kept is an entry of its own (bank_line_entries)
    select m.received_on, m.created_datetime, -- real time: the order in which they were written
           m.original_match_id is not null, m.id, m.line_id, m.amount_cents,
           'till_cards', 'card_receipts', null,
           coalesce((select min(c.number collate "C") from public.counter_till_sessions s
                       join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
                      where s.workspace_id = m.workspace_id and s.till_id = m.till_id and c.business_date = m.day), m.day::text), m.day, m.till_id
      from public.till_card_matches m
     where m.workspace_id = p_workspace_id and m.received_on between p_from and p_to
  )
  select a.received_on, t.site_id is null,
         (public.posting_entry('bank', a.kind, a.received_on, a.id, a.number, p_currency,
            public.posting_line(p_issuer_site_id, 'bank', null, a.received_on, a.amount_cents, true)
            || public.posting_line(p_issuer_site_id, a.role, a.qualifier, a.received_on, a.amount_cents, false)) -> 0)
         || jsonb_build_object('value_date', a.received_on)
         || case when bl.reference <> '' then jsonb_build_object('bank_reference', bl.reference) else '{}'::jsonb end
    from arrived a
    join public.bank_statement_lines bl on bl.id = a.line_id
    left join public.counter_tills t on t.workspace_id = p_workspace_id and t.id = a.till_id
   where not public.till_day_left_out(p_workspace_id, a.till_day)
     and (t.site_id = p_issuer_site_id or (t.site_id is null and p_unassigned))
   order by a.received_on, a.created_datetime, a.back, a.number collate "C", a.id;
$$;

-- What the check of a period says of card takings the bank has not paid after the days of the setting: one line, so that a
-- business that never matched its movements reads one sentence and not one for each day. Nothing without bank statements.
create function public.period_check_cards(p_workspace_id uuid, p_issuer_site_id uuid, p_unassigned boolean, p_to date) returns jsonb
language sql stable security definer set search_path to 'public'
as $$
  with late as (
    select x.day, x.left_cents, (select (public.setting_value(p_workspace_id, 'bank.card_days_unpaid') #>> '{}')::int) as days
      from public.till_cards_left(p_workspace_id, p_to => p_to) x
     where (x.site_id = p_issuer_site_id or (x.site_id is null and p_unassigned))
  )
  select case when count(*) > 0 then jsonb_build_array(jsonb_build_object('reason', 'till_cards_unpaid', 'day', min(l.day), 'last_day', max(l.day),
           'count', count(*), 'days', max(l.days), 'total_cents', sum(l.left_cents)::bigint,
           'currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id))) else '[]'::jsonb end
    from late l
   where l.day + l.days < public.workspace_today(p_workspace_id) and public.feature_effective(p_workspace_id, 'bankImport');
$$;

do $patch$
declare
  r record;
  v_new text;
begin
  for r in select * from (values
    ('bank_lines_standing', $a$      from public.till_deposit_matches d join moved m on m.id = d.line_id$a$, $b$      from public.till_deposit_matches d join moved m on m.id = d.line_id
    union all
    select c.line_id, 'deposit', c.amount_cents, false
      from public.till_card_matches c join moved m on m.id = c.line_id$b$),
    ('bank_statement_lines_v1', $a$  v_deposits jsonb;$a$, $b$  v_deposits jsonb;
  v_cards jsonb;
  v_back int;$b$),
    ('bank_statement_lines_v1', $a$  v_deposits := public.till_deposits_open(v_ws);$a$, $b$  v_deposits := public.till_deposits_open(v_ws);
  -- the card days its movements could pay: no day outside is read
  if public.has_permission(v_ws, 'issueInvoices') then
    v_back := (public.setting_value(v_ws, 'bank.card_days_offered') #>> '{}')::int;
    select public.till_cards_open(v_ws, min(greatest(x.booking_date, x.value_date)) - v_back, max(greatest(x.booking_date, x.value_date)))
      into v_cards from public.bank_statement_lines x where x.statement_id = p_statement_id and x.amount_cents > 0;
  end if;$b$),
    ('bank_statement_lines_v1', $a$      || public.bank_line_till_money(l, v_deposits, public.has_permission(v_ws, 'issueInvoices'))$a$,
     $b$      || public.bank_line_till_money(l, v_deposits, public.has_permission(v_ws, 'issueInvoices'))
      || public.bank_line_till_cards(l, coalesce(v_cards, '[]'::jsonb), v_back)$b$),
    ('period_check_till', $a$  return p_section;$a$, $b$  return p_section || jsonb_build_object('known', (p_section -> 'known')
    || public.period_check_cards(p_workspace_id, p_issuer_site_id, v_unassigned, p_to));$b$)
  ) as p(fn, old, new) loop
    v_new := pg_temp.anchor_replace(pg_get_functiondef(('public.' || r.fn)::regproc), r.old, r.new);
    if v_new is null then
      raise exception '% is not the function this patch was written for: %', r.fn, r.old using errcode = 'P0001';
    end if;
    execute v_new;
  end loop;
end
$patch$;

revoke execute on function public.bank_line_deposited_cents(uuid) from public, anon, authenticated;
revoke execute on function public.bank_line_till_answer(uuid) from public, anon, authenticated;
revoke execute on function public.till_deposit_postings(uuid, uuid, date, date, text, boolean) from public, anon, authenticated;
revoke execute on function public.till_card_days(uuid, date, date) from public, anon, authenticated;
revoke execute on function public.till_cards_left(uuid, date, date) from public, anon, authenticated;
revoke execute on function public.till_cards_open(uuid, date, date) from public, anon, authenticated;
revoke execute on function public.bank_line_till_cards(public.bank_statement_lines, jsonb, int) from public, anon, authenticated;
revoke execute on function public.period_check_cards(uuid, uuid, boolean, date) from public, anon, authenticated;
revoke execute on function public.match_bank_line_till_cards_v1(uuid, jsonb, bigint, boolean, uuid) from public, anon;
revoke execute on function public.unmatch_bank_line_till_cards_v1(uuid, text, uuid) from public, anon;
grant execute on function public.match_bank_line_till_cards_v1(uuid, jsonb, bigint, boolean, uuid) to authenticated;
grant execute on function public.unmatch_bank_line_till_cards_v1(uuid, text, uuid) to authenticated;

insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason) values
('till_card_matches', 'actor_member_id', 'stays', null, 'says who did it, not whose it is');
select public.member_column_guards_set();

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1547);
