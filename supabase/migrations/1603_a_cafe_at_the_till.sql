-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a mark of a service, two settings, one more way of paying; an app of the last release sells and pays as before, as no business has
-- either in use before it is switched on in an app that knows them)
--
-- A cafe sells what it makes, and takes meal vouchers.
--   * A service can have a key at the till (services.at_till): a coffee or a dish is made on the spot, is never counted and has no stock.
--   * counter.meal_vouchers: a sale can be paid in part or whole by meal voucher, a way of paying of its own beside cash, card and other.
--     Nothing is given back as change on it, and what it paid goes back to it and no other way.
--   * What the company behind the vouchers owes stands on the account of the card receipts, or on one of its own
--     (card_receipts:meal_voucher), until a movement of the bank pays it. Its days are matched like card takings, each kind by itself, and
--     the check of a period names them after bank.meal_voucher_days_unpaid.

-- the text p_def with p_old replaced by p_new; nothing where p_old does not stand in it exactly once
create or replace function pg_temp.cafe_replace(p_def text, p_old text, p_new text) returns text language sql immutable as $fn$
  select case when length(p_def) - length(replace(p_def, p_old, '')) = length(p_old) then replace(p_def, p_old, p_new) end;
$fn$;

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('bank.meal_voucher_days_unpaid', 'int', '45'::jsonb, 1, 365, 'days', 'billing', array['platform', 'workspace'], 'workspaceSettings', null, true, null, 'decided 2 Jan 2027: forty-five days, vouchers are sent in once a month and paid some weeks later (#5933)', 'After how many days the check of a period names meal vouchers of the till that the company behind them has not paid yet.'),
('counter.meal_vouchers', 'bool', 'false'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'a cafe sells what it makes, and takes meal vouchers (#5933)', 'Whether a sale at the till can be paid by meal voucher, beside cash and card. Nothing is given back as change on a voucher.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── a service at the till ─────────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (what the till shows is no secret)
alter table public.services add column at_till boolean not null default false;
comment on column public.services.at_till is 'The service has a key at the till. An article of the stock has one by being for sale.';

-- restates 1422
CREATE OR REPLACE FUNCTION public.service_saved_columns()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['name', 'price_cents', 'active', 'vat_rate_id', 'supply_class',
               'description', 'duration_minutes', 'category_id', 'is_public',
               'offer_unit', 'offer_resource', 'offer_party_size', 'offer_eligibility', 'offer_fees_cents',
               'offered_as', 'usual_capacity', 'level', 'room_kind', 'delivery', 'session_join',
               'session_buffer_before_minutes', 'session_buffer_after_minutes', 'session_step_minutes', 'session_deposit_percent',
               'promo_price_cents', 'promo_from', 'promo_until', 'at_till'];
$function$;
revoke execute on function public.service_saved_columns() from public, anon, authenticated;

-- a saved configuration carries it
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('tables.services[].at_till', '{"entity":"services","type":"boolean","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- ── a way of paying of its own ────────────────────────────────────────────────────────────────────────────────────
alter table public.counter_tenders drop constraint counter_tenders_kind_check;
alter table public.counter_tenders add constraint counter_tenders_kind_check check (kind in ('cash', 'card', 'meal_voucher', 'other'));
alter table public.counter_refunds drop constraint counter_refunds_kind_check;
alter table public.counter_refunds add constraint counter_refunds_kind_check check (kind in ('cash', 'meal_voucher', 'other'));
-- audience: all row readers (which takings a movement paid, read with its amount)
alter table public.till_card_matches add column kind text not null default 'card'
  constraint till_card_matches_kind_check check (kind in ('card', 'meal_voucher'));

-- What of a refund goes back to the vouchers of the sale and what another way: each up to what was paid that way.
create function public.counter_refund_vouchers_require(p_workspace_id uuid, p_sale_id uuid, p_refunds jsonb) returns void
language plpgsql security definer set search_path = public as $fn$
declare
  v_total bigint;
  v_voucher bigint;
  v_back bigint;
  v_back_other bigint;
  v_now bigint;
  v_now_other bigint;
begin
  select coalesce(sum(t.amount_minor), 0) into v_voucher from public.counter_tenders t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_sale_id and t.state = 'accepted' and t.kind = 'meal_voucher';
  select coalesce(sum((x ->> 'amount_minor')::bigint) filter (where x ->> 'kind' = 'meal_voucher'), 0),
         coalesce(sum((x ->> 'amount_minor')::bigint) filter (where x ->> 'kind' <> 'meal_voucher'), 0) into v_now, v_now_other
    from jsonb_array_elements(p_refunds) x;
  if v_voucher = 0 and v_now = 0 then return; end if;
  -- two corrections of one sale refunded at once: the second waits here and reads what the first gave back
  select r.total_minor into v_total from public.counter_receipts r where r.workspace_id = p_workspace_id and r.id = p_sale_id for update;
  select coalesce(sum(f.amount_minor) filter (where f.kind = 'meal_voucher'), 0), coalesce(sum(f.amount_minor) filter (where f.kind <> 'meal_voucher'), 0)
    into v_back, v_back_other
    from public.counter_refunds f join public.counter_receipts k on k.workspace_id = f.workspace_id and k.id = f.receipt_id
   where f.workspace_id = p_workspace_id and k.corrects_receipt_id = p_sale_id;
  if v_back + v_now > v_voucher then
    perform public.refuse('DKL08', jsonb_build_object('reason', 'refund_voucher', 'left', (v_voucher - v_back)::text),
      'more goes back to the vouchers than they paid');
  end if;
  if v_back_other + v_now_other > v_total - v_voucher then
    perform public.refuse('DKL08', jsonb_build_object('reason', 'refund_voucher_first', 'left', greatest(v_total - v_voucher - v_back_other, 0)::text),
      'what a voucher paid goes back to the voucher');
  end if;
end;
$fn$;
revoke execute on function public.counter_refund_vouchers_require(uuid, uuid, jsonb) from public, anon, authenticated;


-- ── what the vouchers brought, until the bank has it ──────────────────────────────────────────────────────────────
-- Card takings and vouchers of a day stand side by side, each kind a row of its own, read in one pass.
drop function public.till_cards_left(uuid, date, date);
drop function public.till_card_days(uuid, date, date);
create FUNCTION public.till_card_days(p_workspace_id uuid, p_from date DEFAULT '-infinity'::date, p_to date DEFAULT 'infinity'::date)
 RETURNS TABLE(till_id uuid, till text, site_id uuid, day date, kind text, cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with zone as materialized (
    select coalesce(nullif(w.timezone, ''), 'UTC') as tz, upper(w.currency_code) as currency, public.workspace_today(w.id) as today,
           exists (select 1 from public.book_periods b where b.workspace_id = w.id and b.till_left_out and b.reopened_at is null) as left_out
      from public.workspaces w where w.id = p_workspace_id
  ), sessions as materialized (
    select s.id, s.till_id, s.opened_at, s.day_close_id, c.business_date
      from public.counter_till_sessions s
      left join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
     where s.workspace_id = p_workspace_id
  ), moves (session_id, own_day, kind, cents, back) as (
    -- the own day of a sale inside a session matters only where a day was left out of the books
    select r.till_session_id,
           case when r.till_session_id is null or (select z.left_out from zone z) then (r.finalized_at at time zone (select z.tz from zone z))::date end,
           t.kind, sum(t.amount_minor), false
      from public.counter_tenders t
      join public.counter_receipts r on r.id = t.receipt_id
     where t.workspace_id = p_workspace_id and r.workspace_id = p_workspace_id and t.kind in ('card', 'meal_voucher') and t.state = 'accepted' and r.state = 'finalized'
       and r.kind in ('sale', 'payment') and r.corrects_receipt_id is null and upper(r.currency) = (select z.currency from zone z)
       -- a session belongs to the day of its closing; a day to either side is enough for every time zone
       and (r.till_session_id in (select s.id from sessions s where s.business_date between p_from and p_to)
            or (r.till_session_id is null and r.finalized_at >= p_from - 1 and r.finalized_at < p_to + 2))
     group by 1, 2, 3
    union all
    -- an invoice paid by card at the till and paid back there
    select b.till_session_id, (b.finalized_at at time zone (select z.tz from zone z))::date, 'card', -t.amount_minor, false
      from public.counter_payment_reversals v
      join public.counter_receipts b on b.workspace_id = v.workspace_id and b.id = v.reversal_receipt_id
      join public.counter_tenders t on t.workspace_id = v.workspace_id and t.receipt_id = v.payment_receipt_id and t.kind = 'card' and t.state = 'accepted'
     where v.workspace_id = p_workspace_id and upper(b.currency) = (select z.currency from zone z)
    union all
    -- what a voucher paid goes back to the voucher; other money than cash is card money where the sale was paid by card, as the books have it
    select o.till_session_id, (coalesce(f.happened_at, f.created_datetime) at time zone (select z.tz from zone z))::date,
           case when f.kind = 'meal_voucher' then 'meal_voucher' else 'card' end, -f.amount_minor, true
      from public.counter_refunds f
      join public.counter_receipts k on k.workspace_id = f.workspace_id and k.id = f.receipt_id
      join public.counter_receipts o on o.workspace_id = k.workspace_id and o.id = k.corrects_receipt_id
     where f.workspace_id = p_workspace_id and f.kind <> 'cash' and upper(k.currency) = (select z.currency from zone z)
       and (f.kind = 'meal_voucher'
            or exists (select 1 from public.counter_tenders x
                        where x.workspace_id = p_workspace_id and x.receipt_id = o.id and x.state = 'accepted' and x.kind = 'card'))
  ), placed as (
    select s.till_id, s.business_date, m.back, m.own_day, s.id is not null as in_session, m.kind, sum(m.cents) as cents
      from moves m left join sessions s on s.id = m.session_id
     group by 1, 2, 3, 4, 5, 6
  ), closed as (
    select p.till_id, case when p.back then p.own_day else coalesce(p.business_date, p.own_day) end as day, p.own_day, p.kind, p.cents
      from zone z cross join placed p
     where case when p.in_session and not p.back then p.business_date is not null
                -- what is given back waits for the closing of that day where the till is still open
                else not exists (select 1 from sessions x
                                  where x.till_id = p.till_id and x.day_close_id is null
                                    and (x.opened_at at time zone z.tz)::date <= p.own_day)
                     and (p.own_day < z.today
                          or exists (select 1 from sessions x where x.till_id = p.till_id and x.business_date = p.own_day)) end
  )
  select d.till_id, coalesce(t.name, ''), t.site_id, d.day, d.kind, sum(d.cents)::bigint
    from closed d left join public.counter_tills t on t.workspace_id = p_workspace_id and t.id = d.till_id
   where d.day between p_from and p_to and not case when (select z.left_out from zone z) then public.till_day_left_out(p_workspace_id, d.own_day) else false end
   group by 1, 2, 3, 4, 5;
$function$;
create FUNCTION public.till_cards_left(p_workspace_id uuid, p_from date DEFAULT '-infinity'::date, p_to date DEFAULT 'infinity'::date)
 RETURNS TABLE(till_id uuid, till text, site_id uuid, day date, kind text, left_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with paid as (
    select m.till_id, m.day, m.kind, sum(m.amount_cents) as cents from public.till_card_matches m
     where m.workspace_id = p_workspace_id and m.day between p_from and p_to group by 1, 2, 3
  )
  select d.till_id, d.till, d.site_id, d.day, d.kind, (d.cents - coalesce(p.cents, 0))::bigint
    from public.till_card_days(p_workspace_id, p_from, p_to) d
    left join paid p on p.till_id is not distinct from d.till_id and p.day = d.day and p.kind = d.kind
   where d.cents <> coalesce(p.cents, 0);
$function$;
revoke execute on function public.till_card_days(uuid, date, date) from public, anon, authenticated;
revoke execute on function public.till_cards_left(uuid, date, date) from public, anon, authenticated;
CREATE OR REPLACE FUNCTION public.till_cards_open(p_workspace_id uuid, p_from date DEFAULT '-infinity'::date, p_to date DEFAULT 'infinity'::date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('till_id', x.till_id, 'till', x.till, 'day', x.day, 'kind', x.kind, 'left_cents', x.left_cents)
                            order by x.day, x.till collate "C", x.till_id, x.kind), '[]'::jsonb)
    from public.till_cards_left(p_workspace_id, p_from, p_to) x;
$function$;
revoke execute on function public.till_cards_open(uuid, date, date) from public, anon, authenticated;
CREATE OR REPLACE FUNCTION public.bank_line_till_cards(l bank_statement_lines, p_open jsonb, p_back integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with line as (
    select greatest(l.booking_date, l.value_date) as day,
           p_back is not null and p_open <> '[]'::jsonb and l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null
             and public.bank_line_status(l) = 'open' and public.bank_line_refunded_cents(l.id) = 0
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id) as open
  )
  select jsonb_build_object(
    'till_cards', coalesce((
        select jsonb_agg(jsonb_build_object('match_id', m.id, 'till_id', m.till_id, 'till', coalesce(t.name, ''), 'day', m.day, 'kind', m.kind, 'amount_cents', m.amount_cents)
                         order by m.day, m.id)
          from public.till_card_matches m left join public.counter_tills t on t.workspace_id = m.workspace_id and t.id = m.till_id
         where m.line_id = l.id and m.original_match_id is null
           and not exists (select 1 from public.till_card_matches b where b.original_match_id = m.id)), '[]'::jsonb),
    'till_card_candidates', coalesce((
        select jsonb_agg(d.v order by d.n)
          from line, jsonb_array_elements(p_open) with ordinality d(v, n)
         where line.open and (d.v ->> 'day') collate "C" between (line.day - p_back)::text and line.day::text), '[]'::jsonb));
$function$;
revoke execute on function public.bank_line_till_cards(public.bank_statement_lines, jsonb, int) from public, anon, authenticated;
CREATE OR REPLACE FUNCTION public.period_check_cards(p_workspace_id uuid, p_issuer_site_id uuid, p_unassigned boolean, p_to date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with late as (
    select x.day, x.left_cents, x.kind = 'meal_voucher' as voucher,
           case when x.kind = 'meal_voucher' then (select (public.setting_value(p_workspace_id, 'bank.meal_voucher_days_unpaid') #>> '{}')::int)
                else (select (public.setting_value(p_workspace_id, 'bank.card_days_unpaid') #>> '{}')::int) end as days
      from public.till_cards_left(p_workspace_id, p_to => p_to) x
     where (x.site_id = p_issuer_site_id or (x.site_id is null and p_unassigned))
  )
  select coalesce(jsonb_agg(g.finding order by g.voucher), '[]'::jsonb) from (
  select l.voucher, jsonb_build_object('reason', case when l.voucher then 'till_vouchers_unpaid' else 'till_cards_unpaid' end, 'day', min(l.day),
           'last_day', max(l.day), 'count', count(*), 'days', max(l.days), 'total_cents', sum(l.left_cents)::bigint,
           'currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id)) as finding
    from late l
   where l.day + l.days < public.workspace_today(p_workspace_id) and public.feature_effective(p_workspace_id, 'bankImport')
   group by l.voucher) g;
$function$;
revoke execute on function public.period_check_cards(uuid, uuid, boolean, date) from public, anon, authenticated;

-- ── where a way of paying is asked, booked and matched ────────────────────────────────────────────────────────────
do $patch$
declare
  r record;
  v_new text;
begin
  for r in select * from (values
    ('save_service_v1', $a$'supply_class', 'is_public'] loop$a$,
     $b$'supply_class', 'is_public', 'at_till'] loop$b$),
    ('save_service_v1', $a$promo_until = v_new.promo_until
$a$,
     $b$promo_until = v_new.promo_until,
         at_till = v_new.at_till
$b$),
    ('configuration_row_spec', $a$"session_join","offer_unit"$a$,
     $b$"session_join","at_till","offer_unit"$b$),
    ('counter_receipt_issue', $a$    if v_kind is null or v_kind not in ('cash', 'other') then
      raise exception 'this tender is not taken here' using errcode = 'DKL06', detail = 'tender_kind';
    end if;$a$,
     $b$    if v_kind is null or v_kind not in ('cash', 'meal_voucher', 'other') then
      raise exception 'this tender is not taken here' using errcode = 'DKL06', detail = 'tender_kind';
    end if;
    -- asked before the card was charged, never again once it paid
    if v_kind = 'meal_voucher' and not p_paid and (public.setting_value(p_workspace_id, 'counter.meal_vouchers') #>> '{}')::boolean is not true then
      raise exception 'this business takes no meal vouchers' using errcode = 'DKL06', detail = 'meal_vouchers_off';
    end if;$b$),
    ('counter_refund_v1', $a$not in ('cash', 'other')$a$,
     $b$not in ('cash', 'meal_voucher', 'other')$b$),
    ('counter_refund_v1', $a$  -- a second person where the business asks for one,$a$,
     $b$  perform public.counter_refund_vouchers_require(p_workspace_id, v_rec.corrects_receipt_id, p_refunds);
  -- a second person where the business asks for one,$b$),
    ('counter_tse_begin_v1', $a$not in ('cash', 'card', 'other')$a$,
     $b$not in ('cash', 'card', 'meal_voucher', 'other')$b$),
    ('till_postings', $a$case when t.kind = 'other' then 'other' end, null, t.amount_minor$a$,
     $b$case when t.kind in ('meal_voucher', 'other') then t.kind end, null, t.amount_minor$b$),
    ('till_postings', $a$'qualifier', case when f.kind <> 'cash' and not$a$,
     $b$'qualifier', case when f.kind = 'meal_voucher' then f.kind when f.kind <> 'cash' and not$b$),
    ('till_deposit_postings', $a$'till_cards', 'card_receipts', null,$a$,
     $b$'till_cards', 'card_receipts', case when m.kind = 'meal_voucher' then m.kind end,$b$),
    ('match_bank_line_till_cards_v1', $a$jsonb_to_recordset(p_days) x(till_id uuid, day date, left_cents bigint)
              left join$a$,
     $b$jsonb_to_recordset(p_days) x(till_id uuid, day date, kind text, left_cents bigint)
              left join$b$),
    ('match_bank_line_till_cards_v1', $a$o on o.till_id is not distinct from x.till_id and o.day = x.day
$a$,
     $b$o
                     on o.till_id is not distinct from x.till_id and o.day = x.day and o.kind = coalesce(x.kind, 'card')
$b$),
    ('match_bank_line_till_cards_v1', $a$(select count(*) <> count(distinct (coalesce(x.till_id::text, ''), x.day)) from jsonb_to_recordset(p_days) x(till_id uuid, day date))$a$,
     $b$(select count(*) <> count(distinct (coalesce(x.till_id::text, ''), x.day, coalesce(x.kind, 'card'))) from jsonb_to_recordset(p_days) x(till_id uuid, day date, kind text))$b$),
    ('match_bank_line_till_cards_v1', $a$for d in select x.* from jsonb_to_recordset(p_days) x(till_id uuid, day date, left_cents bigint)
            order by x.left_cents > 0, x.day, x.till_id nulls first loop$a$,
     $b$for d in select x.* from jsonb_to_recordset(p_days) x(till_id uuid, day date, kind text, left_cents bigint)
            order by x.left_cents > 0, x.day, x.till_id nulls first, x.kind nulls first loop$b$),
    ('match_bank_line_till_cards_v1', $a$(workspace_id, till_id, day, line_id, amount_cents, received_on, fee_entry_id, request_id, actor_member_id)
      values (v_ws, d.till_id, d.day,$a$,
     $b$(workspace_id, till_id, day, kind, line_id, amount_cents, received_on, fee_entry_id, request_id, actor_member_id)
      values (v_ws, d.till_id, d.day, coalesce(d.kind, 'card'),$b$),
    ('unmatch_bank_line_till_cards_v1', $a$(workspace_id, till_id, day, line_id, amount_cents,$a$,
     $b$(workspace_id, till_id, day, kind, line_id, amount_cents,$b$),
    ('unmatch_bank_line_till_cards_v1', $a$m.till_id, m.day, m.line_id,$a$,
     $b$m.till_id, m.day, m.kind, m.line_id,$b$)
  ) as p(fn, old, new) loop
    v_new := pg_temp.cafe_replace(pg_get_functiondef(('public.' || r.fn)::regproc), r.old, r.new);
    if v_new is null then
      raise exception '% is not the function this patch was written for: %', r.fn, r.old using errcode = 'P0001';
    end if;
    execute v_new;
  end loop;
end
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1603);
