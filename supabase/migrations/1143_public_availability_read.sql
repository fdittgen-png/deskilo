-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one anonymous read and the per-minute counters it limits itself with; the descriptor lists the read with its
-- bounds; a client that does not know the read never asks it)
--
-- #2833 slice 3 (ADR 0055, decisions 2 to 6) -- directory.availability.read: anyone may ask one published business
-- whether a resource type is free for a party in an interval. The host answers from its own places and clock, with one
-- status (available, unavailable, unsupported, too_wide, rate_limited), its time zone, checked_at and expires_at, and
-- the public services of that type as indicative offers. It answers only the types it books as places (desk, meeting
-- room, parking, office) and publishes a service for; anything else is unsupported, never unavailable. It never
-- returns a booking, a name or a place id, reserves nothing, and names what it did not check: the booking flow
-- revalidates everything when the person acts. The bounds are the installation's, published in the descriptor.

-- audience: nobody reads it but the read itself
-- One row per business and minute for the whole business (caller '*'), and one per caller of that minute: a token
-- derived from the minute and the caller's network address, never the address itself, so one minute's caller cannot be
-- linked to another's. A caller who asks too often is limited without locking the business's other searchers out.
create table if not exists public.public_availability_reads (
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  minute timestamptz not null,
  caller text not null,
  reads integer not null default 0 check (reads >= 0),
  primary key (workspace_id, minute, caller)
);
comment on table public.public_availability_reads is
  '#2833: how often a business, and each caller of one minute, asked directory.availability.read in that minute, so the read limits itself. A caller is a token of the minute and its network address, never the address; rows older than two minutes are removed by the read.';
select public.ensure_system_columns('public_availability_reads');
select public.ensure_table_guards('public.public_availability_reads', null, null);
-- not even the business's members read it: a caller token is the read's alone
drop policy if exists public_availability_reads_select on public.public_availability_reads;
revoke select on table public.public_availability_reads from authenticated;

-- The descriptor lists the read with its bounds (renderPublicNetworkDescriptorSql)
-- restates 0812
create or replace function public.public_network_descriptor()
returns jsonb
language sql
stable
set search_path = public
as $descriptor$
  select $json${"protocol":"deskilo.public-network","protocol_versions":[1],"capabilities":["kind_filter","operation_header","profile_facets"],"operations":[{"id":"network.descriptor.read","versions":[1],"requires":[]},{"id":"directory.sources.list","versions":[1],"requires":[]},{"id":"directory.workspaces.search","versions":[1],"requires":[]},{"id":"directory.workspaces.detail","versions":[1],"requires":[]},{"id":"directory.availability.read","versions":[1],"requires":[],"limits":{"max_interval_days":31,"answer_ttl_seconds":300,"reads_per_minute":20,"business_reads_per_minute":600}},{"id":"directory.sources.register","versions":[1],"requires":[],"unlabelled":1},{"id":"workspace.profile.request","versions":[1],"requires":[],"unlabelled":1}]}$json$::jsonb
    || jsonb_build_object(
         'roles', to_jsonb(i.roles),
         'role_capabilities', coalesce((
           select jsonb_agg(c.capability order by c.ordinal)
             from (values (1, 'personal_home', 'personal@1'), (2, 'workspace_host', 'workspace@1')) as c (ordinal, role, capability)
            where c.role = any (i.roles)), '[]'::jsonb))
    from public.installation_identity i
$descriptor$;
revoke execute on function public.public_network_descriptor() from public, anon;
grant execute on function public.public_network_descriptor() to anon, authenticated;

-- How many places of a resource type are free for a party over the whole interval: a place anyone may see
-- (place_visible_to for no member: the business's own levels, never an external level or a rented room), the kind on, not blocked, and no reserved or checked-in booking overlapping
-- it on itself or on what contains it (its desk, office or level) or, for an office, on anything inside it. A room or
-- an office counts only when it holds the party.
create or replace function public.public_availability_free_places(p_workspace uuid, p_from timestamptz,
  p_to timestamptz, p_resource text, p_party_size integer)
returns integer language sql stable security definer set search_path = public as $fn$
  with span as (select tstzrange(p_from, p_to) as r),
  busy as (
    select x.seat_id, x.desk_id, x.office_id, x.level_id
      from public.reservations x, span
     where x.workspace_id = p_workspace and x.status in ('reserved', 'checked_in')
       and tstzrange(x.starts_at, x.ends_at) && span.r),
  seat_places as (
    select s.id, d.id as desk_id, o.id as office_id, l.id as level_id
      from public.seats s
      join public.desks d on d.id = s.desk_id
      join public.offices o on o.id = d.office_id
      join public.levels l on l.id = o.level_id, span
     where s.workspace_id = p_workspace and public.place_visible_to(null, o.id, null)
       and s.resource_kind = case p_resource when 'desk' then 'seat' when 'meeting_room' then 'room' else 'parking' end
       and public.resource_kind_enabled(p_workspace, s.resource_kind)
       and (p_resource <> 'meeting_room' or coalesce(s.capacity, 0) >= p_party_size)
       and not ((s.blocked_from is not null or s.blocked_to is not null)
                and tstzrange(coalesce(s.blocked_from, '-infinity'::timestamptz),
                              coalesce(s.blocked_to, 'infinity'::timestamptz)) && span.r)
       and not exists (select 1 from busy b where b.seat_id = s.id or b.desk_id = d.id or b.office_id = o.id
                                                or b.level_id = l.id))
  select case
    when p_resource in ('desk', 'meeting_room', 'parking') then (select count(*)::integer from seat_places)
    when p_resource = 'office' then (
      select count(*)::integer
        from public.offices o
        join public.levels l on l.id = o.level_id
       where o.workspace_id = p_workspace and o.bookable_as_whole and public.place_visible_to(null, o.id, null)
         and (select count(*) from public.seats s join public.desks d on d.id = s.desk_id
               where d.office_id = o.id and s.resource_kind = 'seat') >= p_party_size
         and not exists (
           select 1 from busy b
            where b.office_id = o.id or b.level_id = l.id
               or b.desk_id in (select d.id from public.desks d where d.office_id = o.id)
               or b.seat_id in (select s.id from public.seats s join public.desks d on d.id = s.desk_id
                                 where d.office_id = o.id)))
    else 0
  end;
$fn$;
revoke execute on function public.public_availability_free_places(uuid, timestamptz, timestamptz, text, integer)
  from public, anon, authenticated;

-- The read itself: anonymous, one status, the host's clock and time zone, never a booking, a name or a place id.
create or replace function public.public_availability_read(p_workspace uuid, p_from timestamp with time zone,
  p_to timestamp with time zone, p_resource text, p_party_size integer)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_now timestamptz := now();
  v_limits jsonb;
  v_tz text;
  v_answer jsonb;
  v_minute timestamptz;
  v_headers jsonb;
  v_address text;
  v_caller text;
  v_reads integer;
  v_business_reads integer;
  v_offers jsonb;
  v_need integer;
begin
  select o -> 'limits' into v_limits
    from jsonb_array_elements(public.public_network_descriptor() -> 'operations') o
   where o ->> 'id' = 'directory.availability.read';
  select w.timezone into v_tz
    from public.workspaces w join public.public_workspace_cards c on c.workspace_id = w.id
   where w.id = p_workspace and public.feature_effective(w.id, 'publicListings');
  v_answer := jsonb_build_object('checked_at', v_now,
    'expires_at', v_now + make_interval(secs => (v_limits ->> 'answer_ttl_seconds')::integer),
    'time_zone', coalesce(v_tz, 'UTC'));
  -- not published, or not a question this read answers: unsupported, the same for both
  if v_tz is null or p_resource is null or p_party_size is null or p_party_size not between 1 and 1000 then
    return v_answer || '{"status": "unsupported"}'::jsonb;
  end if;
  -- a question outside the bounds is answered before it is counted (five minutes of clock skew allowed)
  if p_from is null or p_to is null or p_to <= p_from or p_from < v_now - make_interval(mins => 5)
     or p_to - p_from > make_interval(days => (v_limits ->> 'max_interval_days')::integer) then
    return v_answer || '{"status": "too_wide"}'::jsonb;
  end if;

  -- counted for the caller first, then, only while the caller is within its own limit, for the business
  v_minute := date_trunc('minute', v_now);
  -- the caller's address: cf-connecting-ip, which the hosted edge sets and overwrites, else the last x-forwarded-for
  -- hop, the one this installation's own gateway appends (a client may prepend values, never choose that one). It
  -- must be an address; without one, every such request shares the one caller 'unknown' and its limit.
  v_headers := coalesce(nullif(current_setting('request.headers', true), '')::jsonb, '{}'::jsonb);
  v_address := coalesce(nullif(btrim(v_headers ->> 'cf-connecting-ip'), ''),
                        nullif(btrim(regexp_replace(coalesce(v_headers ->> 'x-forwarded-for', ''), '^.*,', '')), ''));
  begin
    -- an IPv4 address written as IPv6 (::ffff:a.b.c.d) is that IPv4 address; any other IPv6 caller is its /64, the
    -- block one subscriber holds: rotating addresses inside it is not another caller
    v_address := case
      when v_address::inet <<= '::ffff:0:0/96'::inet then host('0.0.0.0'::inet + (v_address::inet - '::ffff:0:0'::inet))
      when family(v_address::inet) = 6 then network(set_masklen(v_address::inet, 64))::text
      else host(v_address::inet) end;
  exception when invalid_text_representation then
    v_address := null;
  end;
  v_caller := md5(v_minute::text || '|' || coalesce(v_address, 'unknown'));
  delete from public.public_availability_reads where minute < v_minute - make_interval(mins => 2);
  insert into public.public_availability_reads as r (workspace_id, minute, caller, reads)
  values (p_workspace, v_minute, v_caller, 1)
  on conflict (workspace_id, minute, caller) do update set reads = r.reads + 1
  returning r.reads into v_reads;
  if v_reads <= (v_limits ->> 'reads_per_minute')::integer then
    insert into public.public_availability_reads as r (workspace_id, minute, caller, reads)
    values (p_workspace, v_minute, '*', 1)
    on conflict (workspace_id, minute, caller) do update set reads = r.reads + 1
    returning r.reads into v_business_reads;
  end if;
  if v_reads > (v_limits ->> 'reads_per_minute')::integer
     or v_business_reads > (v_limits ->> 'business_reads_per_minute')::integer then
    return v_answer || jsonb_build_object('status', 'rate_limited',
      'retry_after', greatest(1, ceil(extract(epoch from v_minute + make_interval(mins => 1) - v_now))::integer));
  end if;

  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'name', s ->> 'name', 'amount_minor', s -> 'price_minor', 'currency', s -> 'currency',
           'tax_treatment', s -> 'tax_treatment', 'certainty', 'indicative', 'unit', s -> 'unit',
           'duration_minutes', s -> 'duration_minutes', 'resource', s -> 'resource', 'party_size', s -> 'party_size',
           'eligibility', s -> 'eligibility', 'fees_minor', s -> 'fees_minor')))
    into v_offers
    from jsonb_array_elements(coalesce(public.public_workspace_offer(p_workspace) -> 'services', '[]'::jsonb)) s
   where s ->> 'resource' = p_resource;
  if v_offers is null or p_resource not in ('desk', 'meeting_room', 'parking', 'office')
     or not public.feature_effective(p_workspace, 'placeBooking') then
    return v_answer || '{"status": "unsupported"}'::jsonb;
  end if;

  v_answer := v_answer || jsonb_build_object('not_checked',
    jsonb_build_array('opening_hours', 'booking_rules', 'quota', 'eligibility', 'approval'));
  v_need := case when p_resource in ('desk', 'parking') then p_party_size else 1 end;
  if public.public_availability_free_places(p_workspace, p_from, p_to, p_resource, p_party_size) < v_need then
    return v_answer || '{"status": "unavailable"}'::jsonb;
  end if;
  return v_answer || jsonb_build_object('status', 'available', 'offers', v_offers);
end;
$fn$;
revoke execute on function public.public_availability_read(uuid, timestamptz, timestamptz, text, integer)
  from public, anon;
grant execute on function public.public_availability_read(uuid, timestamptz, timestamptz, text, integer)
  to anon, authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1143);
