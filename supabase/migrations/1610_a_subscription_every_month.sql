-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release sells a monthly membership at the desk as before and gets the same answer; the start it cannot
-- send is today. A client's purchase from such an app, which names no month, buys one month that ends by itself)
--
-- A membership with a price is a monthly subscription. Until now its sale wrote one invoice and one membership without an
-- end, and the monthly subscriptions of 1079 were opened by nobody. Now the sale, at the desk and by the client, opens the
-- subscription and bills its first month in the same step; the night run bills each further month once. A client's purchase
-- goes on month by month only when the app says that it showed the monthly terms.
--   * Calendar months of the business. Whoever buys on the 20th pays the whole month; the desk may start on the first of
--     the next month instead, and its invoice is written at the sale.
--   * The first month waits for its money like every sale, and no further month is billed before it is paid or sold on
--     credit. A further month may be used at once and pays for no new booking while a month of the subscription up to it is
--     past its due date and unpaid; what was booked stays.
--   * A subscription ends with its sale: when the first month was given back or released without a payment, or the client
--     withdrew. A withdrawal also takes back the later months billed in advance and not used, and credits their invoices.
--   * The client ends the own subscription at the end of the month that runs, without a reason; whoever leaves ends it the
--     same way. Months billed in advance that begin after the end and were not used end too, and their invoices are credited.
-- No existing row is touched: a membership sold before stays as it is.

create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text) returns text language plpgsql as $fn$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$fn$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- ── one month ─────────────────────────────────────────────────────────
-- Whether the holding [p_entitlement] is a further month of a subscription: one with a month before it.
create function public.session_month_renewed(p_entitlement uuid) returns boolean
language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.session_subscription_periods me
                   join public.session_subscription_periods p on p.subscription_id = me.subscription_id and p.period < me.period
                  where me.entitlement_id = p_entitlement)
$fn$;
revoke execute on function public.session_month_renewed(uuid) from public, anon, authenticated;
comment on function public.session_month_renewed(uuid) is 'Whether a holding is a further month of a monthly subscription.';

-- Whether the sale of the subscription [p_subscription] was undone: the client withdrew, its first month was given back or
-- released without a payment, or none of its months counts any more.
create function public.session_subscription_undone(p_subscription uuid) returns boolean
language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.session_subscription_periods p
                   join public.session_withdrawal_notices n on n.entitlement_id = p.entitlement_id
                   join public.session_entitlements e on e.id = p.entitlement_id
                  where p.subscription_id = p_subscription and e.state = 'revoked')
      or exists (select 1 from public.session_subscription_periods p
                   join public.session_entitlements e on e.id = p.entitlement_id
                  where p.subscription_id = p_subscription and e.state = 'revoked' and not public.session_month_renewed(e.id)
                    and not exists (select 1 from public.invoice_paid_answer(p.invoice_id) a where a.whole or a.given_up))
      or (exists (select 1 from public.session_subscription_periods p where p.subscription_id = p_subscription)
          and not exists (select 1 from public.session_subscription_periods p
                            join public.session_entitlements e on e.id = p.entitlement_id
                           where p.subscription_id = p_subscription and e.state <> 'revoked'))
$fn$;
revoke execute on function public.session_subscription_undone(uuid) from public, anon, authenticated;
comment on function public.session_subscription_undone(uuid) is 'Whether the sale of a monthly subscription was undone, so that it ends.';

-- Whether the first month of [p_subscription] still waits for its money, a place that is only held included.
create function public.session_subscription_waits(p_subscription uuid) returns boolean
language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.session_subscription_periods p
                   join public.session_entitlements e on e.id = p.entitlement_id
                  where p.subscription_id = p_subscription and e.state = 'pending' and not public.session_month_renewed(e.id))
$fn$;
revoke execute on function public.session_subscription_waits(uuid) from public, anon, authenticated;
comment on function public.session_subscription_waits(uuid) is 'Whether the first month of a monthly subscription is not paid yet.';

-- Whether the further month [p_entitlement] pays for no new booking now: the first month still waits for its money, the
-- subscription ended with its sale, or a month up to this one is past its due date and unpaid. A month that stands after the
-- end, because something was booked with it, is invoiced and goes on paying. The
-- first month itself follows its own state, and sold on credit it holds nobody back. Nothing is kept about it, so a payment
-- opens the bookings again at once.
create function public.session_month_held_back(p_workspace_id uuid, p_entitlement uuid) returns boolean
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me public.session_subscription_periods;
  v_s public.session_subscriptions;
begin
  if not public.session_month_renewed(p_entitlement) then return false; end if;
  select * into v_me from public.session_subscription_periods p where p.entitlement_id = p_entitlement;
  select * into v_s from public.session_subscriptions s where s.id = v_me.subscription_id;
  if public.session_subscription_waits(v_s.id)
     or public.session_subscription_undone(v_s.id)
     -- ended by nobody's change, so with its sale: money that comes afterwards opens nothing
     or (v_s.state = 'cancelled' and not exists (select 1 from public.session_subscription_changes c where c.subscription_id = v_s.id)) then
    return true;
  end if;
  return exists (
    select 1 from public.session_subscription_periods p
      join public.session_entitlements e on e.id = p.entitlement_id
      join public.invoices i on i.id = p.invoice_id
     where p.subscription_id = v_s.id and p.period <= v_me.period and e.state <> 'revoked'
       and i.due_on < public.workspace_today(p_workspace_id)
       and (e.credit_by_member_id is null or public.session_month_renewed(e.id))
       and not exists (select 1 from public.invoice_paid_answer(i.id) a where a.whole or a.given_up));
end;
$fn$;
revoke execute on function public.session_month_held_back(uuid, uuid) from public, anon, authenticated;
comment on function public.session_month_held_back(uuid, uuid) is 'Whether a further month pays for no new booking: the subscription is unpaid, behind or over.';

-- Bills the month [p_period] of [p_sub] and answers what it gives; null when the month is billed already. [p_due] is the
-- day the invoice is due, null by the payment terms; [p_request_id] is the sale the month belongs to, null for the night run.
create function public.session_subscription_month(p_sub public.session_subscriptions, p_period text, p_due date, p_request_id uuid)
returns public.session_entitlements language plpgsql security definer set search_path = public as $fn$
declare
  v_start date := to_date(p_period || '-01', 'YYYY-MM-DD');
  v_today date := public.workspace_today(p_sub.workspace_id);
  v_actor public.members;
  v_draft public.standalone_invoice_drafts;
  v_invoice uuid;
  v_renewed boolean;
  v_e public.session_entitlements;
begin
  if exists (select 1 from public.session_subscription_periods p where p.subscription_id = p_sub.id and p.period = p_period) then
    return null;
  end if;
  v_renewed := exists (select 1 from public.session_subscription_periods p
                        where p.subscription_id = p_sub.id and p.period < p_period);
  select * into v_actor from public.members m where m.workspace_id = p_sub.workspace_id and m.id = p_sub.opened_by_member_id;
  insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
  select p_sub.workspace_id, p_sub.member_id, v_start,
         coalesce(p_due, greatest(v_start, (select least(d.due_on, v_today + 365)
                                              from public.invoice_terms_due(p_sub.workspace_id, p_sub.member_id, v_today) d))),
         jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
           'line_id', gen_random_uuid(), 'description', (p_sub.product ->> 'name') || ' ' || p_period, 'quantity', '1',
           'unit_price', trim_scale((p_sub.product ->> 'price_minor')::numeric
                                    / power(10::numeric, public.currency_minor_digits(p_sub.product ->> 'currency')))::text,
           'basis', 'gross', 'supply', 'general', 'sells', 'service', 'base_quantity', '1',
           'unit', jsonb_build_object('code', 'month', 'label', 'mo', 'un_ece_code', 'MON'),
           -- the service the product stands for and its VAT rate, as the sale of every other pass names them
           'service_id', s.id, 'vat_rate_id', s.vat_rate_id)))
    from public.session_entitlement_products p
    left join public.services s on s.workspace_id = p.workspace_id and s.id = p.catalogue_item_id
   where p.workspace_id = p_sub.workspace_id and p.id = p_sub.product_id
  returning * into v_draft;
  v_invoice := public.standalone_invoice_issue_core(p_sub.workspace_id, v_actor, v_draft);
  insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                           state, source_kind, source_line_id, source_invoice_id, credit_by_member_id,
                                           credit_reason, request_id)
  values (p_sub.workspace_id, p_sub.member_id, p_sub.product_id, p_sub.product - 'price_minor' - 'currency', null, v_start,
          (v_start + make_interval(months => 1))::date - 1,
          case when v_renewed or p_sub.credit_by_member_id is not null then 'active' else 'pending' end, 'sale',
          (select (i.lines -> 0 -> 'commercial' ->> 'line_id')::uuid from public.invoices i where i.id = v_invoice), v_invoice,
          p_sub.credit_by_member_id, p_sub.credit_reason, p_request_id)
  returning * into v_e;
  insert into public.session_subscription_periods (workspace_id, subscription_id, period, invoice_id, entitlement_id)
  values (p_sub.workspace_id, p_sub.id, p_period, v_invoice, v_e.id);
  return v_e;
end;
$fn$;
revoke execute on function public.session_subscription_month(public.session_subscriptions, text, date, uuid) from public, anon, authenticated;
comment on function public.session_subscription_month(public.session_subscriptions, text, date, uuid) is 'Bills one month of a subscription, once, and gives what it pays for.';

-- The month of the night run: true when it was billed now.
-- restates 1079
create or replace function public.session_subscription_bill(p_sub public.session_subscriptions, p_period text)
returns boolean language plpgsql security definer set search_path = public as $fn$
begin
  return (public.session_subscription_month(p_sub, p_period, null, null)).id is not null;
end;
$fn$;
revoke execute on function public.session_subscription_bill(public.session_subscriptions, text) from public, anon, authenticated;

-- ── the sale ──────────────────────────────────────────────────────────
-- Opens the subscription of [p_holder] to [p_product] from [p_start] and bills its first month; the answer is that of every
-- other sale. [p_seller] is in whose name its invoices are written. [p_goes_on] is false for a buyer who was not shown the
-- monthly terms: the subscription is ended from the start at the last day of its one month. The sale core has judged who
-- sells, to whom and on what terms.
create function public.session_subscription_sell(p_workspace_id uuid, p_request_id uuid, p_holder uuid,
                                                 p_product public.session_entitlement_products, p_start date,
                                                 p_credit_reason text, p_seller uuid, p_due date, p_goes_on boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_s public.session_subscriptions;
  v_e public.session_entitlements;
begin
  -- the same request sent twice at once: the second waits here and then finds the sale of the first
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_e from public.session_entitlements e where e.workspace_id = p_workspace_id and e.request_id = p_request_id;
  if v_e.id is not null then
    if v_e.member_id is distinct from p_holder or v_e.product_id is distinct from p_product.id then
      perform public.refuse('DKO10', null, 'this request id already holds another sale');
    end if;
    return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_e.source_invoice_id, 'state', v_e.state, 'replayed', true);
  end if;
  insert into public.session_subscriptions (workspace_id, member_id, product_id, product, start_date, opened_by_member_id,
                                            credit_by_member_id, credit_reason, request_id)
  values (p_workspace_id, p_holder, p_product.id,
          -- a month lasts a month: a number of days on the product never moves it when it is paid
          (public.session_entitlement_snapshot(p_product) - 'validity_days')
            || jsonb_build_object('price_minor', p_product.price_minor, 'currency', p_product.currency),
          p_start, p_seller, case when p_credit_reason is not null then p_seller end, btrim(p_credit_reason), p_request_id)
  returning * into v_s;
  v_e := public.session_subscription_month(v_s, to_char(p_start, 'YYYY-MM'), p_due, p_request_id);
  if not p_goes_on then
    perform public.session_subscription_end(v_s, public.session_subscription_month_end(v_s),
                                            md5('session_subscription_one_month:' || p_request_id::text)::uuid, null);
  end if;
  return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_e.source_invoice_id, 'state', v_e.state, 'replayed', false);
end;
$fn$;
revoke execute on function public.session_subscription_sell(uuid, uuid, uuid, public.session_entitlement_products, date, text, uuid, date, boolean)
  from public, anon, authenticated;
comment on function public.session_subscription_sell(uuid, uuid, uuid, public.session_entitlement_products, date, text, uuid, date, boolean)
  is 'Opens a monthly subscription at its sale and bills the first month.';

do $do$
declare
  v_def text;
begin
  -- the sale of a pass hands a membership with a price over to the subscription, from the day asked for
  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.session_entitlement_sell_core(uuid, uuid, uuid, uuid, text, public.members)'::regprocedure),
    'session_entitlement_sell_core\(', 'session_entitlement_sell_from(');
  v_def := pg_temp.place_replace(v_def, 'p_actor\s+(public\.)?members\)', 'p_actor public.members, p_start date, p_goes_on boolean)');
  v_def := pg_temp.place_replace(v_def, 'v_today\s*:=\s*public\.workspace_today\(p_workspace_id\);', $new$\&
  if p_start is not null and (v_p.kind <> 'membership' or v_p.price_minor = 0
                              or p_start not in (v_today, (date_trunc('month', v_today) + make_interval(months => 1))::date)) then
    perform public.refuse('DKO07', '{"reason": "subscription_start"}'::jsonb,
                          'a monthly subscription starts today or on the first of the next month');
  end if;
  -- a membership with a price is paid every month, by a client only when its app showed the monthly terms. A client's first
  -- month is due today whatever the terms say, as below
  if v_p.kind = 'membership' and v_p.price_minor > 0 then
    return public.session_subscription_sell(p_workspace_id, p_request_id, p_holder, v_p, coalesce(p_start, v_today),
                                            p_credit_reason, coalesce(p_actor.id, v_me),
                                            case when p_actor.id is not null then v_today end,
                                            p_actor.id is null or coalesce(p_goes_on, false));
  end if;$new$);
  if v_def is null then
    raise exception '1610: the sale of a pass is not as expected' using errcode = 'DKG11';
  end if;
  execute v_def;

  -- a further month pays for no new booking while the subscription is behind
  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.session_entitlement_payers(uuid, uuid, uuid)'::regprocedure),
    'and\s+\(case\s+when\s+e\.sessions_left\s+is\s+not\s+null',
    E'and not public.session_month_held_back(p_workspace_id, e.id)\n       \\&');
  if v_def is null then
    raise exception '1610: what pays for a booking is not as expected' using errcode = 'DKG11';
  end if;
  execute v_def;

  -- a further month does not wait for its money, so a payment taken back does not make it wait either
  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.session_entitlements_follow_settlement(uuid, uuid)'::regprocedure),
    'e\.state\s*=\s*''active''\s+and\s+e\.credit_by_member_id\s+is\s+null',
    E'\\&\n       and not public.session_month_renewed(e.id)');
  if v_def is null then
    raise exception '1610: what follows a settlement is not as expected' using errcode = 'DKG11';
  end if;
  execute v_def;
  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.session_entitlements_on_cancellation()'::regprocedure),
    'when\s+e\.credit_by_member_id\s+is\s+not\s+null\s+or\s+exists',
    'when e.credit_by_member_id is not null or public.session_month_renewed(e.id) or exists');
  if v_def is null then
    raise exception '1610: what follows a cancellation is not as expected' using errcode = 'DKG11';
  end if;
  execute v_def;

  -- a subscription ended before the last day of a month does not bill that month any more
  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.session_subscriptions_bill_due(uuid)'::regprocedure),
    'continue\s+when\s+s\.end_date\s+is\s+not\s+null\s+and\s+v_period\s*>\s*s\.end_date;',
    $new$continue when s.end_date < (v_period + make_interval(months => 1))::date - 1;
      -- a further month counts on a first one that was paid, or sold on credit
      continue when public.session_subscription_waits(s.id);$new$);
  if v_def is null then
    raise exception '1610: the months of the night run are not as expected' using errcode = 'DKG11';
  end if;
  execute v_def;

  -- a monthly subscription bought for a class starts today, so it pays for a class of this month only
  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.session_place_product_applies(public.session_entitlement_products, public.sessions)'::regprocedure),
    'and\s+\(p_p\.validity_days\s+is\s+null',
    $new$and (p_p.kind <> 'membership'
          or date_trunc('month', p_s.starts_at at time zone (select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w
                                                              where w.id = p_s.workspace_id))
             = date_trunc('month', public.workspace_today(p_s.workspace_id)::timestamp))
     and (p_p.kind = 'membership' or p_p.validity_days is null$new$);
  if v_def is null then
    raise exception '1610: which products pay for a class is not as expected' using errcode = 'DKG11';
  end if;
  execute v_def;
end
$do$;
revoke execute on function public.session_entitlement_sell_from(uuid, uuid, uuid, uuid, text, public.members, date, boolean)
  from public, anon, authenticated;
comment on function public.session_entitlement_sell_from(uuid, uuid, uuid, uuid, text, public.members, date, boolean)
  is 'The sale of a pass or a membership; a monthly subscription starts on the day asked for, null is today.';

-- The sale that names neither a start nor the monthly terms: from today, and for a client one month.
-- restates 1559
create or replace function public.session_entitlement_sell_core(p_workspace_id uuid, p_request_id uuid, p_holder uuid,
                                                                p_product_id uuid, p_credit_reason text, p_actor public.members)
returns jsonb language sql security definer set search_path = public as $fn$
  select public.session_entitlement_sell_from(p_workspace_id, p_request_id, p_holder, p_product_id, p_credit_reason, p_actor, null, false)
$fn$;
revoke execute on function public.session_entitlement_sell_core(uuid, uuid, uuid, uuid, text, public.members)
  from public, anon, authenticated;

-- The sale at the desk, with the day a monthly subscription starts: null is today.
drop function public.session_entitlement_sell_v1(uuid, uuid, uuid, uuid, text, text);
create function public.session_entitlement_sell_v1(p_workspace_id uuid, p_request_id uuid, p_holder uuid, p_product_id uuid,
                                                   p_policy text, p_reason text, p_start date default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_policy text := coalesce(nullif(p_policy, ''), 'settled');
begin
  if char_length(btrim(coalesce(p_reason, ''))) > 200 then
    perform public.refuse('DKO07', '{"reason": "reason_too_long"}'::jsonb, 'a reason is at most 200 characters');
  end if;
  if p_request_id is null or v_policy not in ('settled', 'credit') then
    perform public.refuse('DKO07', '{"reason": "sale_shape"}'::jsonb, 'a sale names its request and its policy');
  end if;
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    perform public.refuse('DKN01', null, 'a pass is sold by whoever issues the invoices');
  end if;
  -- the reason travels only with a sale on credit, empty when none was given, so the core refuses it as before
  return public.session_entitlement_sell_from(p_workspace_id, p_request_id, p_holder, p_product_id,
                                              case when v_policy = 'credit' then coalesce(p_reason, '') end, null, p_start, true);
end;
$fn$;
revoke execute on function public.session_entitlement_sell_v1(uuid, uuid, uuid, uuid, text, text, date) from public, anon;
grant execute on function public.session_entitlement_sell_v1(uuid, uuid, uuid, uuid, text, text, date) to authenticated;

-- ── a sale undone ─────────────────────────────────────────────────────
-- Takes back the months of [p_subscription] after the month [p_period] that were billed in advance and not used: what they give
-- ends, and their invoices are credited whole by the core that credits an unpaid purchase. An invoice somebody credited
-- before is left to them.
create function public.session_subscription_later_months_back(p_subscription uuid, p_period text) returns void
language plpgsql security definer set search_path = public as $fn$
declare
  r record;
  v_actor public.members;
begin
  for r in select p.id, p.workspace_id, p.invoice_id, p.entitlement_id
             from public.session_subscription_periods p
             join public.session_entitlements e on e.id = p.entitlement_id
            where p.subscription_id = p_subscription and e.state <> 'revoked'
              and p.period > p_period
            order by p.period
  loop
    -- a booking takes its month under the same lock: who comes second sees what the first one did
    perform 1 from public.session_entitlements e where e.id = r.entitlement_id for update;
    continue when exists (select 1 from public.session_entitlement_uses u where u.entitlement_id = r.entitlement_id and u.state = 'used');
    update public.session_entitlements e set state = 'revoked', revision = e.revision + 1
     where e.id = r.entitlement_id and e.state <> 'revoked';
    if not exists (select 1 from public.invoices c where c.credit_of_invoice_id = r.invoice_id and c.voided_at is null) then
      select m.* into v_actor from public.invoices i join public.members m on m.id = i.issuer_member_id where i.id = r.invoice_id;
      perform public.invoice_credit_note_whole_core(r.workspace_id, r.invoice_id, v_actor,
                                                    md5('session_subscription_withdrawn:' || r.id::text)::uuid);
    end if;
  end loop;
end;
$fn$;
revoke execute on function public.session_subscription_later_months_back(uuid, text) from public, anon, authenticated;
comment on function public.session_subscription_later_months_back(uuid, text) is 'Ends and credits the unused later months of a subscription that was withdrawn from or ended.';

-- Takes back what [p_s] was billed for after its end, as far as the month has not begun and nothing was booked with it. An
-- invoice that cannot be credited now keeps nobody from ending or leaving: that month stays as it is, and the night run tries
-- again, as it does for a month whose booking was given back.
create function public.session_subscription_settle_end(p_s public.session_subscriptions) returns void
language plpgsql security definer set search_path = public as $fn$
begin
  if p_s.end_date is null then return; end if;
  perform public.session_subscription_later_months_back(
    p_s.id, to_char(greatest(p_s.end_date, public.workspace_today(p_s.workspace_id) - 1), 'YYYY-MM'));
exception when others then
  if public.billing_run_collided(sqlstate) then raise; end if;
  raise warning 'the months after the end of subscription % are not credited yet (%)', p_s.id, sqlstate;
end;
$fn$;
revoke execute on function public.session_subscription_settle_end(public.session_subscriptions) from public, anon, authenticated;
comment on function public.session_subscription_settle_end(public.session_subscriptions) is 'Credits the unused months a monthly subscription was billed for after its end.';

-- The last day of the month that runs, or of the first month of a subscription that has not begun.
create function public.session_subscription_month_end(p_s public.session_subscriptions) returns date
language sql stable security definer set search_path = public as $fn$
  select (date_trunc('month', greatest(public.workspace_today(p_s.workspace_id), p_s.start_date)) + make_interval(months => 1))::date - 1
$fn$;
revoke execute on function public.session_subscription_month_end(public.session_subscriptions) from public, anon, authenticated;
comment on function public.session_subscription_month_end(public.session_subscriptions) is 'The last day of the month of a monthly subscription that runs.';

-- Ends [p_s] with the day [p_end], in the name of [p_by], null for nobody's. What began to pause before stays paused until then.
create function public.session_subscription_end(p_s public.session_subscriptions, p_end date, p_request_id uuid, p_by uuid)
returns public.session_subscriptions language plpgsql security definer set search_path = public as $fn$
declare
  v_s public.session_subscriptions;
begin
  update public.session_subscriptions s
     set state = 'cancelled', state_from = least(s.state_from, p_end + 1), end_date = greatest(p_end, s.start_date), revision = s.revision + 1
   where s.id = p_s.id
  returning * into v_s;
  insert into public.session_subscription_changes (workspace_id, subscription_id, request_id, action, effective_from, changed_by_member_id)
  values (v_s.workspace_id, v_s.id, p_request_id, 'cancel', p_end + 1, p_by);
  perform public.session_subscription_settle_end(v_s);
  return v_s;
end;
$fn$;
revoke execute on function public.session_subscription_end(public.session_subscriptions, date, uuid, uuid) from public, anon, authenticated;
comment on function public.session_subscription_end(public.session_subscriptions, date, uuid, uuid) is 'Ends a monthly subscription with a day and credits the unused months after it.';

-- The client ends the own subscription at the end of the month that runs, without a reason: also while their membership or
-- the subscription is paused, and also as a customer who is no member. The same request, or an end that stands already, is
-- answered as it is.
create function public.session_subscription_end_v1(p_workspace_id uuid, p_request_id uuid, p_subscription_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_account uuid := public.class_account_v1();
  v_s public.session_subscriptions;
  v_c public.session_subscription_changes;
  v_end date;
  v_replayed boolean := false;
begin
  select s.* into v_s from public.session_subscriptions s join public.members m on m.workspace_id = s.workspace_id and m.id = s.member_id
   where s.workspace_id = p_workspace_id and s.id = p_subscription_id
     and (m.user_id = v_account or m.id = public.class_guest_of(p_workspace_id, v_account))
     for update of s;
  if v_s.id is null then
    perform public.refuse('DKN01', null, 'a subscription is ended here by the person it belongs to');
  end if;
  if p_request_id is null then
    perform public.refuse('DKO07', '{"reason": "change_shape"}'::jsonb, 'an end names its request');
  end if;
  select * into v_c from public.session_subscription_changes c where c.workspace_id = p_workspace_id and c.request_id = p_request_id;
  if v_c.id is not null and (v_c.subscription_id <> v_s.id or v_c.action <> 'cancel') then
    perform public.refuse('DKO10', null, 'this request id already holds another change');
  end if;
  v_end := public.session_subscription_month_end(v_s);
  if v_c.id is not null or (v_s.state = 'cancelled' and v_s.end_date <= v_end) then
    v_replayed := true;
  else
    v_s := public.session_subscription_end(v_s, v_end, p_request_id, v_s.member_id);
  end if;
  return jsonb_build_object('state', v_s.state, 'from', v_s.end_date + 1, 'end_date', v_s.end_date, 'revision', v_s.revision,
                            'replayed', v_replayed);
end;
$fn$;
revoke execute on function public.session_subscription_end_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.session_subscription_end_v1(uuid, uuid, uuid) to authenticated;
comment on function public.session_subscription_end_v1(uuid, uuid, uuid) is 'The client ends the own monthly subscription at the end of the month that runs.';

-- Who leaves, is removed or erases the membership ends their subscriptions with the month that runs.
create function public.session_subscriptions_end_with_member() returns trigger
language plpgsql security definer set search_path = public as $fn$
declare
  v_s public.session_subscriptions;
begin
  for v_s in select * from public.session_subscriptions s where s.workspace_id = new.workspace_id and s.member_id = new.id
              order by s.id for update loop
    continue when v_s.state = 'cancelled' and v_s.end_date <= public.session_subscription_month_end(v_s);
    perform public.session_subscription_end(v_s, public.session_subscription_month_end(v_s), gen_random_uuid(), null);
  end loop;
  return null;
end;
$fn$;
revoke execute on function public.session_subscriptions_end_with_member() from public, anon, authenticated;
comment on function public.session_subscriptions_end_with_member() is 'Ends the monthly subscriptions of somebody who leaves the business.';
create trigger session_subscriptions_end_with_member after update of status on public.members
  for each row when (new.status = 'exited' and old.status is distinct from 'exited')
  execute function public.session_subscriptions_end_with_member();

do $do$
declare
  v_def text;
  v_buy regprocedure := 'public.class_buy_v1(uuid, uuid, uuid, uuid, jsonb)'::regprocedure;
begin
  -- the night run credits what an ended subscription was billed for after its end, once it can
  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.session_subscriptions_bill_due(uuid)'::regprocedure),
    'for\s+v_period\s+in\s+select\s+unnest', E'perform public.session_subscription_settle_end(s);\n    \\&');
  if v_def is null then
    raise exception '1610: the subscriptions of the night run are not as expected' using errcode = 'DKG11';
  end if;
  execute v_def;

  -- ended by the desk, also while it is paused, and then what is paused stays so until the end: what was billed after the end
  -- is credited
  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.session_subscription_change_v1(uuid, uuid, uuid, int, text, date)'::regprocedure),
    '\(p_action\s*=\s*''resume''\)\s*=\s*\(v_s\.state\s*=\s*''active''\)',
    $new$(p_action = 'resume' and v_s.state = 'active') or (p_action = 'pause' and v_s.state = 'paused')$new$);
  v_def := pg_temp.place_replace(v_def, 'then\s+null\s+else\s+p_from\s+end', 'then null else least(state_from, p_from) end');
  v_def := pg_temp.place_replace(v_def, 'p_action,\s*p_from,\s*v_me\);',
    E'\\&\n  if p_action = ''cancel'' then perform public.session_subscription_settle_end(v_s); end if;');
  if v_def is null then
    raise exception '1610: the change of a subscription is not as expected' using errcode = 'DKG11';
  end if;
  execute v_def;

  -- a client's purchase says whether the app showed the monthly terms; without that a membership is bought for one month
  v_def := pg_temp.place_replace(
    pg_get_functiondef(v_buy),
    'p_buyer\s+jsonb\s+default\s+null(::jsonb)?\)', 'p_buyer jsonb default null, p_monthly boolean default false)');
  v_def := pg_temp.place_replace(v_def, 'md5\(v_buyer::text\)\)\)', $new$md5(v_buyer::text), case when p_monthly then 'monthly' end))$new$);
  v_def := pg_temp.place_replace(v_def, 'public\.session_entitlement_sell_core\(', 'public.session_entitlement_sell_from(');
  v_def := pg_temp.place_replace(v_def, 'v_p\.id,\s*null,\s*v_who\);', 'v_p.id, null, v_who, null, p_monthly);');
  if v_def is null then
    raise exception '1610: the purchase of a class is not as expected' using errcode = 'DKG11';
  else
    execute 'drop function ' || v_buy;
  end if;
  execute v_def;
end
$do$;
revoke execute on function public.class_buy_v1(uuid, uuid, uuid, uuid, jsonb, boolean) from public, anon;
grant execute on function public.class_buy_v1(uuid, uuid, uuid, uuid, jsonb, boolean) to authenticated;

-- A subscription ends with its sale (session_subscription_undone). A cancellation taken back opens it again, unless somebody
-- had changed it.
create function public.session_subscription_follow_month() returns trigger
language plpgsql security definer set search_path = public as $fn$
declare
  v_s uuid := (select p.subscription_id from public.session_subscription_periods p where p.entitlement_id = new.id);
  v_today date;
begin
  if v_s is null then return null; end if;
  if public.session_subscription_undone(v_s) then
    v_today := public.workspace_today(new.workspace_id);
    update public.session_subscriptions s
       set state = 'cancelled', state_from = v_today, end_date = greatest(s.start_date, v_today), revision = s.revision + 1
     where s.id = v_s and s.state <> 'cancelled';
    if new.state = 'revoked' and exists (select 1 from public.session_withdrawal_notices n where n.entitlement_id = new.id) then
      perform public.session_subscription_later_months_back(
        v_s, (select p.period from public.session_subscription_periods p where p.entitlement_id = new.id));
    end if;
  elsif new.state <> 'revoked' then
    update public.session_subscriptions s set state = 'active', state_from = null, end_date = null, revision = s.revision + 1
     where s.id = v_s and s.state = 'cancelled'
       and not exists (select 1 from public.session_subscription_changes c where c.subscription_id = s.id);
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_subscription_follow_month() from public, anon, authenticated;
comment on function public.session_subscription_follow_month() is 'Ends a monthly subscription whose sale was undone, and opens it again when that is taken back.';
create trigger session_entitlements_subscription after update of state on public.session_entitlements
  for each row when ((old.state = 'revoked') is distinct from (new.state = 'revoked'))
  execute function public.session_subscription_follow_month();

select public.set_deskilo_schema_version(1610);
