-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one new trigger function and its trigger; join_workspace restated with the same signature; no column, no stored
--  value changes. An app of the last release picks a managed identity's country from the postal list, so its saves are
--  not refused, and a person it lets claim a managed profile joins even when that profile holds an unknown country.)
--
-- A managed identity's country goes through the country rule.
--
--   * Saving: every door that writes a managed identity (creating or updating a managed profile, a guest pass, a
--     session client, the sample data) stores a country only when the postal list holds it, checked by
--     country_known(..., 'postal') in a trigger, so no door can skip it. An unknown code is refused with DKX08
--     {"field": "country_code", "reason": "country_unknown"}, the code every other door gives for it. An empty country
--     is still allowed: an address may name none.
--   * Claiming: join_workspace copies the identity's country into a profile that has none. A stored code no list
--     holds (kept from before the rule) is dropped there: the profile's country stays empty and the join succeeds.
--     A lower-case code the list holds is stored upper-case, as before.

-- ── saving a managed identity ──────────────────────────────────────────────────────────────────────────────────────
-- Refuses a managed identity whose country the postal list does not hold (DKX08, reason country_unknown). Definer so
-- that a direct write reads the list too; a write that keeps the stored country as it was is not checked, so an
-- identity saved before the rule still saves its other fields.
create or replace function public.managed_identity_country_known()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_code text := btrim(coalesce(new.identity ->> 'country_code', ''));
  v_stored text;
begin
  if v_code = '' then
    return new;
  end if;
  -- update_managed_identity saves by insert ... on conflict, so an insert compares with the row it would replace
  v_stored := case when tg_op = 'UPDATE' then old.identity ->> 'country_code'
                   else (select mi.identity ->> 'country_code' from public.managed_identities mi
                          where mi.member_id = new.member_id) end;
  if new.identity ->> 'country_code' is not distinct from v_stored then
    return new;
  end if;
  -- the identity clean-up trims but keeps the case, so a code typed `fr` is the list's FR
  if not public.country_known(upper(v_code), 'postal') then
    perform public.refuse('DKX08', jsonb_build_object('field', 'country_code', 'reason', 'country_unknown'),
      '1264: country_code is not a value of its reference');
  end if;
  return new;
end;
$fn$;
revoke execute on function public.managed_identity_country_known() from public, anon, authenticated;

drop trigger if exists managed_identity_country_known on public.managed_identities;
create trigger managed_identity_country_known before insert or update of identity on public.managed_identities
  for each row execute function public.managed_identity_country_known();

-- ── claiming a managed profile ─────────────────────────────────────────────────────────────────────────────────────
-- Joins the business an invitation or invite code names; with an invitation bound to a managed profile, claims it and
-- copies its identity into the empty fields of the person's profile. The change: a country the postal list does not
-- hold is not copied. Its refusals keep their words and gain the codes every migration's refusals now carry: not signed
-- in is DKN01, and a code that names nothing, a profile already claimed or a person already a member is DKH01 (this
-- invitation cannot be used), the code the invitations of billing customers give for the same refusal.
-- restates 0200: 11 of 153 lines change
create or replace function public.join_workspace(p_invite_code text)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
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
  v_defaults jsonb;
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
    select coalesce(billing_rules->'new_member_defaults', '{}'::jsonb)
      into v_defaults from public.workspaces where id = ws_id;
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
            coalesce((v_defaults->>'subscription_pct')::int, 100),
            coalesce(v_defaults->>'overage_policy', 'blocked'))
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
          insert into public.members
            (workspace_id, user_id, is_admin, status, origin)
          values (v_prod, auth.uid(), v_admin, 'pending', 'invited');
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
-- unchanged: the person joining calls it, nobody signed out does
revoke execute on function public.join_workspace(text) from public, anon;

select public.set_deskilo_schema_version(1264);
