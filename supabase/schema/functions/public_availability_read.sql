-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.public_availability_read(p_workspace uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_resource text, p_party_size integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
