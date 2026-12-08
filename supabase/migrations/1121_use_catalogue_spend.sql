-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (new functions and anchored patches; with `useCatalogue` off every path is the one before; on, the coworking rows are
--  still written beside the catalogue's, so an app of the last release reads carnets, packages and guest passes as before)
--
-- #4718 P2b -- with `useCatalogue` on, a place booking spends from the one catalogue, and a sale writes there first.
--   * The month's share first (member_quota_shortfall, unchanged), then the passes counted in half-days the person holds,
--     soonest-expiring first, then the oldest; a cancelled or moved booking gives its uses back (use_catalogue_rebalance,
--     the rebalance of 0237 read from the catalogue). A carnet's use is written in the catalogue first and its coworking row
--     under the same id, so the mirror (1116) meets the row it would have made; a pass with no coworking row (granted in
--     the catalogue) is spent there alone.
--   * The month's live uses are read from the catalogue (member_credit_uses_in_period): the quota check, the statement and
--     the rebalance count what was spent from any pass, not only from carnets.
--   * sell_credit, buy_package and sell_guest_pass write the holding first, under the id the coworking row then takes.
--   * Off, nothing changes: the switch is read in each place, and the mirror keeps the catalogue current as in 1116.

create or replace function pg_temp.anchor_once(p_def text, p_old text, p_new text, p_what text)
returns text
language plpgsql
as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception '1121: % is not found exactly once', p_what using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;
revoke execute on function pg_temp.anchor_once(text, text, text, text) from public;

-- ── whether the catalogue is spent ──────────────────────────────────────────────────────────────────────
create or replace function public.use_catalogue_on(p_workspace_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $fn$
  select coalesce(public.feature_effective(p_workspace_id, 'useCatalogue'), false)
$fn$;
revoke execute on function public.use_catalogue_on(uuid) from public, anon, authenticated;

-- ── the month's live uses ───────────────────────────────────────────────────────────────────────────────
-- audience: TIME (the half-days a member-month holds: from the catalogue when it is spent, else from the carnets' uses)
-- restates 0237: the same sum of a member-month's live carnet uses, or the catalogue's uses when it is spent
create or replace function public.member_credit_uses_in_period(
  p_member_id uuid, p_from timestamptz, p_to timestamptz)
returns int
language sql
stable
security definer
set search_path = public
as $$
  select case
    when public.use_catalogue_on((select m.workspace_id from public.members m where m.id = p_member_id)) then
      (select coalesce(sum(u.units), 0)::int
         from public.session_entitlement_uses u
         join public.reservations r on r.id = u.reservation_id
        where r.member_id = p_member_id
          and u.state = 'used'
          and r.starts_at >= p_from and r.starts_at < p_to)
    else
      (select coalesce(sum(u.half_days), 0)::int
         from public.member_credit_uses u
         join public.reservations r on r.id = u.reservation_id
        where r.member_id = p_member_id
          and u.released_at is null
          and r.starts_at >= p_from and r.starts_at < p_to)
  end;
$$;
revoke execute on function public.member_credit_uses_in_period(uuid, timestamptz, timestamptz)
  from public, anon, authenticated;

-- ── a carnet's holding, from its row or from a sale ─────────────────────────────────────────────────────
-- [p_credit]'s holding with [p_left] half-days left; use_catalogue_put_credit counts them from its uses, a sale gives them all.
create or replace function public.use_catalogue_hold_credit(p_credit public.member_credits, p_left int)
returns uuid
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_tz text;
begin
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_credit.workspace_id;
  return public.use_catalogue_put_holding(p_credit.workspace_id, p_credit.member_id,
    public.use_catalogue_credit_product(p_credit),
    jsonb_build_object('table', 'member_credits', 'id', p_credit.id::text),
    p_left,
    (p_credit.purchased_at at time zone v_tz)::date,
    case when p_credit.expires_at is null then null
         else greatest(public.use_catalogue_last_day(p_credit.expires_at, v_tz),
                       (p_credit.purchased_at at time zone v_tz)::date) end);
end
$fn$;
revoke execute on function public.use_catalogue_hold_credit(public.member_credits, int) from public, anon, authenticated;

-- restates 1116: a carnet's holding, its half-days less the live uses (the holding itself is use_catalogue_hold_credit)
create or replace function public.use_catalogue_put_credit(p_credit_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $fn$
declare
  c public.member_credits;
begin
  select * into c from public.member_credits where id = p_credit_id;
  if c.id is null then return null; end if;
  return public.use_catalogue_hold_credit(c,
    c.half_days - coalesce((select sum(u.half_days) from public.member_credit_uses u
                             where u.credit_id = c.id and u.released_at is null), 0)::int);
end
$fn$;
revoke execute on function public.use_catalogue_put_credit(uuid) from public, anon, authenticated;

-- ── spending and giving back ────────────────────────────────────────────────────────────────────────────
-- [p_n] half-days of the carnet held as [p_holding] pay [p_reservation_id]: the catalogue's use first, then the carnet's
-- use under the same id (a live use of the same booking and carnet grows instead).
create or replace function public.use_catalogue_spend_credit(
  p_holding public.session_entitlements, p_reservation_id uuid, p_day date, p_n int)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_credit uuid := (p_holding.legacy ->> 'id')::uuid;
  v_id uuid;
begin
  select u.id into v_id from public.member_credit_uses u
   where u.reservation_id = p_reservation_id and u.credit_id = v_credit and u.released_at is null;
  if v_id is not null then
    update public.member_credit_uses set half_days = half_days + p_n where id = v_id;
    return;
  end if;
  v_id := gen_random_uuid();
  insert into public.session_entitlement_uses
    (workspace_id, entitlement_id, reservation_id, units, period_date, state, legacy)
  values (p_holding.workspace_id, p_holding.id, p_reservation_id, p_n, p_day, 'used',
          jsonb_build_object('table', 'member_credit_uses', 'id', v_id::text));
  insert into public.member_credit_uses (id, workspace_id, credit_id, reservation_id, half_days)
  values (v_id, p_holding.workspace_id, v_credit, p_reservation_id, p_n);
end
$fn$;
revoke execute on function public.use_catalogue_spend_credit(public.session_entitlements, uuid, date, int)
  from public, anon, authenticated;

-- [p_excess] half-days of the use [p_use] given back: a carnet's through its coworking row (the mirror follows), a pass
-- held only in the catalogue there. Returns the half-days given back.
create or replace function public.use_catalogue_give_back(p_use public.session_entitlement_uses, p_excess int)
returns int
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_n int := least(p_use.units, p_excess);
begin
  if p_use.legacy ->> 'table' = 'member_credit_uses' then
    if v_n = p_use.units then
      update public.member_credit_uses set released_at = now() where id = (p_use.legacy ->> 'id')::uuid;
    else
      update public.member_credit_uses set half_days = half_days - v_n where id = (p_use.legacy ->> 'id')::uuid;
    end if;
    return v_n;
  end if;
  if v_n = p_use.units then
    update public.session_entitlement_uses set state = 'given_back', given_back_at = now() where id = p_use.id;
  else
    update public.session_entitlement_uses set units = units - v_n where id = p_use.id;
  end if;
  update public.session_entitlements set sessions_left = sessions_left + v_n
   where id = p_use.entitlement_id and sessions_left is not null;
  return v_n;
end
$fn$;
revoke execute on function public.use_catalogue_give_back(public.session_entitlement_uses, int) from public, anon, authenticated;

-- audience: TIME (a member-month: what its bookings need beyond the share, against what its passes already pay)
-- The rebalance of 0237 read from the catalogue: beyond the share, the passes counted in half-days pay, soonest-expiring
-- first, then the oldest, each locked; fewer needed, the uses of bookings that stopped counting go back first, then the
-- most recent. The month's extensions and a guest's pass are not spent: they raise the share (member_quota_shortfall).
create or replace function public.use_catalogue_rebalance(p_member_id uuid, p_at timestamptz, p_reservation_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_member public.members;
  v_tz text;
  v_month date;
  v_from timestamptz;
  v_to timestamptz;
  v_day date;
  v_need int;
  v_held int;
  v_take int;
  v_n int;
  v_excess int;
  v_e public.session_entitlements;
  v_use public.session_entitlement_uses;
begin
  select * into v_member from public.members where id = p_member_id;
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = v_member.workspace_id;
  v_month := date_trunc('month', p_at at time zone v_tz)::date;
  v_from := v_month::timestamp at time zone v_tz;
  v_to := (v_month + make_interval(months => 1))::timestamp at time zone v_tz;

  v_need := public.member_quota_shortfall(p_member_id, p_at);
  v_held := public.member_credit_uses_in_period(p_member_id, v_from, v_to);

  if v_need > v_held then
    select (r.starts_at at time zone v_tz)::date into v_day
      from public.reservations r
     where r.id = p_reservation_id and r.member_id = p_member_id
       and r.status in ('reserved', 'checked_in', 'completed')
       and r.starts_at >= v_from and r.starts_at < v_to;
    if v_day is null then
      return;
    end if;
    v_take := v_need - v_held;
    for v_e in
      select e.* from public.session_entitlements e
       where e.workspace_id = v_member.workspace_id and e.member_id = p_member_id
         and e.state = 'active' and e.unit = 'half_day' and e.sessions_left > 0
         and coalesce(e.legacy ->> 'table', '') not in ('quota_extensions', 'guest_passes', 'members')
         and (e.valid_until is null or e.valid_until >= (p_at at time zone v_tz)::date)
       order by e.valid_until nulls last, e.valid_from, e.created_datetime, e.id
         for update of e
    loop
      exit when v_take <= 0;
      v_n := least(v_take, v_e.sessions_left);
      if v_e.legacy ->> 'table' = 'member_credits' then
        perform public.use_catalogue_spend_credit(v_e, p_reservation_id, v_day, v_n);
      else
        insert into public.session_entitlement_uses
          (workspace_id, entitlement_id, reservation_id, units, period_date, state)
        values (v_e.workspace_id, v_e.id, p_reservation_id, v_n, v_day, 'used');
        update public.session_entitlements set sessions_left = sessions_left - v_n where id = v_e.id;
      end if;
      v_take := v_take - v_n;
    end loop;
    -- What is still missing is assert_member_quota's to refuse.
  elsif v_need < v_held then
    v_excess := v_held - v_need;
    for v_use in
      select u.* from public.session_entitlement_uses u
        join public.reservations r on r.id = u.reservation_id
       where r.member_id = p_member_id and u.state = 'used'
         and r.starts_at >= v_from and r.starts_at < v_to
       order by (r.status in ('reserved', 'checked_in', 'completed')) asc, u.created_datetime desc, u.id desc
    loop
      exit when v_excess <= 0;
      v_excess := v_excess - public.use_catalogue_give_back(v_use, v_excess);
    end loop;
  end if;
end
$fn$;
revoke execute on function public.use_catalogue_rebalance(uuid, timestamptz, uuid) from public, anon, authenticated;

-- ── the sales: the holding first, under the id the coworking row takes ─────────────────────────────────────
-- restates 0236: the carnet's holding written in the catalogue first when it is spent, under the id the carnet then takes; its VAT rate read on the business's day
CREATE OR REPLACE FUNCTION public.sell_credit(p_workspace_id uuid, p_member_id uuid, p_product_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_product public.credit_products;
  v_tz text;
  v_period text;
  v_vat numeric;
  v_ledger uuid;
  v_credit uuid;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'only someone who issues invoices sells a carnet';
  end if;
  if not public.feature_effective(p_workspace_id, 'placeBooking') then
    raise exception 'place booking is off in this workspace' using errcode = '55000';
  end if;
  if not public.feature_effective(p_workspace_id, 'carnets') then
    raise exception 'carnets are off in this workspace';
  end if;
  select * into v_member from public.members
   where id = p_member_id and workspace_id = p_workspace_id and status = 'active';
  if v_member.id is null then
    raise exception 'not an active member of this workspace';
  end if;
  select * into v_product from public.credit_products
   where id = p_product_id and workspace_id = p_workspace_id and active;
  if v_product.id is null then
    raise exception 'unknown or inactive carnet';
  end if;

  select timezone into v_tz from public.workspaces where id = p_workspace_id;
  v_period := to_char(now() at time zone v_tz, 'YYYY-MM');
  if public.workspace_charges_vat(p_workspace_id) then
    select coalesce(public.vat_rate_percent_at(v_product.vat_rate_id, public.workspace_today(p_workspace_id)),
                    public.workspace_default_vat_percent(p_workspace_id))
      into v_vat;
  else
    v_vat := 0;
  end if;

  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, vat_percent)
  values (p_workspace_id, p_member_id, 'charge', 'package', v_product.price_cents,
          v_product.name, v_period, v_vat)
  returning id into v_ledger;

  v_credit := gen_random_uuid();
  -- #4718 P2b: with one catalogue, the carnet is held there first
  if public.use_catalogue_on(p_workspace_id) then
    perform public.use_catalogue_hold_credit(jsonb_populate_record(null::public.member_credits, jsonb_build_object(
      'id', v_credit, 'workspace_id', p_workspace_id, 'member_id', p_member_id, 'product_id', v_product.id,
      'half_days', v_product.half_days, 'purchased_at', now(), 'source', 'carnet',
      'expires_at', case when v_product.validity_months is null then null
                         else now() + make_interval(months => v_product.validity_months) end)),
      v_product.half_days);
  end if;
  insert into public.member_credits
    (id, workspace_id, member_id, product_id, half_days, purchased_at, expires_at,
     source, price_cents, vat_rate_id, ledger_entry_id)
  values (v_credit, p_workspace_id, p_member_id, v_product.id, v_product.half_days, now(),
          case when v_product.validity_months is null then null
               else now() + make_interval(months => v_product.validity_months) end,
          'carnet', v_product.price_cents, v_product.vat_rate_id, v_ledger)
  returning id into v_credit;
  return v_credit;
end $function$;

-- restates 0095: the month's extension held in the catalogue first when it is spent, under the id the extension then takes; its VAT rate read on the business's day
CREATE OR REPLACE FUNCTION public.buy_package(p_workspace_id uuid, p_package_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_pkg public.packages;
  v_tz text;
  v_period text;
  v_ext_id uuid;
  v_vat numeric;
  v_unit int;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select * into v_member from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_member.id is null then raise exception 'not an active member'; end if;
  if coalesce(v_member.overage_policy, 'blocked') <> 'package' then
    raise exception 'member is not on the package plan';
  end if;

  select * into v_pkg from public.packages
    where id = p_package_id and workspace_id = p_workspace_id and active;
  if v_pkg.id is null then raise exception 'unknown or inactive package'; end if;

  v_unit := coalesce(public.negotiated_item_price(v_member.id, 'packages', v_pkg.id), v_pkg.price_cents);
  select timezone into v_tz from public.workspaces where id = p_workspace_id;
  v_period := to_char(now() at time zone v_tz, 'YYYY-MM');

  v_ext_id := gen_random_uuid();
  -- #4718 P2b: with one catalogue, the month's extension is held there first
  if public.use_catalogue_on(p_workspace_id) then
    perform public.use_catalogue_put_extension(jsonb_populate_record(null::public.quota_extensions, jsonb_build_object(
      'id', v_ext_id, 'workspace_id', p_workspace_id, 'member_id', v_member.id, 'period', v_period,
      'half_days', v_pkg.days * 2)));
  end if;
  insert into public.quota_extensions
    (id, workspace_id, member_id, period, half_days)
  values (v_ext_id, p_workspace_id, v_member.id, v_period, v_pkg.days * 2)
  returning id into v_ext_id;

  if public.workspace_charges_vat(p_workspace_id) then
    select coalesce(
        public.vat_rate_percent_at(v_pkg.vat_rate_id, public.workspace_today(p_workspace_id)),
        public.workspace_default_vat_percent(p_workspace_id))
      into v_vat;
  else
    v_vat := 0;
  end if;

  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description,
     period, vat_percent)
  values (
    p_workspace_id, v_member.id, 'charge', 'package', v_unit,
    v_pkg.name || ' (' || v_pkg.days || 'd)', v_period, v_vat
  );

  return v_ext_id;
end;
$function$;

-- ── the anchored patches ───────────────────────────────────────────────────────────────────────────────
do $patch$
declare
  v_def text;
begin
  -- rebalance_member_credits (0237): with the catalogue spent, the rebalance reads and writes it
  v_def := pg_get_functiondef('public.rebalance_member_credits(uuid,timestamptz,uuid)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def,
    E'  if v_member.id is null or coalesce(v_member.overage_policy, ''blocked'') = ''payg'' then\n    return;\n  end if;\n',
    E'  if v_member.id is null or coalesce(v_member.overage_policy, ''blocked'') = ''payg'' then\n    return;\n  end if;\n'
    || E'  -- #4718 P2b: with one catalogue, the passes it holds are spent from it\n'
    || E'  if public.use_catalogue_on(v_member.workspace_id) then\n'
    || E'    perform public.use_catalogue_rebalance(p_member_id, p_at, p_reservation_id);\n    return;\n  end if;\n',
    'the member read');
  execute v_def;

  -- sell_guest_pass: the pass held first, under the id its row takes
  v_def := pg_get_functiondef(
    'public.sell_guest_pass(uuid,uuid,jsonb,uuid,timestamptz,timestamptz,uuid,boolean,text,integer)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def,
    E'  insert into public.guest_passes\n    (workspace_id, offer_id, member_id, client_request_id, unit, units, unit_price_cents,\n'
    || E'     amount_cents, starts_at, ends_at, reservation_ids, invoice_id, payment_event_id, sold_by)\n'
    || E'  values (p_workspace_id, v_offer.id, v_member, p_request_id, v_offer.unit, v_units,\n',
    E'  v_pass := gen_random_uuid();\n'
    || E'  -- #4718 P2b: with one catalogue, the pass is held there first\n'
    || E'  if public.use_catalogue_on(p_workspace_id) then\n'
    || E'    perform public.use_catalogue_put_guest_pass(jsonb_populate_record(null::public.guest_passes, jsonb_build_object(\n'
    || E'      ''id'', v_pass, ''workspace_id'', p_workspace_id, ''offer_id'', v_offer.id, ''member_id'', v_member,\n'
    || E'      ''starts_at'', p_starts_at,\n'
    || E'      ''ends_at'', ((p_ends_at at time zone v_tz) + make_interval(days => p_days - 1)) at time zone v_tz)));\n'
    || E'  end if;\n'
    || E'  insert into public.guest_passes\n    (id, workspace_id, offer_id, member_id, client_request_id, unit, units, unit_price_cents,\n'
    || E'     amount_cents, starts_at, ends_at, reservation_ids, invoice_id, payment_event_id, sold_by)\n'
    || E'  values (v_pass, p_workspace_id, v_offer.id, v_member, p_request_id, v_offer.unit, v_units,\n',
    'the pass written');
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1121);
