-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- A job of the night tries again what only met another run, and a job that takes so many records in a run gets past those
-- that are stuck.
--
-- A change of a member's terms that meets another run stays planned, and the later changes of the same member wait with it.
-- In the run of one business it ends that run before anything is invoiced; the next run makes the change first. What was
-- refused for such a reason before stays refused: its day has passed, and whoever manages the members plans it again.
--
-- A message or a notice that could not be sent goes behind those that wait. Its row says when it was tried; how often it was
-- sent counts what was sent, as before. A row that cannot be written at all cannot say so and keeps its place: only a rule
-- of the table that its own content breaks does that, and it stands in the record of the job until somebody repairs it.
-- The notices of a business at rest wait until it goes on: nothing of it can be written, so the job passes it by.
-- A message to another server may arrive after a newer one, as after every repetition: identity_status_apply,
-- membership_fact_apply and membership_snapshot_apply let the higher revision or the later state stand.
--
-- An app of the last release calls the same functions with the same arguments and gets the same answers.

-- Whoever reads a notice may read when it was tried: the grant is on the table.
-- audience: all row readers

-- ── 1. the changes of a member's terms ──────────────────────────────────────────────────────────────────────────────
-- restates 0766: 2 of 85 lines change
create or replace function public.apply_member_term_change(p_change_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_c public.member_term_changes;
  v_m public.members;
  v_last public.member_term_changes;
  v_today date;
  v_refusal text;
begin
  select * into v_c from public.member_term_changes where id = p_change_id;
  if v_c.id is null then return 'unknown'; end if;
  perform pg_advisory_xact_lock(hashtext(v_c.workspace_id::text));
  select * into v_c from public.member_term_changes where id = p_change_id for update;
  v_today := public.workspace_today(v_c.workspace_id);
  if v_c.state <> 'scheduled' or v_c.due_on > v_today then
    return v_c.state;
  end if;
  select * into v_m from public.members where id = v_c.member_id for update;
  select * into v_last from public.member_term_changes
   where member_id = v_c.member_id and kind = 'status' and state = 'applied'
   order by due_on desc, seq desc limit 1;
  -- the rules of an immediate change hold on the change's day, and a change
  -- applies only to a member in the state it starts from
  v_refusal := case
    when v_m.status in ('exited', 'tombstone') then 'the membership has ended'
    when v_c.kind = 'status' and v_m.is_owner then 'an owner hands the workspace over first'
    when v_c.kind = 'status' and v_c.to_status = 'paused' and v_m.status <> 'active' then 'the member is not active'
    when v_c.kind = 'status' and v_c.to_status = 'active' and v_m.status <> 'paused' then 'the member is not paused'
    when v_c.kind = 'status' and v_c.to_status = 'active'
         and (v_last.group_id is distinct from v_c.group_id or v_last.to_status <> 'paused')
      then 'the member was paused again since'
  end;
  if v_refusal is null then
    -- recorded first: what the member's row triggers (the credit rebalance)
    -- reads the terms with this change in force
    update public.member_term_changes
       set state = 'applied', applied_on = v_today,
           from_pct = case when kind = 'share' then coalesce(v_m.subscription_pct, 100) end,
           from_status = case when kind = 'status' then v_m.status end
     where id = p_change_id;
    begin
      perform set_config('deskilo.term_change_applying', 'on', true);
      if v_c.kind = 'share' then
        update public.members set subscription_pct = v_c.to_pct where id = v_c.member_id;
      else
        update public.members set status = v_c.to_status where id = v_c.member_id;
      end if;
      perform set_config('deskilo.term_change_applying', '', true);
    exception when others then
      perform set_config('deskilo.term_change_applying', '', true);
      -- another run in the way, or a server that ends the run, says nothing about the change: it stays as it was
      if public.billing_run_collided(sqlstate) or public.maintenance_run_ends(sqlstate) then raise; end if;
      v_refusal := left(sqlerrm, 300);
    end;
  end if;
  if v_refusal is not null then
    update public.member_term_changes
       set state = 'refused', reason = v_refusal, applied_on = null
     where id = p_change_id;
    if v_c.kind = 'status' and v_c.to_status = 'paused' and v_c.group_id is not null then
      update public.member_term_changes
         set state = 'cancelled', reason = 'its pause was refused'
       where group_id = v_c.group_id and id <> p_change_id and state in ('pending', 'scheduled');
    end if;
    return 'refused';
  end if;
  -- an approved change's event already stands
  if v_c.event_id is null then
    perform public.record_applied_event(v_c.workspace_id,
      case when v_c.kind = 'share' then 'subscription_change' else 'member_status_change' end,
      -- whoever scheduled it; the member, when that person is gone
      coalesce(v_c.requested_by, v_c.member_id), v_c.member_id,
      jsonb_build_object('member_id', v_c.member_id, 'change_id', v_c.id,
        'before', case when v_c.kind = 'share' then to_jsonb(coalesce(v_m.subscription_pct, 100))
                       else to_jsonb(v_m.status) end,
        'after', case when v_c.kind = 'share' then to_jsonb(v_c.to_pct) else to_jsonb(v_c.to_status) end,
        'effective_on', v_c.due_on));
  end if;
  return 'applied';
end;
$function$;
revoke execute on function public.apply_member_term_change(uuid) from public, anon, authenticated;

-- restates 0766
create or replace function public.apply_due_member_term_changes(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_c record;
  -- the members of whom a change met another run
  v_waits uuid[] := '{}';
  v_state text;
  v_reason text;
  v_n integer := 0;
begin
  for v_c in
    select c.id, c.member_id from public.member_term_changes c
     where c.state = 'scheduled' and c.due_on <= public.workspace_today(c.workspace_id)
       and ((p_workspace_id is null and not public.business_at_rest(c.workspace_id)) or c.workspace_id = p_workspace_id)
     order by c.workspace_id, c.due_on, c.released_at, c.seq
  loop
    -- the later changes of a member wait with the earlier one: a resume tried before its pause would be refused for good
    continue when v_c.member_id = any (v_waits);
    begin
      v_state := public.apply_member_term_change(v_c.id);
    exception when others then
      v_reason := left(sqlerrm, 300);
      perform set_config('deskilo.term_change_applying', '', true);
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      if public.billing_run_collided(sqlstate) then
        -- whoever asks for one business goes on to its invoices: they wait too, or they would be made with the terms of before
        if p_workspace_id is not null then raise; end if;
        raise log 'the change of terms % met another run and is left to the next (%)', v_c.id, sqlstate;
        v_waits := v_waits || v_c.member_id;
        continue;
      end if;
      update public.member_term_changes set state = 'refused', reason = v_reason
       where id = v_c.id and state = 'scheduled';
      v_state := 'refused';
    end;
    if v_state in ('applied', 'refused') then v_n := v_n + 1; end if;
  end loop;
  return v_n;
end;
$function$;
revoke execute on function public.apply_due_member_term_changes(uuid) from public, anon, authenticated;
comment on function public.apply_due_member_term_changes(uuid) is
  'Makes the changes of terms that are due, each on its own, and answers how many were applied or refused. One that met another run stays planned, with the later ones of its member; asked for one business, it raises instead, so that nothing is invoiced before.';

-- ── 2. the messages to linked installations ─────────────────────────────────────────────────────────────────────────
-- The order in which the messages that wait have their turn. The older indexes stay: the answers and the end of the
-- validity are looked for by the state, a renewed fact by its person.
create index identity_status_outbox_waiting on public.identity_status_outbox ((coalesce(last_attempt_at, issued_at)), issued_at)
  where state = 'pending';
create index membership_fact_outbox_turn on public.membership_fact_outbox ((coalesce(last_attempt_at, asserted_at)), asserted_at)
  where state = 'pending';
create index membership_snapshot_outbox_waiting on public.membership_snapshot_outbox ((coalesce(last_attempt_at, asserted_at)), asserted_at, page)
  where state = 'pending';

-- restates 1493: 8 of 125 lines change
create or replace function public.identity_status_drain()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.identity_status_outbox;
  v_target public.enrolled_installations;
  v_code int;
  v_content text;
  v_timed_out boolean;
  v_found int;
  v_outcome text;
  v_first text;
  v_wait interval := public.federation_answer_wait();
  v_headers jsonb;
  v_sent int := 0;
  v_settled int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  -- 1. the answers to earlier attempts
  if to_regclass('net._http_response') is not null then
    for v_row in select * from public.identity_status_outbox
                  where state = 'sent' order by issued_at for update skip locked loop
      begin
        execute 'select status_code, content, timed_out from net._http_response where id = $1'
          into v_code, v_content, v_timed_out using v_row.net_request_id;
        get diagnostics v_found = row_count;
        begin
          v_outcome := v_content::jsonb->>'outcome';
          v_first := v_content::jsonb->>'first_outcome';
        exception when others then
          v_outcome := null;
          v_first := null;
        end;
        if v_found = 0 then
          -- No answer yet; pg_net answers or times out well within a minute.
          if v_row.last_attempt_at < now() - v_wait then
            update public.identity_status_outbox set state = 'pending', outcome = 'no_answer'
             where event_id = v_row.event_id;
          end if;
          continue;
        end if;
        if v_code between 200 and 299 and v_outcome = 'duplicate'
           and public.federation_outcome_refused(v_first) then
          -- A retry of an event the receiver refused the first time: it
          -- stays refused, for the first reason, never delivered.
          update public.identity_status_outbox
             set state = 'refused', outcome = v_first
           where event_id = v_row.event_id;
        elsif v_code between 200 and 299 then
          update public.identity_status_outbox
             set state = 'delivered', delivered_at = now(), outcome = coalesce(v_outcome, 'delivered')
           where event_id = v_row.event_id;
        elsif v_code in (400, 409, 421, 422) then
          update public.identity_status_outbox
             set state = 'refused', outcome = coalesce(v_outcome, 'http_' || v_code)
           where event_id = v_row.event_id;
        else
          update public.identity_status_outbox
             set state = 'pending',
                 outcome = coalesce(v_outcome, case when coalesce(v_timed_out, false)
                                                    then 'timeout' else 'http_' || v_code end)
           where event_id = v_row.event_id;
        end if;
        v_settled := v_settled + 1;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
        v_failures := v_failures || public.maintenance_failure('identity_status', v_row.event_id::text, sqlstate);
      end;
    end loop;
  end if;
  -- 2. what lapsed undelivered: every older assertion has lapsed with it
  update public.identity_status_outbox set state = 'expired'
   where state in ('pending', 'sent') and valid_until <= now();
  -- 3. send
  if to_regprocedure('net.http_post(text, jsonb, jsonb, jsonb, integer)') is null then
    perform public.maintenance_run_keep('identity-status-drain', v_started, v_settled, v_failures);
    return jsonb_build_object('settled', v_settled, 'sent', 0, 'transport', 'unavailable');
  end if;
  for v_row in select * from public.identity_status_outbox
                where state = 'pending' order by coalesce(last_attempt_at, issued_at), issued_at limit 200 for update skip locked loop
    begin
      select * into v_target from public.enrolled_installations
       where installation_id = v_row.target_installation_id;
      if not coalesce(v_target.enabled, false) then
        update public.identity_status_outbox set state = 'refused', outcome = 'target_revoked'
         where event_id = v_row.event_id;
        continue;
      end if;
      begin
        v_headers := public.federation_envelope_headers('identity_status',
          v_row.target_installation_id, v_row.event_id, '/federation-inbox', v_row.body);
      exception when sqlstate 'P0002' then
        update public.identity_status_outbox set outcome = 'no_outbound_key', last_attempt_at = now()
         where event_id = v_row.event_id;
        continue;
      end;
      update public.identity_status_outbox
         set state = 'sent', attempts = attempts + 1, last_attempt_at = now(),
             net_request_id = net.http_post(
               url := v_target.origin || '/functions/v1/federation-inbox',
               body := v_row.body,
               headers := v_headers || jsonb_build_object('Content-Type', 'application/json',
                                                          'apikey', v_target.publishable_key),
               timeout_milliseconds := 10000)
       where event_id = v_row.event_id;
      v_sent := v_sent + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('identity_status', v_row.event_id::text, sqlstate);
      -- its next turn comes after those that wait; a row that cannot be written at all keeps its place
      begin
        update public.identity_status_outbox set last_attempt_at = now() where event_id = v_row.event_id;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
      end;
    end;
  end loop;
  perform public.maintenance_run_keep('identity-status-drain', v_started, v_settled + v_sent, v_failures);
  return jsonb_build_object('settled', v_settled, 'sent', v_sent);
end;
$function$;
revoke execute on function public.identity_status_drain() from public, anon, authenticated;

-- restates 1493: 8 of 125 lines change
create or replace function public.membership_fact_drain()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.membership_fact_outbox;
  v_home record;
  v_code int;
  v_content text;
  v_timed_out boolean;
  v_found int;
  v_outcome text;
  v_first text;
  v_wait interval := public.federation_answer_wait();
  v_headers jsonb;
  v_sent int := 0;
  v_settled int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  -- 1. the answers to earlier attempts
  if to_regclass('net._http_response') is not null then
    for v_row in select * from public.membership_fact_outbox
                  where state = 'sent' order by asserted_at for update skip locked loop
      begin
        execute 'select status_code, content, timed_out from net._http_response where id = $1'
          into v_code, v_content, v_timed_out using v_row.net_request_id;
        get diagnostics v_found = row_count;
        begin
          v_outcome := v_content::jsonb->>'outcome';
          v_first := v_content::jsonb->>'first_outcome';
        exception when others then
          v_outcome := null;
          v_first := null;
        end;
        if v_found = 0 then
          if v_row.last_attempt_at < now() - v_wait then
            update public.membership_fact_outbox set state = 'pending', outcome = 'no_answer'
             where event_id = v_row.event_id;
          end if;
          continue;
        end if;
        if v_code between 200 and 299 and v_outcome = 'duplicate'
           and public.federation_outcome_refused(v_first) then
          -- A retry of an event the receiver refused the first time: it
          -- stays refused, for the first reason, never delivered.
          update public.membership_fact_outbox
             set state = 'refused', outcome = v_first
           where event_id = v_row.event_id;
        elsif v_code between 200 and 299 then
          update public.membership_fact_outbox
             set state = 'delivered', delivered_at = now(), outcome = coalesce(v_outcome, 'delivered')
           where event_id = v_row.event_id;
        elsif v_code in (400, 409, 421, 422) then
          update public.membership_fact_outbox
             set state = 'refused', outcome = coalesce(v_outcome, 'http_' || v_code)
           where event_id = v_row.event_id;
        else
          update public.membership_fact_outbox
             set state = 'pending',
                 outcome = coalesce(v_outcome, case when coalesce(v_timed_out, false)
                                                    then 'timeout' else 'http_' || v_code end)
           where event_id = v_row.event_id;
        end if;
        v_settled := v_settled + 1;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
        v_failures := v_failures || public.maintenance_failure('membership_fact', v_row.event_id::text, sqlstate);
      end;
    end loop;
  end if;
  -- 2. what lapsed undelivered, and what can no longer matter
  update public.membership_fact_outbox set state = 'expired'
   where state in ('pending', 'sent') and valid_until <= now();
  delete from public.membership_fact_outbox
   where state in ('delivered', 'refused', 'expired') and valid_until <= now();
  -- 3. send
  if to_regprocedure('net.http_post(text, jsonb, jsonb, jsonb, integer)') is null then
    perform public.maintenance_run_keep('membership-fact-drain', v_started, v_settled, v_failures);
    return jsonb_build_object('settled', v_settled, 'sent', 0, 'transport', 'unavailable');
  end if;
  select * into v_home from public.membership_fact_home();
  for v_row in select * from public.membership_fact_outbox
                where state = 'pending' order by coalesce(last_attempt_at, asserted_at), asserted_at limit public.membership_fact_drain_batch() for update skip locked loop
    begin
      if v_row.target_installation_id is distinct from v_home.home_installation_id then
        update public.membership_fact_outbox set state = 'refused', outcome = 'home_changed'
         where event_id = v_row.event_id;
        continue;
      end if;
      begin
        v_headers := public.federation_envelope_headers('membership_fact',
          v_row.target_installation_id, v_row.event_id, '/federation-inbox', v_row.body);
      exception when sqlstate 'P0002' then
        update public.membership_fact_outbox set outcome = 'no_outbound_key', last_attempt_at = now()
         where event_id = v_row.event_id;
        continue;
      end;
      update public.membership_fact_outbox
         set state = 'sent', attempts = attempts + 1, last_attempt_at = now(),
             net_request_id = net.http_post(
               url := v_home.home_origin || '/functions/v1/federation-inbox',
               body := v_row.body,
               headers := v_headers || jsonb_build_object('Content-Type', 'application/json',
                                                          'apikey', v_home.home_key),
               timeout_milliseconds := 10000)
       where event_id = v_row.event_id;
      v_sent := v_sent + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('membership_fact', v_row.event_id::text, sqlstate);
      -- its next turn comes after those that wait; a row that cannot be written at all keeps its place
      begin
        update public.membership_fact_outbox set last_attempt_at = now() where event_id = v_row.event_id;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
      end;
    end;
  end loop;
  perform public.maintenance_run_keep('membership-fact-drain', v_started, v_settled + v_sent, v_failures);
  return jsonb_build_object('settled', v_settled, 'sent', v_sent);
end;
$function$;
revoke execute on function public.membership_fact_drain() from public, anon, authenticated;

-- restates 1493: 8 of 125 lines change
create or replace function public.membership_snapshot_drain()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.membership_snapshot_outbox;
  v_home record;
  v_code int;
  v_content text;
  v_timed_out boolean;
  v_found int;
  v_outcome text;
  v_first text;
  v_wait interval := public.federation_answer_wait();
  v_headers jsonb;
  v_sent int := 0;
  v_settled int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  -- 1. the answers to earlier attempts
  if to_regclass('net._http_response') is not null then
    for v_row in select * from public.membership_snapshot_outbox
                  where state = 'sent' order by asserted_at, page for update skip locked loop
      begin
        execute 'select status_code, content, timed_out from net._http_response where id = $1'
          into v_code, v_content, v_timed_out using v_row.net_request_id;
        get diagnostics v_found = row_count;
        begin
          v_outcome := v_content::jsonb->>'outcome';
          v_first := v_content::jsonb->>'first_outcome';
        exception when others then
          v_outcome := null;
          v_first := null;
        end;
        if v_found = 0 then
          if v_row.last_attempt_at < now() - v_wait then
            update public.membership_snapshot_outbox set state = 'pending', outcome = 'no_answer'
             where event_id = v_row.event_id;
          end if;
          continue;
        end if;
        if v_code between 200 and 299 and v_outcome = 'duplicate'
           and public.federation_outcome_refused(v_first) then
          -- A retry of an event the receiver refused the first time: it
          -- stays refused, for the first reason, never delivered.
          update public.membership_snapshot_outbox
             set state = 'refused', outcome = v_first
           where event_id = v_row.event_id;
        elsif v_code between 200 and 299 then
          update public.membership_snapshot_outbox
             set state = 'delivered', delivered_at = now(), outcome = coalesce(v_outcome, 'delivered')
           where event_id = v_row.event_id;
        elsif v_code in (400, 409, 421, 422) then
          update public.membership_snapshot_outbox
             set state = 'refused', outcome = coalesce(v_outcome, 'http_' || v_code)
           where event_id = v_row.event_id;
        else
          update public.membership_snapshot_outbox
             set state = 'pending',
                 outcome = coalesce(v_outcome, case when coalesce(v_timed_out, false)
                                                    then 'timeout' else 'http_' || v_code end)
           where event_id = v_row.event_id;
        end if;
        v_settled := v_settled + 1;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
        v_failures := v_failures || public.maintenance_failure('membership_snapshot', v_row.event_id::text, sqlstate);
      end;
    end loop;
  end if;
  -- 2. what lapsed undelivered, and what can no longer matter
  update public.membership_snapshot_outbox set state = 'expired'
   where state in ('pending', 'sent') and valid_until <= now();
  delete from public.membership_snapshot_outbox
   where state in ('delivered', 'refused', 'expired') and valid_until <= now();
  -- 3. send
  if to_regprocedure('net.http_post(text, jsonb, jsonb, jsonb, integer)') is null then
    perform public.maintenance_run_keep('membership-snapshot-drain', v_started, v_settled, v_failures);
    return jsonb_build_object('settled', v_settled, 'sent', 0, 'transport', 'unavailable');
  end if;
  select * into v_home from public.membership_fact_home();
  for v_row in select * from public.membership_snapshot_outbox
                where state = 'pending' order by coalesce(last_attempt_at, asserted_at), asserted_at, page limit 200 for update skip locked loop
    begin
      if v_row.target_installation_id is distinct from v_home.home_installation_id then
        update public.membership_snapshot_outbox set state = 'refused', outcome = 'home_changed'
         where event_id = v_row.event_id;
        continue;
      end if;
      begin
        v_headers := public.federation_envelope_headers('membership_fact',
          v_row.target_installation_id, v_row.event_id, '/federation-inbox', v_row.body);
      exception when sqlstate 'P0002' then
        update public.membership_snapshot_outbox set outcome = 'no_outbound_key', last_attempt_at = now()
         where event_id = v_row.event_id;
        continue;
      end;
      update public.membership_snapshot_outbox
         set state = 'sent', attempts = attempts + 1, last_attempt_at = now(),
             net_request_id = net.http_post(
               url := v_home.home_origin || '/functions/v1/federation-inbox',
               body := v_row.body,
               headers := v_headers || jsonb_build_object('Content-Type', 'application/json',
                                                          'apikey', v_home.home_key),
               timeout_milliseconds := 10000)
       where event_id = v_row.event_id;
      v_sent := v_sent + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('membership_snapshot', v_row.event_id::text, sqlstate);
      -- its next turn comes after those that wait; a row that cannot be written at all keeps its place
      begin
        update public.membership_snapshot_outbox set last_attempt_at = now() where event_id = v_row.event_id;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
      end;
    end;
  end loop;
  perform public.maintenance_run_keep('membership-snapshot-drain', v_started, v_settled + v_sent, v_failures);
  return jsonb_build_object('settled', v_settled, 'sent', v_sent);
end;
$function$;
revoke execute on function public.membership_snapshot_drain() from public, anon, authenticated;

-- ── 3. the notices of the classes ───────────────────────────────────────────────────────────────────────────────────
alter table public.session_notices add column tried_at timestamptz;
comment on column public.session_notices.tried_at is
  'When a run last tried to send the notice and could not; null when none did. due_at stays the time the notice is for.';
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that session_notices has a new column
alter function public.system_columns_stamp() cost 100;
drop index public.session_notices_due;
create index session_notices_due on public.session_notices ((coalesce(tried_at, due_at))) where state = 'queued';

-- restates 1493: 24 of 149 lines change
create or replace function public.session_notices_dispatch(p_limit integer DEFAULT 200)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_n public.session_notices;
  v_d public.session_notice_deliveries;
  v_b public.session_bookings;
  v_s public.sessions;
  v_reason text;
  v_event uuid;
  v_answers jsonb;
  v_answered int;
  v_ending int := 0;
  v_retried int := 0;
  v_reminders int := 0;
  v_sent int := 0;
  v_dropped int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  v_answers := public.session_notice_answers();
  v_answered := (v_answers ->> 'answered')::int;
  v_failures := v_answers -> 'failures';
  -- one statement for all passes that end: when it fails, the notices that wait are still sent
  begin
    v_ending := public.session_pass_endings_queue(p_limit);
  exception when others then
    if public.maintenance_run_ends(sqlstate) then raise; end if;
    v_failures := v_failures || public.maintenance_failure('step', 'pass_endings', sqlstate);
  end;

  for v_d in select * from public.session_notice_deliveries d
              -- a business at rest can neither be told nor marked: its records wait, and take nobody's place
              where d.state = 'retry' and d.next_attempt_at <= now() and not public.business_at_rest(d.workspace_id)
              order by d.next_attempt_at limit p_limit for update skip locked
  loop
    begin
      select * into v_n from public.session_notices n where n.id = v_d.notice_id;
      if public.session_notice_drop_reason(v_n) is not null then
        update public.session_notice_deliveries set state = 'dropped', next_attempt_at = null where id = v_d.id;
      else
        perform public.session_notice_push(v_d.id);
        v_retried := v_retried + 1;
      end if;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('notice_delivery', v_d.id::text, sqlstate);
      -- as long as after a request that could not be queued; a row that cannot be written at all keeps its place
      begin
        update public.session_notice_deliveries set next_attempt_at = now() + make_interval(mins => 2 * greatest(v_d.attempts, 1))
         where id = v_d.id and state = 'retry';
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
      end;
    end;
  end loop;

  -- a reminder the queue lacks: a moved session's next one, or a booking older than the queue. The limit counts what was
  -- queued, so that a booking that fails takes no other's place; the time before the session bounds what is looked at
  for v_b in
    select b.* from public.session_bookings b
      join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
     cross join lateral (select (public.setting_value(b.workspace_id, 'sessions.reminder_lead_minutes') #>> '{}')::int as lead) l
     where b.state = 'booked' and s.state = 'scheduled'
       and s.starts_at > now()
       and l.lead > 0 and s.starts_at - make_interval(mins => l.lead) <= now()
       and b.created_datetime < s.starts_at - make_interval(mins => l.lead)
       and not exists (select 1 from public.session_notices n
                        where n.workspace_id = b.workspace_id and n.booking_id = b.id and n.kind = 'session_reminder'
                          and n.occasion = public.session_reminder_occasion(s))
       and public.feature_effective(b.workspace_id, 'sessionNotices') and not public.business_at_rest(b.workspace_id)
     order by s.starts_at
  loop
    exit when v_reminders >= p_limit;
    begin
      perform public.session_reminder_enqueue(v_b);
      v_reminders := v_reminders + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('booking', v_b.id::text, sqlstate);
    end;
  end loop;

  for v_n in select * from public.session_notices q
              -- what was tried was due before; the second condition ends the walk through the index at what is not due yet
              where q.state = 'queued' and q.due_at <= now() and coalesce(q.tried_at, q.due_at) <= now()
                and not public.business_at_rest(q.workspace_id)
              order by coalesce(q.tried_at, q.due_at) limit p_limit for update skip locked
  loop
    begin
      v_reason := public.session_notice_drop_reason(v_n);
      if v_reason is not null then
        update public.session_notices set state = 'dropped', dropped_reason = v_reason, decided_at = now() where id = v_n.id;
        v_dropped := v_dropped + 1;
        continue;
      end if;
      select * into v_s from public.sessions s where s.workspace_id = v_n.workspace_id and s.id = v_n.session_id;
      select * into v_b from public.session_bookings b where b.workspace_id = v_n.workspace_id and b.id = v_n.booking_id;
      insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
      values (v_n.workspace_id, v_n.kind, 'created', v_n.member_id, v_n.member_id,
              jsonb_strip_nulls(jsonb_build_object(
                'notice_id', v_n.id, 'session_id', v_n.session_id, 'booking_id', v_n.booking_id,
                'service_id', v_s.service_id, 'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'revision', v_n.revision,
                'offered_until', case when v_n.kind = 'session_place_offered' then v_b.offered_until end,
                'reason', case when v_n.kind = 'session_called_off' then v_s.state_reason end,
                'paid_back', case when v_n.kind = 'session_called_off' then v_n.facts ? 'paid_kind' end,
                'entitlement_id', v_n.entitlement_id, 'pass', v_n.facts ->> 'pass',
                'valid_until', v_n.facts ->> 'valid_until',
                'request', case when v_n.kind in ('session_request_accepted', 'session_request_declined') then v_n.facts end)
                || public.session_room_notice_entry(v_n)
                || case when v_n.kind = 'session_teacher_account' then v_n.facts else '{}'::jsonb end),
              'applied')
      on conflict ((payload ->> 'notice_id'))
        where type in ('session_booked', 'session_reminder', 'session_place_offered', 'session_called_off', 'session_moved',
                       'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending',
                       'session_request_accepted', 'session_request_declined', 'session_room_reserved',
                       'session_room_moved', 'session_teacher_account')
        do nothing
      returning id into v_event;
      insert into public.session_notice_deliveries (workspace_id, notice_id, member_id, kind, channel, revision, state, event_id)
      values (v_n.workspace_id, v_n.id, v_n.member_id, v_n.kind, 'feed', v_n.revision, 'delivered', v_event),
             (v_n.workspace_id, v_n.id, v_n.member_id, v_n.kind, 'push', v_n.revision, 'pending', v_event)
      on conflict (workspace_id, notice_id, member_id, kind, channel) do nothing;
      update public.session_notices set state = 'sent', event_id = v_event, delivered_at = now(), decided_at = now()
       where id = v_n.id;
      select * into v_d from public.session_notice_deliveries d
       where d.workspace_id = v_n.workspace_id and d.notice_id = v_n.id and d.channel = 'push';
      perform public.session_notice_push(v_d.id);
      v_sent := v_sent + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('notice', v_n.id::text, sqlstate);
      -- its next turn comes after those that wait; a row that cannot be written at all keeps its place
      begin
        update public.session_notices set tried_at = now() where id = v_n.id;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
      end;
    end;
  end loop;

  perform public.maintenance_run_keep('session-notices', v_started, v_answered + v_ending + v_retried + v_reminders + v_sent + v_dropped, v_failures);
  return jsonb_build_object('answered', v_answered, 'retried', v_retried, 'reminders_queued', v_reminders,
                            'sent', v_sent, 'dropped', v_dropped);
end;
$function$;
revoke execute on function public.session_notices_dispatch(integer) from public, anon, authenticated;

-- ── 4. the messages to linked businesses ────────────────────────────────────────────────────────────────────────────
-- restates 1491
create or replace function public.business_outbox_take(p_lease_seconds integer, p_event_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  o public.business_outbox;
  l public.remote_business_links;
  v_key text;
begin
  perform pg_advisory_xact_lock(hashtextextended('business_outbox_take', 0));
  -- a server the operator took off the list gets nothing; its messages wait
  update public.business_outbox b set outcome = 'server_not_allowed', state = 'pending', lease_token = null, lease_until = null,
         next_attempt_at = now() + make_interval(hours => 1)
   where public.business_outbox_origin(b) <> all (public.instance_linked_servers()) and b.next_attempt_at <= now() and not public.business_at_rest(b.workspace_id)
     and (b.state = 'pending' or (b.state = 'sending' and b.lease_until < now()));
  select b.* into o from public.business_outbox b join public.remote_business_links k on k.link_id = b.link_id
   where b.next_attempt_at <= now() and (b.state = 'pending' or (b.state = 'sending' and b.lease_until < now()))
     and (p_event_id is null or b.event_id = p_event_id) and not public.business_at_rest(b.workspace_id)
     and (b.kind like 'link.%' or k.state = 'active')
     -- a claim and an agreement go first; the rest in its order, once there are keys and the agreement has been answered
     and (b.kind in ('link.claim', 'link.agreed')
          or (k.out_secret_id is not null
              and not exists (select 1 from public.business_outbox e where e.link_id = b.link_id and e.state in ('pending', 'sending')
                                 and (e.kind = 'link.agreed' or (e.kind <> 'link.claim' and e.sequence < b.sequence and not (b.kind like 'link.%' and e.kind like 'order.%'))))))
     and (select count(*) from public.business_outbox s
           where s.state = 'sending' and s.lease_until >= now() and public.business_outbox_origin(s) = public.business_outbox_origin(b)) < 2
   -- one taken before whose answer nobody booked comes after those that wait since before its lease ran out
   order by greatest(b.next_attempt_at, b.lease_until), b.event_id limit 1 for update of b;
  if o.event_id is null then
    return null;
  end if;
  update public.business_outbox set state = 'sending', attempts = attempts + 1, lease_token = gen_random_uuid(),
         lease_until = now() + make_interval(secs => p_lease_seconds)
   where event_id = o.event_id returning * into o;
  select * into l from public.remote_business_links where link_id = o.link_id;
  if o.kind = 'link.claim' then
    -- only the ticket names the server that made it
    l.peer_installation_id := null;
    select public.remote_link_key(s.decrypted_secret, 'deskilo-claim-v1|' || h.link_id) into v_key
      from public.remote_link_handshakes h join vault.decrypted_secrets s on s.id = h.ticket_secret_id where h.link_id = o.link_id;
  else
    select s.decrypted_secret into v_key from vault.decrypted_secrets s where s.id = l.out_secret_id;
  end if;
  return jsonb_build_object('event_id', o.event_id, 'lease_token', o.lease_token, 'origin', public.business_outbox_origin(o),
    'url', public.business_outbox_origin(o) || '/functions/v1/business-inbox', 'body', o.body,
    'headers', public.business_message_headers(case when o.kind = 'link.claim' then 'claim:' || l.link_id else l.out_key_id end,
                                               v_key, l.peer_installation_id, o.event_id, o.body));
end;
$function$;
revoke execute on function public.business_outbox_take(integer, uuid) from public, anon, authenticated;

select public.set_deskilo_schema_version(1501);
