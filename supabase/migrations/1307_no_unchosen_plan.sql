-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (create_managed_member takes the share as a new last parameter with a default: an app of the last release calls it as
--  before, and the person it creates has no plan until somebody picks one on the member page.)
--
-- Nobody has a plan that nobody chose.
--
--   * new_member_share says which share somebody gets who joins by themselves: what the business configured; without a
--     configured share 100 where places are booked, and none in a business without places.
--   * A person the desk creates has no plan unless the desk picks one. That pick follows the rule for changes of plan.
--   * Whoever founds a business, its twin or an organisation's house owes it nothing, and an owner without a plan takes
--     the business's places without an allowance.
--   * unchosen_plans_v1 lists the people whose plan nobody chose, and unchosen_plans_clear_v1 takes those plans away
--     after a person has seen the list. This file changes nobody's plan.

-- ── 1. what somebody new starts with ────────────────────────────────────────────────────────────────────────────────
-- The share a person gets who joins the business [p_workspace_id] by themselves: the configured one; without it, none
-- while the business books no places, else the whole month.
create or replace function public.new_member_share(p_workspace_id uuid)
returns integer language sql stable security definer set search_path = public as $fn$
  select coalesce((w.billing_rules -> 'new_member_defaults' ->> 'subscription_pct')::int,
                  case when public.feature_effective(w.id, 'placeBooking') then 100 else 0 end)
    from public.workspaces w where w.id = p_workspace_id;
$fn$;
revoke execute on function public.new_member_share(uuid) from public, anon, authenticated;

-- What happens when somebody new with the share [p_share] has used it up: the configured answer, but never "pay as they
-- go" without a plan, because nothing would then be charged.
create or replace function public.new_member_overage(p_workspace_id uuid, p_share integer)
returns text language sql stable security definer set search_path = public as $fn$
  select case when p_share = 0 and x.policy = 'payg' then 'blocked' else x.policy end
    from (select coalesce(w.billing_rules -> 'new_member_defaults' ->> 'overage_policy', 'blocked') as policy
            from public.workspaces w where w.id = p_workspace_id) x;
$fn$;
revoke execute on function public.new_member_overage(uuid, integer) from public, anon, authenticated;

-- restates 1264: 7 of 153 lines change
-- Joins the caller to the business of an invitation or of its code; somebody new starts with new_member_share.
CREATE OR REPLACE FUNCTION public.join_workspace(p_invite_code text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  ws_id uuid;
  v_code text;
  v_admin boolean := false;
  v_member_id uuid;
  v_bound uuid;
  v_target public.members;
  v_mi jsonb;
  v_also_prod boolean := false;
  v_ws public.workspaces;
  v_prod uuid;
  v_prod_joined boolean := false;
  v_share int;
  v_returning uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  v_code := upper(trim(p_invite_code));
  select id into ws_id from public.workspaces where invite_code = v_code;
  if ws_id is null then
    update public.invitations
       set redeemed_by = auth.uid(), redeemed_at = now()
     where code = v_code
       and redeemed_at is null
       and expires_at > now()
    returning workspace_id, is_admin, member_id, also_prod into ws_id, v_admin, v_bound, v_also_prod;
  end if;
  if ws_id is null then raise exception 'invalid invite code' using errcode = 'DKH01'; end if;

  if v_bound is not null then
    select * into v_target from public.members where id = v_bound for update;
    if not found then raise exception 'invalid invite code' using errcode = 'DKH01'; end if;
    if v_target.user_id is not null then raise exception 'profile already claimed' using errcode = 'DKH01'; end if;
    if exists (select 1 from public.members
                where workspace_id = ws_id and user_id = auth.uid()) then
      raise exception 'already a member of this workspace' using errcode = 'DKH01';
    end if;
    select coalesce(mi.identity, '{}'::jsonb) into v_mi
      from public.managed_identities mi where mi.member_id = v_bound;
    v_mi := coalesce(v_mi, '{}'::jsonb);
    delete from public.managed_identities where member_id = v_bound;
    update public.profiles p set
      first_name   = case when coalesce(p.first_name, '') = ''   then coalesce(v_mi->>'first_name', '')   else p.first_name end,
      last_name    = case when coalesce(p.last_name, '') = ''    then coalesce(v_mi->>'last_name', '')    else p.last_name end,
      company      = case when coalesce(p.company, '') = ''      then coalesce(v_mi->>'company', '')      else p.company end,
      street       = case when coalesce(p.street, '') = ''       then coalesce(v_mi->>'street', '')       else p.street end,
      postal_code  = case when coalesce(p.postal_code, '') = ''  then coalesce(v_mi->>'postal_code', '')  else p.postal_code end,
      city         = case when coalesce(p.city, '') = ''         then coalesce(v_mi->>'city', '')         else p.city end,
      -- a stored country no list holds is dropped, not refused: an identity kept from before the country rule must not
      -- fail the join; the profile's country stays empty, as for an identity without one, and the person picks it
      country_code = case when coalesce(p.country_code, '') <> '' then p.country_code
                          when public.country_known(upper(btrim(coalesce(v_mi->>'country_code', ''))), 'postal')
                          then upper(btrim(v_mi->>'country_code'))
                          else '' end,
      subdivision  = case when coalesce(p.subdivision, '') = '' then public.subdivision_code(v_mi->>'subdivision') else p.subdivision end,
      phone        = case when coalesce(p.phone, '') = ''        then coalesce(v_mi->>'phone', '')        else p.phone end,
      email        = case when coalesce(p.email, '') = ''        then coalesce(v_mi->>'email', '')        else p.email end,
      vat_id       = case when coalesce(p.vat_id, '') = ''       then coalesce(v_mi->>'vat_id', '')       else p.vat_id end,
      legal_id     = case when coalesce(p.legal_id, '') = ''     then coalesce(v_mi->>'legal_id', '')     else p.legal_id end
    where p.id = auth.uid();
    -- `origin` is deliberately absent: the row is already `delegated`
    -- and claiming it does not change how it began.
    -- #4008: a managed profile that had left comes back as a new member
    perform public.member_return_as_new(v_bound);
    update public.members
       set user_id = auth.uid(), claimed_at = now(),
           managed_identity = '{}'::jsonb, managed_name = '',
           managed_access = '{}'::jsonb, status = 'pending'
     where id = v_bound
    returning id into v_member_id;
  else
    v_share := public.new_member_share(ws_id);
    -- #4008: a person who left this business and comes back is a new member
    -- of it, with what this way of joining gives a first-time member
    select m.id into v_returning from public.members m
     where m.workspace_id = ws_id and m.user_id = auth.uid() and m.status = 'exited';
    if v_returning is not null then
      perform public.member_return_as_new(v_returning);
      update public.members set is_admin = v_admin where id = v_returning;
    end if;
    insert into public.members (workspace_id, user_id, is_admin, status, origin,
                                subscription_pct, overage_policy)
    values (ws_id, auth.uid(), v_admin, 'pending', 'invited',
            v_share, public.new_member_overage(ws_id, v_share))
    on conflict (workspace_id, user_id) do update
      set status = case when public.members.status = 'exited'
                        then 'pending' else public.members.status end,
          is_admin = public.members.is_admin or excluded.is_admin
    returning id into v_member_id;
    -- A re-join of an EXITED membership keeps the origin it already
    -- had: somebody who founded the space and left did not become an
    -- invitee by coming back.
    update public.members set member_number = public.next_document_number(ws_id, 'member')
      where id = v_member_id and member_number = '';
  end if;

  -- #1119 — the environment half of the invitation.
  if v_also_prod and v_member_id is not null then
    select * into v_ws from public.workspaces where id = ws_id;
    if v_ws.pair_id is not null and v_ws.environment = 'dev' then
      select id into v_prod from public.workspaces
       where pair_id = v_ws.pair_id and environment = 'prod'
         and id <> v_ws.id limit 1;
      if v_prod is not null then
        -- Re-checked here because the matrix can have changed since
        -- the invitation was written. If it no longer holds, the
        -- person still joins the dev side and the event says the
        -- prod half was dropped — refusing the whole join would
        -- punish them for somebody else's later decision.
        if public.role_holds(v_prod,
             case when v_admin then 'admin' else 'member' end,
             'accessProd')
           and not exists (select 1 from public.members
                            where workspace_id = v_prod
                              and user_id = auth.uid()) then
          v_share := public.new_member_share(v_prod);
          insert into public.members
            (workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy)
          values (v_prod, auth.uid(), v_admin, 'pending', 'invited',
                  v_share, public.new_member_overage(v_prod, v_share));
          update public.members
             set member_number = public.next_document_number(v_prod, 'member')
           where workspace_id = v_prod and user_id = auth.uid()
             and member_number = '';
          v_prod_joined := true;
        end if;
      end if;
    end if;
  end if;

  if exists (select 1 from public.members
              where id = v_member_id and status = 'pending')
     and not exists (
       select 1 from public.events
       where subject_member_id = v_member_id
         and type = 'member_join' and status = 'pending') then
    insert into public.events
      (workspace_id, type, action, actor_member_id, subject_member_id,
       payload, status)
    values (ws_id, 'member_join', 'submitted', v_member_id, v_member_id,
            jsonb_build_object('as_admin', v_admin, 'claimed', v_bound is not null,
              'also_prod_asked', v_also_prod,
              'also_prod_given', v_prod_joined),
            'pending');
  end if;
  return ws_id;
end;
$function$;
revoke execute on function public.join_workspace(text) from public, anon;

-- restates 0781: 8 of 88 lines change
-- Asks for, or gives, membership of a house of the organisation; somebody new starts with new_member_share.
CREATE OR REPLACE FUNCTION public.request_house_membership(p_house uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
  v_house public.workspaces;
  v_from public.workspaces;
  v_member public.members;
  v_head uuid;
  v_welcome boolean;
  v_share int;
  v_id uuid;
  v_status text;
begin
  if v_me is null or public.mcp_is_delegated() then
    raise exception 'only a person asks to join a house' using errcode = 'DKN01';
  end if;
  select * into v_house from public.workspaces where id = p_house;
  if v_house.id is null or v_house.organisation_id is null
     or (v_house.pair_id is not null and v_house.environment <> 'prod') then
    raise exception 'this business is no house of an organisation' using errcode = 'DKN02', detail = 'house';
  end if;
  select o.head_workspace_id into v_head from public.organisations o where o.id = v_house.organisation_id;
  v_welcome := public.house_welcomes_members(p_house);
  -- the house the person comes from: one where they are active, the head first
  select w.* into v_from
    from public.workspaces w
    join public.members m on m.workspace_id = w.id and m.user_id = auth.uid() and m.status = 'active'
   where w.organisation_id = v_house.organisation_id and w.id <> v_house.id
     and not (w.pair_id is not null and w.environment <> 'prod')
   order by w.id = v_head desc, lower(w.name), w.id
   limit 1;
  if v_from.id is null then
    raise exception 'only a member of a house of this organisation asks to join another' using errcode = 'DKN01';
  end if;

  select * into v_member from public.members where workspace_id = p_house and user_id = auth.uid();
  if v_member.id is not null and v_member.status <> 'exited' then
    -- already there, or already asking: nothing is asked twice
    return jsonb_build_object('workspace_id', p_house, 'status', v_member.status,
                              'from_workspace_id', v_from.id);
  end if;

  v_share := public.new_member_share(p_house);
  if v_member.id is not null then
    -- an exited member returns as a new member would, never with the role
    -- or the terms they had, and the house decides: its welcome is for
    -- members new to it, not for someone it let go
    v_status := 'pending';
    v_id := v_member.id;
    perform public.member_return_as_new(v_id);
  else
    v_status := case when v_welcome then 'active' else 'pending' end;
    insert into public.members (workspace_id, user_id, is_admin, status, origin,
                                subscription_pct, overage_policy)
    values (p_house, auth.uid(), false, v_status, 'invited',
            v_share, public.new_member_overage(p_house, v_share))
    returning id into v_id;
  end if;
  update public.members set member_number = public.next_document_number(p_house, 'member')
   where id = v_id and member_number = '';

  if v_status = 'pending' and not exists (
       select 1 from public.events
        where subject_member_id = v_id and type = 'member_join' and status = 'pending') then
    insert into public.events
      (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (p_house, 'member_join', 'submitted', v_id, v_id,
            jsonb_build_object('as_admin', false, 'claimed', false,
              'from_workspace_id', v_from.id, 'from_workspace_name', v_from.name),
            'pending');
  elsif v_status = 'active' then
    -- the house's welcome decided it: the journal says who came and from where
    insert into public.events
      (workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
    values (p_house, 'member_join', 'approved', v_id, v_id,
            jsonb_build_object('as_admin', false, 'claimed', false,
              'from_workspace_id', v_from.id, 'from_workspace_name', v_from.name,
              'by', 'house_welcome'),
            'confirmed', now());
  end if;
  return jsonb_build_object('workspace_id', p_house, 'status', v_status,
                            'from_workspace_id', v_from.id);
end;
$function$;
revoke execute on function public.request_house_membership(uuid) from public, anon;

-- restates 0782
-- Somebody who left comes back as a new member would start.
CREATE OR REPLACE FUNCTION public.member_return_as_new(p_member uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_share int;
begin
  select m.workspace_id into v_ws from public.members m where m.id = p_member and m.status = 'exited';
  if v_ws is null then return; end if;
  v_share := public.new_member_share(v_ws);
  -- the guard lets this row, and only this row, out of 'exited'
  perform set_config('deskilo.member_return', p_member::text, true);
  -- in one statement: pending, the business's terms for a new member, and
  -- every other right and term back to the column's default
  execute format('update public.members set status = %L, subscription_pct = $2, overage_policy = $3%s where id = $1',
    'pending',
    (select coalesce(string_agg(format(', %I = default', c), ''), '')
       from jsonb_array_elements_text(public.house_member_return_columns()->'reset') c
      where c not in ('status', 'subscription_pct', 'overage_policy')))
    using p_member, v_share, public.new_member_overage(v_ws, v_share);
  perform set_config('deskilo.member_return', '', true);
  delete from public.workspace_role_members where member_id = p_member;
end;
$function$;
revoke execute on function public.member_return_as_new(uuid) from public, anon;

-- restates 0221
-- Stores one billing rule. A new member's share is 0 ("No plan") to 100.
CREATE OR REPLACE FUNCTION public.set_billing_rule(p_workspace_id uuid, p_key text, p_value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_rules jsonb;
begin
  if auth.uid() is null
     or not (public.has_permission(p_workspace_id, 'workspaceSettings')
             or public.has_permission(p_workspace_id, 'manageBilling')) then
    raise exception 'only workspace settings managers may change the billing rules' using errcode = 'DKN01';
  end if;
  if p_key !~ '^[a-z][a-z0-9_]{0,63}$' then
    raise exception 'unknown billing rule %', p_key using errcode = 'DKN02', detail = 'billing_rule';
  end if;
  -- 0 is "No plan", as members_subscription_pct_check allows it
  if p_key = 'new_member_defaults'
     and (p_value->>'subscription_pct') is not null
     and ((p_value->>'subscription_pct')::int < 0
          or (p_value->>'subscription_pct')::int > 100) then
    raise exception 'a new member''s subscription is a percentage between 0 and 100' using errcode = 'DKN02', detail = 'share';
  end if;
  update public.workspaces
     set billing_rules = jsonb_set(
           coalesce(billing_rules, '{}'::jsonb), array[p_key], p_value, true)
   where id = p_workspace_id
  returning billing_rules into v_rules;
  if v_rules is null then raise exception 'unknown workspace' using errcode = 'DKN02', detail = 'workspace'; end if;
  return v_rules;
end $function$;
revoke execute on function public.set_billing_rule(uuid, text, jsonb) from public, anon;

-- restates 0144
-- Stores all billing rules at once. A new member's share is 0 ("No plan") to 100.
CREATE OR REPLACE FUNCTION public.set_billing_rules(p_workspace_id uuid, p_rules jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.has_permission(p_workspace_id, 'workspaceSettings') or public.has_permission(p_workspace_id, 'manageBilling')) then
    raise exception 'not allowed to change the workspace settings' using errcode = 'DKN01';
  end if;
  -- 0 is "No plan", as members_subscription_pct_check allows it
  if p_rules ? 'new_member_defaults' then
    if (p_rules->'new_member_defaults'->>'subscription_pct') is not null
       and ((p_rules->'new_member_defaults'->>'subscription_pct')::int < 0
            or (p_rules->'new_member_defaults'->>'subscription_pct')::int > 100) then
      raise exception 'a new member''s subscription is a percentage between 0 and 100' using errcode = 'DKN02', detail = 'share';
    end if;
  end if;
  update public.workspaces set billing_rules = coalesce(p_rules, '{}'::jsonb)
    where id = p_workspace_id;
end;
$function$;
revoke execute on function public.set_billing_rules(uuid, jsonb) from public, anon;

-- ── 2. a person the desk creates ─────────────────────────────────────────────────────────────────────────────────────
drop function if exists public.create_managed_member(uuid, jsonb, jsonb);
-- Creates a person without an account, run by the desk. [p_share] is the plan the desk picked; not given means no plan.
-- A picked plan is asked for as any later change of plan: it holds at once, or waits where the business has a rule for it.
-- The business's default for new members is not used here: it is for people who join by themselves and see it first.
CREATE FUNCTION public.create_managed_member(p_workspace_id uuid, p_identity jsonb, p_access jsonb DEFAULT '{}'::jsonb, p_share integer DEFAULT NULL::integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_identity jsonb;
  v_id uuid;
  v_share int := coalesce(p_share, 0);
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  if not public.has_permission(p_workspace_id, 'manageMembers') then
    raise exception 'only admins may add managed profiles' using errcode = 'DKN01';
  end if;
  if v_share < 0 or v_share > 100 then
    raise exception 'pct out of range' using errcode = 'DKN02', detail = 'share';
  end if;
  v_identity := public.managed_identity_clean(p_identity);
  if public.managed_identity_name(v_identity) = '' then
    raise exception 'a managed profile needs a name' using errcode = 'DKN02', detail = 'name';
  end if;
  -- `delegated` is stamped HERE, when the admin creates the row, not
  -- when the person claims it. Somebody handed a profile still reads as
  -- delegated afterwards, which is the fact worth keeping — `claimed_at`
  -- says when, `origin` says how.
  insert into public.members
    (workspace_id, user_id, is_admin, status, managed_identity, managed_by,
     managed_access, managed_name, origin, subscription_pct, overage_policy)
  values (p_workspace_id, null, false, 'active',
          public.managed_identity_public(v_identity), auth.uid(),
          coalesce(p_access, '{}'::jsonb),
          public.managed_identity_name(v_identity), 'delegated',
          0, public.new_member_overage(p_workspace_id, 0))
  returning id into v_id;
  update public.members set member_number = public.next_document_number(p_workspace_id, 'member')
    where id = v_id and member_number = '';
  insert into public.managed_identities (member_id, workspace_id, identity)
  values (v_id, p_workspace_id, v_identity);
  insert into public.data_access_log
    (workspace_id, actor_member_id, subject_member_id, category)
  select p_workspace_id, me.id, v_id, 'profile' from public.members me
   where me.workspace_id = p_workspace_id and me.user_id = auth.uid();
  -- the plan picked, through the one way a plan changes; "pay as they go" is only given with a plan that holds
  if v_share > 0 and not (public.request_subscription_change(v_id, v_share) ->> 'pending')::boolean then
    update public.members set overage_policy = public.new_member_overage(p_workspace_id, subscription_pct) where id = v_id;
  end if;
  return v_id;
end;
$function$;
revoke execute on function public.create_managed_member(uuid, jsonb, jsonb, integer) from public, anon;
grant execute on function public.create_managed_member(uuid, jsonb, jsonb, integer) to authenticated;

-- ── 3. whoever founds a business ────────────────────────────────────────────────────────────────────────────────────
-- restates 1287
-- Creates a business and its founder, who has no plan in it.
CREATE OR REPLACE FUNCTION public.create_workspace(p_name text, p_country_code text, p_currency_code text, p_timezone text, p_environment text DEFAULT 'dev'::text, p_with_twin boolean DEFAULT true, p_feature_flags jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  ws_id uuid;
  twin_id uuid;
  v_pair uuid;
  v_other text;
  -- Only an object is accepted. A client that sends an array or a
  -- string does not get to decide the shape of this column.
  v_flags jsonb := case
    when p_feature_flags is null then '{}'::jsonb
    when jsonb_typeof(p_feature_flags) = 'object' then p_feature_flags
    else '{}'::jsonb
  end;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  if not public.user_has_email(auth.uid()) then raise exception 'an owner must have an e-mail address' using errcode = 'DKN02', detail = 'owner_email'; end if;
  if coalesce(p_environment, 'dev') not in ('dev', 'prod') then
    raise exception 'unknown environment %', p_environment using errcode = 'DKN02', detail = 'environment';
  end if;
  v_pair := case when p_with_twin then gen_random_uuid() else null end;
  insert into public.workspaces
    (name, country_code, currency_code, timezone, created_by, environment,
     pair_id, feature_flags)
  values (p_name, upper(p_country_code), upper(p_currency_code), p_timezone,
          auth.uid(), coalesce(p_environment, 'dev'), v_pair, v_flags)
  returning id into ws_id;
  -- #5287: a currency withdrawn on or before the new workspace's own day is refused; the creation rolls back.
  perform public.refuse('DKR04', jsonb_build_object('currency', c.code, 'withdrawn_on', c.withdrawn_on),
      format('the currency %s was withdrawn on %s', c.code, c.withdrawn_on))
     from public.currency_reference c
    where c.code = upper(p_currency_code)
      and c.withdrawn_on <= public.workspace_today(ws_id);
  insert into public.members (workspace_id, user_id, is_admin, is_owner, origin, subscription_pct)
  values (ws_id, auth.uid(), true, true, 'founder', 0);
  update public.members set member_number = public.next_document_number(ws_id, 'member')
    where workspace_id = ws_id and user_id = auth.uid();
  -- the site that stands for the business itself: its first document already has an issuer
  perform public.ensure_default_site(ws_id);
  if p_with_twin then
    v_other := case when coalesce(p_environment, 'dev') = 'dev' then 'prod' else 'dev' end;
    insert into public.workspaces
      (name, country_code, currency_code, timezone, created_by, environment,
       pair_id, feature_flags)
    values (p_name, upper(p_country_code), upper(p_currency_code), p_timezone,
            auth.uid(), v_other, v_pair, v_flags)
    returning id into twin_id;
    insert into public.members (workspace_id, user_id, is_admin, is_owner, origin, subscription_pct)
    values (twin_id, auth.uid(), true, true, 'founder', 0);
    update public.members set member_number = public.next_document_number(twin_id, 'member')
      where workspace_id = twin_id and user_id = auth.uid();
    perform public.ensure_default_site(twin_id);
  end if;
  return ws_id;
end;
$function$;
revoke execute on function public.create_workspace(text, text, text, text, text, boolean, jsonb) from public, anon;

-- restates 1287
-- Creates the other side of a business; its founder has no plan in it.
CREATE OR REPLACE FUNCTION public.create_workspace_twin(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  twin_id uuid;
  v_pair uuid;
begin
  if not public.is_owner_of(p_workspace_id) then
    raise exception 'only owners may create the twin' using errcode = 'DKN01';
  end if;
  select * into v_ws from public.workspaces where id = p_workspace_id;
  if public.workspace_twin_id(p_workspace_id) is not null then
    raise exception 'this workspace already has its twin' using errcode = 'DKN02', detail = 'twin_exists';
  end if;
  v_pair := coalesce(v_ws.pair_id, gen_random_uuid());
  update public.workspaces set pair_id = v_pair where id = p_workspace_id;
  insert into public.workspaces
    (name, country_code, currency_code, timezone, created_by, environment, pair_id)
  values (v_ws.name, v_ws.country_code, v_ws.currency_code, v_ws.timezone,
          auth.uid(), case when v_ws.environment = 'dev' then 'prod' else 'dev' end, v_pair)
  returning id into twin_id;
  insert into public.members (workspace_id, user_id, is_admin, is_owner, origin, subscription_pct)
  values (twin_id, auth.uid(), true, true, 'founder', 0);
  update public.members set member_number = public.next_document_number(twin_id, 'member')
    where workspace_id = twin_id and user_id = auth.uid();
  perform public.import_workspace_configuration(twin_id, public.export_workspace_configuration(p_workspace_id), 'mirror');
  -- after the copy, so that a default site it brought along is the one that stays
  perform public.ensure_default_site(twin_id);
  return twin_id;
end;
$function$;
revoke execute on function public.create_workspace_twin(uuid) from public, anon;

-- restates 0778: 2 of 132 lines change
-- Creates a house of an organisation, once per request. The head's other owners own it too, without a plan.
CREATE OR REPLACE FUNCTION public.create_organisation_house_once(p_organisation uuid, p_name text, p_country text, p_currency text, p_timezone text, p_language text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_head public.workspaces;
  v_house uuid;
  v_country text := upper(btrim(coalesce(p_country, '')));
  v_currency text := upper(btrim(coalesce(p_currency, '')));
  v_same_currency boolean;
  v_same_country boolean;
  v_cfg jsonb;
  v_fenced jsonb := public.organisation_house_fenced_amounts();
  v_tables jsonb := '{}'::jsonb;
  v_table text;
  v_rows jsonb;
  v_row jsonb;
  v_col text;
  v_hints jsonb := '{}'::jsonb;
  v_flags jsonb := '{}'::jsonb;
  v_flag record;
  v_priced int := 0;
  v_added uuid[];
  v_carried jsonb;
  v_existing public.organisation_houses;
  v_prior uuid;
begin
  select w.* into v_head from public.workspaces w
    join public.organisations o on o.head_workspace_id = w.id
   where o.id = p_organisation;
  perform public.organisation_owner_check(v_head.id);
  perform public.organisation_feature_check(v_head.id);
  if nullif(btrim(p_language), '') is not null and not public.document_language_supported(btrim(p_language)) then
    raise exception 'the language is one of en, fr, de, es, it' using errcode = 'DKN02', detail = 'language';
  end if;

  -- a request id answers one house: one the caller already used for another
  -- business answers nothing here
  select r.created_workspace_id into v_prior from public.workspace_creation_requests r
   where r.created_by = auth.uid() and r.client_request_id = p_client_request_id;
  if found and not exists (select 1 from public.organisation_houses h where h.workspace_id = v_prior) then
    raise exception 'this request id already created another business' using errcode = 'DKN02', detail = 'request_id';
  end if;

  -- the business, as any the caller creates; the same request answers the same house
  v_house := public.create_workspace_once(
    p_client_request_id, p_name, v_country, v_currency, p_timezone,
    v_head.environment, false, null, null);
  select * into v_existing from public.organisation_houses where workspace_id = v_house;
  if v_existing.workspace_id is not null then
    return jsonb_build_object('workspace_id', v_house, 'carried', v_existing.carried);
  end if;
  update public.workspaces w
     set default_locale = coalesce(nullif(btrim(p_language), ''), w.default_locale)
   where w.id = v_house;
  perform public.organisation_place(v_house, p_organisation);

  -- the head's other owners, once, as co-owners: a copy at birth, not a mirror
  with added as (
    insert into public.members (workspace_id, user_id, is_owner, is_admin, co_owner, status, subscription_pct)
    select v_house, m.user_id, false, true, 'active', 'active', 0
      from public.members m
     where m.workspace_id = v_head.id and m.status = 'active'
       and (m.is_owner or m.co_owner = 'active')
       and m.user_id is not null and m.user_id <> auth.uid()
    on conflict do nothing
    returning user_id)
  select coalesce(array_agg(user_id), '{}') into v_added from added;

  -- the features the house's country offers, as the head has them
  for v_flag in select key, value from jsonb_each(coalesce(v_head.feature_flags, '{}'::jsonb)) loop
    if public.feature_available_in(v_country, v_flag.key) then
      v_flags := v_flags || jsonb_build_object(v_flag.key, v_flag.value);
    end if;
  end loop;
  update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb) || v_flags
   where id = v_house;

  -- the head's configuration, fenced
  v_cfg := public.export_workspace_configuration(v_head.id);
  v_same_currency := upper(v_head.currency_code) = v_currency;
  v_same_country := upper(v_head.country_code) = v_country;
  for v_table in select jsonb_object_keys(v_fenced) loop
    if v_table = 'closure_days' and not v_same_country then continue; end if;
    v_rows := '[]'::jsonb;
    for v_row in select value from jsonb_array_elements(coalesce(v_cfg->'tables'->v_table, '[]'::jsonb)) loop
      if v_table in ('services', 'packages') then
        -- priced: inactive, no rate, the head's rate category as a hint
        if v_row->>'vat_rate' is not null then
          v_hints := v_hints || jsonb_build_object(v_table || ':' || (v_row->>'name'),
            (select r.category from public.vat_rates r
              where r.workspace_id = v_head.id and r.label = v_row->>'vat_rate' limit 1));
        end if;
        v_row := (v_row - 'vat_rate') || jsonb_build_object('active', false);
        v_priced := v_priced + 1;
      end if;
      -- every fenced amount: kept in the same currency, 0 in another
      if not v_same_currency then
        for v_col in select jsonb_array_elements_text(v_fenced->v_table) loop
          if v_row ? v_col then v_row := v_row || jsonb_build_object(v_col, 0); end if;
        end loop;
      end if;
      v_rows := v_rows || jsonb_build_array(v_row);
    end loop;
    v_tables := v_tables || jsonb_build_object(v_table, v_rows);
  end loop;
  perform public.import_workspace_configuration(v_house, jsonb_build_object(
    'workspace', jsonb_strip_nulls(jsonb_build_object(
      'booking_rules', v_cfg->'workspace'->'booking_rules',
      'desk_opacity', v_cfg->'workspace'->'desk_opacity',
      'role_permissions', v_cfg->'workspace'->'role_permissions',
      'dunning_rules', v_cfg->'workspace'->'dunning_rules')),
    'tables', v_tables), 'merge');

  v_carried := jsonb_build_object(
    'services', jsonb_array_length(v_tables->'services'),
    'packages', jsonb_array_length(v_tables->'packages'),
    'validation_policies', jsonb_array_length(v_tables->'validation_policies'),
    'document_design', 'not carried',
    'document_links', 'not carried',
    'closure_days', coalesce(jsonb_array_length(v_tables->'closure_days'), 0),
    'features', (select count(*) from jsonb_object_keys(v_flags)),
    'amounts_kept', v_same_currency,
    'rate_hints', v_hints);
  insert into public.organisation_houses
    (workspace_id, organisation_id, head_workspace_id, carried, co_owners_added, prices_pending)
  values (v_house, p_organisation, v_head.id, v_carried, v_added, v_priced > 0);
  return jsonb_build_object('workspace_id', v_house, 'carried', v_carried);
end;
$function$;
revoke execute on function public.create_organisation_house_once(uuid, text, text, text, text, text, uuid) from public, anon;

-- restates 1204
-- Refuses a booking beyond the member's allowance of the month. An owner without a plan has no allowance to use up.
CREATE OR REPLACE FUNCTION public.assert_member_quota(p_member_id uuid, p_at timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_tz text;
  v_open int[];
  v_pct int;
  v_period text;
  v_month_first date;
  v_period_start timestamptz;
  v_period_end timestamptz;
  v_open_days int;
  v_included int;
  v_ext int;
  v_used int;
  -- #446 working hours
  v_rules jsonb;
  v_gran text;
  v_bound int;
  v_half_minutes numeric;
begin
  select * into v_member from public.members where id = p_member_id;
  -- #5157: the units used, included and extended of the month come from one calculation (member_month_units),
  -- the one the statement reads too
  v_period := to_char(p_at at time zone (select w.timezone from public.workspaces w where w.id = v_member.workspace_id),
                      'YYYY-MM');
  -- an owner without a plan in the month of the booking takes their own places freely: there is no allowance to use up
  if (v_member.is_owner or v_member.co_owner = 'active')
     and public.member_pct_in(p_member_id, to_date(v_period || '-01', 'YYYY-MM-DD'), coalesce(v_member.subscription_pct, 100)) = 0 then
    return;
  end if;
  select q.period_start, q.period_end, q.included_units, q.extended_units, q.used_units
    into v_period_start, v_period_end, v_included, v_ext, v_used
    from public.member_month_units(p_member_id, v_period) q;

  if v_used > v_included + v_ext + public.member_credit_uses_in_period(p_member_id, v_period_start, v_period_end) then
    -- pay-as-you-go members may go over; the overage bills at the band rate
    if coalesce(v_member.overage_policy, 'blocked') = 'payg' then
      return;
    end if;
    -- the client pins the substring 'half-day quota' of this message
    raise exception 'half-day quota exceeded — request additional half-days' using errcode = 'DKK02';
  end if;
end;
$function$;
revoke execute on function public.assert_member_quota(uuid, timestamp with time zone) from public, anon;

-- ── 4. the plans nobody chose ───────────────────────────────────────────────────────────────────────────────────────
-- The active people of the business whose plan nobody chose, with what it costs them a month. 100 is the share a person
-- was given when nobody said one; any other share was typed, configured or agreed. Somebody is left out as soon as a
-- choice is on record, on either side of a business and its twin: a change of share, made or asked for; a price agreed
-- with them; "pay as you go", which only means something on top of a plan; the share the business configured; or having
-- joined by themselves where the share is shown first. Whoever was invoiced the plan is left out too.
create or replace function public.unchosen_plan_people(p_workspace_id uuid)
returns table(member_id uuid, share integer, monthly_minor bigint)
language sql stable security definer set search_path = public as $fn$
  select m.id, m.subscription_pct,
         coalesce((select b.fee_cents from public.fee_bands b
                    where b.workspace_id = m.workspace_id and b.from_pct < m.subscription_pct
                      and m.subscription_pct <= b.to_pct
                    limit 1), 0)::bigint
    from public.members m
    join public.workspaces w on w.id = m.workspace_id
    -- the same person here and on the other side of the pair, from where a member is copied with their share
    cross join lateral (
      select array_agg(o.id) as ids
        from public.members o join public.workspaces ow on ow.id = o.workspace_id
       where o.id = m.id or (m.user_id is not null and o.user_id = m.user_id and ow.pair_id = w.pair_id)) person
   where m.workspace_id = p_workspace_id and m.status = 'active' and not m.is_kiosk
     and m.subscription_pct = 100 and m.overage_policy <> 'payg'
     and not (m.origin <> 'founder' and not m.is_owner and m.co_owner <> 'active'
              and (coalesce(w.billing_rules -> 'new_member_defaults' ->> 'subscription_pct', '') = '100'
                   or (m.origin = 'invited' and public.new_member_share(w.id) = 100)))
     and not exists (select 1 from public.member_term_changes c
                      where c.member_id = any(person.ids) and c.kind = 'share')
     and not exists (select 1 from public.events e
                      where e.type = 'subscription_change' and e.subject_member_id = any(person.ids)
                        and e.status not in ('rejected', 'expired', 'withdrawn'))
     and not exists (select 1 from public.price_negotiations n
                      where n.member_id = any(person.ids) and n.status <> 'rejected')
     and not exists (select 1 from public.invoices i
                      where i.member_id = m.id and i.voided_at is null
                        and (i.kind = 'subscription' or i.lines @> '[{"kind": "subscription"}]'::jsonb))
     and not exists (select 1 from public.sample_data_records s
                      where s.table_name = 'members' and s.record_id = m.id);
$fn$;
revoke execute on function public.unchosen_plan_people(uuid) from public, anon, authenticated;

-- The list of unchosen_plan_people as the app shows it, with a revision that names exactly this list and these amounts.
create or replace function public.unchosen_plans_json(p_workspace_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'people', coalesce(jsonb_agg(jsonb_build_object('member_id', p.member_id, 'share', p.share,
                                                    'monthly_minor', p.monthly_minor) order by p.member_id), '[]'::jsonb),
    'monthly_minor', coalesce(sum(p.monthly_minor), 0),
    'revision', md5(coalesce(string_agg(concat_ws(':', p.member_id, p.share, p.monthly_minor), ',' order by p.member_id), '')))
    from public.unchosen_plan_people(p_workspace_id) p;
$fn$;
revoke execute on function public.unchosen_plans_json(uuid) from public, anon, authenticated;

-- The people whose plan nobody chose, for whoever may change a member's share.
create or replace function public.unchosen_plans_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.mcp_require_native();
  if not public.has_permission(p_workspace_id, 'manageMembers') then
    raise exception 'not allowed to change subscriptions' using errcode = 'DKN01';
  end if;
  return public.unchosen_plans_json(p_workspace_id);
end
$fn$;
revoke execute on function public.unchosen_plans_v1(uuid) from public, anon;
grant execute on function public.unchosen_plans_v1(uuid) to authenticated;

-- Takes away the plans of the list the person saw: [p_revision] names it and [p_members] are its people. It is refused
-- when the list is another one by now. Each plan ends as any change of a share does: from the first month not invoiced,
-- on record, and as a request where the business has a rule for it. Sent again after it was done, it changes nothing.
create or replace function public.unchosen_plans_clear_v1(p_workspace_id uuid, p_revision text, p_members uuid[])
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_member uuid;
  v_changed int := 0;
  v_waiting int := 0;
begin
  perform public.mcp_require_native();
  if not public.has_permission(p_workspace_id, 'manageMembers') then
    raise exception 'not allowed to change subscriptions' using errcode = 'DKN01';
  end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  if public.unchosen_plans_json(p_workspace_id) ->> 'revision' is distinct from p_revision then
    -- done before: each of these people has no plan, or the end of it is on its way
    if cardinality(p_members) > 0 and not exists (
         select 1 from unnest(p_members) x(id)
          where not exists (
            select 1 from public.members m
             where m.id = x.id and m.workspace_id = p_workspace_id
               and (m.subscription_pct = 0
                    or exists (select 1 from public.member_term_changes c
                                where c.member_id = m.id and c.kind = 'share' and c.to_pct = 0 and c.state = 'scheduled')
                    or exists (select 1 from public.events e
                                where e.subject_member_id = m.id and e.type = 'subscription_change'
                                  and e.status = 'pending' and e.payload ->> 'after' = '0')))) then
      return jsonb_build_object('changed', 0, 'waiting', 0, 'replayed', true);
    end if;
    raise exception 'the plans nobody chose changed since they were read' using errcode = 'DK409';
  end if;
  for v_member in select p.member_id from public.unchosen_plan_people(p_workspace_id) p order by p.member_id loop
    if (public.request_subscription_change(v_member, 0) ->> 'pending')::boolean then
      v_waiting := v_waiting + 1;
    else
      v_changed := v_changed + 1;
    end if;
  end loop;
  return jsonb_build_object('changed', v_changed, 'waiting', v_waiting, 'replayed', false);
end
$fn$;
revoke execute on function public.unchosen_plans_clear_v1(uuid, text, uuid[]) from public, anon;
grant execute on function public.unchosen_plans_clear_v1(uuid, text, uuid[]) to authenticated;

select public.set_deskilo_schema_version(1307);
