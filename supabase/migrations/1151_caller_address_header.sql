-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one column of the installation's identity row, its operator setter; the read and the descriptor restated)
--
-- #4788 -- an installation states which header carries the caller's address: Cloudflare (`cf-connecting-ip`), its
-- own proxy (the last `x-forwarded-for` hop), or none. The per-caller limit of directory.availability.read (#2833,
-- ADR 0055) uses only that header, so a client cannot pick its own caller by sending the other one; with none, only
-- the per-business ceiling applies. The descriptor publishes the choice. The default is what the hosted installation
-- runs behind (Cloudflare); an operator behind their own proxy, or behind none, states it in the console.

alter table public.installation_identity
  add column if not exists caller_address_header text not null default 'cf-connecting-ip';
comment on column public.installation_identity.caller_address_header is
  '#4788: the one request header the installation reads a caller''s address from (cf-connecting-ip, x-forwarded-for: its last hop, or none); published in public_network_descriptor().';
-- the descriptor, read by anyone, publishes it
grant select (caller_address_header) on public.installation_identity to anon, authenticated;

-- The operator states it, with the second factor, as every console change (0343). This setter is the row's only
-- writer (the table is closed to every client role), and it takes the three values only.
create or replace function public.instance_set_caller_address_header(p_header text)
returns text language plpgsql volatile security definer set search_path = public as $fn$
begin
  perform public.instance_operator_require(true);
  if p_header is null or p_header not in ('cf-connecting-ip', 'x-forwarded-for', 'none') then
    perform public.refuse('DKS02', jsonb_build_object('reason', 'header_unknown', 'header', p_header),
      'unknown caller address header');
  end if;
  update public.installation_identity set caller_address_header = p_header;
  return p_header;
end;
$fn$;
revoke execute on function public.instance_set_caller_address_header(text) from public, anon;
grant execute on function public.instance_set_caller_address_header(text) to authenticated;

-- The descriptor (renderPublicNetworkDescriptorSql), now with the caller address header
-- restates 1143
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
            where c.role = any (i.roles)), '[]'::jsonb),
         'caller_address_header', i.caller_address_header)
    from public.installation_identity i
$descriptor$;
revoke execute on function public.public_network_descriptor() from public, anon;
grant execute on function public.public_network_descriptor() to anon, authenticated;

-- The read: the caller's address from the stated header only
-- restates 1143: 21 of 105 lines change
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
  v_source text;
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
  -- #4788 -- the caller's address comes from the ONE header the installation states, never from another a client could
  -- set: cf-connecting-ip (Cloudflare sets and overwrites it), or the last x-forwarded-for hop (the one this
  -- installation's own proxy appends; a client may prepend values, never choose that one), or none. It must be an
  -- address; without one, every such request shares the one caller 'unknown' and its limit.
  select i.caller_address_header into v_source from public.installation_identity i;
  v_headers := coalesce(nullif(current_setting('request.headers', true), '')::jsonb, '{}'::jsonb);
  v_address := case v_source
    when 'cf-connecting-ip' then nullif(btrim(v_headers ->> 'cf-connecting-ip'), '')
    when 'x-forwarded-for' then
      nullif(btrim(regexp_replace(coalesce(v_headers ->> 'x-forwarded-for', ''), '^.*,', '')), '')
    end;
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
  delete from public.public_availability_reads where minute < v_minute - make_interval(mins => 2);
  if v_source = 'none' then
    -- #4788 -- no header names the caller: no per-caller count, only the business's ceiling applies
    v_reads := 0;
  else
    v_caller := md5(v_minute::text || '|' || coalesce(v_address, 'unknown'));
    insert into public.public_availability_reads as r (workspace_id, minute, caller, reads)
    values (p_workspace, v_minute, v_caller, 1)
    on conflict (workspace_id, minute, caller) do update set reads = r.reads + 1
    returning r.reads into v_reads;
  end if;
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

select public.set_deskilo_schema_version(1151);
