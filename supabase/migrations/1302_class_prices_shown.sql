-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new reads and one rule read the same way twice; no table and no write)
--
-- Where the price of a class is read. Two questions a client could not answer from what it reads today:
--
--   * session_class_prices_v1: what the classes ahead cost the person who asks, in one read. The amount stands on the
--     session, but whether a pass, a trial or a membership of theirs would pay it (its category, its quota, its hours, a
--     freeze) is judged by session_entitlement_covers, which no client may call, and the VAT rate is the service's own or
--     the business's default. A place they already hold says what happened to it: covered when what they hold paid it.
--   * session_open_places_v1: how many class places of the business nobody paid for, and for how much, per currency.
--     session_place_open_minor decides each one, so the number is the sum of what the rosters show, past days included.
--     A single roster answers one class only, and no client may read what the others owe.
--
--   * session_entitlement_covers says what session_entitlement_take would do: a pass bought with a class place pays for
--     nothing before it is paid itself, so it covers nothing until then either.
--
-- Every amount is gross, the VAT inside, as the price of a class is written.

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
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.session_entitlement_covers(uuid, uuid, uuid)'::regprocedure),
    $o$where f.entitlement_id = e.id and c.day between f.from_date and f.to_date)$o$,
    $n$where f.entitlement_id = e.id and c.day between f.from_date and f.to_date)
       and not exists (select 1 from public.session_place_purchases pp where pp.entitlement_id = e.id and pp.state <> 'paid')$n$);
  if v_def is null then
    raise exception 'the session_entitlement_covers anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- What each priced class of [p_workspace_id] starting in [p_from, p_to) costs the caller, an active member: its price in
-- minor units of its currency, whether the business charges VAT and at how many percent on the day of the class (null when
-- no rate applies), and whether something the caller holds pays it. A free class and an appointment have no row. A window
-- longer than the year a timetable may be made ahead answers nothing.
create or replace function public.session_class_prices_v1(p_workspace_id uuid, p_from timestamptz, p_to timestamptz)
returns table (session_id uuid, price_minor bigint, currency text, vat_charged boolean, vat_percent numeric, covered boolean)
language sql stable security definer set search_path = public as $fn$
  with caller as (
    select public.session_caller_member(p_workspace_id) as member_id,
           public.workspace_charges_vat(p_workspace_id) as charges_vat,
           public.workspace_default_vat_rate_id(p_workspace_id) as default_rate,
           public.feature_effective(p_workspace_id, 'sessionPasses') as passes)
  select s.id, s.offered_price_minor, s.currency, c.charges_vat,
         case when c.charges_vat then
           public.vat_rate_percent_at(coalesce(sv.vat_rate_id, c.default_rate),
                                      (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) end,
         -- a place the caller has says what paid it; without one, what they hold is asked
         coalesce((select b.paid_kind is not distinct from 'session_entitlement' from public.session_bookings b
                    where b.session_id = s.id and b.member_id = c.member_id and b.state in ('booked', 'attended', 'no_show')
                    limit 1 -- a person has one live booking in a class
                  ), c.passes and public.session_entitlement_covers(p_workspace_id, c.member_id, s.id))
    from caller c
    join public.sessions s on s.workspace_id = p_workspace_id
    join public.workspaces w on w.id = s.workspace_id
    join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
   where c.member_id is not null
     and public.feature_effective(p_workspace_id, 'sessions') and not public.mcp_is_delegated()
     and s.state = 'scheduled' and s.origin <> 'appointment' and s.offered_price_minor > 0
     and s.starts_at >= p_from and s.starts_at < p_to and p_to - p_from <= make_interval(days => 366);
$fn$;
revoke execute on function public.session_class_prices_v1(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.session_class_prices_v1(uuid, timestamptz, timestamptz) to authenticated;

-- The open class places of [p_workspace_id], one row per currency: how many, what they owe together, and the oldest class
-- among them. No row when nothing is open. For whoever manages the billing, never for an assistant.
create or replace function public.session_open_places_v1(p_workspace_id uuid)
returns table (currency text, places int, open_minor bigint, oldest_session_id uuid, oldest_starts_at timestamptz)
language plpgsql stable security definer set search_path = public as $fn$
#variable_conflict use_column
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageBilling') then
    perform public.refuse('DKN01', null, 'reading the open places is not allowed');
  end if;
  return query
    -- the places that may be open, without those a pass paid: they are most of a studio's past, and are not asked one by one
    with candidate as materialized (
      select b.id, s.id as session_id, s.starts_at, s.currency
        from public.session_bookings b
        join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
       where b.workspace_id = p_workspace_id and b.state in ('booked', 'attended', 'no_show')
         and s.offered_price_minor > 0 and s.state in ('scheduled', 'completed') -- the sessions that have a roster
         and not (b.paid_kind is not distinct from 'session_entitlement'
                  and exists (select 1 from public.session_entitlement_uses u where u.id = b.paid_ref)))
    select k.currency, count(*)::int, sum(o.minor)::bigint,
           (array_agg(k.session_id order by k.starts_at, k.session_id))[1], min(k.starts_at)
      from candidate k, lateral (select public.session_place_open_minor(k.id) as minor) o
     where o.minor is not null
     group by k.currency
     order by k.currency;
end;
$fn$;
revoke execute on function public.session_open_places_v1(uuid) from public, anon;
grant execute on function public.session_open_places_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1302);
