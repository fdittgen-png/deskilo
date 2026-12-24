-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three functions of the figures restated or patched, seven new ones; nothing stored changes. An app of the last
--  release reads its count of active people under version 1 through the batch, the accounts of the bank as before, and
--  does not know the two figures on classes)
--
-- The figures the Overview of a small business shows, each counting what its name says.
--
--   * people.active_memberships_current, version 2: the people with a plan above 0 or with a running membership of the
--     studio, each once; the people of the business are a line of their own in the answer.
--   * kpi_bank_movements also answers one sum per currency. A transfer between own accounts leaves one of them and
--     reaches another: with several accounts added, the lines set aside as own_transfer are in neither side of the sum.
--   * sessions.places_booked_ahead: the places taken of the classes of the coming days, of the places they have.
--   * sessions.passes_ending: the running passes with few classes or few days left.
--   * class_places_ahead_v1 and passes_ending_v1: the rows behind these two, for whoever may read the figure.
-- Refusals: 42501 for a reader without the right, an assistant's token, and a function of the business that is off.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── the registry: version 2 of the memberships, and the two figures on classes ──────────────────────────
-- restates 1216: version 2 of the memberships, and the two figures on classes
create or replace function public.kpi_registry()
returns jsonb language sql immutable set search_path = public as $$
  select '{"capacity.seat_utilisation":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"reservation_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"finance.invoiced":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.collected":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_matched_at","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.ap_outstanding":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.member_reimbursements_due":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.pending_reviews":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.recorded_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_reported_paid","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.operating_costs":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.acquisitions":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.recorded_contribution":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.book_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"book_value_period","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.contribution_after_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.unbilled_commitments":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"occurrence_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.cost_allocation":{"version":2,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.forecast_outflows":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"people.active_memberships_current":{"version":2,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"sales.overdue_receivables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"operations.pending_actions_current":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"sessions.places_booked_ahead":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"]},"sessions.passes_ending":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","manageServices"]},"customers.payment_behaviour":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.dunning_load":{"version":1,"unit":"count","aggregation":"sum","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.credit_and_writeoff":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.concentration":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.category_spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.payment_punctuality":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"payable_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.billing_lag":{"version":1,"unit":"days","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.delivery":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_kind":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_service":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.room_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.unit_prices":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.product_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.vendor_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_inflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_unallocated":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]}}'::jsonb;
$$;
revoke execute on function public.kpi_registry() from public, anon;
grant execute on function public.kpi_registry() to authenticated;

-- ── the memberships ─────────────────────────────────────────────────────────────────────────────────────
-- restates 0536: the people with a membership, no longer every active account
create or replace function public.kpi_memberships_current(p_workspace_id uuid, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'people.active_memberships_current', p_from, p_to);
  v_current boolean := (v_scope ->> 'current')::boolean;
  v_today date := public.workspace_today(p_workspace_id);
  v_people int;
  v_memberships int;
begin
  -- The people are the members whose status is active; the account of a kiosk is a device and nobody.
  -- A membership is one of two things a person has: a plan (members.subscription_pct above 0; 0 is "No plan") or a
  -- studio's membership (a session entitlement of the kind membership) that is active, has begun, is not over and is
  -- not frozen today. Whoever has both counts once. An entitlement with a legacy mark mirrors the plan of the same
  -- person and is not a second membership.
  select count(*),
         count(*) filter (where coalesce(m.subscription_pct, 100) > 0 or exists (
           select 1 from public.session_entitlements e
            where e.workspace_id = m.workspace_id and e.member_id = m.id and e.state = 'active'
              and e.product ->> 'kind' = 'membership' and e.legacy is null
              and e.valid_from <= v_today and (e.valid_until is null or e.valid_until >= v_today)
              and not exists (select 1 from public.session_entitlement_freezes f
                               where f.entitlement_id = e.id and v_today between f.from_date and f.to_date)))
    into v_people, v_memberships
    from public.members m
   where m.workspace_id = p_workspace_id and m.status = 'active' and not m.is_kiosk;
  return jsonb_build_object(
    'kpi', 'people.active_memberships_current', 'version', 2,
    'from', p_from, 'to', p_to,
    'value', v_memberships, 'count', v_memberships, 'people', v_people, 'currency', '',
    'quality', case when v_current then '[]'::jsonb else '["not_recorded"]'::jsonb end,
    'reasons', case when v_current then '[]'::jsonb else '["current_state"]'::jsonb end,
    'computed_at', now());
end
$$;
revoke execute on function public.kpi_memberships_current(uuid, text, text) from public, anon;
grant execute on function public.kpi_memberships_current(uuid, text, text) to authenticated;
comment on function public.kpi_memberships_current(uuid, text, text) is
  'The active memberships of today: the active people with a plan above 0 or a running membership of the studio, each once; the active people beside them.';

-- ── the bank: one sum per currency ──────────────────────────────────────────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.kpi_bank_movements(uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  v_accounts jsonb; v_months jsonb; v_partial boolean;$o$,
    $n$  v_accounts jsonb; v_months jsonb; v_partial boolean; v_currencies jsonb;$n$);
  -- the kind a line was set aside with is its closing record's
  v_def := pg_temp.anchor_replace(v_def, $o$           public.bank_line_status(l) as status,
$o$, $n$           public.bank_line_status(l) as status,
           exists (select 1 from public.bank_line_closures c
                    where c.id = l.closure_id and c.ending = 'set_aside' and c.kind = 'own_transfer') as own_transfer,
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$ as sa_out,
           count(*) as n
$o$, $n$ as sa_out,
           coalesce(sum(x.amount) filter (where x.amount > 0 and x.status = 'set_aside' and x.own_transfer), 0) as own_in,
           coalesce(-sum(x.amount) filter (where x.amount < 0 and x.status = 'set_aside' and x.own_transfer), 0) as own_out,
           count(*) as n
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$sum(m.sa_out) as sa_out,
$o$, $n$sum(m.sa_out) as sa_out,
           sum(m.own_in) as own_in, sum(m.own_out) as own_out,
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$           coalesce(a.sa_out, 0) as sa_out, coalesce(a.n, 0) as n
$o$, $n$           coalesce(a.sa_out, 0) as sa_out, coalesce(a.n, 0) as n,
           coalesce(a.own_in, 0) as own_in, coalesce(a.own_out, 0) as own_out
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$'set_aside_out_minor', a.sa_out::text,
           'lines', a.n)$o$, $n$'set_aside_out_minor', a.sa_out::text,
           'own_transfer_in_minor', a.own_in::text, 'own_transfer_out_minor', a.own_out::text,
           'lines', a.n)$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$            from per_month m)
    into v_accounts, v_partial, v_months
$o$, $n$            from per_month m),
         -- One sum per currency. Several accounts leave out what only moved between them, on both sides; one account
         -- alone keeps every line it has.
         (select coalesce(jsonb_agg(jsonb_build_object(
                   'currency', s.currency, 'accounts', s.accounts, 'covers_period', s.covers,
                   'own_transfers_left_out', s.accounts > 1,
                   'in_minor', (s.in_c - case when s.accounts > 1 then s.own_in else 0 end)::text,
                   'out_minor', (s.out_c - case when s.accounts > 1 then s.own_out else 0 end)::text,
                   'unexplained_in_minor', s.un_in::text, 'unexplained_out_minor', s.un_out::text)
                   order by s.currency), '[]'::jsonb)
            from (select b.currency, count(*) as accounts, bool_and(b.covers) as covers, sum(b.in_c) as in_c,
                         sum(b.out_c) as out_c, sum(b.own_in) as own_in, sum(b.own_out) as own_out,
                         sum(b.un_in) as un_in, sum(b.un_out) as un_out
                    from accounts b group by b.currency) s)
    into v_accounts, v_partial, v_months, v_currencies
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$    'months', v_months,
$o$, $n$    'months', v_months,
    'currencies', v_currencies,
$n$);
  if v_def is null then raise exception 'kpi_bank_movements is not as expected' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- ── the classes of the coming days, and the passes that end soon ────────────────────────────────────────
-- What "the coming days" and "soon" are, in one place; every answer carries them, and the app's words take them there.
create or replace function public.overview_class_limits()
returns jsonb language sql immutable set search_path = public as $$
  select '{"days_ahead": 7, "pass_sessions": 2, "pass_days": 14}'::jsonb
$$;
comment on function public.overview_class_limits() is
  'How many days the places booked look ahead, and at how many classes or days left a pass is ending.';
revoke execute on function public.overview_class_limits() from public, anon, authenticated;

-- An appointment is made for one person and is always full: it is no class with places to fill.
create or replace function public.class_places_on_days(p_workspace_id uuid, p_first date, p_days int)
returns table (session_id uuid, service text, starts_at timestamptz, taken int, places int)
language sql stable security definer set search_path = public as $$
  select s.id, coalesce(v.name, ''), s.starts_at, p.taken, s.capacity
    from public.workspaces w
   -- the midnights of the business's own clock: a day with a change of the clock is a day like the others
   cross join lateral (select coalesce(nullif(w.timezone, ''), 'UTC') as tz) z
   cross join lateral public.session_places_core(w.id, p_first::timestamp at time zone z.tz,
                                                 (p_first + p_days)::timestamp at time zone z.tz) p
    join public.sessions s on s.id = p.session_id
    left join public.services v on v.workspace_id = s.workspace_id and v.id = s.service_id
   where w.id = p_workspace_id and s.origin <> 'appointment'
$$;
comment on function public.class_places_on_days(uuid, date, int) is
  'The classes that take place on the days from p_first on, by the business''s calendar, with the places taken and the places they have.';
revoke execute on function public.class_places_on_days(uuid, date, int) from public, anon, authenticated;

create or replace function public.passes_ending_on(p_workspace_id uuid, p_today date)
returns table (entitlement_id uuid, member_id uuid, pass text, sessions_left int, valid_until date)
language sql stable security definer set search_path = public as $$
  select e.id, e.member_id, coalesce(e.product ->> 'name', ''), e.sessions_left, e.valid_until
    from public.session_entitlements e
    join public.members m on m.workspace_id = e.workspace_id and m.id = e.member_id
   cross join lateral (select public.overview_class_limits() as l) k
   where e.workspace_id = p_workspace_id and m.status = 'active'
     -- a pass alone: a single class or a trial is short by its nature, and a membership has no classes to use up
     and e.product ->> 'kind' = 'session_pass' and e.legacy is null and e.state = 'active'
     and e.valid_from <= p_today and (e.valid_until is null or e.valid_until >= p_today)
     and coalesce(e.sessions_left, 0) > 0
     and not exists (select 1 from public.session_entitlement_freezes f
                      where f.entitlement_id = e.id and p_today between f.from_date and f.to_date)
     -- the hours of a pass by the hour are not classes: such a pass is judged by its days
     and ((e.unit = 'session' and e.sessions_left <= (k.l ->> 'pass_sessions')::int)
          or e.valid_until <= p_today + (k.l ->> 'pass_days')::int)
$$;
comment on function public.passes_ending_on(uuid, date) is
  'The running passes of a day with few classes or few days left: used up, over, frozen and not yet begun are none.';
revoke execute on function public.passes_ending_on(uuid, date) from public, anon, authenticated;

-- Refuses a figure on classes where the business has its function switched off. Who is asking is judged before it, by
-- kpi_overview_scope, so a stranger learns nothing here.
create or replace function public.require_class_figure(p_workspace_id uuid, p_kpi text)
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not public.feature_effective(p_workspace_id, 'sessions')
     or (p_kpi = 'sessions.passes_ending' and not public.feature_effective(p_workspace_id, 'sessionPasses')) then
    perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'this function is off for this workspace');
  end if;
end
$$;
comment on function public.require_class_figure(uuid, text) is
  'Refuses a figure on classes, and its list, while the function it counts is off for the business.';
revoke execute on function public.require_class_figure(uuid, text) from public, anon, authenticated;

create or replace function public.kpi_class_places(p_workspace_id uuid, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'sessions.places_booked_ahead', p_from, p_to);
  v_current boolean := (v_scope ->> 'current')::boolean;
  v_days int := (public.overview_class_limits() ->> 'days_ahead')::int;
  v_taken bigint; v_places bigint; v_classes int;
begin
  perform public.require_class_figure(p_workspace_id, 'sessions.places_booked_ahead');
  select coalesce(sum(c.taken), 0), coalesce(sum(c.places), 0), count(*) into v_taken, v_places, v_classes
    from public.class_places_on_days(p_workspace_id, public.workspace_today(p_workspace_id), v_days) c;
  return jsonb_build_object(
    'kpi', 'sessions.places_booked_ahead', 'version', 1, 'from', p_from, 'to', p_to,
    'value', v_taken, 'count', v_classes, 'places', v_places, 'days', v_days, 'currency', '',
    'quality', case when v_current then '[]'::jsonb else '["not_recorded"]'::jsonb end,
    'reasons', case when v_current then '[]'::jsonb else '["current_state"]'::jsonb end,
    'computed_at', now());
end
$$;
comment on function public.kpi_class_places(uuid, text, text) is
  'The places booked in the classes of today and the days after it, of the places those classes have.';
revoke execute on function public.kpi_class_places(uuid, text, text) from public, anon;
grant execute on function public.kpi_class_places(uuid, text, text) to authenticated;

create or replace function public.kpi_passes_ending(p_workspace_id uuid, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'sessions.passes_ending', p_from, p_to);
  v_current boolean := (v_scope ->> 'current')::boolean;
  v_limits jsonb := public.overview_class_limits();
  v_count int;
begin
  perform public.require_class_figure(p_workspace_id, 'sessions.passes_ending');
  select count(*) into v_count from public.passes_ending_on(p_workspace_id, public.workspace_today(p_workspace_id));
  return jsonb_build_object(
    'kpi', 'sessions.passes_ending', 'version', 1, 'from', p_from, 'to', p_to,
    'value', v_count, 'count', v_count, 'currency', '',
    'max_sessions', v_limits -> 'pass_sessions', 'max_days', v_limits -> 'pass_days',
    'quality', case when v_current then '[]'::jsonb else '["not_recorded"]'::jsonb end,
    'reasons', case when v_current then '[]'::jsonb else '["current_state"]'::jsonb end,
    'computed_at', now());
end
$$;
comment on function public.kpi_passes_ending(uuid, text, text) is
  'How many running passes have few classes or few days left today.';
revoke execute on function public.kpi_passes_ending(uuid, text, text) from public, anon;
grant execute on function public.kpi_passes_ending(uuid, text, text) to authenticated;

create or replace function public.class_places_ahead_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_month text := to_char(now(), 'YYYY-MM');
  v_days int := (public.overview_class_limits() ->> 'days_ahead')::int;
begin
  perform public.kpi_overview_scope(p_workspace_id, 'sessions.places_booked_ahead', v_month, v_month);
  perform public.require_class_figure(p_workspace_id, 'sessions.places_booked_ahead');
  return jsonb_build_object('days', v_days, 'classes', (
    select coalesce(jsonb_agg(jsonb_build_object('session_id', c.session_id, 'service', c.service,
             'starts_at', c.starts_at, 'taken', c.taken, 'places', c.places) order by c.starts_at, c.session_id), '[]'::jsonb)
      from public.class_places_on_days(p_workspace_id, public.workspace_today(p_workspace_id), v_days) c));
end
$$;
comment on function public.class_places_ahead_v1(uuid) is
  'The classes behind sessions.places_booked_ahead, for whoever may read that figure; it names nobody.';
revoke execute on function public.class_places_ahead_v1(uuid) from public, anon;
grant execute on function public.class_places_ahead_v1(uuid) to authenticated;

create or replace function public.passes_ending_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_month text := to_char(now(), 'YYYY-MM');
  v_limits jsonb := public.overview_class_limits();
begin
  perform public.kpi_overview_scope(p_workspace_id, 'sessions.passes_ending', v_month, v_month);
  perform public.require_class_figure(p_workspace_id, 'sessions.passes_ending');
  return jsonb_build_object('max_sessions', v_limits -> 'pass_sessions', 'max_days', v_limits -> 'pass_days', 'passes', (
    select coalesce(jsonb_agg(jsonb_build_object('entitlement_id', p.entitlement_id, 'member_id', p.member_id,
             'name', coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, ''),
             'pass', p.pass, 'sessions_left', p.sessions_left, 'valid_until', p.valid_until)
             order by p.valid_until nulls last, p.sessions_left, p.entitlement_id), '[]'::jsonb)
      from public.passes_ending_on(p_workspace_id, public.workspace_today(p_workspace_id)) p
      join public.members m on m.id = p.member_id and m.status = 'active'));
end
$$;
comment on function public.passes_ending_v1(uuid) is
  'The passes behind sessions.passes_ending with the person who holds each, for whoever may read that figure.';
revoke execute on function public.passes_ending_v1(uuid) from public, anon;
grant execute on function public.passes_ending_v1(uuid) to authenticated;

-- ── the batch ───────────────────────────────────────────────────────────────────────────────────────────
-- Patched in place, not restated: an app already installed knows a refusal of this function by 42501 alone.
do $patch$
declare
  v_def text := pg_get_functiondef('public.bi_query_batch_v1(uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$    "cash.bank_unallocated": "kpi_bank_movements"
$o$, $n$    "cash.bank_unallocated": "kpi_bank_movements",
    "sessions.places_booked_ahead": "kpi_class_places",
    "sessions.passes_ending": "kpi_passes_ending"
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_budget interval;
begin$o$, $n$  v_budget interval;
  v_people_only boolean;
begin$n$);
  -- An app that asks for version 1 of the memberships is answered version 1, the count of the active accounts, under
  -- that version: it never shows the one count under the name of the other.
  v_def := pg_temp.anchor_replace(v_def, $o$      if r ? 'metric_version' and r -> 'metric_version' <> v_def -> 'version' then$o$,
    $n$      v_people_only := v_function = 'kpi_memberships_current' and coalesce(r -> 'metric_version' = '1'::jsonb, false);
      if v_people_only then
        v_meta := v_meta || '{"metric_version": 1}'::jsonb;
      elsif r ? 'metric_version' and r -> 'metric_version' <> v_def -> 'version' then$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$          v_res := public.kpi_memberships_current(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
$o$, $n$          v_res := public.kpi_memberships_current(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
          if v_people_only then
            v_res := (v_res - 'people') || (select jsonb_build_object('version', 1, 'value', count(*), 'count', count(*))
              from public.members m where m.workspace_id = p_workspace_id and m.status = 'active');
          end if;
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$          v_res := public.kpi_bank_movements(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
$o$, $n$          v_res := public.kpi_bank_movements(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_class_places' then
          v_res := public.kpi_class_places(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_passes_ending' then
          v_res := public.kpi_passes_ending(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
$n$);
  if v_def is null then raise exception 'bi_query_batch_v1 is not as expected' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1358);
