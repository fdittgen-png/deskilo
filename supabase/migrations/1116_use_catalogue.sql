-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (columns with defaults, wider checks, mirror triggers and one reader; anchored patches of session_entitlement_take,
--  session_entitlement_product_for_sale and workspace_setup_status, and mcp_op_list_my_session_holdings restated; the coworking tables stay the source of truth, so an app of the last release reads and writes them
--  as before)
--
-- #4718 P1 -- one catalogue of what a customer buys to use the business: the studio's products and holdings (1073, S4) widen to
-- coworking, and every coworking product and holding is mirrored into them, with no loss.
--   * A product says what one use is (`unit`: a session, a half-day, a day, an hour), how long it stays valid (`validity_rule`:
--     days, months, to the end of the month bought, or without end), and for a membership whether its monthly allowance is a
--     share of the month's open half-days (`quota_basis` share, `share_pct`) priced by the fee bands (`fee_rule` share_band).
--   * The units are data, known in one place (price_unit_known); `fee_rule` rule leaves the price to price-rule lines (#4720).
--   * `legacy` names the coworking row a product, a holding or a use mirrors: carnets (`credit_products`, `member_credits`,
--     `member_credit_uses`), day packages (`packages`) and the month's extensions (`quota_extensions`), guest passes
--     (`guest_pass_offers`, `guest_passes`), and the shares a member holds (`members.subscription_pct`, priced by the levels
--     the business offers). Triggers on those tables keep the mirror current; deleting a coworking row deletes its mirror.
--   * A use pays for a place booking (`reservation_id`, `units` half-days) or for a session booking (`booking_id`, one).
--   * The studio's booking takes only what is counted in sessions; its rows and readers are otherwise unchanged.
--   * use_catalogue_balance_v1(ws, member): what a person holds, per unit, and the memberships in force.

-- ── price units: one place that knows them ─────────────────────────────────────────────────────────────
-- #4718, #4720: a price unit names how a price applies to what is used -- per session, per hour, half day, day, week, month
-- or year, or flat for the whole. The units are data checked here; how many of them a span holds is defined beside this,
-- once, so a new unit is one case in one place and never a new check.
create or replace function public.price_unit_known(p_unit text)
returns boolean
language sql
immutable
set search_path = public
as $fn$
  select p_unit in ('session', 'hour', 'half_day', 'day', 'week', 'month', 'year', 'flat')
$fn$;
revoke execute on function public.price_unit_known(text) from public, anon;
grant execute on function public.price_unit_known(text) to authenticated;

-- ── the catalogue's columns ────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (who reads the business's products and holdings reads what one use is and what a row mirrors)
alter table public.session_entitlement_products
  add column if not exists unit text not null default 'session' check (public.price_unit_known(unit)),
  add column if not exists covers jsonb not null default '{}'::jsonb check (jsonb_typeof(covers) = 'object'),
  add column if not exists validity_rule text not null default 'days'
    check (validity_rule in ('days', 'months', 'calendar_month', 'none')),
  add column if not exists validity_months int check (validity_months between 1 and 120),
  add column if not exists quota_basis text not null default 'fixed' check (quota_basis in ('fixed', 'share')),
  add column if not exists share_pct int check (share_pct between 1 and 100),
  -- price: its own price; share_band: the fee band its share falls in; rule: its price-rule lines (unit x duration band, #4720)
  add column if not exists fee_rule text not null default 'price' check (fee_rule in ('price', 'share_band', 'rule')),
  add column if not exists legacy jsonb check (legacy is null or jsonb_typeof(legacy) = 'object');
-- a membership's quota is fixed (both or neither of period and count) or a share of the month (no count, a share)
alter table public.session_entitlement_products
  drop constraint session_entitlement_products_check1,
  add constraint session_entitlement_products_quota_shape check (
    case quota_basis when 'share' then kind = 'membership' and quota_period = 'month' and quota is null and share_pct is not null
                     else (quota_period is null) = (quota is null) and share_pct is null end),
  drop constraint session_entitlement_products_check3,
  add constraint session_entitlement_products_validity_shape check (
    kind = 'membership'
    or case validity_rule when 'days' then validity_days is not null when 'months' then validity_months is not null else true end);
create unique index if not exists session_entitlement_products_legacy
  on public.session_entitlement_products (workspace_id, (legacy ->> 'table'), (legacy ->> 'id')) where legacy is not null;

-- audience: all row readers (who reads a holding or a use reads its unit and the coworking row it mirrors)
alter table public.session_entitlements
  add column if not exists unit text not null default 'session' check (public.price_unit_known(unit)),
  add column if not exists legacy jsonb check (legacy is null or jsonb_typeof(legacy) = 'object'),
  drop constraint session_entitlements_source_kind_check,
  add constraint session_entitlements_source_kind_check check (source_kind in ('sale', 'grant', 'counter', 'migrated')),
  add constraint session_entitlements_migrated check ((source_kind = 'migrated') = (legacy is not null));
-- what a person holds goes with them: a member row deleted (the sample data cleared, a test's fixture) takes its holdings,
-- and their uses and freezes, along, whatever deletes it and in whatever order its rows go
alter table public.session_entitlements
  drop constraint session_entitlements_workspace_id_member_id_fkey,
  add constraint session_entitlements_workspace_id_member_id_fkey
    foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade;
alter table public.session_entitlement_freezes
  drop constraint session_entitlement_freezes_workspace_id_entitlement_id_fkey,
  add constraint session_entitlement_freezes_workspace_id_entitlement_id_fkey
    foreign key (workspace_id, entitlement_id) references public.session_entitlements (workspace_id, id) on delete cascade;
create unique index if not exists session_entitlements_legacy
  on public.session_entitlements (workspace_id, (legacy ->> 'table'), (legacy ->> 'id'))
  where legacy is not null and state <> 'revoked';

-- audience: all row readers (who reads a use reads the reservation it paid and its half-days)
alter table public.session_entitlement_uses
  add column if not exists reservation_id uuid references public.reservations (id) on delete cascade,
  add column if not exists units int not null default 1 check (units between 1 and 500),
  add column if not exists legacy jsonb check (legacy is null or jsonb_typeof(legacy) = 'object'),
  alter column booking_id drop not null,
  add constraint session_entitlement_uses_one_booking check ((booking_id is null) <> (reservation_id is null)),
  drop constraint session_entitlement_uses_workspace_id_entitlement_id_fkey,
  add constraint session_entitlement_uses_workspace_id_entitlement_id_fkey
    foreign key (workspace_id, entitlement_id) references public.session_entitlements (workspace_id, id) on delete cascade;
create unique index if not exists session_entitlement_uses_legacy
  on public.session_entitlement_uses (workspace_id, (legacy ->> 'table'), (legacy ->> 'id')) where legacy is not null;

-- ── the anchored patches ───────────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_once(p_def text, p_old text, p_new text, p_what text)
returns text
language plpgsql
as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception '1116: % is not found exactly once', p_what using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;
revoke execute on function pg_temp.anchor_once(text, text, text, text) from public;

do $patch$
declare
  v_def text;
begin
  -- session_entitlement_take (1073): a session is paid only by what is counted in sessions
  v_def := pg_get_functiondef('public.session_entitlement_take(uuid,uuid)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def,
    'where e.workspace_id = p_workspace_id and e.member_id = v_booking.member_id and e.state = ''active''',
    'where e.workspace_id = p_workspace_id and e.member_id = v_booking.member_id and e.state = ''active'' and e.unit = ''session''',
    'the holdings it takes from');
  execute v_def;

  -- session_entitlement_product_for_sale (1075): the studio sells and grants what is counted in sessions
  v_def := pg_get_functiondef('public.session_entitlement_product_for_sale(uuid,uuid,uuid)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def, 'where p.workspace_id = p_workspace_id and p.id = p_product_id;',
    'where p.workspace_id = p_workspace_id and p.id = p_product_id and p.unit = ''session'';', 'the product sold');
  execute v_def;

  -- workspace_setup_status (1113): the studio's passes are the products counted in sessions
  v_def := pg_get_functiondef('public.workspace_setup_status(uuid)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def, E'from public.session_entitlement_products\n                                where workspace_id = p_workspace_id and active)',
    E'from public.session_entitlement_products\n                                where workspace_id = p_workspace_id and active and unit = ''session'')',
    'the studio''s passes');
  execute v_def;
end
$patch$;

-- restates 1093: a person's sessions held, as before (the catalogue also holds their half-days)
create or replace function public.mcp_op_list_my_session_holdings(c public.mcp_call_context, p_args jsonb)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select case when not public.feature_effective(c.workspace_id, 'sessionPasses')
              then public.mcp_outcome('denied', null, 'not_exposed') else
         public.mcp_outcome('completed', jsonb_build_object('items', coalesce((
    select jsonb_agg(h order by h->>'valid_from' desc, h->>'holding_id')
      from (select jsonb_build_object('holding_id', e.id, 'kind', e.product ->> 'kind', 'product', e.product ->> 'name',
                     'sessions_left', e.sessions_left, 'valid_from', e.valid_from, 'valid_until', e.valid_until,
                     'state', e.state) as h
              from public.session_entitlements e
             where e.workspace_id = c.workspace_id and e.member_id = c.member_id and e.unit = 'session'
            union all
            select jsonb_build_object('holding_id', u.id, 'kind', 'subscription', 'product', u.product ->> 'name',
                     'sessions_left', null, 'valid_from', u.start_date, 'valid_until', u.end_date, 'state', u.state)
              from public.session_subscriptions u
             where u.workspace_id = c.workspace_id and u.member_id = c.member_id) q), '[]'::jsonb))) end
$fn$;
revoke execute on function public.mcp_op_list_my_session_holdings(public.mcp_call_context, jsonb) from public, anon, authenticated;

-- The last day of the business's calendar before [p_end] (an end that is exclusive: midnight ends the day before).
create or replace function public.use_catalogue_last_day(p_end timestamptz, p_tz text)
returns date
language sql
stable
set search_path = public
as $fn$
  select (p_end at time zone p_tz)::date - ((p_end at time zone p_tz)::time = time '00:00')::int
$fn$;
revoke execute on function public.use_catalogue_last_day(timestamptz, text) from public, anon, authenticated;

-- ── mirroring: products ────────────────────────────────────────────────────────────────────────────────
-- Upserts the mirrored product named by [p_legacy] from [p_row] (the product's columns as jsonb); answers its id.
create or replace function public.use_catalogue_put_product(p_workspace_id uuid, p_legacy jsonb, p_row jsonb)
returns uuid
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_id uuid;
  v_currency text;
begin
  select coalesce(nullif(w.currency_code, ''), 'EUR') into v_currency from public.workspaces w where w.id = p_workspace_id;
  insert into public.session_entitlement_products as p
    (workspace_id, kind, name, sessions, quota_period, quota, validity_days, price_minor, currency, active,
     unit, validity_rule, validity_months, quota_basis, share_pct, fee_rule, legacy)
  values (p_workspace_id, p_row ->> 'kind', p_row ->> 'name', (p_row ->> 'sessions')::int, p_row ->> 'quota_period',
          null, null, coalesce((p_row ->> 'price_minor')::bigint, 0), v_currency, coalesce((p_row ->> 'active')::boolean, true),
          p_row ->> 'unit', p_row ->> 'validity_rule', (p_row ->> 'validity_months')::int,
          coalesce(p_row ->> 'quota_basis', 'fixed'), (p_row ->> 'share_pct')::int, coalesce(p_row ->> 'fee_rule', 'price'), p_legacy)
  on conflict (workspace_id, (legacy ->> 'table'), (legacy ->> 'id')) where legacy is not null do update
    set name = excluded.name, sessions = excluded.sessions, price_minor = excluded.price_minor, active = excluded.active,
        validity_rule = excluded.validity_rule, validity_months = excluded.validity_months, share_pct = excluded.share_pct,
        revision = p.revision + 1
  returning p.id into v_id;
  return v_id;
end
$fn$;
revoke execute on function public.use_catalogue_put_product(uuid, jsonb, jsonb) from public, anon, authenticated;

-- The membership a share of [p_pct] % is, priced by the band it falls in.
create or replace function public.use_catalogue_share_product(p_workspace_id uuid, p_pct int)
returns uuid
language sql
security definer
set search_path = public
as $fn$
  select public.use_catalogue_put_product(p_workspace_id,
    jsonb_build_object('table', 'subscription_levels', 'id', p_pct::text),
    jsonb_build_object('kind', 'membership', 'name', p_pct::text || ' %', 'unit', 'half_day', 'quota_period', 'month',
      'quota_basis', 'share', 'share_pct', p_pct, 'fee_rule', 'share_band', 'validity_rule', 'none',
      'price_minor', coalesce((select b.fee_cents from public.fee_bands b
                                where b.workspace_id = p_workspace_id and p_pct > b.from_pct and p_pct <= b.to_pct limit 1), 0)))
$fn$;
revoke execute on function public.use_catalogue_share_product(uuid, int) from public, anon, authenticated;

-- A coworking product row of [p_table] as the catalogue's columns.
create or replace function public.use_catalogue_product_row(p_table text, r jsonb)
returns jsonb
language sql
immutable
set search_path = public
as $fn$
  select case p_table
    when 'credit_products' then jsonb_build_object('kind', 'session_pass', 'name', r ->> 'name', 'unit', 'half_day',
      'sessions', (r ->> 'half_days')::int, 'price_minor', (r ->> 'price_cents')::bigint, 'active', (r ->> 'active')::boolean,
      'validity_rule', case when r ->> 'validity_months' is null then 'none' else 'months' end,
      'validity_months', (r ->> 'validity_months')::int)
    when 'packages' then jsonb_build_object('kind', 'session_pass', 'name', r ->> 'name', 'unit', 'half_day',
      'sessions', (r ->> 'days')::int * 2, 'price_minor', (r ->> 'price_cents')::bigint, 'active', (r ->> 'active')::boolean,
      'validity_rule', 'calendar_month')
    else jsonb_build_object('kind', 'single_session', 'name', r ->> 'name', 'unit', r ->> 'unit', 'sessions', 1,
      'price_minor', (r ->> 'price_cents')::bigint, 'active', (r ->> 'active')::boolean, 'validity_rule', 'none') end
$fn$;
revoke execute on function public.use_catalogue_product_row(text, jsonb) from public, anon, authenticated;

create or replace function public.use_catalogue_mirror_products()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  r record := case when tg_op = 'DELETE' then old else new end;
  v_legacy jsonb := jsonb_build_object('table', tg_table_name, 'id', r.id::text);
begin
  if tg_op = 'DELETE' then
    -- a deleted product stops being offered; what was bought with it keeps it
    update public.session_entitlement_products set active = false
     where workspace_id = r.workspace_id and legacy ->> 'table' = tg_table_name and legacy ->> 'id' = r.id::text;
    return old;
  end if;
  perform public.use_catalogue_put_product(r.workspace_id, v_legacy, public.use_catalogue_product_row(tg_table_name, to_jsonb(new)));
  return new;
end
$fn$;
revoke execute on function public.use_catalogue_mirror_products() from public, anon, authenticated;

create trigger credit_products_use_catalogue after insert or update or delete on public.credit_products
  for each row execute function public.use_catalogue_mirror_products();
create trigger packages_use_catalogue after insert or update or delete on public.packages
  for each row execute function public.use_catalogue_mirror_products();
create trigger guest_pass_offers_use_catalogue after insert or update or delete on public.guest_pass_offers
  for each row execute function public.use_catalogue_mirror_products();

-- the levels a business offers are its share memberships
create or replace function public.use_catalogue_put_levels(p_workspace_id uuid, p_levels jsonb)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_pct int;
  v_offered int[] := '{}';
begin
  for v_pct in select distinct x::int from jsonb_array_elements_text(
                 coalesce(p_levels -> 'enabled_presets', '[]'::jsonb) || coalesce(p_levels -> 'extra_levels', '[]'::jsonb)) x
                where x ~ '^\d+$' and x::int between 1 and 100 loop
    perform public.use_catalogue_share_product(p_workspace_id, v_pct);
    v_offered := v_offered || v_pct;
  end loop;
  -- a share no longer offered stops being offered; who holds it keeps it
  update public.session_entitlement_products p set active = false
   where p.workspace_id = p_workspace_id and p.legacy ->> 'table' = 'subscription_levels' and p.active
     and not (p.share_pct = any(v_offered));
end
$fn$;
revoke execute on function public.use_catalogue_put_levels(uuid, jsonb) from public, anon, authenticated;

create or replace function public.use_catalogue_mirror_levels()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
begin
  perform public.use_catalogue_put_levels(new.id, new.subscription_levels);
  return new;
end
$fn$;
revoke execute on function public.use_catalogue_mirror_levels() from public, anon, authenticated;
create trigger workspaces_use_catalogue_levels after insert or update of subscription_levels on public.workspaces
  for each row execute function public.use_catalogue_mirror_levels();

-- a band repriced reprices the share memberships it covers
create or replace function public.use_catalogue_mirror_bands()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_ws uuid := case when tg_op = 'DELETE' then old.workspace_id else new.workspace_id end;
begin
  update public.session_entitlement_products p
     set price_minor = coalesce((select b.fee_cents from public.fee_bands b
                                  where b.workspace_id = v_ws and p.share_pct > b.from_pct and p.share_pct <= b.to_pct limit 1), 0),
         revision = p.revision + 1
   where p.workspace_id = v_ws and p.legacy ->> 'table' = 'subscription_levels';
  return null;
end
$fn$;
revoke execute on function public.use_catalogue_mirror_bands() from public, anon, authenticated;
create trigger fee_bands_use_catalogue after insert or update or delete on public.fee_bands
  for each row execute function public.use_catalogue_mirror_bands();

-- ── mirroring: holdings ────────────────────────────────────────────────────────────────────────────────
-- Upserts the mirrored holding named by [p_legacy]; answers its id.
create or replace function public.use_catalogue_put_holding(
  p_workspace_id uuid, p_member_id uuid, p_product_id uuid, p_legacy jsonb, p_left int, p_from date, p_until date)
returns uuid
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_p public.session_entitlement_products;
  v_id uuid;
begin
  -- a member already gone (deleted with their carnets) holds nothing more
  if not exists (select 1 from public.members m where m.id = p_member_id) then
    return null;
  end if;
  select * into v_p from public.session_entitlement_products where id = p_product_id;
  insert into public.session_entitlements as e
    (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until, state, source_kind, unit, legacy)
  values (p_workspace_id, p_member_id, v_p.id, public.session_entitlement_snapshot(v_p) || jsonb_build_object('unit', v_p.unit),
          case when v_p.kind = 'membership' then null else greatest(p_left, 0) end, p_from, p_until, 'active', 'migrated',
          v_p.unit, p_legacy)
  on conflict (workspace_id, (legacy ->> 'table'), (legacy ->> 'id')) where legacy is not null and state <> 'revoked' do update
    set sessions_left = excluded.sessions_left, valid_from = excluded.valid_from, valid_until = excluded.valid_until,
        revision = e.revision + 1
  returning e.id into v_id;
  return v_id;
end
$fn$;
revoke execute on function public.use_catalogue_put_holding(uuid, uuid, uuid, jsonb, int, date, date) from public, anon, authenticated;

-- Deletes the mirrored holdings named by [p_table] and [p_ids], and their uses.
create or replace function public.use_catalogue_drop_holdings(p_workspace_id uuid, p_table text, p_ids text[])
returns void
language plpgsql
security definer
set search_path = public
as $fn$
begin
  delete from public.session_entitlement_uses u
   using public.session_entitlements e
   where u.entitlement_id = e.id and e.workspace_id = p_workspace_id
     and e.legacy ->> 'table' = p_table and e.legacy ->> 'id' = any(p_ids);
  delete from public.session_entitlements e
   where e.workspace_id = p_workspace_id and e.legacy ->> 'table' = p_table and e.legacy ->> 'id' = any(p_ids);
end
$fn$;
revoke execute on function public.use_catalogue_drop_holdings(uuid, text, text[]) from public, anon, authenticated;

-- The mirrored carnet product of [p_credit] (its own, else one per source for credits sold without a product).
create or replace function public.use_catalogue_credit_product(p_credit public.member_credits)
returns uuid
language sql
security definer
set search_path = public
as $fn$
  select coalesce(
    (select p.id from public.session_entitlement_products p
      where p.workspace_id = p_credit.workspace_id and p.legacy ->> 'table' = 'credit_products'
        and p.legacy ->> 'id' = p_credit.product_id::text),
    public.use_catalogue_put_product(p_credit.workspace_id,
      jsonb_build_object('table', 'credit_products', 'id', 'source:' || p_credit.source),
      jsonb_build_object('kind', 'session_pass', 'name', p_credit.source, 'unit', 'half_day', 'sessions', 500,
        'active', false, 'validity_rule', 'none')))
$fn$;
revoke execute on function public.use_catalogue_credit_product(public.member_credits) from public, anon, authenticated;

-- A carnet: its half-days less the live uses, valid to the day before it expires (in the business's time zone).
create or replace function public.use_catalogue_put_credit(p_credit_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $fn$
declare
  c public.member_credits;
  v_tz text;
begin
  select * into c from public.member_credits where id = p_credit_id;
  if c.id is null then return null; end if;
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = c.workspace_id;
  return public.use_catalogue_put_holding(c.workspace_id, c.member_id, public.use_catalogue_credit_product(c),
    jsonb_build_object('table', 'member_credits', 'id', c.id::text),
    c.half_days - coalesce((select sum(u.half_days) from public.member_credit_uses u
                             where u.credit_id = c.id and u.released_at is null), 0)::int,
    (c.purchased_at at time zone v_tz)::date,
    case when c.expires_at is null then null
         else greatest(public.use_catalogue_last_day(c.expires_at, v_tz), (c.purchased_at at time zone v_tz)::date) end);
end
$fn$;
revoke execute on function public.use_catalogue_put_credit(uuid) from public, anon, authenticated;

create or replace function public.use_catalogue_mirror_credits()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if tg_op = 'DELETE' then
    perform public.use_catalogue_drop_holdings(old.workspace_id, 'member_credits', array[old.id::text]);
    return old;
  end if;
  perform public.use_catalogue_put_credit(new.id);
  return new;
end
$fn$;
revoke execute on function public.use_catalogue_mirror_credits() from public, anon, authenticated;
create trigger member_credits_use_catalogue after insert or update or delete on public.member_credits
  for each row execute function public.use_catalogue_mirror_credits();

-- A use of a carnet: the half-days a place booking drew from it, given back when released.
create or replace function public.use_catalogue_put_credit_use(r public.member_credit_uses)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_holding uuid := public.use_catalogue_put_credit(r.credit_id);
  v_day date;
begin
  select (x.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date into v_day
    from public.reservations x join public.workspaces w on w.id = x.workspace_id where x.id = r.reservation_id;
  insert into public.session_entitlement_uses as u
    (workspace_id, entitlement_id, reservation_id, units, period_date, state, given_back_at, legacy)
  values (r.workspace_id, v_holding, r.reservation_id, r.half_days, coalesce(v_day, r.created_at::date),
          case when r.released_at is null then 'used' else 'given_back' end, r.released_at,
          jsonb_build_object('table', 'member_credit_uses', 'id', r.id::text))
  on conflict (workspace_id, (legacy ->> 'table'), (legacy ->> 'id')) where legacy is not null do update
    set units = excluded.units, state = excluded.state, given_back_at = excluded.given_back_at;
end
$fn$;
revoke execute on function public.use_catalogue_put_credit_use(public.member_credit_uses) from public, anon, authenticated;

create or replace function public.use_catalogue_mirror_credit_uses()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if tg_op = 'DELETE' then
    delete from public.session_entitlement_uses
     where workspace_id = old.workspace_id and legacy ->> 'table' = 'member_credit_uses' and legacy ->> 'id' = old.id::text;
    perform public.use_catalogue_put_credit(old.credit_id);
    return old;
  end if;
  perform public.use_catalogue_put_credit_use(new);
  -- the carnet's half-days left move with its uses
  perform public.use_catalogue_put_credit(new.credit_id);
  return new;
end
$fn$;
revoke execute on function public.use_catalogue_mirror_credit_uses() from public, anon, authenticated;
create trigger member_credit_uses_use_catalogue after insert or update or delete on public.member_credit_uses
  for each row execute function public.use_catalogue_mirror_credit_uses();

-- A month's extension (a day package bought, or extra half-days granted): valid that month.
create or replace function public.use_catalogue_put_extension(x public.quota_extensions)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_from date := to_date(x.period || '-01', 'YYYY-MM-DD');
  v_kind text := case when x.event_id is null then 'package' else 'granted' end;
begin
  perform public.use_catalogue_put_holding(x.workspace_id, x.member_id,
    public.use_catalogue_put_product(x.workspace_id, jsonb_build_object('table', 'quota_extensions', 'id', v_kind),
      jsonb_build_object('kind', 'session_pass', 'name', v_kind, 'unit', 'half_day', 'sessions', 1000, 'active', false,
        'validity_rule', 'calendar_month')),
    jsonb_build_object('table', 'quota_extensions', 'id', x.id::text),
    x.half_days, v_from, date_trunc('month', v_from + 31)::date - 1);
end
$fn$;
revoke execute on function public.use_catalogue_put_extension(public.quota_extensions) from public, anon, authenticated;

create or replace function public.use_catalogue_mirror_extensions()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if tg_op = 'DELETE' then
    perform public.use_catalogue_drop_holdings(old.workspace_id, 'quota_extensions', array[old.id::text]);
    return old;
  end if;
  perform public.use_catalogue_put_extension(new);
  return new;
end
$fn$;
revoke execute on function public.use_catalogue_mirror_extensions() from public, anon, authenticated;
create trigger quota_extensions_use_catalogue after insert or update or delete on public.quota_extensions
  for each row execute function public.use_catalogue_mirror_extensions();

-- A guest pass sold: its days or hours were booked at the sale, so nothing is left to spend.
create or replace function public.use_catalogue_put_guest_pass(g public.guest_passes)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_tz text;
begin
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = g.workspace_id;
  perform public.use_catalogue_put_holding(g.workspace_id, g.member_id,
    (select p.id from public.session_entitlement_products p
      where p.workspace_id = g.workspace_id and p.legacy ->> 'table' = 'guest_pass_offers' and p.legacy ->> 'id' = g.offer_id::text),
    jsonb_build_object('table', 'guest_passes', 'id', g.id::text), 0,
    (g.starts_at at time zone v_tz)::date, public.use_catalogue_last_day(g.ends_at, v_tz));
end
$fn$;
revoke execute on function public.use_catalogue_put_guest_pass(public.guest_passes) from public, anon, authenticated;

create or replace function public.use_catalogue_mirror_guest_passes()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if tg_op = 'DELETE' then
    perform public.use_catalogue_drop_holdings(old.workspace_id, 'guest_passes', array[old.id::text]);
    return old;
  end if;
  perform public.use_catalogue_put_guest_pass(new);
  return new;
end
$fn$;
revoke execute on function public.use_catalogue_mirror_guest_passes() from public, anon, authenticated;
create trigger guest_passes_use_catalogue after insert or update or delete on public.guest_passes
  for each row execute function public.use_catalogue_mirror_guest_passes();

-- The share a member holds: one membership in force while it is above 0 % and the member is active. A member who goes
-- has no membership; a member row deleted takes its holdings with it (the cascade above).
create or replace function public.use_catalogue_mirror_share()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if tg_op = 'DELETE' then
    perform public.use_catalogue_drop_holdings(old.workspace_id, 'members', array[old.id::text]);
    delete from public.session_entitlement_uses u using public.session_entitlements e
     where u.entitlement_id = e.id and e.member_id = old.id and e.legacy is not null;
    delete from public.session_entitlements e where e.member_id = old.id and e.legacy is not null;
    return old;
  end if;
  if tg_op = 'UPDATE' and new.subscription_pct is not distinct from old.subscription_pct
     and new.status is not distinct from old.status then
    return new;
  end if;
  update public.session_entitlements set state = 'revoked'
   where workspace_id = new.workspace_id and legacy ->> 'table' = 'members' and legacy ->> 'id' = new.id::text
     and state <> 'revoked';
  if coalesce(new.subscription_pct, 0) > 0 and new.status = 'active' then
    perform public.use_catalogue_put_holding(new.workspace_id, new.id,
      public.use_catalogue_share_product(new.workspace_id, new.subscription_pct::int),
      jsonb_build_object('table', 'members', 'id', new.id::text), null, public.workspace_today(new.workspace_id), null);
  end if;
  return new;
end
$fn$;
revoke execute on function public.use_catalogue_mirror_share() from public, anon, authenticated;
create trigger members_use_catalogue_share after insert or update of subscription_pct, status on public.members
  for each row execute function public.use_catalogue_mirror_share();

-- ── what a person holds ────────────────────────────────────────────────────────────────────────────────
-- The uses left per unit of what [p_member_id] holds on the business's day, and the memberships in force; the person
-- themselves, or who reads the business's finances or sells its passes.
create or replace function public.use_catalogue_balance_v1(p_workspace_id uuid, p_member_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $fn$
declare
  v_today date := public.workspace_today(p_workspace_id);
begin
  -- a person of the business today: active, paused or pending
  if not exists (select 1 from public.members m where m.id = p_member_id and m.workspace_id = p_workspace_id
                   and m.status in ('active', 'paused', 'pending')) then
    perform public.refuse('DKO03', '{"reason": "member_unknown"}'::jsonb, 'no such person in this business');
  end if;
  if not exists (select 1 from public.members m where m.id = p_member_id and m.user_id = auth.uid()
                   and m.status in ('active', 'paused', 'pending'))
     and not public.has_permission(p_workspace_id, 'viewFinances')
     and not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKO03', '{"reason": "not_allowed"}'::jsonb, 'not allowed to read what this person holds');
  end if;
  return jsonb_build_object(
    'left', coalesce((select jsonb_object_agg(t.unit, t.n) from (
        select e.unit, sum(e.sessions_left)::int n from public.session_entitlements e
         where e.workspace_id = p_workspace_id and e.member_id = p_member_id and e.state = 'active'
           and e.sessions_left is not null and e.valid_from <= v_today
           and (e.valid_until is null or e.valid_until >= v_today)
         group by e.unit) t), '{}'::jsonb),
    'memberships', coalesce((select jsonb_agg(jsonb_build_object('product_id', e.product_id, 'name', e.product ->> 'name',
                                  'unit', e.unit, 'share_pct', p.share_pct, 'valid_until', e.valid_until) order by e.valid_from)
        from public.session_entitlements e join public.session_entitlement_products p on p.id = e.product_id
       where e.workspace_id = p_workspace_id and e.member_id = p_member_id and e.state = 'active'
         and p.kind = 'membership' and e.valid_from <= v_today and (e.valid_until is null or e.valid_until >= v_today)),
      '[]'::jsonb));
end
$fn$;
revoke execute on function public.use_catalogue_balance_v1(uuid, uuid) from public, anon;
grant execute on function public.use_catalogue_balance_v1(uuid, uuid) to authenticated;

-- ── the backfill: every coworking product and holding, once ────────────────────────────────────────────
do $backfill$
declare
  r record;
begin
  for r in select w.id, w.subscription_levels from public.workspaces w where w.subscription_levels is not null loop
    perform public.use_catalogue_put_levels(r.id, r.subscription_levels);
  end loop;
  for r in select x.workspace_id, x.id, to_jsonb(x) j from public.credit_products x loop
    perform public.use_catalogue_put_product(r.workspace_id, jsonb_build_object('table', 'credit_products', 'id', r.id::text),
      public.use_catalogue_product_row('credit_products', r.j));
  end loop;
  for r in select x.workspace_id, x.id, to_jsonb(x) j from public.packages x loop
    perform public.use_catalogue_put_product(r.workspace_id, jsonb_build_object('table', 'packages', 'id', r.id::text),
      public.use_catalogue_product_row('packages', r.j));
  end loop;
  for r in select x.workspace_id, x.id, to_jsonb(x) j from public.guest_pass_offers x loop
    perform public.use_catalogue_put_product(r.workspace_id, jsonb_build_object('table', 'guest_pass_offers', 'id', r.id::text),
      public.use_catalogue_product_row('guest_pass_offers', r.j));
  end loop;
  for r in select x.id from public.member_credits x loop
    perform public.use_catalogue_put_credit(r.id);
  end loop;
  perform public.use_catalogue_put_credit_use(x) from public.member_credit_uses x;
  perform public.use_catalogue_put_credit(x.id) from public.member_credits x;
  perform public.use_catalogue_put_extension(x) from public.quota_extensions x;
  perform public.use_catalogue_put_guest_pass(x) from public.guest_passes x;
  for r in select * from public.members where coalesce(subscription_pct, 0) > 0 and status = 'active' loop
    perform public.use_catalogue_put_holding(r.workspace_id, r.id,
      public.use_catalogue_share_product(r.workspace_id, r.subscription_pct::int),
      jsonb_build_object('table', 'members', 'id', r.id::text), null, coalesce(r.joined_at::date, public.workspace_today(r.workspace_id)), null);
  end loop;
end
$backfill$;

select public.set_deskilo_schema_version(1116);
