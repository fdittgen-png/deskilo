-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no signature an app calls changes. An app of the last release reads the same fields; it does not say that the person a
--  request waits for is not active, and shows the withdrawal of a payment as soon as the server offers it.)
--
-- A request about a person with an account waits for that person.
--
--   * request_decided_alone: where the person a request is about has the say on it, the owner who asked decides it alone
--     only when that person has no login. With one, whatever their status, the request waits for them or is taken back.
--   * request_waits_json names that person, and says so (away) while they are not active.
--   * Every such request has a way out for whoever asked: a payment is taken back with withdraw_event_v1, like a service
--     charge and the removal of a usage record; cancelling a booking takes back the request that waits for it.

-- ── 1. who decides alone ────────────────────────────────────────────────────────────────────────────────────────────
-- Whether [p_member_id], the owner who asked for [p_event], is the only one who can decide it under a rule that asks for
-- one person. The say of a person with a login is never replaced, also while they cannot give it.
-- restates 1301
create or replace function public.request_decided_alone(p_event public.events, p_member_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select not public.mcp_is_delegated()
     and p_event.actor_member_id = p_member_id
     and exists (select 1 from public.members m
                  where m.id = p_member_id and m.workspace_id = p_event.workspace_id and m.status = 'active' and m.is_owner)
     and coalesce((select vp.required_count from public.effective_validation_policy(p_event.workspace_id, p_event.type) vp), 1) <= 1
     and not exists (select 1 from public.request_deciders(p_event))
     and not (public.request_subject_decides(p_event)
              and exists (select 1 from public.members m where m.id = p_event.subject_member_id and m.user_id is not null));
$fn$;
revoke execute on function public.request_decided_alone(public.events, uuid) from public, anon, authenticated;

-- ── 2. for whom it waits ────────────────────────────────────────────────────────────────────────────────────────────
-- The people [p_members] as {who, more}: at most five names, and how many more there are (a person without a name counts
-- among those). Whether somebody can answer now is the caller's to ask: a request may wait for a person who is paused.
-- restates 1301
create or replace function public.decision_people_json(p_members uuid[])
returns jsonb language sql stable security definer set search_path = public as $fn$
  with held as (
    select h.name, row_number() over (order by h.name = '', h.name, h.id) as n
      from (select m.id, public.account_display_name(m.user_id) as name
              from public.members m
             where m.user_id is not null and m.id = any(p_members)) h)
  select jsonb_build_object(
    'who', coalesce(jsonb_agg(held.name order by held.n) filter (where held.n <= 5 and held.name <> ''), '[]'::jsonb),
    'more', count(*) filter (where held.n > 5 or held.name = ''))
    from held;
$fn$;
revoke execute on function public.decision_people_json(uuid[]) from public, anon, authenticated;

-- What the member [p_me] reads of the waiting request [p_event]: for whom it waits (who and more, the names only with
-- [p_names]), whether whoever asked decides it alone, how many yes the rule asks for (required) and how many people could
-- give one (able), whether it is short of them, and whether the reader can take it back. The person it is about counts
-- among them also while they are not active: the request waits for them, and away says why nothing happens. Away is only
-- there when it is true, and only for a reader who may see the members.
-- restates 1301
create or replace function public.request_waits_json(p_event public.events, p_me uuid, p_names boolean)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_required int := 1;
  v_owner_required boolean := false;
  v_self boolean := false;
  v_by_subject boolean := public.request_subject_decides(p_event);
  v_alone boolean := public.request_decided_alone(p_event, p_event.actor_member_id);
  v_away boolean;
  v_able uuid[];
  v_waits uuid[];
  v_short boolean;
begin
  select greatest(1, vp.required_count), vp.owner_required,
         vp.owner_may_self_validate and exists (select 1 from public.members m
           where m.id = p_event.actor_member_id and m.status = 'active' and m.is_owner and m.user_id is not null)
    into v_required, v_owner_required, v_self
    from public.effective_validation_policy(p_event.workspace_id, p_event.type) vp;
  v_required := coalesce(v_required, 1);
  v_owner_required := coalesce(v_owner_required, false);
  v_waits := array(select d.member_id from public.request_deciders(p_event) d);
  -- the person it is about has the say and a login, but is not active: the request waits for them all the same
  v_away := v_by_subject
    and exists (select 1 from public.members m
                 where m.id = p_event.subject_member_id and m.user_id is not null and m.status <> 'active')
    and not exists (select 1 from public.event_decisions d
                     where d.event_id = p_event.id and d.member_id = p_event.subject_member_id);
  if v_away then
    v_waits := v_waits || p_event.subject_member_id;
  end if;
  -- the owner's own yes counts where the rule lets the owner decide their own, or where nobody else can
  if v_alone or coalesce(v_self, false) then
    v_waits := v_waits || p_event.actor_member_id;
  end if;
  v_able := array(select unnest(v_waits) union
                  select d.member_id from public.event_decisions d
                   where d.event_id = p_event.id and d.decision = 'accept' and d.member_id is not null);
  v_short := not v_alone and (cardinality(v_able) < v_required
    or (v_owner_required and not exists (
          select 1 from public.members m where m.id = any(v_able) and m.is_owner))
    or (v_by_subject and not p_event.subject_member_id = any(v_able)));
  -- whose yes is still missing: of one yes, that of the person it is about when theirs is the one that counts; never the
  -- reader's own request waiting for the reader
  v_waits := array(select w from unnest(v_waits) w
                    where (w <> p_me or p_me <> p_event.actor_member_id)
                      and (not v_by_subject or v_required > 1 or v_owner_required or v_alone or w = p_event.subject_member_id)
                      and not exists (select 1 from public.event_decisions d
                                       where d.event_id = p_event.id and d.member_id = w));
  return jsonb_build_object('event_id', p_event.id, 'alone', v_alone, 'required', v_required,
      'able', cardinality(v_able), 'short', v_short,
      'can_withdraw', p_event.actor_member_id = p_me and public.request_withdrawable(p_event.type, p_event.payload))
    || case when v_away and p_names then '{"away": true}'::jsonb else '{}'::jsonb end
    || case when p_names then public.decision_people_json(v_waits)
            else jsonb_build_object('who', '[]'::jsonb, 'more', cardinality(v_waits)) end;
end;
$fn$;
revoke execute on function public.request_waits_json(public.events, uuid, boolean) from public, anon, authenticated;

-- ── 3. taking a request back ────────────────────────────────────────────────────────────────────────────────────────
-- Whether a request of the kind [p_type] is taken back with withdraw_event_v1. The kinds left out have their own way:
-- a booking is cancelled, a room given back, a recurring expense ended, a planned pause or change of a share cancelled; a
-- claimed expense and a payment matched to an invoice are undone on their document; a request to join is the person's
-- admission, decided there. A payment is also taken back with withdraw_payment_declaration, to the same end.
-- restates 1301
create or replace function public.request_withdrawable(p_type text, p_payload jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select p_type in ('commitment_variance', 'expense_repartition', 'invoice_issue', 'invoice_void', 'invoice_writeoff',
                    'lease_change', 'matrix_change', 'payment', 'payment_terms_change', 'price_negotiation', 'quota', 'refund',
                    'reservation_delete', 'role_change', 'service_charge', 'session_late_check_in', 'session_substitute',
                    'usage_correction', 'usage_record_delete')
      or (p_type in ('member_status_change', 'subscription_change') and not p_payload ? 'change_id');
$fn$;
revoke execute on function public.request_withdrawable(text, jsonb) from public, anon, authenticated;

-- Cancels a booking: its holder's own, or anybody's with the right to manage reservations. A cancelled booking leaves
-- nothing to decide: the request that waits for it is taken back with it. The request is locked before the booking, in the
-- order a decision locks them, so the two never wait for each other.
-- restates 0082
CREATE OR REPLACE FUNCTION public.cancel_reservation(p_reservation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_res public.reservations;
  v_own boolean;
  v_actor public.members;
begin
  -- the decision locks the request before the booking; so does this
  perform 1 from public.events e
    where e.reservation_id = p_reservation_id and e.status = 'pending' and e.type in ('reservation', 'space_reservation')
    order by e.id for update;
  select r.* into v_res from public.reservations r
    where r.id = p_reservation_id for update;
  if v_res.id is null or not public.reservation_place_visible(
       v_res.workspace_id, v_res.member_id, v_res.seat_id, v_res.desk_id, v_res.office_id, v_res.level_id, v_res.removed_place_hidden) then
    raise exception 'not your reservation' using errcode = 'DKK29';
  end if;

  select exists (
    select 1 from public.members m
    where m.id = v_res.member_id and m.user_id = auth.uid()
  ) into v_own;

  if not v_own and not public.has_permission(v_res.workspace_id, 'manageReservations') then
    raise exception 'not your reservation' using errcode = 'DKK29';
  end if;

  if v_res.status not in ('reserved','checked_in') then
    raise exception 'not cancellable' using errcode = 'DKK30';
  end if;
  update public.reservations set status = 'cancelled' where id = p_reservation_id;
  -- nothing is left to decide
  update public.events e
     set status = 'withdrawn', decided_at = now(), payload = e.payload || jsonb_build_object('withdrawn_by', coalesce(
           (select m.id from public.members m
             where m.workspace_id = v_res.workspace_id and m.user_id = auth.uid() and m.status = 'active'), v_res.member_id))
   where e.reservation_id = p_reservation_id and e.status = 'pending' and e.type in ('reservation', 'space_reservation');

  -- Overrule (#424): the log trigger just stamped the event with the
  -- displaced member as actor; attribute it to the admin who acted so
  -- the push fanout (below) and the feed tell the truth.
  if not v_own then
    select m.* into v_actor from public.members m
      where m.workspace_id = v_res.workspace_id
        and m.user_id = auth.uid() and m.status = 'active';
    if v_actor.id is not null then
      update public.events
        set actor_member_id = v_actor.id
        where reservation_id = p_reservation_id
          and type = 'reservation' and action = 'cancelled';
    end if;
  end if;
end;
$function$;
revoke execute on function public.cancel_reservation(uuid) from public, anon;
grant execute on function public.cancel_reservation(uuid) to authenticated;

select public.set_deskilo_schema_version(1304);
