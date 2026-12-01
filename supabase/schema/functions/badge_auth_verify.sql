-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.badge_auth_verify(p_uid text, p_pin text DEFAULT NULL::text, p_source text DEFAULT NULL::text, p_device_id uuid DEFAULT NULL::uuid, p_device_secret text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_hash text := public.badge_token_hash(p_uid);
  v_source text := public.badge_source_key(p_source);
  v_badge public.member_badges;
  v_member public.members;
  v_pin_hash text;
  v_pin_matches boolean := false;
  v_enabled boolean := false;
  v_failures int := (public.setting_value(null, 'security.badge_lockout_failures') #>> '{}')::int;
  v_window int := (public.setting_value(null, 'security.badge_lockout_minutes') #>> '{}')::int;
  v_per_tag int;
  v_per_source int;
  v_recent int;
  v_hour int;
  v_day int;
  v_profile public.profiles;
  v_kiosk uuid;
  v_on_kiosk boolean;
  v_place uuid;
  v_name text;
begin
  -- #3675: the device first, through the same steps whether it is one or
  -- not; a revoked, unknown or foreign device is no device.
  v_kiosk := public.kiosk_device_business(p_device_id, p_device_secret);

  -- SCAN: counted per tag and per source; the same answer for every tag,
  -- except on a valid kiosk, which names the person of its own business.
  if p_pin is null then
    v_per_tag := (public.setting_value(null, 'security.badge_identify_per_tag_limit') #>> '{}')::int;
    v_per_source := (public.setting_value(null, 'security.badge_identify_per_source_limit') #>> '{}')::int;
    perform pg_advisory_xact_lock(hashtextextended('badge-identify:' || v_hash, 0));
    if v_source is not null then
      perform pg_advisory_xact_lock(hashtextextended('badge-identify-source:' || v_source, 0));
    end if;
    -- Scans older than the window count for nothing: they go.
    delete from public.badge_auth_attempts
     where step = 'identify' and attempted_at <= now() - make_interval(mins => v_window);
    if v_source is not null and (select count(*) from public.badge_auth_attempts
         where source_hash = v_source and step = 'identify') >= v_per_source then
      -- One place scanning past its ceiling: the business of a known badge
      -- is told once per window.
      select * into v_badge from public.member_badges
       where token_hash = v_hash and revoked_at is null
       order by created_at, id limit 1;
      if v_badge.workspace_id is not null and not exists (
        select 1 from public.events where workspace_id = v_badge.workspace_id
          and type = 'badge_security_alert'
          and created_at > now() - make_interval(mins => v_window)) then
        insert into public.events
          (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
        select v_badge.workspace_id, 'badge_security_alert', 'created', m.id, m.id,
          jsonb_build_object('failures', v_per_source, 'window_minutes', v_window), 'applied'
          from public.members m where m.workspace_id = v_badge.workspace_id
            and m.status = 'active' and (m.is_owner or m.co_owner = 'active');
      end if;
      return jsonb_build_object('ok', false, 'reason', 'locked');
    end if;
    if (select count(*) from public.badge_auth_attempts
         where token_hash = v_hash and step = 'identify') >= v_per_tag then
      return jsonb_build_object('ok', false, 'reason', 'locked');
    end if;
    -- A valid kiosk of a paused business: every tag scanned there waits.
    if v_kiosk is not null and public.badge_signin_paused(v_kiosk) then
      return jsonb_build_object('ok', false, 'reason', 'locked');
    end if;
    insert into public.badge_auth_attempts (token_hash, succeeded, step, source_hash)
    values (v_hash, true, 'identify', v_source);
    if v_kiosk is not null then
      select p.display_name into v_name
        from public.member_badges b
        join public.members m on m.id = b.member_id and m.status = 'active'
        join public.workspaces w on w.id = b.workspace_id
        join public.profiles p on p.id = m.user_id
       where b.token_hash = v_hash and b.revoked_at is null and b.auth_enabled
         and b.workspace_id = v_kiosk
         and public.feature_effective_in(w.feature_flags, 'badgeSignIn')
       order by b.created_at, b.id limit 1;
      if v_name is not null then
        return jsonb_build_object('ok', true, 'display_name', v_name);
      end if;
    end if;
    return jsonb_build_object('ok', true);
  end if;

  select * into v_badge from public.member_badges
   where token_hash = v_hash and revoked_at is null and auth_enabled
   order by (workspace_id is not distinct from v_kiosk) desc, created_at, id limit 1;
  v_on_kiosk := v_kiosk is not null and v_kiosk = v_badge.workspace_id;
  -- Where the attempt counts: the kiosk's business only for a badge of that
  -- business at its own kiosk. Everything else -- no device, a revoked or a
  -- foreign one, an unknown tag at any kiosk -- shares the one pool of the
  -- tag, as before kiosks: no place gives extra guesses, and none can fill
  -- the pool of a badge at its own kiosk.
  v_place := case when v_on_kiosk then v_kiosk end;

  -- Every PIN attempt does one bcrypt operation at the stored cost, including
  -- unknown, inactive, disabled, missing-PIN, off-kiosk and locked
  -- credentials. This fixed dummy is not a credential and can never
  -- authorize an account.
  select k.pin_hash into v_pin_hash from public.account_badge_pins k
    join public.members m on m.user_id = k.user_id where m.id = v_badge.member_id;
  v_pin_matches := extensions.crypt(p_pin, coalesce(nullif(v_pin_hash,''),
    '$2a$10$2plMicy7EHI.UoIbbvMoN.1Qo8HHEaVimd3U1x43GzYgUfyETw.H.')) = v_pin_hash;

  -- Serialize the check and the failure record across badges of one workspace.
  -- An unknown tag retains its own lock without charging an unrelated workspace.
  perform pg_advisory_xact_lock(hashtextextended(
    'badge-signin:' || coalesce(v_badge.workspace_id::text, v_hash), 0));
  -- The failures made in this place only: the badge at its own kiosk, or
  -- the one pool of everything else.
  select count(*) filter (where attempted_at > now() - make_interval(mins => v_window)),
         count(*) filter (where attempted_at > now() - interval '1 hour'), count(*)
    into v_recent, v_hour, v_day from public.badge_auth_attempts
   where token_hash = v_hash and not succeeded and step = 'pin'
     and kiosk_workspace_id is not distinct from v_place
     and attempted_at > now() - interval '24 hours';
  if v_recent >= v_failures or v_hour >= 2*v_failures or v_day >= 3*v_failures then
    return jsonb_build_object('ok',false,'reason','locked');
  end if;
  -- A valid kiosk of a paused business: every tag there waits.
  if v_kiosk is not null and public.badge_signin_paused(v_kiosk) then
    return jsonb_build_object('ok',false,'reason','locked');
  end if;
  -- Off a kiosk of its own business, a tag of a business that signs in on
  -- enrolled kiosks only, or of a paused one, is answered and counted as an
  -- unknown tag in this place: per tag, never against the business, and
  -- never toward the lock at its own kiosk. Its owners are told if it is
  -- hammered.
  if not v_on_kiosk and v_badge.workspace_id is not null
     and (public.badge_signin_kiosks_only(v_badge.workspace_id)
          or public.badge_signin_paused(v_badge.workspace_id)) then
    perform public.record_badge_auth_failure(v_hash, null, v_place, v_badge.workspace_id);
    return jsonb_build_object('ok',false,'reason','refused');
  end if;

  select * into v_member from public.members
   where id = v_badge.member_id and status = 'active';
  if v_member.id is not null then
    select public.feature_effective_in(w.feature_flags,'badgeSignIn') into v_enabled
      from public.workspaces w where w.id = v_member.workspace_id;
  end if;
  -- A badge opens its own workspace. An account that owns or administers
  -- another one signs in with its password. Answered like an unknown badge
  -- and counted for the tag only, as the kiosks-only refusal is: it never
  -- counts toward the business's pause or its owners' alert.
  if v_member.id is not null and exists (
       select 1 from public.members o
         join public.workspaces ow on ow.id = o.workspace_id
         join public.workspaces bw on bw.id = v_member.workspace_id
        where o.user_id = v_member.user_id and o.status = 'active'
          and o.workspace_id <> v_member.workspace_id
          and (ow.pair_id is null or ow.pair_id is distinct from bw.pair_id)
          and (o.is_owner or o.is_admin or o.co_owner = 'active')) then
    perform public.record_badge_auth_failure(v_hash, null, v_place, v_badge.workspace_id);
    return jsonb_build_object('ok',false,'reason','refused');
  end if;
  if v_badge.id is null or v_member.id is null or not coalesce(v_enabled,false)
      or length(coalesce(p_uid,'')) < 8 or not coalesce(v_pin_matches,false) then
    perform public.record_badge_auth_failure(v_hash, v_badge.workspace_id, v_place);
    return jsonb_build_object('ok',false,'reason','refused');
  end if;
  insert into public.badge_auth_attempts (token_hash,succeeded,workspace_id,step,kiosk_workspace_id)
  values (v_hash,true,v_badge.workspace_id,'pin',v_place);
  -- The right PIN: this badge's scans stop counting.
  delete from public.badge_auth_attempts
   where step = 'identify' and token_hash = v_hash;
  if v_on_kiosk then
    update public.kiosk_devices set last_used_at = now() where id = p_device_id;
  end if;
  select * into v_profile from public.profiles where id = v_member.user_id;
  -- The name is said once the PIN is right.
  return jsonb_build_object('ok',true,'user_id',v_member.user_id,
    'display_name',coalesce(v_profile.display_name,''));
end;
$function$
