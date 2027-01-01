-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (four functions take one more parameter with a default; an app that does not send it calls them as before)
--
-- Somebody presses, the answer is lost, and they press again: one payout, one agreement, one request for more half days.
--
--   * request_refund, settle_credit_invoice, create_expense_schedule and request_quota_extension take a request id. The same id
--     is answered with what the first call did, and nothing happens again; with other content it is refused (DKG30). Two ids are
--     two requests, also for the same amount. Who may is asked before the id is looked up.
--   * A payout asked under an id is kept in the one store its commands share (financial_command_receipts), so that an id sent to
--     request_refund and to request_refund_v1 is one request. The others are kept in command_request.
--   * Without an id only the state can tell a repeat. A request for as many half days of the same month, and an agreement with
--     the same words, amount and rhythm, that still wait for a decision are not filed a second time: refused (DK409) with what
--     already waits, in the message and the detail. An app that sends no id words the code alone: it says that something changed
--     and is to be opened again, not what waits. A part of a credit note paid back leaves nothing that tells a repeat from a
--     second payout of the same amount, so without an id it is paid again, as before.
--   * confirm_expense_occurrence holds the occurrence before it reads what became of it: of two confirmations at once the second
--     finds it handled (DKD01).
--   * A payout asked for over MCP carries the request id it came with.

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- the kept commands learn these three, whatever else they list by now
do $commands$
declare
  v_def text := (select pg_get_constraintdef(c.oid) from pg_constraint c
                  where c.conrelid = 'public.command_request'::regclass and c.conname = 'command_request_command_check');
  v_new text := regexp_replace(v_def, $p$'project_create'(::text)?$p$,
    $n$'project_create'\1, 'settle_credit_invoice'\1, 'create_expense_schedule'\1, 'request_quota_extension'\1$n$);
begin
  if v_new is null or v_new = v_def then
    raise exception '1570: the list of the kept commands is not found' using errcode = 'P0001';
  end if;
  alter table public.command_request drop constraint command_request_command_check;
  execute 'alter table public.command_request add constraint command_request_command_check ' || v_new;
end
$commands$;

-- ── a credit note paid back ─────────────────────────────────────────────────────────────────────────────────
-- Pays a credit note back, or asks for the approval the business's rule wants first. The answer says which; asked again
-- under the same p_request_id it says it again.
drop function if exists public.request_refund(uuid, text, integer, date, text);
create function public.request_refund(p_invoice_id uuid, p_note text default '', p_amount_cents integer default null,
                                      p_day date default null, p_way text default null, p_request_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare v_inv public.invoices; v_actor public.members; v_id uuid; v_payload jsonb; v_amount int;
begin
  select * into v_inv from public.invoices where id = p_invoice_id;
  -- An unknown document is refused in the words for another business's.
  v_actor := public.my_active_member(v_inv.workspace_id);
  if not public.has_permission(v_inv.workspace_id, 'issueInvoices') then raise exception 'not allowed to refund' using errcode = 'DKN01'; end if;
  -- An id is kept and answered where every payout under an id is; that command calls this function without one.
  if p_request_id is not null then
    return public.request_refund_v1(p_invoice_id, p_request_id, p_note, p_amount_cents, p_day, p_way);
  end if;
  -- The payout below pays the amount the rule was asked about: the check holds the invoice and its credit note.
  v_amount := public.credit_note_refund_check(p_invoice_id, p_amount_cents, p_day, p_way);
  v_payload := jsonb_build_object('invoice_id', p_invoice_id, 'number', v_inv.number, 'amount_cents', v_amount, 'note', left(coalesce(p_note, ''), 300))
    || jsonb_strip_nulls(jsonb_build_object('part_cents', p_amount_cents, 'day', p_day, 'way', p_way));
  if public.credit_note_refund_needs_approval(p_invoice_id, v_amount) then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_inv.workspace_id, 'refund', 'submitted', v_actor.id, v_inv.member_id, v_payload, 'pending') returning id into v_id;
    return jsonb_build_object('pending', true, 'event_id', v_id);
  end if;
  perform public.credit_note_refund_pay(p_invoice_id, p_note, p_amount_cents, p_day, p_way);
  perform public.record_applied_event(v_inv.workspace_id, 'refund', v_actor.id, v_inv.member_id, v_payload);
  return jsonb_build_object('pending', false);
end $fn$;
revoke execute on function public.request_refund(uuid, text, integer, date, text, uuid) from public, anon;
grant execute on function public.request_refund(uuid, text, integer, date, text, uuid) to authenticated;

-- Pays a credit note back at once. It answers nothing, so where the rule for payouts asks for a second person it is
-- refused, and request_refund makes the request.
drop function if exists public.settle_credit_invoice(uuid, text, integer, date, text);
create function public.settle_credit_invoice(p_invoice_id uuid, p_note text default '', p_amount_cents integer default null,
                                             p_day date default null, p_way text default null, p_request_id uuid default null)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid := (select i.workspace_id from public.invoices i where i.id = p_invoice_id);
  v_amount int;
begin
  -- who may, before the request is looked up
  perform public.issuing_member(v_ws);
  if p_request_id is not null
     and public.command_request_begin(v_ws, p_request_id, 'settle_credit_invoice',
           md5(jsonb_build_array(auth.uid(), p_invoice_id, coalesce(p_note, ''), p_amount_cents, p_day, p_way)::text)) is not null then
    return;
  end if;
  -- two statements: the check takes the lock, and the rule then counts what stands under it
  v_amount := public.credit_note_refund_check(p_invoice_id, p_amount_cents, p_day, p_way);
  if public.credit_note_refund_needs_approval(p_invoice_id, v_amount) then
    raise exception 'this payout waits for a second person' using errcode = 'DKI01', detail = 'approval_required';
  end if;
  perform public.credit_note_refund_pay(p_invoice_id, p_note, p_amount_cents, p_day, p_way);
  if p_request_id is not null then
    perform public.command_request_end(v_ws, p_request_id, jsonb_build_object('invoice_id', p_invoice_id, 'amount_cents', v_amount));
  end if;
end;
$fn$;
revoke execute on function public.settle_credit_invoice(uuid, text, integer, date, text, uuid) from public, anon;
grant execute on function public.settle_credit_invoice(uuid, text, integer, date, text, uuid) to authenticated;

-- ── an agreement for a repeated expense ─────────────────────────────────────────────────────────────────────
drop function if exists public.create_expense_schedule(uuid, text, integer, date, text, integer, integer, date, text);
create function public.create_expense_schedule(p_workspace_id uuid, p_title text, p_amount_cents integer, p_starts_on date, p_unit text,
                                               p_every integer default 1, p_repeat_count integer default null, p_ends_on date default null,
                                               p_description text default '', p_request_id uuid default null)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_done jsonb;
  v_id uuid;
  v_event_id uuid;
begin
  if not public.feature_effective(p_workspace_id, 'scheduledExpenses') then
    raise exception 'scheduled expenses are disabled in this workspace' using errcode = 'DKG01', detail = '{"feature": "scheduledExpenses"}';
  end if;
  select * into v_actor from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  if p_request_id is not null then
    v_done := public.command_request_begin(p_workspace_id, p_request_id, 'create_expense_schedule',
      md5(jsonb_build_array(auth.uid(), trim(p_title), p_amount_cents, p_starts_on, p_unit, p_every, p_repeat_count, p_ends_on,
                            coalesce(p_description, ''))::text));
    if v_done is not null then return (v_done ->> 'id')::uuid; end if;
  end if;
  if p_amount_cents <= 0 then
    raise exception 'amount must be positive' using errcode = 'DKG11', detail = '{"field": "amount_cents", "reason": "out_of_range"}';
  end if;
  if char_length(trim(p_title)) not between 1 and 80 then
    raise exception 'title must be 1–80 characters' using errcode = 'DKG11', detail = '{"field": "title", "reason": "out_of_range"}';
  end if;
  if p_unit not in ('day','week','month','year') then
    raise exception 'unknown unit' using errcode = 'DKG11', detail = '{"field": "unit", "reason": "unknown"}';
  end if;
  if p_every is null or p_every not between 1 and 365 then
    raise exception 'interval must be between 1 and 365' using errcode = 'DKG11', detail = '{"field": "every", "reason": "out_of_range"}';
  end if;
  if p_repeat_count is not null and p_repeat_count not between 1 and 500 then
    raise exception 'repetitions must be between 1 and 500' using errcode = 'DKG11',
      detail = '{"field": "repeat_count", "reason": "out_of_range"}';
  end if;
  if p_ends_on is not null and p_ends_on < p_starts_on then
    raise exception 'the end date lies before the start' using errcode = 'DKG11', detail = '{"field": "ends_on", "reason": "before_start"}';
  end if;

  if p_request_id is null then
    -- Without an id the state alone tells a repeat: one at a time for this person, then the same agreement still waiting.
    perform pg_advisory_xact_lock(hashtextextended('create_expense_schedule:' || v_actor.id::text, 0));
    select s.id into v_id from public.expense_schedules s join public.events e on e.id = s.event_id and e.status = 'pending'
     where s.workspace_id = p_workspace_id and s.member_id = v_actor.id and s.status = 'pending'
       and s.title = trim(p_title) and s.description = coalesce(p_description, '') and s.amount_cents = p_amount_cents
       and s.starts_on = p_starts_on and s.ends_on is not distinct from p_ends_on
       and s.unit = p_unit and s.every = p_every and s.repeat_count is not distinct from p_repeat_count
     limit 1;
    if v_id is not null then
      raise exception 'the same agreement already waits for a decision' using errcode = 'DK409',
        detail = jsonb_build_object('reason', 'already_waiting', 'schedule_id', v_id)::text;
    end if;
  end if;

  insert into public.expense_schedules
    (workspace_id, member_id, title, description, amount_cents,
     starts_on, ends_on, unit, every, repeat_count)
  values (p_workspace_id, v_actor.id, trim(p_title), coalesce(p_description, ''),
          p_amount_cents, p_starts_on, p_ends_on, p_unit, p_every, p_repeat_count)
  returning id into v_id;

  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_workspace_id, 'expense_schedule', 'submitted', v_actor.id, v_actor.id,
          jsonb_build_object(
            'schedule_id', v_id, 'title', trim(p_title),
            'amount_cents', p_amount_cents, 'note', coalesce(p_description, ''),
            'starts_on', p_starts_on, 'ends_on', p_ends_on,
            'unit', p_unit, 'every', p_every, 'repeat_count', p_repeat_count),
          'pending')
  returning id into v_event_id;
  update public.expense_schedules set event_id = v_event_id where id = v_id;
  if p_request_id is not null then
    perform public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('id', v_id));
  end if;
  return v_id;
end;
$fn$;
revoke execute on function public.create_expense_schedule(uuid, text, integer, date, text, integer, integer, date, text, uuid) from public, anon;
grant execute on function public.create_expense_schedule(uuid, text, integer, date, text, integer, integer, date, text, uuid) to authenticated;

-- ── more half days ──────────────────────────────────────────────────────────────────────────────────────────
drop function if exists public.request_quota_extension(uuid, text, integer);
create function public.request_quota_extension(p_workspace_id uuid, p_period text, p_half_days integer, p_request_id uuid default null)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_member public.members;
  v_done jsonb;
  v_id uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  select * into v_member from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_member.id is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  if p_request_id is not null then
    v_done := public.command_request_begin(p_workspace_id, p_request_id, 'request_quota_extension',
      md5(jsonb_build_array(auth.uid(), p_period, p_half_days)::text));
    if v_done is not null then return (v_done ->> 'id')::uuid; end if;
  end if;
  if p_period is null or p_period !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception 'period must be YYYY-MM' using errcode = 'DKG11', detail = '{"field": "period", "reason": "not_a_month"}';
  end if;
  if p_half_days is null or p_half_days < 1 or p_half_days > 100 then
    raise exception 'half_days must be between 1 and 100' using errcode = 'DKG11',
      detail = '{"field": "half_days", "reason": "out_of_range"}';
  end if;
  if p_request_id is null then
    -- Without an id the state alone tells a repeat: one at a time for this person, then the same request still waiting.
    perform pg_advisory_xact_lock(hashtextextended('request_quota_extension:' || v_member.id::text, 0));
    select e.id into v_id from public.events e
     where e.workspace_id = p_workspace_id and e.type = 'quota' and e.status = 'pending' and e.actor_member_id = v_member.id
       and e.payload ->> 'period' = p_period and (e.payload ->> 'half_days')::integer = p_half_days
     limit 1;
    if v_id is not null then
      raise exception 'a request for % half days in % already waits for a decision', p_half_days, p_period using errcode = 'DK409',
        detail = jsonb_build_object('reason', 'already_waiting', 'event_id', v_id)::text;
    end if;
  end if;
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (
    p_workspace_id, 'quota', 'submitted', v_member.id, v_member.id,
    jsonb_build_object('period', p_period, 'half_days', p_half_days),
    'pending'
  )
  returning id into v_id;
  if p_request_id is not null then
    perform public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('id', v_id));
  end if;
  return v_id;
end;
$fn$;
revoke execute on function public.request_quota_extension(uuid, text, integer, uuid) from public, anon;
grant execute on function public.request_quota_extension(uuid, text, integer, uuid) to authenticated;

-- ── a repeated expense that came due, confirmed ─────────────────────────────────────────────────────────────
do $do$
declare
  v_def text := pg_get_functiondef('public.confirm_expense_occurrence(uuid, integer, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$  select * into v_o from public.expense_occurrences where id = p_occurrence_id;$a$,
    $a$  -- held before its state is read: of two confirmations at once the second reads what the first made of it
  select * into v_o from public.expense_occurrences where id = p_occurrence_id for update;$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$'occurrence already handled';$a$,
    $a$'occurrence already handled' using errcode = 'DKD01';$a$);
  if v_def is null then raise exception '1570: confirm_expense_occurrence reads otherwise than expected' using errcode = 'P0001'; end if;
  execute v_def;
end
$do$;

-- ── a payout asked for over MCP ─────────────────────────────────────────────────────────────────────────────
-- restates 1314
create or replace function public.mcp_op_request_refund(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_result jsonb;
begin
  begin
    v_result := public.request_refund(public.mcp_uuid_arg(p_args, 'invoice_id'), left(coalesce(p_args->>'note', ''), 500),
      p_request_id => c.request_id);
  -- a closed period, or an id that already holds another request
  exception when sqlstate 'DKB08' or sqlstate 'DKG30' then
    raise exception '%', sqlerrm using errcode = 'DK409';
  end;
  return public.mcp_invoice_outcome(v_result, jsonb_strip_nulls(jsonb_build_object('event_id', v_result->'event_id')),
    public.mcp_uuid_arg(p_args, 'invoice_id', false), false);
end;
$fn$;
revoke execute on function public.mcp_op_request_refund(public.mcp_call_context, jsonb) from public, anon, authenticated;

select public.set_deskilo_schema_version(1570);
