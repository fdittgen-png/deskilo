-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- Who waits to be let in is let in by the join decision. Somebody who left and is taken back is let in by the join
-- decision. What a new member gets (share, rights, roles, terms) is written when the person is let in; a return that is
-- declined, taken back or left without an answer leaves the person as they were.

-- The place of a patch, asked for exactly once: null says that it is not there, or there more than once.
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;

-- a former customer of a group may wait to be let in, their record as it was
alter table public.members drop constraint members_group_only_on_customer,
  add constraint members_group_only_on_customer
    check (customer_group_id is null or status in ('customer', 'active', 'paused', 'exited', 'pending'));

-- ── the steps of a return ──
-- Somebody who left waits to be let in again: the row is as it was, only its status says that they wait.
create or replace function public.member_return_asked(p_member uuid) returns void
language plpgsql security definer set search_path to 'public' as $function$
begin
  -- a request from before the person left is over: one return, one decision
  update public.events e set status = 'withdrawn', decided_at = public.business_now(e.workspace_id)
    from public.members m
   where m.id = p_member and m.status = 'exited' and e.workspace_id = m.workspace_id
     and e.subject_member_id = m.id and e.type = 'member_join' and e.status = 'pending';
  -- the guard lets this row, and only this row, out of 'exited'
  perform set_config('deskilo.member_return', p_member::text, true);
  update public.members set status = 'pending' where id = p_member and status = 'exited';
  perform set_config('deskilo.member_return', '', true);
end;
$function$;
revoke execute on function public.member_return_asked(uuid) from public, anon, authenticated;

-- What a new member has, for somebody who waits: the business's share and terms, no right and no role of before.
create or replace function public.member_return_terms(p_member uuid, p_as_admin boolean) returns void
language plpgsql security definer set search_path to 'public' as $function$
declare
  v_ws uuid;
  v_share int;
begin
  select m.workspace_id into v_ws from public.members m where m.id = p_member and m.status = 'pending' for update;
  if v_ws is null then return; end if;
  v_share := public.new_member_share(v_ws);
  -- in one statement: the business's terms for a new member, and every other right and term back to the column's default
  execute format('update public.members set subscription_pct = $2, overage_policy = $3%s where id = $1',
    (select coalesce(string_agg(format(', %I = default', c), ''), '')
       from jsonb_array_elements_text(public.house_member_return_columns()->'reset') c
      where c not in ('status', 'subscription_pct', 'overage_policy')))
    using p_member, v_share, public.new_member_overage(v_ws, v_share);
  delete from public.workspace_role_members where member_id = p_member;
  if p_as_admin then
    update public.members set is_admin = true where id = p_member;
  end if;
end;
$function$;
revoke execute on function public.member_return_terms(uuid, boolean) from public, anon, authenticated;

-- Somebody who left is a new member who waits, with their new terms at once: for a way back that asks nobody, and for a
-- claimed profile, whose row becomes the claiming person's.
-- restates 1308
create or replace function public.member_return_as_new(p_member uuid) returns void
language plpgsql security definer set search_path to 'public' as $function$
begin
  if not exists (select 1 from public.members m where m.id = p_member and m.status = 'exited') then return; end if;
  perform public.member_return_asked(p_member);
  perform public.member_return_terms(p_member, false);
end;
$function$;
revoke execute on function public.member_return_as_new(uuid) from public, anon, authenticated;

-- Somebody who left is taken back by p_actor: at once where the business confirms no joining, else by the join decision.
-- The caller's own yes goes the way every yes goes; where the rules do not take it, the request waits.
create or replace function public.member_taken_back(p_member uuid, p_actor uuid) returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
declare
  v_ws uuid;
  v_event uuid;
begin
  select m.workspace_id into v_ws from public.members m where m.id = p_member and m.status = 'exited' for update;
  if v_ws is null then raise exception 'unknown member' using errcode = 'DKN04'; end if;
  if not public.validation_requires(v_ws, 'member_join', 0) then
    perform public.member_return_as_new(p_member);
    update public.members set status = 'active' where id = p_member;
    return jsonb_build_object('pending', false);
  end if;
  perform public.member_return_asked(p_member);
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (v_ws, 'member_join', 'submitted', p_actor, p_member,
    jsonb_build_object('as_admin', false, 'claimed', false, 'returning', true), 'pending') returning id into v_event;
  -- an assistant asks; a yes through it is a request of its own
  if not public.mcp_is_delegated() then
    begin
      perform public.respond_to_event(v_event, true);
    exception when sqlstate 'DKN01' then
      -- this yes is not the caller's to give: somebody else decides
      null;
    end;
  end if;
  if exists (select 1 from public.members m where m.id = p_member and m.status = 'pending') then
    return jsonb_build_object('pending', true, 'event_id', v_event);
  end if;
  return jsonb_build_object('pending', false);
end;
$function$;
revoke execute on function public.member_taken_back(uuid, uuid) from public, anon, authenticated;

-- ── a change of status, asked and confirmed ──
-- restates 0181
CREATE OR REPLACE FUNCTION public.request_member_status_change(p_member_id uuid, p_status text, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_m public.members;
  v_actor public.members;
  v_id uuid;
  v_payload jsonb;
  v_answer jsonb;
begin
  -- the words released apps and the assistant know, with the codes schedule_member_pause gives them
  select m.workspace_id into v_ws from public.members m where m.id = p_member_id;
  if v_ws is null then raise exception 'unknown member' using errcode = 'DKN04'; end if;
  if p_status not in ('active', 'paused', 'exited') then raise exception 'unknown status' using errcode = 'DKN02'; end if;
  v_actor := public.my_active_member(v_ws);
  if not public.has_permission(v_ws, 'manageMembers') then raise exception 'not allowed to change memberships' using errcode = 'DKN01'; end if;
  -- the lock schedule_member_pause takes too: whoever asks at the same moment reads what the first one left
  perform pg_advisory_xact_lock(hashtext(v_ws::text));
  select * into v_m from public.members where id = p_member_id for update;
  if v_m.id is null then raise exception 'unknown member' using errcode = 'DKN04'; end if;
  -- before the state is looked at: a retry after the change was made gets its answer, not a refusal
  if p_request_id is not null then
    v_answer := public.command_request_begin(v_ws, p_request_id, 'request_member_status_change',
      md5(jsonb_build_array(p_member_id, p_status)::text));
    if v_answer is not null then return v_answer; end if;
  end if;
  if v_m.status = 'pending' then
    raise exception 'whoever waits to be let in is let in by the join decision' using errcode = 'DKM02';
  end if;
  if v_m.is_owner then raise exception 'an owner hands the workspace over first' using errcode = 'DKN01'; end if;
  -- a member who left comes back as a new member, never paused
  if v_m.status = 'exited' and p_status = 'paused' then
    raise exception 'a member who left comes back as a new member' using errcode = 'DKM01';
  end if;
  -- a pause from a later day (its event names the change) is another change than the one of today
  select e.id into v_id from public.events e
   where e.workspace_id = v_ws and e.type = 'member_status_change' and e.subject_member_id = p_member_id
     and e.status = 'pending' and e.payload ->> 'after' = p_status and not e.payload ? 'change_id'
   order by e.created_at, e.id limit 1;
  v_payload := jsonb_build_object('member_id', p_member_id, 'before', v_m.status, 'after', p_status);
  if v_id is not null then
    v_answer := jsonb_build_object('pending', true, 'event_id', v_id);
  elsif v_m.status = 'exited' and p_status = 'active'
        and (public.validation_requires(v_ws, 'member_join', 0) or not public.validation_requires(v_ws, 'member_status_change', 0)) then
    -- where joining is confirmed, the join decision alone; where only a change of status is, the return waits as one below
    v_answer := public.member_taken_back(p_member_id, v_actor.id);
    if not public.validation_requires(v_ws, 'member_join', 0) then
      perform public.record_applied_event(v_ws, 'member_status_change', v_actor.id, p_member_id, v_payload);
    end if;
  elsif public.validation_requires(v_ws, 'member_status_change', 0) then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_ws, 'member_status_change', 'submitted', v_actor.id, p_member_id, v_payload, 'pending') returning id into v_id;
    v_answer := jsonb_build_object('pending', true, 'event_id', v_id);
  else
    update public.members set status = p_status where id = p_member_id;
    perform public.record_applied_event(v_ws, 'member_status_change', v_actor.id, p_member_id, v_payload);
    -- which months stay due and the first a pause frees
    v_answer := jsonb_build_object('pending', false)
      || case when p_status = 'paused'
              then public.member_pause_money(p_member_id, public.workspace_today(v_ws), null)
              else '{}'::jsonb end;
  end if;
  if p_request_id is not null then
    perform public.command_request_end(v_ws, p_request_id, v_answer);
  end if;
  return v_answer;
end;
$function$;

-- restates 1504
CREATE OR REPLACE FUNCTION public.apply_validated_decision_0181()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_inv uuid; v_perms text[]; v_term jsonb; v_status text;
begin
  -- a return nobody decided, or whose request was taken back, ends as a declined one: the person has left, as before
  if new.type = 'member_join' and old.status = 'pending' and new.status in ('expired', 'withdrawn')
     and new.payload ->> 'returning' = 'true' then
    update public.members set status = 'exited' where id = new.subject_member_id and status = 'pending';
  end if;
  if new.status = old.status or new.status <> 'confirmed' then return new; end if;
  case new.type
    when 'member_join' then
      -- before the person is let in: a new member's terms, written only now
      if new.payload ->> 'returning' = 'true' then
        perform public.member_return_terms(new.subject_member_id, coalesce((new.payload ->> 'as_admin')::boolean, false));
      end if;
    when 'invoice_issue' then
      perform set_config('deskilo.invoice_approved', '1', true);
      v_inv := public.create_invoice(new.workspace_id, (new.payload->>'member_id')::uuid, new.payload->>'period', null,
        coalesce((new.payload->>'detailed')::boolean, false), coalesce(new.payload->>'kind', 'full'),
        coalesce((new.payload->>'allow_zero')::boolean, false), new.payload->>'buyer_reference', new.payload->>'purchase_order');
      perform set_config('deskilo.invoice_approved', '', true);
      update public.events set payload = payload || jsonb_build_object('invoice_id', v_inv) where id = new.id;
    when 'invoice_void' then perform public.void_invoice((new.payload->>'invoice_id')::uuid, new.payload->'goods');
    when 'refund' then
      -- the check locks the credit note, so the sum before and the sum after differ by this payout alone
      perform public.credit_note_refund_check((new.payload->>'invoice_id')::uuid, (new.payload->>'part_cents')::integer,
        (new.payload->>'day')::date, new.payload->>'way');
      v_term := to_jsonb(coalesce((select sum(r.amount_cents) from public.credit_note_refunds r
                                    where r.invoice_id = (new.payload->>'invoice_id')::uuid), 0));
      perform public.credit_note_refund_pay((new.payload->>'invoice_id')::uuid, coalesce(new.payload->>'note', ''),
        (new.payload->>'part_cents')::integer, (new.payload->>'day')::date, new.payload->>'way');
      if exists (select 1 from public.credit_note_refunds m
                  where m.invoice_id = (new.payload->>'invoice_id')::uuid
                    having sum(m.amount_cents) - v_term::text::bigint > (new.payload->>'amount_cents')::bigint) then
        raise exception 'more is to be paid back now than was approved' using errcode = 'DK409';
      end if;
    when 'member_status_change' then
      -- #3858: a scheduled change is the store's to apply
      if not (new.payload ? 'change_id') then
        select m.status into v_status from public.members m where m.id = (new.payload->>'member_id')::uuid for update;
        -- also when the request to join was declined since: this answer was asked about somebody who waited
        if v_status = 'pending' or new.payload->>'before' = 'pending' then
          raise exception 'whoever waits to be let in is let in by the join decision' using errcode = 'DKM02';
        end if;
        if v_status = 'exited' and new.payload->>'after' = 'active' then
          -- asked by whoever asked for the change; whoever confirms it here gives their own yes to the return
          perform public.member_taken_back((new.payload->>'member_id')::uuid, new.actor_member_id);
        else
          update public.members set status = new.payload->>'after' where id = (new.payload->>'member_id')::uuid;
        end if;
      end if;
    when 'subscription_change' then
      if not (new.payload ? 'change_id') then
        v_term := public.member_share_at_once((new.payload->>'member_id')::uuid,
          (new.payload->>'after')::int, new.actor_member_id, new.id);
        update public.events set payload = payload || jsonb_build_object('effective_on', v_term -> 'effective_on')
         where id = new.id;
      end if;
    when 'matrix_change' then
      perform public.role_rights_decided(new);
    else null;
  end case;
  return new;
end $function$;

revoke execute on function public.request_member_status_change(uuid, text, uuid) from public, anon;
revoke execute on function public.apply_validated_decision_0181() from public, anon, authenticated;

-- ── a pause from a later day, and the ways back a person takes by themselves ──
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.schedule_member_pause(uuid, date, date, uuid)'::regprocedure),
    $p$  -- as for an immediate status change \(0181\): an owner is not paused$p$,
    $n$  if exists (select 1 from public.members m where m.id = p_member_id and m.status = 'pending') then
    raise exception 'whoever waits to be let in is let in by the join decision' using errcode = 'DKM02';
  end if;
  -- as for an immediate status change (0181): an owner is not paused$n$);
  if v_def is null then raise exception 'place not found once: schedule_member_pause' using errcode = 'DKN02'; end if;
  execute v_def;

  v_def := pg_temp.place_replace(pg_temp.place_replace(
    pg_get_functiondef('public.request_house_membership(uuid)'::regprocedure),
    $p$perform public\.member_return_as_new\(v_id\);$p$, $n$perform public.member_return_asked(v_id);$n$),
    $p$('member_join', 'submitted', v_id, v_id,\s*jsonb_build_object\('as_admin', false, 'claimed', false,)$p$,
    $n$\1 'returning', v_member.id is not null,$n$);
  if v_def is null then raise exception 'place not found once: request_house_membership' using errcode = 'DKN02'; end if;
  execute v_def;

  -- the invitation's administrator flag of somebody who comes back is the request's until they are let in
  v_def := pg_temp.place_replace(pg_temp.place_replace(
    pg_get_functiondef('public.join_workspace(text)'::regprocedure),
    $p$perform public\.member_return_as_new\(v_returning\);\s*update public\.members set is_admin = v_admin where id = v_returning;(.*?)is_admin = public\.members\.is_admin or excluded\.is_admin$p$,
    $n$perform public.member_return_asked(v_returning);\1is_admin = public.members.is_admin or (v_returning is null and excluded.is_admin)$n$),
    $p$'claimed', v_bound is not null,$p$, $n$'claimed', v_bound is not null, 'returning', v_returning is not null,$n$);
  if v_def is null then raise exception 'place not found once: join_workspace' using errcode = 'DKN02'; end if;
  execute v_def;

  -- the pair follows a membership that runs: a row that waits or has left hands nothing on
  v_def := pg_temp.place_replace(pg_temp.place_replace(
    pg_get_functiondef('public.members_mirror_to_twin()'::regprocedure),
    $p$  if not exists \(select 1 from public\.members where workspace_id = v_twin\.id and user_id = new\.user_id\) then$p$,
    $n$  if not exists (select 1 from public.members where workspace_id = v_twin.id and user_id = new.user_id) then
    if tg_op = 'UPDATE' and new.status not in ('active', 'paused') then return new; end if;$n$),
    $p$if v_ws\.environment = 'prod' then$p$, $n$if v_ws.environment = 'prod' and new.status in ('active', 'paused') then$n$);
  if v_def is null then raise exception 'place not found once: members_mirror_to_twin' using errcode = 'DKN02'; end if;
  execute v_def;

  -- a former customer who waits keeps their group until they are let in
  v_def := pg_temp.place_replace(pg_get_functiondef('public.members_customer_group_rules()'::regprocedure),
    $p$not \(new\.status in \('active', 'paused', 'exited'\)$p$,
    $n$not ((new.status in ('active', 'paused', 'exited') or (old.status = 'exited' and new.status = 'pending'))$n$);
  if v_def is null then raise exception 'place not found once: members_customer_group_rules' using errcode = 'DKN02'; end if;
  execute v_def;
end
$patch$;

-- an assistant reads why somebody who left or who waits is not changed
-- restates 1400
CREATE OR REPLACE FUNCTION public.mcp_outcome_of(p_sqlstate text, p_message text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_sqlstate = '22023' and p_message ilike '%not in this workspace%'
      then public.mcp_outcome('not_found', null, 'not_found')
    -- #3704 DKS02: an assistant's setup choice that is no choice
    when p_sqlstate in ('22023', '22P02', '22007', '22008', 'DKS02')
      then public.mcp_outcome('validation_error', null, 'invalid_arguments')
    -- #4647
    when p_sqlstate in ('DKP03', 'DKP04', 'DKP05', 'DKP06', 'DKP07', 'DKP08')
      then public.mcp_outcome('validation_error', null, case p_sqlstate
        when 'DKP03' then 'iban_shape' when 'DKP04' then 'iban_check_digits' when 'DKP05' then 'bic_shape'
        when 'DKP06' then 'qr_iban_range' when 'DKP07' then 'bank_code_shape' else 'paypal_space' end)
    else public.mcp_outcome('conflict',
           jsonb_build_object('reason', case when p_sqlstate = 'P0001' or p_sqlstate like 'DKK%'
      or p_sqlstate in ('DKI01', 'DKI03', 'DKI04', 'DKI05', 'DKI06', 'DKI07', 'DKI11', 'DKB02', 'DK409', 'DKD01', 'DKN01', 'DKG01', 'DKM01', 'DKM02') then left(p_message, 200) end), 'refused')
  end;
$function$;
revoke execute on function public.mcp_outcome_of(text, text) from public, anon;

select public.set_deskilo_schema_version(1599);
