-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (a member's own reservation awaiting validation is decided by a validator, never by that member; a reservation
-- someone else made for a member still takes the member's consent)
--
-- #4881 (the owner's rule of 10 December 2026) -- nobody approves their own request unless a rule of the business says
-- so explicitly (an owner's ownerMaySelfValidate). A reservation's subject decided it whoever had made it, so a member
-- whose own booking waited for validation could accept it themself; the subject's say now covers only what someone else
-- did to them, as it already did for payments, service charges and usage deletions.

-- restates 0101: 6 of 240 lines change
-- (from the live definition, carrying every anchored patch since: the subject decides only what another did)
CREATE OR REPLACE FUNCTION public.respond_to_event(p_event_id uuid, p_accept boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  v_event public.events;
  v_caller public.members;
  v_policy record;
  v_subject_decides boolean;
  v_in_pool boolean;
  v_pool_size int;
  v_required int;
  v_accepts int;
  v_subject_ok boolean;
  v_owner_ok boolean;
begin
  select e.* into v_event from public.events e where e.id = p_event_id for update;
  -- #4216 -- a booking request the caller may not see is an unknown event.
  if v_event.id is not null
     and not public.booking_event_visible(v_event.workspace_id, v_event.reservation_id) then
    v_event := null;
  end if;
  if v_event.id is null then raise exception 'unknown event' using errcode = 'DKN01', detail = '{"reason": "event"}'; end if;
  if v_event.status <> 'pending' then raise exception 'already decided' using errcode = 'DKD01'; end if;

  select m.* into v_caller from public.members m
    where m.workspace_id = v_event.workspace_id and m.user_id = auth.uid()
      and m.status = 'active';
  if v_caller.id is null then raise exception 'not a member' using errcode = 'DKN01', detail = '{"reason": "member"}'; end if;
  -- #4146 -- a decision needs the right to read the event; the owner always
  -- decides. A request to join is read as its reviewer, never by being its
  -- member (#4143).
  if not v_caller.is_owner
     and public.event_readable_by(v_caller.id, v_event.workspace_id, v_event.type,
           case when v_event.type = 'member_join' then null else v_event.actor_member_id end,
           case when v_event.type = 'member_join' then null else v_event.subject_member_id end) is not true then
    raise exception 'you are not an eligible validator for this event' using errcode = 'DKN01';
  end if;
  if exists (select 1 from public.event_decisions d
              where d.event_id = p_event_id and d.member_id = v_caller.id) then
    raise exception 'you already decided this event' using errcode = 'DKD01';
  end if;

  select * into v_policy from public.effective_validation_policy(v_event.workspace_id, v_event.type);
  if v_policy is null then
    select null::uuid as id, v_event.workspace_id as workspace_id,
           null::text as event_type, 1 as required_count,
           true as admins_may_validate, '{}'::uuid[] as eligible_admin_ids,
           false as owner_required, 'admins'::text as validator_scope,
           false as owner_may_self_validate, false as sequential
      into v_policy;
  end if;

  -- #4881 -- the subject's say decides only what someone else did to them: never their own request
  v_subject_decides := v_event.type in ('reservation','payment','service_charge','usage_record_delete')
    and v_event.actor_member_id <> v_event.subject_member_id;

  select count(*) into v_pool_size from public.members m
    where m.workspace_id = v_event.workspace_id and m.status = 'active'
      and m.id not in (v_event.actor_member_id, v_event.subject_member_id)
      and (m.is_owner
           or (coalesce(v_policy.validator_scope, 'admins') = 'members')
           or (coalesce(v_policy.validator_scope, 'admins') = 'listed'
               and m.id = any(v_policy.eligible_admin_ids))
           or (coalesce(v_policy.validator_scope, 'admins') = 'admins'
               and m.is_admin and v_policy.admins_may_validate
               and (cardinality(v_policy.eligible_admin_ids) = 0
                    or m.id = any(v_policy.eligible_admin_ids))));

  v_in_pool := (v_caller.is_owner
                or (coalesce(v_policy.validator_scope, 'admins') = 'members')
                or (coalesce(v_policy.validator_scope, 'admins') = 'listed'
                    and v_caller.id = any(v_policy.eligible_admin_ids))
                or (coalesce(v_policy.validator_scope, 'admins') = 'admins'
                    and v_caller.is_admin and v_policy.admins_may_validate
                    and (cardinality(v_policy.eligible_admin_ids) = 0
                         or v_caller.id = any(v_policy.eligible_admin_ids))))
    and (v_caller.id <> v_event.subject_member_id
         or (not v_subject_decides and v_pool_size = 0))
    and (v_caller.id <> v_event.actor_member_id or (v_caller.is_owner and coalesce(v_policy.owner_may_self_validate, false)));
  if v_pool_size = 0
     and (v_caller.id <> v_event.actor_member_id or (v_caller.is_owner and coalesce(v_policy.owner_may_self_validate, false)))
     and (v_caller.is_owner
         or coalesce(v_policy.validator_scope, 'admins') = 'members'
         or (coalesce(v_policy.validator_scope, 'admins') = 'listed'
             and v_caller.id = any(v_policy.eligible_admin_ids))
         or (v_caller.is_admin and v_policy.admins_may_validate)) then
    v_pool_size := 1;
  end if;

  if v_subject_decides and v_caller.id = v_event.subject_member_id then
    null;
  elsif v_in_pool then
    null;
  else
    raise exception 'you are not an eligible validator for this event' using errcode = 'DKN01';
  end if;

  insert into public.event_decisions (event_id, member_id, decision)
  values (p_event_id, v_caller.id, case when p_accept then 'accept' else 'reject' end);

  if not p_accept then
    update public.events set status = 'rejected', decided_at = now()
      where id = p_event_id;
    if v_event.reservation_id is not null then
      update public.reservations set status = 'cancelled'
        where id = v_event.reservation_id and status in ('reserved','checked_in');
    end if;
    if v_event.type = 'member_join' then
      update public.members set status = 'exited'
        where id = v_event.subject_member_id and status = 'pending';
      -- #1119/0204 — and exits with it when refused.
      update public.members p set status = 'exited'
        from public.members d
        join public.workspaces wd on wd.id = d.workspace_id
        join public.workspaces wp on wp.pair_id = wd.pair_id
                                 and wp.environment = 'prod' and wp.id <> wd.id
       where d.id = v_event.subject_member_id
         and wd.environment = 'dev' and wd.pair_id is not null
         and p.workspace_id = wp.id and p.user_id = d.user_id
         and p.status = 'pending'
         and not exists (select 1 from public.events e
                          where e.subject_member_id = p.id
                            and e.type = 'member_join' and e.status = 'pending');
    end if;
    if v_event.type = 'invoice_payment' then
      -- #816 — ONE release, shared with the expiry sweep.
      perform public.release_invoice_payment(v_event.id);
    end if;
    return;
  end if;

  select count(*) into v_accepts from public.event_decisions
    where event_id = p_event_id and decision = 'accept';
  if coalesce(v_policy.sequential, false) then
    update public.events set payload = payload
      || jsonb_build_object('validation_stage', v_accepts + 1)
     where id = p_event_id;
  end if;
  -- #840 — the configured number holds.
  v_required := greatest(1, v_policy.required_count);
  v_subject_ok := not v_subject_decides or exists (
    select 1 from public.event_decisions d
    where d.event_id = p_event_id and d.decision = 'accept'
      and d.member_id = v_event.subject_member_id);
  v_owner_ok := not v_policy.owner_required or exists (
    select 1 from public.event_decisions d
    join public.members m on m.id = d.member_id
    where d.event_id = p_event_id and d.decision = 'accept' and m.is_owner);

  if v_accepts >= v_required and v_subject_ok and v_owner_ok then
    update public.events set status = 'confirmed', decided_at = now()
      where id = p_event_id;

    if v_event.type in ('payment','expense') then
      insert into public.ledger_entries
        (workspace_id, member_id, kind, category, amount_cents, description,
         period, event_id, occurred_on)
      values (
        v_event.workspace_id, v_event.subject_member_id, 'credit',
        case when v_event.type = 'payment' then 'payment' else 'expense' end,
        (v_event.payload->>'amount_cents')::int,
        coalesce(v_event.payload->>'note', ''),
        coalesce(v_event.payload->>'period', to_char(now(), 'YYYY-MM')),
        v_event.id,
        (v_event.payload->>'paid_on')::date
      );
    elsif v_event.type = 'service_charge' then
      insert into public.ledger_entries
        (workspace_id, member_id, kind, category, amount_cents, description,
         period, event_id, vat_percent)
      values (
        v_event.workspace_id, v_event.subject_member_id, 'charge', 'service',
        (v_event.payload->>'amount_cents')::int,
        (v_event.payload->>'name') || ' x' || (v_event.payload->>'quantity'),
        coalesce(v_event.payload->>'period', to_char(now(), 'YYYY-MM')),
        v_event.id,
        (v_event.payload->>'vat_percent')::numeric
      );
    elsif v_event.type = 'quota' then
      insert into public.quota_extensions
        (workspace_id, member_id, period, half_days, event_id)
      values (
        v_event.workspace_id, v_event.subject_member_id,
        v_event.payload->>'period',
        (v_event.payload->>'half_days')::int,
        v_event.id
      );
    elsif v_event.type = 'role_change' then
      update public.members
        set is_admin = (v_event.payload->>'make_admin')::boolean
        where id = v_event.subject_member_id;
    elsif v_event.type = 'member_join' then
      update public.members set status = 'active'
        where id = v_event.subject_member_id and status = 'pending';
      -- #1119/0204 — the invitation's prod twin follows the decision.
      update public.members p set status = 'active'
        from public.members d
        join public.workspaces wd on wd.id = d.workspace_id
        join public.workspaces wp on wp.pair_id = wd.pair_id
                                 and wp.environment = 'prod' and wp.id <> wd.id
       where d.id = v_event.subject_member_id
         and wd.environment = 'dev' and wd.pair_id is not null
         and p.workspace_id = wp.id and p.user_id = d.user_id
         and p.status = 'pending'
         and not exists (select 1 from public.events e
                          where e.subject_member_id = p.id
                            and e.type = 'member_join' and e.status = 'pending');
    elsif v_event.type = 'invoice_payment' then
      update public.invoice_matches set status = 'confirmed'
        where event_id = v_event.id;
      if coalesce(v_event.payload->>'additional', 'false') = 'true' then
        update public.invoice_matches m
          set paid_cents = m.paid_cents + jr.amount_cents,
              resolution = jr.resolution,
              note = case when jr.note = '' then m.note else jr.note end,
              payment_ledger_id = jr.payment_ledger_id,
              credit_ledger_id =
                coalesce(jr.credit_ledger_id, m.credit_ledger_id),
              matched_at = now(),
              by_name = jr.by_name
          from public.invoice_match_payments jr
          where jr.event_id = v_event.id
            and m.invoice_id = jr.invoice_id;
      end if;
    elsif v_event.type = 'reservation_delete' then
      update public.reservations set status = 'cancelled'
        where id = (v_event.payload->>'reservation_id')::uuid
          and status in ('reserved','checked_in','completed');
    elsif v_event.type = 'invoice_writeoff' then
      update public.invoice_matches
        set writeoff_at = now(), writeoff_event_id = v_event.id
        where invoice_id = (v_event.payload->>'invoice_id')::uuid
          and resolution = 'under_accepted' and writeoff_at is null;
    end if;
  end if;
end;
$fn$;
revoke execute on function public.respond_to_event(uuid, boolean) from public, anon;
grant execute on function public.respond_to_event(uuid, boolean) to authenticated;

select public.set_deskilo_schema_version(1149);
