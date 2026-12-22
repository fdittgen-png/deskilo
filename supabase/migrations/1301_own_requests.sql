-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no signature an app calls changes. respond_to_event answers, refuses and applies as before; the owner who is the only
--  person able to decide a request of their own is no longer refused. An app of the last release shows no button for it
--  and keeps saying that the request waits.)
--
-- Whoever works alone finishes every request, and whoever waits reads for whom.
--
--   * request_deciders lists the people who can answer one request now, other than whoever asked: those the rule in force
--     for its type names, who may read it, with a login, active. It says of each person what respond_to_event says when
--     they answer; where the rule leaves the decision to the owner, only owners are listed. Nobody of another business is one: the linked other side decides its own requests, never this one's.
--   * request_decided_alone says whether the owner who asked is the only one who can decide it. A rule for two people or
--     more is never fulfilled by one; it is said to be short instead. An assistant never decides its person's own request.
--   * respond_to_event asks it under the lock it takes on the request, so a right given before that moment counts and one
--     given after it comes after the decision. A decision taken alone is recorded with record_sole_decision, once.
--   * withdraw_event_v1 takes a request back: by whoever asked, while nobody decided it, for the kinds that have no
--     command of their own for it (request_withdrawable).
--   * decision_waits_v1 is what the lists of requests read: for each waiting request the caller may read, for whom it
--     waits, whether its rule is short and what the caller can do; and who else decides the bills.

-- ── 1. the people a decision waits for ──────────────────────────────────────────────────────────────────────────────
-- The people [p_members] as {who, more}: at most five names, and how many more there are (a person without a name counts
-- among those).
create or replace function public.decision_people_json(p_members uuid[])
returns jsonb language sql stable security definer set search_path = public as $fn$
  with held as (
    select h.name, row_number() over (order by h.name = '', h.name, h.id) as n
      from (select m.id, public.account_display_name(m.user_id) as name
              from public.members m
             where m.status = 'active' and m.user_id is not null and m.id = any(p_members)) h)
  select jsonb_build_object(
    'who', coalesce(jsonb_agg(held.name order by held.n) filter (where held.n <= 5 and held.name <> ''), '[]'::jsonb),
    'more', count(*) filter (where held.n > 5 or held.name = ''))
    from held;
$fn$;
revoke execute on function public.decision_people_json(uuid[]) from public, anon, authenticated;

-- restates 1295
-- For whom a decision that asks for a right waits, as {who, more}. The names are the ones every member reads in the
-- directory.
create or replace function public.decision_waits_for(p_workspace_id uuid, p_permission text, p_except uuid,
  p_also text default null)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select public.decision_people_json(array(
    select h.member_id from public.decision_holders(p_workspace_id, p_permission, p_except, p_also) h));
$fn$;
revoke execute on function public.decision_waits_for(uuid, text, uuid, text) from public, anon, authenticated;

-- ── 2. who can answer a request ─────────────────────────────────────────────────────────────────────────────────────
-- Whether the person the request [p_event] is about has the say on it, as respond_to_event reads it: something somebody
-- else did to them. A payment for somebody without a login is the rule's to decide.
create or replace function public.request_subject_decides(p_event public.events)
returns boolean language sql stable security definer set search_path = public as $fn$
  select p_event.type in ('reservation', 'payment', 'service_charge', 'usage_record_delete')
     and p_event.actor_member_id <> p_event.subject_member_id
     and not (p_event.type = 'payment' and exists (
       select 1 from public.members m where m.id = p_event.subject_member_id and m.user_id is null));
$fn$;
revoke execute on function public.request_subject_decides(public.events) from public, anon, authenticated;

-- The people other than whoever asked who can answer the request [p_event] now.
create or replace function public.request_deciders(p_event public.events)
returns table(member_id uuid) language sql stable security definer set search_path = public as $fn$
  with rule as (
    select coalesce(vp.validator_scope, 'admins') as scope, coalesce(vp.admins_may_validate, true) as admins,
           coalesce(vp.eligible_admin_ids, '{}'::uuid[]) as listed,
           -- a rule for one person that asks for the owner's yes is the owner's to decide: no other yes completes it
           coalesce(vp.owner_required, false) and coalesce(vp.required_count, 1) <= 1 as owner_only
      from (values (1)) one(n)
      left join public.effective_validation_policy(p_event.workspace_id, p_event.type) vp on true),
  -- whoever the rule names, with or without a login: respond_to_event counts them so
  named as (
    select m.id, m.user_id, m.is_owner
      from public.members m cross join rule r
     where m.workspace_id = p_event.workspace_id and m.status = 'active' and m.id <> p_event.actor_member_id
       and (m.is_owner
            or r.scope = 'members'
            or (r.scope = 'listed' and m.id = any(r.listed))
            or (r.scope = 'admins' and m.is_admin and r.admins and (cardinality(r.listed) = 0 or m.id = any(r.listed))))),
  said as (select public.request_subject_decides(p_event) as by_subject)
  -- a decision needs the right to read the request; the owner always decides
  select n.id
    from named n cross join said s cross join rule r
   where n.user_id is not null and (n.is_owner or not r.owner_only)
     and (n.is_owner or public.event_readable_by(n.id, p_event.workspace_id, p_event.type,
            case when p_event.type = 'member_join' then null else p_event.actor_member_id end,
            case when p_event.type = 'member_join' then null else p_event.subject_member_id end))
     -- the person it is about answers for the rule only when it names nobody else
     and (n.id <> p_event.subject_member_id
          or (not s.by_subject and not exists (select 1 from named o where o.id <> p_event.subject_member_id)))
  union
  select m.id
    from public.members m cross join said s
   where s.by_subject and m.id = p_event.subject_member_id and m.workspace_id = p_event.workspace_id
     and m.status = 'active' and m.user_id is not null;
$fn$;
revoke execute on function public.request_deciders(public.events) from public, anon, authenticated;

-- Whether [p_member_id], the owner who asked for [p_event], is the only one who can decide it under a rule that asks for
-- one person.
create or replace function public.request_decided_alone(p_event public.events, p_member_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select not public.mcp_is_delegated()
     and p_event.actor_member_id = p_member_id
     and exists (select 1 from public.members m
                  where m.id = p_member_id and m.workspace_id = p_event.workspace_id and m.status = 'active' and m.is_owner)
     and coalesce((select vp.required_count from public.effective_validation_policy(p_event.workspace_id, p_event.type) vp), 1) <= 1
     and not exists (select 1 from public.request_deciders(p_event));
$fn$;
revoke execute on function public.request_decided_alone(public.events, uuid) from public, anon, authenticated;

-- ── 3. the record of a decision taken alone ─────────────────────────────────────────────────────────────────────────
-- Records that [p_member_id] decided their own as the only one who can: [p_what] was done, for how much, on which
-- purchase document or, with [p_event_id], on which request. Of a request it says the kind, and the amount only when
-- everybody who reads such records may read that kind of request. The caller writes it once, in the transaction of the
-- decision; a repeated request answers before it.
drop function if exists public.record_sole_decision(uuid, uuid, text, bigint, text, uuid);
create function public.record_sole_decision(p_workspace_id uuid, p_member_id uuid, p_what text,
  p_amount_minor bigint, p_currency text, p_purchase_id uuid, p_event_id uuid default null)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  perform public.record_applied_event(p_workspace_id, 'sole_decision', p_member_id, p_member_id,
    case when p_event_id is null then
      (select jsonb_build_object('what', p_what, 'amount_cents', p_amount_minor, 'currency', p_currency,
                                 'purchase_id', p_purchase_id, 'reference', d.original_reference)
         from public.purchase_documents d where d.id = p_purchase_id and d.workspace_id = p_workspace_id)
    else
      (select jsonb_build_object('what', p_what, 'event_id', e.id, 'event_type', e.type)
              || case when p_amount_minor is not null
                       and public.event_type_view_permissions('sole_decision') <@ public.event_type_view_permissions(e.type)
                      then jsonb_build_object('amount_cents', p_amount_minor, 'currency', coalesce(p_currency, w.currency_code))
                      else '{}'::jsonb end
         from public.events e join public.workspaces w on w.id = e.workspace_id
        where e.id = p_event_id and e.workspace_id = p_workspace_id)
    end);
end;
$fn$;
revoke execute on function public.record_sole_decision(uuid, uuid, text, bigint, text, uuid, uuid) from public, anon, authenticated;

-- ── 4. the decision itself ──────────────────────────────────────────────────────────────────────────────────────────
-- [p_def] with the one place [p_pattern] finds replaced by [p_new]; null when it is not found exactly once. The pattern
-- reads any space between the words, because an installed function can be laid out differently.
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- The owner who asked and is the only one who can decide does so, recorded. Read after the lock on the request, in a
-- statement of its own: whoever got the right before that counts.
do $patch$
declare
  v_def text := pg_get_functiondef('public.respond_to_event(uuid, boolean)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, 'v_owner_ok\s+boolean\s*;', $n$v_owner_ok boolean;
  v_sole boolean;$n$);
  v_def := pg_temp.place_replace(v_def, 'if\s+v_subject_decides\s+and\s+v_caller\.id\s*=\s*v_event\.subject_member_id\s+then\s+null\s*;\s*elsif\s+v_in_pool\s+then\s+null\s*;', $n$-- the owner's own request, when nobody else can decide it
  v_sole := public.request_decided_alone(v_event, v_caller.id);
  if v_subject_decides and v_caller.id = v_event.subject_member_id then
    null;
  elsif v_in_pool or v_sole then
    null;$n$);
  v_def := pg_temp.place_replace(v_def, $p$insert\s+into\s+public\.event_decisions\s*\(\s*event_id\s*,\s*member_id\s*,\s*decision\s*\)\s*values\s*\(\s*p_event_id\s*,\s*v_caller\.id\s*,\s*case\s+when\s+p_accept\s+then\s+'accept'\s+else\s+'reject'\s+end\s*\)\s*;$p$, $n$insert into public.event_decisions (event_id, member_id, decision)
  values (p_event_id, v_caller.id, case when p_accept then 'accept' else 'reject' end);
  if v_sole then
    perform public.record_sole_decision(v_event.workspace_id, v_caller.id,
      case when p_accept then 'request_accepted' else 'request_declined' end,
      (v_event.payload ->> 'amount_cents')::bigint, null, null, v_event.id);
  end if;$n$);
  -- nobody can say yes for a person without a login; alone, the owner's yes stands
  v_def := pg_temp.place_replace(v_def, 'v_subject_ok\s*:=\s*not\s+v_subject_decides\s+or\s+exists', 'v_subject_ok := not v_subject_decides or v_sole or exists');
  if v_def is null then raise exception 'respond_to_event: a place to change is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;
revoke execute on function public.respond_to_event(uuid, boolean) from public, anon;
grant execute on function public.respond_to_event(uuid, boolean) to authenticated;

-- ── 5. taking a request back ────────────────────────────────────────────────────────────────────────────────────────
-- Whether a request of the kind [p_type] is taken back with withdraw_event_v1. The kinds left out have their own way:
-- a booking is cancelled, a room given back, a payment declaration withdrawn, a recurring expense ended, a planned pause or
-- change of a share cancelled; a claimed expense and a recorded payment are undone on their document; a request to join is
-- the person's admission, decided there.
create or replace function public.request_withdrawable(p_type text, p_payload jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select p_type in ('commitment_variance', 'expense_repartition', 'invoice_issue', 'invoice_void', 'invoice_writeoff',
                    'lease_change', 'matrix_change', 'payment_terms_change', 'price_negotiation', 'quota', 'refund',
                    'reservation_delete', 'role_change', 'service_charge', 'session_late_check_in', 'session_substitute',
                    'usage_correction', 'usage_record_delete')
      or (p_type in ('member_status_change', 'subscription_change') and not p_payload ? 'change_id');
$fn$;
revoke execute on function public.request_withdrawable(text, jsonb) from public, anon, authenticated;

-- A price deal and a shared expense that wait for the request end with it, as when it is refused; every other kind keeps
-- nothing aside while it waits.
do $patch$
declare
  v_def text := pg_get_functiondef('public.apply_negotiation_on_decision()'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, $p$elsif\s+new\.status\s+in\s*\(\s*'rejected'\s*,\s*'expired'\s*\)\s*then$p$, $n$elsif new.status in ('rejected', 'expired', 'withdrawn') then$n$);
  if v_def is null then raise exception 'apply_negotiation_on_decision: the place to change is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
  v_def := pg_get_functiondef('public.apply_expense_repartition_decision()'::regprocedure);
  v_def := pg_temp.place_replace(v_def, $p$elsif\s+new\.status\s+in\s*\(\s*'rejected'\s*,\s*'expired'\s*\)\s*then$p$, $n$elsif new.status in ('rejected', 'expired', 'withdrawn') then$n$);
  v_def := pg_temp.place_replace(v_def, 'set\s+status\s*=\s*new\.status', $n$set status = case new.status when 'withdrawn' then 'rejected' else new.status end$n$);
  if v_def is null then raise exception 'apply_expense_repartition_decision: a place to change is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;
revoke execute on function public.apply_negotiation_on_decision() from public, anon, authenticated;
revoke execute on function public.apply_expense_repartition_decision() from public, anon, authenticated;

-- the withdrawal answers a retry with its first outcome, so its request ids are kept like the other commands'
alter table public.command_request drop constraint command_request_command_check,
  add constraint command_request_command_check
    check (command in ('sell_credit', 'buy_package', 'submit_expense', 'distribute_expense', 'billing_customer_create',
                       'space_rental_book', 'service_charge', 'move_reservation', 'withdraw_event'));

-- Takes back the request [p_event_id] of the caller while nobody decided it. The same request answers its first answer,
-- and a request taken back already answers the same.
create or replace function public.withdraw_event_v1(p_workspace_id uuid, p_request_id uuid, p_event_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_event public.events;
  v_done jsonb;
begin
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or public.mcp_is_delegated() then
    perform public.refuse('DKN01', '{"reason": "member"}'::jsonb, 'not allowed to withdraw a request');
  end if;
  -- the right first, without a lock: whose request it is and its kind never change
  select e.* into v_event from public.events e where e.workspace_id = p_workspace_id and e.id = p_event_id;
  if v_event.id is null or v_event.actor_member_id is distinct from v_me then
    perform public.refuse('DKN01', '{"reason": "event"}'::jsonb, 'a request is withdrawn by whoever asked');
  end if;
  if public.event_type_waits_for_decision(v_event.type) is not true
     or not public.request_withdrawable(v_event.type, v_event.payload) then
    perform public.refuse('DKN01', '{"reason": "kind"}'::jsonb, 'this kind of request is not withdrawn here');
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'withdraw_event', md5(concat_ws('|', v_me, p_event_id)));
  if v_done is not null then return v_done; end if;
  -- then the lock the decision takes: whichever comes second meets what the first one did
  select e.* into v_event from public.events e where e.id = p_event_id for update;
  if v_event.status not in ('pending', 'withdrawn') then
    perform public.refuse('DKD01', jsonb_build_object('status', v_event.status), 'already decided');
  end if;
  if v_event.status = 'pending' then
    update public.events
       set status = 'withdrawn', decided_at = now(), payload = payload || jsonb_build_object('withdrawn_by', v_me)
     where id = p_event_id;
  end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('event_id', p_event_id, 'status', 'withdrawn', 'replayed', false));
end;
$fn$;
revoke execute on function public.withdraw_event_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.withdraw_event_v1(uuid, uuid, uuid) to authenticated;

-- ── 6. what waits, and for whom ─────────────────────────────────────────────────────────────────────────────────────
-- What the member [p_me] reads of the waiting request [p_event]: for whom it waits (who and more, the names only with
-- [p_names]), whether whoever asked decides it alone, how many yes the rule asks for (required) and how many people could
-- give one (able), whether it is short of them, and whether the reader can take it back.
create or replace function public.request_waits_json(p_event public.events, p_me uuid, p_names boolean)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_required int := 1;
  v_owner_required boolean := false;
  v_self boolean := false;
  v_by_subject boolean := public.request_subject_decides(p_event);
  v_alone boolean := public.request_decided_alone(p_event, p_event.actor_member_id);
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
    || case when p_names then public.decision_people_json(v_waits)
            else jsonb_build_object('who', '[]'::jsonb, 'more', cardinality(v_waits)) end;
end;
$fn$;
revoke execute on function public.request_waits_json(public.events, uuid, boolean) from public, anon, authenticated;

-- What waits in the business, for whom: requests, the newest two hundred the caller may read, each as request_waits_json
-- gives it; bills, who else decides a bill, for somebody who decides them (null for everybody else). The names are given
-- to whoever may see the members, a number to anybody else. No amount is read here.
create or replace function public.decision_waits_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_names boolean;
  v_requests jsonb;
  v_bills jsonb;
begin
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or public.mcp_is_delegated() then
    perform public.refuse('DKN01', '{"reason": "member"}'::jsonb, 'not a member');
  end if;
  v_names := public.has_permission(p_workspace_id, 'viewDirectory') or public.has_permission(p_workspace_id, 'manageMembers');
  select coalesce(jsonb_agg(public.request_waits_json(w.e, v_me, v_names) order by (w.e).created_at desc, (w.e).id desc), '[]'::jsonb)
    into v_requests
    from (select e from public.events e
           where e.workspace_id = p_workspace_id and e.status = 'pending'
             and public.event_type_waits_for_decision(e.type) is true
             and public.event_readable(e.workspace_id, e.type, e.actor_member_id, e.subject_member_id)
             and public.booking_event_visible(e.workspace_id, e.reservation_id)
           order by e.created_at desc, e.id desc limit 200) w;
  if public.feature_effective(p_workspace_id, 'purchases') and public.has_permission(p_workspace_id, 'approveExpenses') then
    v_bills := public.decision_waits_for(p_workspace_id, 'approveExpenses', v_me);
    if not v_names then
      v_bills := jsonb_build_object('who', '[]'::jsonb,
        'more', jsonb_array_length(v_bills -> 'who') + (v_bills ->> 'more')::int);
    end if;
  end if;
  return jsonb_build_object('requests', v_requests, 'bills', v_bills);
end;
$fn$;
revoke execute on function public.decision_waits_v1(uuid) from public, anon;
grant execute on function public.decision_waits_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1301);
