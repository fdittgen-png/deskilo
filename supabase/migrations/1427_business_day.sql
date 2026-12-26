-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- The day, the VAT rate and the month of a sale come from the calendar of the business.
--
-- The database counts in UTC. Where a function asked it for "today", a business in Paris sold at the old rate for the
-- first hour of a new one, and a service entered in New York on the last evening of a month went on the next bill.
--   * business_day answers the day a moment is on in a business; it reads no clock. workspace_today is the day of now.
--   * A sale reads its day once: month and rate are of that day.
--   * Leases, certificates, deals, the licence and the check of a rate in force use the same day.
-- Nothing written before is changed, and a month or a day an app names counts as before.

-- the day [p_at] is on in the calendar of business [p_workspace_id]: the one place that turns a moment into a day
create or replace function public.business_day(p_workspace_id uuid, p_at timestamptz)
returns date language sql stable security definer set search_path = public as $fn$
  select (p_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date
    from public.workspaces w where w.id = p_workspace_id
$fn$;
revoke execute on function public.business_day(uuid, timestamptz) from public, anon, authenticated;
comment on function public.business_day(uuid, timestamptz) is
  'The day a moment is on in the calendar of a business. Every other day is read through it or through workspace_today.';

-- the business's day now
-- restates 0766
create or replace function public.workspace_today(p_workspace_id uuid)
returns date language sql stable security definer set search_path = public as $fn$
  select public.business_day(p_workspace_id, now())
$fn$;
revoke execute on function public.workspace_today(uuid) from public, anon, authenticated;

-- a service is entered with the month and the rate of one day
-- restates 1404
CREATE OR REPLACE FUNCTION public.record_service_charge(p_workspace_id uuid, p_subject_member_id uuid, p_service_id uuid, p_quantity integer, p_period text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_service public.services;
  v_unit int;
  v_period text;
  v_event_id uuid;
  v_vat numeric;
  -- the business's day, read once: month and rate are of the same one
  v_day date := public.workspace_today(p_workspace_id);
begin
  select * into v_actor from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  -- #2137 -- or whoever holds manageServices, through a role.
  if v_actor.id <> p_subject_member_id and not (v_actor.is_admin or v_actor.is_owner
       or public.has_permission(p_workspace_id, 'manageServices')) then
    raise exception 'only admins may add services for other members' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'services');
  if not exists (
    select 1 from public.members
    where id = p_subject_member_id and workspace_id = p_workspace_id and status = 'active'
  ) then raise exception 'unknown subject member' using errcode = 'DKN04'; end if;

  select * into v_service from public.services
    where id = p_service_id and workspace_id = p_workspace_id;
  if v_service.id is null then
    perform public.refuse('DKG11', '{"field": "service", "reason": "unknown"}'::jsonb, 'unknown service');
  end if;
  if not v_service.active then
    perform public.refuse('DKG11', '{"field": "service", "reason": "archived"}'::jsonb, 'service is inactive');
  end if;
  if v_service.stock is not null and v_service.stock < p_quantity then
    perform public.refuse('DKG03', public.stock_short_facts(v_service.id, null, v_service.stock, p_quantity),
      format('out of stock: %s left', v_service.stock));
  end if;
  if p_quantity is null or p_quantity < 1 or p_quantity > 999 then
    perform public.refuse('DKG11', '{"field": "quantity", "reason": "out_of_range"}'::jsonb, 'quantity must be between 1 and 999');
  end if;
  v_unit := coalesce(public.negotiated_item_price(p_subject_member_id, 'services', v_service.id), v_service.price_cents);
  v_period := coalesce(p_period, to_char(v_day, 'YYYY-MM'));
  if v_period !~ '^\d{4}-\d{2}$' then
    perform public.refuse('DKG11', '{"field": "period", "reason": "not_a_month"}'::jsonb, 'period must be YYYY-MM');
  end if;

  if public.workspace_charges_vat(p_workspace_id) then
    select coalesce(
        public.vat_rate_percent_at(coalesce(v_service.vat_rate_id, public.item_rate_in_force(p_workspace_id, v_service.id, 'vat_rate_id')), v_day),
        public.workspace_default_vat_percent(p_workspace_id, v_day))
      into v_vat;
  else
    v_vat := 0;
  end if;

  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (
    p_workspace_id, 'service_charge', 'submitted', v_actor.id, p_subject_member_id,
    jsonb_build_object(
      'service_id', v_service.id,
      'name', v_service.name,
      'price_cents', v_unit,
      'catalogue_price_cents', v_service.price_cents,
      'quantity', p_quantity,
      'amount_cents', v_unit * p_quantity,
      'vat_percent', v_vat,
      'period', v_period
    ),
    'pending'
  ) returning id into v_event_id;
  return v_event_id;
end;
$function$;
revoke execute on function public.record_service_charge(uuid, uuid, uuid, integer, text) from public, anon;

-- what was decided goes on the bill of the business's month when the request names none
-- restates 1310
CREATE OR REPLACE FUNCTION public.event_ledger_entry(p_event events)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- the business's month, for a request that names none
  v_month text := to_char(public.workspace_today(p_event.workspace_id), 'YYYY-MM');
begin
  if p_event.type in ('payment','expense') then
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description,
       period, event_id, occurred_on)
    values (
      p_event.workspace_id, p_event.subject_member_id, 'credit',
      case when p_event.type = 'payment' then 'payment' else 'expense' end,
      (p_event.payload->>'amount_cents')::int,
      coalesce(p_event.payload->>'note', ''),
      coalesce(p_event.payload->>'period', v_month),
      p_event.id,
      (p_event.payload->>'paid_on')::date
    );
  elsif p_event.type = 'service_charge' then
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description,
       period, event_id, vat_percent)
    values (
      p_event.workspace_id, p_event.subject_member_id, 'charge', 'service',
      (p_event.payload->>'amount_cents')::int,
      (p_event.payload->>'name') || ' x' || (p_event.payload->>'quantity'),
      coalesce(p_event.payload->>'period', v_month),
      p_event.id,
      (p_event.payload->>'vat_percent')::numeric
    );
  end if;
end;
$function$;
revoke execute on function public.event_ledger_entry(public.events) from public, anon, authenticated;

-- a payment is left over once its month is over in the business's calendar
-- restates 1299: 4 of 94 lines change
CREATE OR REPLACE FUNCTION public.member_account(p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_credit int;
  v_refunds int;
  v_open jsonb;
  v_open_total int;
  -- the month that runs in the member's business
  v_month text;
begin
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null then raise exception 'unknown member' using errcode = 'DKN01'; end if;
  if not public.may_view_member_finances(p_member_id) then
    raise exception 'not your account' using errcode = 'DKN01';
  end if;
  v_month := to_char(public.workspace_today(v_member.workspace_id), 'YYYY-MM');

  -- Credit on account: unconsumed, not baked into an issued invoice,
  -- and genuinely SPARE — an avoir (adjustment) of any month, or a
  -- payment left over from a PAST month. A payment declared for the
  -- running month is not spare: it offsets that month's upcoming
  -- invoice and stays an ordinary payment on the bill.
  select coalesce(sum(le.amount_cents - public.payment_used_cents(le.id)), 0) into v_credit
  from public.ledger_entries le
  where le.member_id = p_member_id
    and le.kind = 'credit' and le.category in ('payment', 'adjustment')
    and (le.category = 'adjustment' or le.allocation_mode = 'explicit'
         or le.period < v_month)
    and le.amount_cents > public.payment_used_cents(le.id)
    and not exists (
      select 1 from public.invoices i
      where le.allocation_mode = 'legacy' and i.member_id = p_member_id
        and i.period = le.period
        and i.voided_at is null
        and i.issued_at > le.created_at);

  -- Open POSITIVE invoices (not voided, not replaced) at their
  -- remaining value; pending matches settle nothing yet. A settled
  -- invoice keeps what its payments did not cover: its credit note,
  -- counted below, covers that.
  select coalesce(jsonb_agg(jsonb_build_object(
           'invoice_id', o.id, 'number', o.number, 'period', o.period,
           'total_cents', o.total_cents, 'paid_cents', o.paid,
           'remaining_cents', o.remaining) order by o.issued_at),
         '[]'::jsonb),
         coalesce(sum(o.remaining), 0)
    into v_open, v_open_total
  from (
    select i.id, i.number, i.period, i.total_cents, i.issued_at,
           coalesce(m.paid_cents, 0) as paid,
           case when m.status = 'confirmed'
                then greatest(i.total_cents - m.paid_cents
                       -- what of the payments was kept as a credit on the account paid nothing here
                       + coalesce((select sum(le.amount_cents) from public.invoice_match_payments p
                                     join public.ledger_entries le on le.id = p.credit_ledger_id
                                    where p.invoice_id = i.id and le.kind = 'credit' and le.category = 'adjustment'
                                      and public.invoice_match_event_status_at(p.event_id, 'infinity')
                                          is distinct from 'pending'), 0), 0)
                else i.total_cents end as remaining
    from public.invoices i
    left join public.invoice_matches m on m.invoice_id = i.id
    where i.member_id = p_member_id
      and i.total_cents > 0
      and i.voided_at is null
      and not exists (select 1 from public.invoices r
                       where r.replaces_invoice_id = i.id
                         and r.voided_at is null)
      and m.writeoff_at is null
  ) o where o.remaining > 0;

  -- Refunds due: what of each live credit note is not paid back.
  select coalesce(sum(greatest(-i.total_cents - case when m.invoice_id is null then 0
                                                     when m.resolution = 'refunded' then abs(m.paid_cents)
                                                     else -i.total_cents end, 0)), 0) into v_refunds
  from public.invoices i
  left join public.invoice_matches m on m.invoice_id = i.id
  where i.member_id = p_member_id
    and i.total_cents < 0
    and i.voided_at is null;

  return jsonb_build_object(
    'credit_cents', v_credit,
    'open_invoices', v_open,
    'open_total_cents', v_open_total,
    'refunds_due_cents', v_refunds,
    'net_position_cents', v_credit + v_refunds - v_open_total
  );
end;
$function$;
revoke execute on function public.member_account(uuid) from public, anon;

-- a lease is ended from its last day on, in the business's calendar
-- restates 0474
CREATE OR REPLACE FUNCTION public.premises_lease_json(l premises_leases)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', l.id, 'revision', l.revision,
    'supplier_id', l.supplier_id,
    'supplier_name', (select s.name from public.suppliers s
                       where s.workspace_id = l.workspace_id and s.id = l.supplier_id),
    'responsible_member_id', l.responsible_member_id,
    'premises', l.premises, 'site_id', l.site_id, 'area_m2', l.area_m2,
    'covered_levels', l.covered_levels,
    'starts_on', l.starts_on, 'fixed_until', l.fixed_until,
    'notice_months', l.notice_months,
    'notice_deadline', case when l.fixed_until is null then null
                            else (l.fixed_until - make_interval(months => l.notice_months))::date end,
    'indexation_note', l.indexation_note, 'deposit_cents', l.deposit_cents,
    'contract_document_id', l.contract_document_id,
    'status', case when l.status = 'notice_given' and l.effective_end <= public.workspace_today(l.workspace_id)
                   then 'ended' else l.status end,
    'notice_given_on', l.notice_given_on, 'effective_end', l.effective_end,
    'termination_reason', l.termination_reason,
    'terminated_by_member_id', l.terminated_by_member_id,
    'deposit_due_back_cents', case when l.status in ('notice_given', 'ended') then l.deposit_cents else 0 end,
    'terms', coalesce((select jsonb_agg(jsonb_build_object(
        'id', t.id, 'kind', t.kind, 'label', t.label, 'text', t.text_facts, 'amount_cents', t.amount_cents,
        'every_months', t.every_months, 'effective_from', t.effective_from,
        'effective_to', t.effective_to,
        'occurrences_done', (select es.occurrences_done from public.expense_schedules es
                              where es.id = t.schedule_id))
        order by t.kind, t.label, t.effective_from)
        from public.lease_terms t where t.lease_id = l.id), '[]'::jsonb),
    'settlements', coalesce((select jsonb_agg(jsonb_build_object(
        'id', s.id, 'period_start', s.period_start, 'period_end', s.period_end,
        'advances_cents', s.advances_cents, 'actual_cents', s.actual_cents,
        'balance_cents', s.balance_cents, 'credit_cents', greatest(-s.balance_cents, 0),
        'due_on', s.due_on) order by s.period_start)
        from public.lease_settlements s where s.lease_id = l.id), '[]'::jsonb),
    'occurrences_after_end', case when l.effective_end is null then 0 else
      (select count(*)::int from public.expense_occurrences o
        join public.lease_terms t on t.schedule_id = o.schedule_id
       where t.lease_id = l.id and o.due_on > l.effective_end) end);
$function$;
revoke execute on function public.premises_lease_json(public.premises_leases) from public, anon, authenticated;

-- the month that only has to be a valid one is the business's
-- restates 1367
CREATE OR REPLACE FUNCTION public.require_session_figures(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_cut text, p_filter_by text, p_filter_value text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c_dimensions constant text[] := array['service', 'room', 'weekday', 'hour', 'practitioner'];
  v_month constant text := to_char(public.workspace_today(p_workspace_id), 'YYYY-MM');
  -- the longest exact period is the one of the figure on places
  v_days constant int := (public.setting_value(null, 'kpi.capacity_range_days') #>> '{}')::int;
begin
  -- the reader and the Overview, as every figure of the Overview asks for them; the month is only there to be a valid one
  perform public.kpi_overview_scope(p_workspace_id, 'sessions.' || k, v_month, v_month)
     from unnest(array['fill_rate', 'attendance', 'no_shows', 'late_cancellations', 'waiting_length']) k;
  perform public.require_class_figure(p_workspace_id, 'sessions.fill_rate');
  if 'practitioner' in (coalesce(p_cut, ''), coalesce(p_filter_by, ''))
     and public.has_permission(p_workspace_id, 'viewPersonalData') is not true then
    perform public.refuse('DKN01', null, 'the figures of a teacher ask for the right to the people');
  end if;
  if p_from is null or p_to is null or p_to <= p_from then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'a period is [from, to) with from < to');
  end if;
  if p_to - p_from > make_interval(days => v_days) then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'span', 'max', v_days), 'the period is too long');
  end if;
  if p_cut <> all (c_dimensions) or p_filter_by <> all (c_dimensions) or (p_filter_by is null) <> (p_filter_value is null) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb,
                          'the figures on classes are cut and filtered by service, room, weekday, hour or practitioner');
  end if;
end
$function$;
revoke execute on function public.require_session_figures(uuid, timestamp with time zone, timestamp with time zone, text, text, text) from public, anon, authenticated;

-- the same, for the amounts of the classes
-- restates 1370
CREATE OR REPLACE FUNCTION public.require_session_sales(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_cut text, p_filter_by text, p_filter_value text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c_dimensions constant text[] := array['service', 'room', 'weekday', 'hour', 'practitioner'];
  v_month constant text := to_char(public.workspace_today(p_workspace_id), 'YYYY-MM');
  v_days constant int := (public.setting_value(null, 'kpi.capacity_range_days') #>> '{}')::int;
begin
  perform public.kpi_overview_scope(p_workspace_id, 'sessions.' || k, v_month, v_month)
     from unnest(array['sales_invoiced', 'sales_received', 'value']) k;
  perform public.require_class_figure(p_workspace_id, 'sessions.value');
  if 'practitioner' in (coalesce(p_cut, ''), coalesce(p_filter_by, ''))
     and public.has_permission(p_workspace_id, 'viewPersonalData') is not true then
    perform public.refuse('DKN01', null, 'the figures of a teacher ask for the right to the people');
  end if;
  if p_from is null or p_to is null or p_to <= p_from
     or p_cut <> all (c_dimensions) or p_filter_by <> all (c_dimensions) or (p_filter_by is null) <> (p_filter_value is null) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'the amounts of the classes ask for a period, a cut and a filter that exist');
  end if;
  if p_to - p_from > make_interval(days => v_days) then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'span', 'max', v_days), 'the period is too long');
  end if;
end
$function$;
revoke execute on function public.require_session_sales(uuid, timestamp with time zone, timestamp with time zone, text, text, text) from public, anon, authenticated;

-- the same, for the places booked ahead
-- restates 1358
CREATE OR REPLACE FUNCTION public.class_places_ahead_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_month text := to_char(public.workspace_today(p_workspace_id), 'YYYY-MM');
  v_days int := (public.overview_class_limits() ->> 'days_ahead')::int;
begin
  perform public.kpi_overview_scope(p_workspace_id, 'sessions.places_booked_ahead', v_month, v_month);
  perform public.require_class_figure(p_workspace_id, 'sessions.places_booked_ahead');
  return jsonb_build_object('days', v_days, 'classes', (
    select coalesce(jsonb_agg(jsonb_build_object('session_id', c.session_id, 'service', c.service,
             'starts_at', c.starts_at, 'taken', c.taken, 'places', c.places) order by c.starts_at, c.session_id), '[]'::jsonb)
      from public.class_places_on_days(p_workspace_id, public.workspace_today(p_workspace_id), v_days) c));
end
$function$;
revoke execute on function public.class_places_ahead_v1(uuid) from public, anon;

-- the same, for the passes about to end
-- restates 1358
CREATE OR REPLACE FUNCTION public.passes_ending_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_month text := to_char(public.workspace_today(p_workspace_id), 'YYYY-MM');
  v_limits jsonb := public.overview_class_limits();
begin
  perform public.kpi_overview_scope(p_workspace_id, 'sessions.passes_ending', v_month, v_month);
  perform public.require_class_figure(p_workspace_id, 'sessions.passes_ending');
  return jsonb_build_object('max_sessions', v_limits -> 'pass_sessions', 'max_days', v_limits -> 'pass_days', 'passes', (
    select coalesce(jsonb_agg(jsonb_build_object('entitlement_id', p.entitlement_id, 'member_id', p.member_id,
             'name', public.session_person_name(m),
             'pass', p.pass, 'sessions_left', p.sessions_left, 'valid_until', p.valid_until)
             order by p.valid_until nulls last, p.sessions_left, p.entitlement_id), '[]'::jsonb)
      from public.passes_ending_on(p_workspace_id, public.workspace_today(p_workspace_id)) p
      join public.members m on m.id = p.member_id and public.session_bookable(p_workspace_id, m.id)));
end
$function$;
revoke execute on function public.passes_ending_v1(uuid) from public, anon;

-- The functions below are changed where they ask for the day and nowhere else: who may ask, and the words they refuse
-- with, stay as the apps in use know them. A place that is not found exactly once stops the migration.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

do $do$
declare
  v_def text;
begin
  -- the rate of a day nobody names is the one of the business's day
  v_def := pg_get_functiondef('public.workspace_default_vat_percent(uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$p_workspace_id, current_date$o$, $n$p_workspace_id, public.workspace_today(p_workspace_id)$n$);
  if v_def is null then raise exception '1427: an anchor of workspace_default_vat_percent is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- and the rate of the tariff
  v_def := pg_get_functiondef('public.workspace_tariff_vat_percent(uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$p_workspace_id, current_date$o$, $n$p_workspace_id, public.workspace_today(p_workspace_id)$n$);
  if v_def is null then raise exception '1427: an anchor of workspace_tariff_vat_percent is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- a day package: month and rate of one day
  v_def := pg_get_functiondef('public.buy_package(uuid, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_tz text;$o$, $n$  v_day date;$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  select timezone into v_tz from public.workspaces where id = p_workspace_id;$o$, $n$  v_day := public.workspace_today(p_workspace_id);$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$to_char(now() at time zone v_tz, 'YYYY-MM')$o$, $n$to_char(v_day, 'YYYY-MM')$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$v_pkg.vat_rate_id, current_date$o$, $n$v_pkg.vat_rate_id, v_day$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$workspace_default_vat_percent(p_workspace_id)$o$, $n$workspace_default_vat_percent(p_workspace_id, v_day)$n$);
  if v_def is null then raise exception '1427: an anchor of buy_package is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- a carnet: month and rate of one day
  v_def := pg_get_functiondef('public.sell_credit(uuid, uuid, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_tz text;$o$, $n$  v_day date;$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  select timezone into v_tz from public.workspaces where id = p_workspace_id;$o$, $n$  v_day := public.workspace_today(p_workspace_id);$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$to_char(now() at time zone v_tz, 'YYYY-MM')$o$, $n$to_char(v_day, 'YYYY-MM')$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$v_product.vat_rate_id, current_date$o$, $n$v_product.vat_rate_id, v_day$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$workspace_default_vat_percent(p_workspace_id)$o$, $n$workspace_default_vat_percent(p_workspace_id, v_day)$n$);
  if v_def is null then raise exception '1427: an anchor of sell_credit is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the payment an offset registers is of the business's month
  v_def := pg_get_functiondef('public.offset_member_claim_v1(uuid, uuid, uuid, bigint, integer, uuid, text)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$to_char(now(), 'YYYY-MM')$o$, $n$to_char(public.workspace_today(o.workspace_id), 'YYYY-MM')$n$);
  if v_def is null then raise exception '1427: an anchor of offset_member_claim_v1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- a deal without a first day begins with the business's month
  v_def := pg_get_functiondef('public.propose_price_negotiation(uuid, integer, integer, numeric, text, date, integer, jsonb)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$date_trunc('month', now())$o$, $n$date_trunc('month', public.workspace_today(v_member.workspace_id))$n$);
  if v_def is null then raise exception '1427: an anchor of propose_price_negotiation is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the tax category of a settlement. The day inside its signature stays the server's: nothing computes that signature again
  -- (verify_invoice_signature reads other facts and answers unverifiable for a settlement), so it is a mark, not a date
  v_def := pg_get_functiondef('public.settle_invoices(uuid, uuid, uuid[], text)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$'not_subject'), current_date);$o$, $n$'not_subject'), public.workspace_today(p_workspace_id));$n$);
  if v_def is null then raise exception '1427: an anchor of settle_invoices is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- a rate is in force from the business's day on
  v_def := pg_get_functiondef('public.set_vat_rates(uuid, jsonb)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$v_old.valid_from <= current_date$o$, $n$v_old.valid_from <= public.workspace_today(p_workspace_id)$n$);
  if v_def is null then raise exception '1427: an anchor of set_vat_rates is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- a period of a lease is over on the business's day
  v_def := pg_get_functiondef('public.settle_lease_charges_v1(uuid, uuid, integer, date, date, bigint, date, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$p_period_end > current_date$o$, $n$p_period_end > public.workspace_today(p_workspace_id)$n$);
  if v_def is null then raise exception '1427: an anchor of settle_lease_charges_v1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- a lease whose last day is there is ended at once
  v_def := pg_get_functiondef('public.give_lease_notice_v1(uuid, uuid, integer, date, date, text, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$p_effective_end <= current_date$o$, $n$p_effective_end <= public.workspace_today(p_workspace_id)$n$);
  if v_def is null then raise exception '1427: an anchor of give_lease_notice_v1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the rent of a room changes on the business's day
  v_def := pg_get_functiondef('public.room_rental_commitment_sync()'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_title text;$o$, $n$  v_title text;
  v_today date := public.workspace_today(new.workspace_id);$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$least(coalesce(ends_on, current_date - 1), current_date - 1)$o$, $n$least(coalesce(ends_on, v_today - 1), v_today - 1)$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$new.available_from, current_date$o$, $n$new.available_from, v_today$n$);
  if v_def is null then raise exception '1427: an anchor of room_rental_commitment_sync is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- a certificate begins on the business's day
  v_def := pg_get_functiondef('public.set_tax_exemption_certificate(uuid, uuid, text, text, text, date, date, text)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$coalesce(p_valid_from, current_date)$o$, $n$coalesce(p_valid_from, public.workspace_today(p_workspace_id))$n$);
  if v_def is null then raise exception '1427: an anchor of set_tax_exemption_certificate is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- and ends on it
  v_def := pg_get_functiondef('public.end_tax_exemption_certificate(uuid, date)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$coalesce(p_on, current_date)$o$, $n$coalesce(p_on, public.workspace_today(c.workspace_id))$n$);
  if v_def is null then raise exception '1427: an anchor of end_tax_exemption_certificate is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- and counts on it
  v_def := pg_get_functiondef('public.sales_tax_certificate_of(uuid, uuid, text, date)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$c.valid_from <= coalesce(p_on, current_date)$o$, $n$c.valid_from <= coalesce(p_on, public.workspace_today(p_workspace_id))$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$c.valid_to >= coalesce(p_on, current_date)$o$, $n$c.valid_to >= coalesce(p_on, public.workspace_today(p_workspace_id))$n$);
  if v_def is null then raise exception '1427: an anchor of sales_tax_certificate_of is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the licence is read on the business's day; the day an app names counts as before
  v_def := pg_get_functiondef('public.workspace_licence_status(uuid, date)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$p_on date DEFAULT CURRENT_DATE$o$, $n$p_on date DEFAULT NULL::date$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_override boolean := false;$o$, $n$  v_override boolean := false;
  v_on date := coalesce(p_on, public.workspace_today(p_workspace));$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$p_on <= lp.free_until$o$, $n$v_on <= lp.free_until$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$'evaluated_on', p_on$o$, $n$'evaluated_on', v_on$n$);
  if v_def is null then raise exception '1427: an anchor of workspace_licence_status is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$do$;

select public.set_deskilo_schema_version(1427);
