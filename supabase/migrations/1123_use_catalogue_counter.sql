-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two nullable columns, one command, four functions restated with the same parameters; with `useCatalogue` off every path
--  is the one before, so an app of the last release books, sells and corrects as before)
--
-- #4718 P4 -- the practice, the salon and the counter spend from the one catalogue, and every pass is a till key.
--   * A session (a class, or a practice's or a salon's appointment, 1065) is paid by a pass counted in sessions (one) or,
--     with `useCatalogue` on, by a pass counted in hours: as many as the session lasts, counted by price_units_in (1118).
--     Soonest-expiring first; a cancellation gives back what was taken (its `units`).
--   * A carnet and a day package are till keys: their catalogue row names the till item (`catalogue_item_id`), set by
--     use_catalogue_set_till_item_v1. A finalized receipt writes the coworking row that owns the sale (a carnet in
--     `member_credits`, the month's extension in `quota_extensions`, each naming the receipt line), and the mirror (1116)
--     holds it in the catalogue; the receipt is the sale, so no ledger charge is posted. A studio product sold at the
--     counter keeps its unit and its validity rule.
--   * A corrected receipt removes what it sold: a studio pass is revoked as before, a carnet nobody used is removed and a
--     used one keeps only what was used, a month's extension is removed.
-- Refusals: DKO16 a till key is refused (reason: unknown, not_a_pass, item_taken); DKN01 the feature is off.

-- ── the receipt line a coworking sale came from ────────────────────────────────────────────────────────────────────────
-- audience: all row readers (who reads a carnet or a month's extension reads the receipt line that sold it, when one did)
alter table public.member_credits
  add column if not exists counter_line_id uuid references public.counter_receipt_lines (id) on delete set null;
alter table public.quota_extensions
  add column if not exists counter_line_id uuid references public.counter_receipt_lines (id) on delete set null;
create index if not exists member_credits_counter_line on public.member_credits (counter_line_id) where counter_line_id is not null;
create index if not exists quota_extensions_counter_line on public.quota_extensions (counter_line_id)
  where counter_line_id is not null;

-- ── a session paid by its unit ─────────────────────────────────────────────────────────────────────────────────────────
-- audience: TIME (a session's date and length in the business's time zone decide what pays and how much)
-- restates 1073: as patched by 1116 (only what is counted in sessions), and with the catalogue on what is counted in hours,
-- as many as the session lasts
create or replace function public.session_entitlement_take(p_workspace_id uuid, p_booking_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_use public.session_entitlement_uses;
  v_booking public.session_bookings;
  v_day date;
  v_category uuid;
  v_e public.session_entitlements;
  v_id uuid;
  v_used int;
  v_hours int;
  v_units int;
begin
  select * into v_use from public.session_entitlement_uses u
   where u.workspace_id = p_workspace_id and u.booking_id = p_booking_id and u.state = 'used';
  if v_use.id is not null then
    return jsonb_build_object('use_id', v_use.id, 'entitlement_id', v_use.entitlement_id, 'replayed', true);
  end if;
  select * into v_booking from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id for update;
  if v_booking.id is null then
    perform public.refuse('DKO03', '{"reason": "booking_unknown"}'::jsonb, 'no such booking');
  end if;
  -- the session's date in the business's time zone, its service's category, and (the catalogue on) its hours
  select (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date, sv.category_id,
         case when public.use_catalogue_on(p_workspace_id)
              then greatest(coalesce(public.price_units_in('hour', s.starts_at, s.ends_at, p_workspace_id), 1), 1) end
    into v_day, v_category, v_hours
    from public.sessions s
    join public.workspaces w on w.id = s.workspace_id
    join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
   where s.workspace_id = p_workspace_id and s.id = v_booking.session_id;
  -- the applicable entitlements, the one that expires first then the oldest; each locked, then judged again under its lock
  for v_id in
    select e.id from public.session_entitlements e
     where e.workspace_id = p_workspace_id and e.member_id = v_booking.member_id and e.state = 'active'
       and (e.unit = 'session' or (v_hours is not null and e.unit = 'hour'))
       and e.valid_from <= v_day and (e.valid_until is null or e.valid_until >= v_day)
       and (jsonb_array_length(coalesce(e.product -> 'category_ids', '[]'::jsonb)) = 0
            or (v_category is not null and e.product -> 'category_ids' ? v_category::text))
       and not exists (select 1 from public.session_entitlement_freezes f
                        where f.entitlement_id = e.id and v_day between f.from_date and f.to_date)
     order by e.valid_until nulls last, e.created_datetime, e.id
  loop
    select * into v_e from public.session_entitlements e where e.id = v_id and e.state = 'active' for update;
    continue when v_e.id is null;
    v_units := case when v_e.unit = 'hour' then v_hours else 1 end;
    if v_e.sessions_left is not null then
      continue when v_e.sessions_left < v_units;
    elsif (v_e.product ->> 'quota') is not null then
      select coalesce(sum(u.units), 0)::int into v_used from public.session_entitlement_uses u
       where u.entitlement_id = v_e.id and u.state = 'used'
         and date_trunc(v_e.product ->> 'quota_period', u.period_date) = date_trunc(v_e.product ->> 'quota_period', v_day);
      continue when v_used + v_units > (v_e.product ->> 'quota')::int;
    end if;
    update public.session_entitlements set sessions_left = sessions_left - v_units where id = v_e.id and sessions_left is not null;
    insert into public.session_entitlement_uses (workspace_id, entitlement_id, booking_id, period_date, units)
    values (p_workspace_id, v_e.id, p_booking_id, v_day, v_units)
    returning * into v_use;
    update public.session_bookings set paid_kind = 'session_entitlement', paid_ref = v_use.id where id = p_booking_id;
    return jsonb_build_object('use_id', v_use.id, 'entitlement_id', v_e.id, 'replayed', false);
  end loop;
  perform public.refuse('DKO03', jsonb_build_object('reason', 'nothing_to_take', 'period_date', v_day),
    'the person holds nothing that pays for this session');
end;
$function$;
revoke execute on function public.session_entitlement_take(uuid, uuid) from public, anon, authenticated;

-- restates 1073: what the use took comes back (its units, one for a session)
create or replace function public.session_entitlement_give_back(p_workspace_id uuid, p_booking_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_use public.session_entitlement_uses;
begin
  select * into v_use from public.session_entitlement_uses u
   where u.workspace_id = p_workspace_id and u.booking_id = p_booking_id and u.state = 'used' for update;
  if v_use.id is null then
    return jsonb_build_object('given_back', false);
  end if;
  update public.session_entitlement_uses set state = 'given_back', given_back_at = now() where id = v_use.id;
  -- what paid for the session comes back to it; its validity stays as it is
  update public.session_entitlements set sessions_left = sessions_left + v_use.units
   where id = v_use.entitlement_id and sessions_left is not null;
  update public.session_bookings set paid_kind = null, paid_ref = null where id = p_booking_id and paid_ref = v_use.id;
  return jsonb_build_object('given_back', true, 'use_id', v_use.id, 'entitlement_id', v_use.entitlement_id);
end;
$function$;
revoke execute on function public.session_entitlement_give_back(uuid, uuid) from public, anon, authenticated;

-- ── every pass a till key ──────────────────────────────────────────────────────────────────────────────────────────────
-- The last day a pass bought on [p_from] is valid, by its product's rule: days, months, to the end of the month, or none.
create or replace function public.use_catalogue_valid_until(p_p public.session_entitlement_products, p_from date)
returns date
language sql
immutable
set search_path = public
as $fn$
  select case p_p.validity_rule
    when 'days' then p_from + p_p.validity_days - 1
    when 'months' then (p_from + make_interval(months => p_p.validity_months))::date - 1
    when 'calendar_month' then (date_trunc('month', p_from) + make_interval(months => 1))::date - 1
  end
$fn$;
revoke execute on function public.use_catalogue_valid_until(public.session_entitlement_products, date) from public, anon, authenticated;

-- [p_units] of the coworking pass [p_p] sold on receipt line [p_line] to [p_member]: a carnet or the month's extension,
-- written where it is owned; the mirror holds it in the catalogue.
create or replace function public.use_catalogue_counter_sell(
  p_p public.session_entitlement_products, p_member uuid, p_line uuid, p_units int)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_today date := public.workspace_today(p_p.workspace_id);
begin
  if p_p.legacy ->> 'table' = 'credit_products' then
    insert into public.member_credits
      (workspace_id, member_id, product_id, half_days, purchased_at, expires_at, source, price_cents, vat_rate_id, counter_line_id)
    select c.workspace_id, p_member, c.id, c.half_days, now(),
           case when c.validity_months is null then null else now() + make_interval(months => c.validity_months) end,
           'carnet', c.price_cents, c.vat_rate_id, p_line
      from public.credit_products c, generate_series(1, p_units)
     where c.workspace_id = p_p.workspace_id and c.id = (p_p.legacy ->> 'id')::uuid;
  elsif p_p.legacy ->> 'table' = 'packages' then
    insert into public.quota_extensions (workspace_id, member_id, period, half_days, counter_line_id)
    select k.workspace_id, p_member, to_char(v_today, 'YYYY-MM'), k.days * 2, p_line
      from public.packages k, generate_series(1, p_units)
     where k.workspace_id = p_p.workspace_id and k.id = (p_p.legacy ->> 'id')::uuid;
  end if;
end
$fn$;
revoke execute on function public.use_catalogue_counter_sell(public.session_entitlement_products, uuid, uuid, int)
  from public, anon, authenticated;

-- audience: TIME (the day a pass sold at the counter starts is the business's day)
-- restates 1077: a studio product keeps its unit and its validity rule; with the catalogue on, a carnet or a day package
-- sold at the counter is written where it is owned
create or replace function public.session_entitlements_on_counter_sale()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
declare
  l record;
  v_p public.session_entitlement_products;
  v_units int;
  v_today date;
  v_passes boolean;
  v_catalogue boolean;
begin
  if not (old.state = 'draft' and new.state = 'finalized' and new.kind = 'sale') then
    return null;
  end if;
  v_passes := public.feature_effective(new.workspace_id, 'sessionPasses');
  v_catalogue := public.use_catalogue_on(new.workspace_id);
  if not (v_passes or v_catalogue) then
    return null;
  end if;
  for l in select x.id, x.item_id, x.quantity from public.counter_receipt_lines x
            where x.workspace_id = new.workspace_id and x.receipt_id = new.id and x.item_id is not null order by x.line_no loop
    select * into v_p from public.session_entitlement_products p
     where p.workspace_id = new.workspace_id and p.catalogue_item_id = l.item_id and p.active;
    continue when v_p.id is null;
    continue when (v_p.legacy is null and not v_passes) or (v_p.legacy is not null and not v_catalogue);
    if new.financial_subject_id is null then
      perform public.refuse('DKO07', '{"reason": "holder_required"}'::jsonb, 'a session product is sold to the person who will hold it');
    end if;
    if l.quantity <> trunc(l.quantity) or l.quantity < 1 then
      perform public.refuse('DKO07', '{"reason": "whole_units"}'::jsonb, 'a session product is sold whole');
    end if;
    v_units := l.quantity::int;
    if v_p.legacy is not null then
      perform public.use_catalogue_counter_sell(v_p, new.financial_subject_id, l.id, v_units);
      continue;
    end if;
    v_today := coalesce(v_today, public.workspace_today(new.workspace_id));
    insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                             state, source_kind, source_line_id, source_unit, unit)
    select new.workspace_id, new.financial_subject_id, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
           public.use_catalogue_valid_until(v_p, v_today), 'active', 'counter', l.id, u, v_p.unit
      from generate_series(1, v_units) u
    on conflict (workspace_id, source_line_id, source_unit) where source_kind = 'counter' do nothing;
  end loop;
  return null;
end;
$function$;
revoke execute on function public.session_entitlements_on_counter_sale() from public, anon, authenticated;

-- restates 1077: a corrected sale also removes the carnets and month's extensions it sold
create or replace function public.session_entitlements_on_counter_correction()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_units int;
  c record;
begin
  -- whether or not the session passes are on: a corrected sale never leaves its passes to be used again
  if new.corrects_line_id is null then
    return null;
  end if;
  v_units := floor(new.quantity)::int;
  update public.session_entitlements e set state = 'revoked', revision = e.revision + 1
   where e.id in (
     select x.id from public.session_entitlements x
      where x.workspace_id = new.workspace_id and x.source_kind = 'counter' and x.source_line_id = new.corrects_line_id
        and x.state <> 'revoked'
      order by (select count(*) from public.session_entitlement_uses u where u.entitlement_id = x.id and u.state = 'used'),
               x.source_unit desc
      limit v_units);
  -- a carnet it sold: removed when nobody used it, else it keeps only what was used
  for c in
    select x.id, coalesce((select sum(u.half_days) from public.member_credit_uses u
                            where u.credit_id = x.id and u.released_at is null), 0)::int as used
      from public.member_credits x
     where x.workspace_id = new.workspace_id and x.counter_line_id = new.corrects_line_id and x.half_days > coalesce(
             (select sum(u.half_days) from public.member_credit_uses u where u.credit_id = x.id and u.released_at is null), 0)
     order by 2, x.created_datetime desc
     limit v_units
  loop
    if c.used = 0 then
      delete from public.member_credits where id = c.id;
    else
      update public.member_credits set half_days = c.used where id = c.id;
    end if;
  end loop;
  delete from public.quota_extensions q
   where q.id in (select x.id from public.quota_extensions x
                   where x.workspace_id = new.workspace_id and x.counter_line_id = new.corrects_line_id
                   order by x.created_datetime desc limit v_units);
  return null;
end;
$function$;
revoke execute on function public.session_entitlements_on_counter_correction() from public, anon, authenticated;

-- ── who names a pass's till key ───────────────────────────────────────────────────────────────────────────────────────
-- [p_item_id] becomes the till item that sells the coworking pass [p_product_id] (a carnet or a day package), or none when
-- null. Whoever manages billing, with the catalogue on.
create or replace function public.use_catalogue_set_till_item_v1(p_workspace_id uuid, p_product_id uuid, p_item_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_p public.session_entitlement_products;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    perform public.refuse('DKO16', '{"reason": "not_allowed"}'::jsonb, 'only someone who manages billing names a till key');
  end if;
  if not public.use_catalogue_on(p_workspace_id) then
    perform public.refuse('DKN01', '{"feature": "useCatalogue"}'::jsonb, 'the catalogue is off in this workspace');
  end if;
  select * into v_p from public.session_entitlement_products p
   where p.workspace_id = p_workspace_id and p.id = p_product_id for update;
  if v_p.id is null then
    perform public.refuse('DKO16', '{"reason": "unknown"}'::jsonb, 'no such pass');
  end if;
  if coalesce(v_p.legacy ->> 'table', '') not in ('credit_products', 'packages') then
    perform public.refuse('DKO16', '{"reason": "not_a_pass"}'::jsonb, 'only a carnet or a day package is named a till key here');
  end if;
  if p_item_id is not null and exists (
       select 1 from public.session_entitlement_products p
        where p.workspace_id = p_workspace_id and p.catalogue_item_id = p_item_id and p.id <> v_p.id) then
    perform public.refuse('DKO16', '{"reason": "item_taken"}'::jsonb, 'that till item already sells another pass');
  end if;
  update public.session_entitlement_products set catalogue_item_id = p_item_id, revision = revision + 1 where id = v_p.id;
  return jsonb_build_object('id', v_p.id, 'catalogue_item_id', p_item_id);
end
$fn$;
revoke execute on function public.use_catalogue_set_till_item_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.use_catalogue_set_till_item_v1(uuid, uuid, uuid) to authenticated;

select public.set_deskilo_schema_version(1123);
