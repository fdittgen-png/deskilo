-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (ten functions take one more parameter with a default; an app that does not send it calls them as before)
--
-- Somebody presses, the answer is lost, and they press again: one order, one quote, one invoice draft, one member, one
-- reminder, one request, one notice.
--
--   * save_customer_quote_draft_v1, save_standalone_invoice_draft_v1, create_managed_member, record_invoice_reminder,
--     request_role_change, request_subscription_change, request_usage_record_delete and record_privacy_incident take a request
--     id, kept in command_request. The same id is answered with what the first call did, and nothing happens again; with other
--     content, or of another person, it is refused (DKG30). Two ids are two requests. Who may is asked before the id is looked up.
--   * save_customer_order_draft_v1 had the id, for a customer made with the order only. It now holds for every new order. An id
--     counts only for a draft that has no id of its own: a saved draft has its version.
--   * request_invoice_issue and request_invoice_void hand an id to the command that keeps it (request_invoice_issue_v1,
--     request_invoice_void_v1), so an id sent to either of the two is one request.
--   * Without an id only the state can tell a repeat: a request of the same person with the same content that still waits for
--     a decision is not filed a second time (DK409, already_waiting, with the event).

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- a function written again with each pair of p_changes (old, new) replaced once; p_drop takes the old one away first, for a
-- function that gets another parameter
create or replace function pg_temp.rewrite(p_function regprocedure, p_changes text[], p_drop boolean default false) returns void language plpgsql as $fn$
declare v_def text := pg_get_functiondef(p_function); v_name text := p_function::text; i int;
begin
  for i in 1 .. array_length(p_changes, 1) loop
    v_def := pg_temp.anchor_replace(v_def, p_changes[i][1], p_changes[i][2]);
    if v_def is null then raise exception '% is not the function this was written for (change %)', v_name, i using errcode = 'P0001'; end if;
  end loop;
  if p_drop then execute 'drop function ' || p_function; end if;
  execute v_def;
end;
$fn$;

-- the kept commands learn these, whatever else they list by now
do $commands$
declare
  v_def text := (select pg_get_constraintdef(c.oid) from pg_constraint c
                  where c.conrelid = 'public.command_request'::regclass and c.conname = 'command_request_command_check');
  v_new text := regexp_replace(v_def, $p$'project_create'(::text)?$p$,
    $n$'project_create'\1, 'customer_order_draft'\1, 'customer_quote_draft'\1, 'standalone_invoice_draft'\1, 'create_managed_member'\1, 'record_invoice_reminder'\1, 'request_role_change'\1, 'request_subscription_change'\1, 'request_usage_record_delete'\1, 'record_privacy_incident'\1$n$);
begin
  if v_new is null or v_new = v_def then
    raise exception '1582: the list of the kept commands is not found' using errcode = 'P0001';
  end if;
  alter table public.command_request drop constraint command_request_command_check;
  execute 'alter table public.command_request add constraint command_request_command_check ' || v_new;
end
$commands$;

-- Refuses a request the signed-in person has filed already with the same content about the same member, while it waits for a
-- decision. Two at the same moment are looked at one after the other.
create function public.request_not_waiting(p_workspace_id uuid, p_type text, p_subject uuid, p_content jsonb)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_actor uuid := (select m.id from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active');
  v_event uuid;
begin
  perform pg_advisory_xact_lock(hashtextextended('request_waits:' || p_type || ':' || v_actor::text, 0));
  select e.id into v_event from public.events e
   where e.workspace_id = p_workspace_id and e.type = p_type and e.status = 'pending' and e.actor_member_id = v_actor
     and e.subject_member_id is not distinct from p_subject and e.payload @> p_content
   limit 1;
  if v_event is not null then
    raise exception 'the same request already waits for a decision' using errcode = 'DK409',
      detail = jsonb_build_object('reason', 'already_waiting', 'event_id', v_event)::text;
  end if;
end
$$;
revoke execute on function public.request_not_waiting(uuid, text, uuid, jsonb) from public, anon, authenticated;
comment on function public.request_not_waiting(uuid, text, uuid, jsonb) is
  'Refuses (DK409) what the signed-in person has asked already, with the same content, while it waits for a decision.';

-- ── a new order ─────────────────────────────────────────────────────────────────────────────────────────────
-- restates 1436: 13 of 20 lines change
create or replace function public.save_customer_order_draft_v1(p_workspace_id uuid, p_order_id uuid, p_expected_version integer, p_subject uuid, p_ordered_on date, p_requested_on date, p_buyer_reference text, p_notes text, p_lines jsonb, p_header jsonb default null, p_one_time_party jsonb default null, p_request_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_actor uuid := (public.customer_order_actor(p_workspace_id)).id;
  -- an order with a customer made for it is kept by that customer, under the same id
  v_kept boolean := p_request_id is not null and p_order_id is null and nullif(p_one_time_party, 'null'::jsonb) is null;
  v_answer jsonb;
begin
  if v_kept then
    v_answer := public.command_request_begin(p_workspace_id, p_request_id, 'customer_order_draft',
      md5(jsonb_build_array(auth.uid(), p_subject, p_ordered_on, p_requested_on, p_buyer_reference, p_notes, p_lines, p_header)::text));
    if v_answer is not null then return v_answer; end if;
  end if;
  v_answer := public.save_customer_order_draft_core(p_workspace_id, v_actor, p_order_id, p_expected_version, p_subject,
    p_ordered_on, p_requested_on, p_buyer_reference, p_notes, p_lines, p_header, p_one_time_party, p_request_id);
  if v_kept then perform public.command_request_end(p_workspace_id, p_request_id, v_answer); end if;
  return v_answer;
end;
$$;
revoke execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb, jsonb, uuid) from public, anon;
grant execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb, jsonb, uuid) to authenticated;

-- ── a new quote ─────────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.rewrite('public.save_customer_quote_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, text, jsonb, jsonb)', array[
  [$o$p_header jsonb DEFAULT NULL::jsonb)$o$, $n$p_header jsonb DEFAULT NULL::jsonb, p_request_id uuid DEFAULT NULL::uuid)$n$],
  [$o$  v_actor := public.customer_quote_actor(p_workspace_id);
$o$, $n$  v_actor := public.customer_quote_actor(p_workspace_id);
  -- a new quote sent again under its id is the quote of the first time; a saved one has its version
  if p_request_id is not null and p_quote_id is null then
    v_answer := public.command_request_begin(p_workspace_id, p_request_id, 'customer_quote_draft',
      md5(jsonb_build_array(auth.uid(), p_subject, p_issued_on, p_valid_until, p_buyer_reference, p_purchase_order, p_notes, p_lines, p_header)::text));
    if v_answer is not null then return v_answer; end if;
  end if;
$n$],
  [$o$  v_chk text[];
begin$o$, $n$  v_chk text[];
  v_answer jsonb;
begin$n$],
  [$o$  return jsonb_build_object('quote_id', v_q.id, 'revision', v_rev.revision, 'version', v_rev.draft_version,
                            'missing', to_jsonb(public.document_lines_missing(p_workspace_id, v_rev.lines)));$o$,
   $n$  v_answer := jsonb_build_object('quote_id', v_q.id, 'revision', v_rev.revision, 'version', v_rev.draft_version,
                                 'missing', to_jsonb(public.document_lines_missing(p_workspace_id, v_rev.lines)));
  if p_request_id is not null and p_quote_id is null then
    perform public.command_request_end(p_workspace_id, p_request_id, v_answer);
  end if;
  return v_answer;$n$]], true);
revoke execute on function public.save_customer_quote_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, text, jsonb, jsonb, uuid) from public, anon;
grant execute on function public.save_customer_quote_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, text, jsonb, jsonb, uuid) to authenticated;

-- ── a new draft of an invoice ───────────────────────────────────────────────────────────────────────────────
select pg_temp.rewrite('public.save_standalone_invoice_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb)', array[
  [$o$p_lines jsonb)$o$, $n$p_lines jsonb, p_request_id uuid DEFAULT NULL::uuid)$n$],
  [$o$  v_rentals jsonb;
begin$o$, $n$  v_rentals jsonb;
  v_done jsonb;
begin$n$],
  [$o$  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
$o$, $n$  -- a new draft sent again under its id is the draft of the first time, as it stands now; a saved one has its revision
  if p_request_id is not null and p_draft_id is null then
    v_done := public.command_request_begin(p_workspace_id, p_request_id, 'standalone_invoice_draft',
      md5(jsonb_build_array(auth.uid(), p_subject, p_service_date, p_due_on, p_buyer_reference, p_purchase_order, p_lines)::text));
    if v_done is not null then
      select * into v_draft from public.standalone_invoice_drafts d
       where d.id = (v_done ->> 'draft_id')::uuid and d.workspace_id = p_workspace_id;
      if v_draft.id is null then
        raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_unknown';
      end if;
      return jsonb_build_object('draft_id', v_draft.id, 'revision', v_draft.revision, 'lines', v_draft.lines, 'replayed', true);
    end if;
  end if;
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
$n$],
  [$o$            coalesce(p_buyer_reference, ''), coalesce(p_purchase_order, ''), v_lines)
    returning * into v_draft;$o$, $n$            coalesce(p_buyer_reference, ''), coalesce(p_purchase_order, ''), v_lines)
    returning * into v_draft;
    if p_request_id is not null then
      perform public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('draft_id', v_draft.id));
    end if;$n$]], true);
revoke execute on function public.save_standalone_invoice_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, uuid) from public, anon;
grant execute on function public.save_standalone_invoice_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, uuid) to authenticated;

-- ── a member ────────────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.rewrite('public.create_managed_member(uuid, jsonb, jsonb, integer)', array[
  [$o$p_share integer DEFAULT NULL::integer)$o$, $n$p_share integer DEFAULT NULL::integer, p_request_id uuid DEFAULT NULL::uuid)$n$],
  [$o$  v_share int := coalesce(p_share, 0);
begin$o$, $n$  v_share int := coalesce(p_share, 0);
  v_done jsonb;
begin$n$],
  [$o$  if v_share < 0 or v_share > 100 then$o$, $n$  if p_request_id is not null then
    v_done := public.command_request_begin(p_workspace_id, p_request_id, 'create_managed_member',
      md5(jsonb_build_array(auth.uid(), p_identity, coalesce(p_access, '{}'::jsonb), v_share)::text));
    if v_done is not null then return (v_done ->> 'id')::uuid; end if;
  end if;
  if v_share < 0 or v_share > 100 then$n$],
  [$o$  return v_id;$o$, $n$  if p_request_id is not null then
    perform public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('id', v_id));
  end if;
  return v_id;$n$]], true);
revoke execute on function public.create_managed_member(uuid, jsonb, jsonb, integer, uuid) from public, anon;
grant execute on function public.create_managed_member(uuid, jsonb, jsonb, integer, uuid) to authenticated;

-- ── a reminder ──────────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.rewrite('public.record_invoice_reminder(uuid)', array[
  [$o$(p_invoice_id uuid)$o$, $n$(p_invoice_id uuid, p_request_id uuid DEFAULT NULL::uuid)$n$],
  [$o$  v_actor := public.issuing_member(v_invoice.workspace_id);
$o$, $n$  v_actor := public.issuing_member(v_invoice.workspace_id);
  if p_request_id is not null
     and public.command_request_begin(v_invoice.workspace_id, p_request_id, 'record_invoice_reminder',
           md5(jsonb_build_array(auth.uid(), p_invoice_id)::text)) is not null then
    return;
  end if;
$n$],
  [$o$  update public.reminder_intents set status = 'declared_delivered' where id = v_intent_id;
$o$, $n$  update public.reminder_intents set status = 'declared_delivered' where id = v_intent_id;
  if p_request_id is not null then
    perform public.command_request_end(v_invoice.workspace_id, p_request_id, jsonb_build_object('reminder_id', v_reminder_id, 'level', v_level));
  end if;
$n$]], true);
revoke execute on function public.record_invoice_reminder(uuid, uuid) from public, anon;
grant execute on function public.record_invoice_reminder(uuid, uuid) to authenticated;

-- ── an invoice asked for, or to be voided ───────────────────────────────────────────────────────────────────
-- The body of each becomes an inner function that the kept command and the plain one both call.
select pg_temp.rewrite('public.request_invoice_issue(uuid, uuid, text, text, boolean, boolean, text, text)', array[
  [$o$FUNCTION public.request_invoice_issue($o$, $n$FUNCTION public.invoice_issue_asked($n$],
  [$o$'not allowed to issue invoices';$o$, $n$'not allowed to issue invoices' using errcode = 'DKN01';$n$]]);
revoke execute on function public.invoice_issue_asked(uuid, uuid, text, text, boolean, boolean, text, text) from public, anon, authenticated;
comment on function public.invoice_issue_asked(uuid, uuid, text, text, boolean, boolean, text, text) is
  'Issues an invoice of a month, or files the request where the rule asks for a second person. Called by request_invoice_issue and request_invoice_issue_v1.';
drop function public.request_invoice_issue(uuid, uuid, text, text, boolean, boolean, text, text);
create function public.request_invoice_issue(p_workspace_id uuid, p_member_id uuid, p_period text, p_kind text default 'full', p_detailed boolean default false, p_allow_zero boolean default false, p_buyer_reference text default null, p_purchase_order text default null, p_request_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if p_request_id is not null then
    return public.request_invoice_issue_v1(p_workspace_id, p_member_id, p_period, p_request_id, p_kind, p_detailed, p_allow_zero,
                                           p_buyer_reference, p_purchase_order);
  end if;
  perform public.issuing_member(p_workspace_id);
  perform public.request_not_waiting(p_workspace_id, 'invoice_issue', p_member_id, jsonb_build_object('period', p_period, 'kind', p_kind,
    'detailed', p_detailed, 'allow_zero', p_allow_zero, 'buyer_reference', p_buyer_reference, 'purchase_order', p_purchase_order));
  return public.invoice_issue_asked(p_workspace_id, p_member_id, p_period, p_kind, p_detailed, p_allow_zero, p_buyer_reference, p_purchase_order);
end
$$;
revoke execute on function public.request_invoice_issue(uuid, uuid, text, text, boolean, boolean, text, text, uuid) from public, anon;
grant execute on function public.request_invoice_issue(uuid, uuid, text, text, boolean, boolean, text, text, uuid) to authenticated;
select pg_temp.rewrite('public.request_invoice_issue_v1(uuid, uuid, text, uuid, text, boolean, boolean, text, text)', array[
  [$o$v_res := public.request_invoice_issue($o$, $n$v_res := public.invoice_issue_asked($n$],
  [$o$'not allowed to issue invoices';$o$, $n$'not allowed to issue invoices' using errcode = 'DKN01';$n$],
  [$o$'request conflict: this request id was used for another command';$o$,
   $n$'request conflict: this request id was used for another command' using errcode = 'DKG30';$n$]]);

select pg_temp.rewrite('public.request_invoice_void(uuid, text, jsonb)', array[
  [$o$FUNCTION public.request_invoice_void($o$, $n$FUNCTION public.invoice_void_asked($n$]]);
revoke execute on function public.invoice_void_asked(uuid, text, jsonb) from public, anon, authenticated;
comment on function public.invoice_void_asked(uuid, text, jsonb) is
  'Voids an invoice, or files the request where the rule asks for a second person. Called by request_invoice_void and request_invoice_void_v1.';
drop function public.request_invoice_void(uuid, text, jsonb);
create function public.request_invoice_void(p_invoice_id uuid, p_reason text default '', p_goods jsonb default null, p_request_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_inv public.invoices;
begin
  if p_request_id is not null then
    return public.request_invoice_void_v1(p_invoice_id, p_request_id, p_reason, p_goods);
  end if;
  select * into v_inv from public.invoices where id = p_invoice_id;
  if v_inv.id is null then raise exception 'unknown invoice' using errcode = 'DKB02'; end if;
  perform public.my_active_member(v_inv.workspace_id);
  perform public.request_not_waiting(v_inv.workspace_id, 'invoice_void', v_inv.member_id,
    jsonb_build_object('invoice_id', p_invoice_id, 'reason', left(coalesce(p_reason, ''), 300)));
  return public.invoice_void_asked(p_invoice_id, p_reason, p_goods);
end
$$;
revoke execute on function public.request_invoice_void(uuid, text, jsonb, uuid) from public, anon;
grant execute on function public.request_invoice_void(uuid, text, jsonb, uuid) to authenticated;
select pg_temp.rewrite('public.financial_subject_command_v1(text, uuid, uuid, text, jsonb)', array[
  [$o$v_res := public.request_invoice_void($o$, $n$v_res := public.invoice_void_asked($n$]]);

-- ── another role ────────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.rewrite('public.request_role_change(uuid, uuid, boolean)', array[
  [$o$p_make_admin boolean)$o$, $n$p_make_admin boolean, p_request_id uuid DEFAULT NULL::uuid)$n$],
  [$o$  v_id uuid;
begin$o$, $n$  v_id uuid;
  v_done jsonb;
begin$n$],
  [$o$  select * into v_target from public.members$o$, $n$  if p_request_id is not null then
    v_done := public.command_request_begin(p_workspace_id, p_request_id, 'request_role_change',
      md5(jsonb_build_array(auth.uid(), p_target_member_id, p_make_admin)::text));
    if v_done is not null then return (v_done ->> 'id')::uuid; end if;
  end if;
  select * into v_target from public.members$n$],
  [$o$  insert into public.events$o$, $n$  if p_request_id is null then
    perform public.request_not_waiting(p_workspace_id, 'role_change', p_target_member_id, jsonb_build_object('make_admin', p_make_admin));
  end if;
  insert into public.events$n$],
  [$o$  return v_id;$o$, $n$  if p_request_id is not null then
    perform public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('id', v_id));
  end if;
  return v_id;$n$]], true);
revoke execute on function public.request_role_change(uuid, uuid, boolean, uuid) from public, anon;
grant execute on function public.request_role_change(uuid, uuid, boolean, uuid) to authenticated;

-- ── another subscription ────────────────────────────────────────────────────────────────────────────────────
select pg_temp.rewrite('public.request_subscription_change(uuid, integer)', array[
  [$o$p_pct integer)$o$, $n$p_pct integer, p_request_id uuid DEFAULT NULL::uuid)$n$],
  [$o$v_at jsonb;
begin$o$, $n$v_at jsonb; v_answer jsonb;
begin$n$],
  [$o$  v_payload := jsonb_build_object('member_id', p_member_id, 'before'$o$, $n$  if p_request_id is not null then
    v_answer := public.command_request_begin(v_m.workspace_id, p_request_id, 'request_subscription_change',
      md5(jsonb_build_array(auth.uid(), p_member_id, p_pct)::text));
    if v_answer is not null then return v_answer; end if;
  end if;
  v_payload := jsonb_build_object('member_id', p_member_id, 'before'$n$],
  [$o$    insert into public.events$o$, $n$    if p_request_id is null then
      perform public.request_not_waiting(v_m.workspace_id, 'subscription_change', p_member_id, jsonb_build_object('after', p_pct));
    end if;
    insert into public.events$n$],
  [$o$    return jsonb_build_object('pending', true, 'event_id', v_id);
$o$, $n$    v_answer := jsonb_build_object('pending', true, 'event_id', v_id);
    if p_request_id is not null then perform public.command_request_end(v_m.workspace_id, p_request_id, v_answer); end if;
    return v_answer;
$n$],
  [$o$  return jsonb_build_object('pending', false) || v_at;$o$, $n$  v_answer := jsonb_build_object('pending', false) || v_at;
  if p_request_id is not null then perform public.command_request_end(v_m.workspace_id, p_request_id, v_answer); end if;
  return v_answer;$n$]], true);
revoke execute on function public.request_subscription_change(uuid, integer, uuid) from public, anon;
grant execute on function public.request_subscription_change(uuid, integer, uuid) to authenticated;

-- ── a record of use to be taken out ─────────────────────────────────────────────────────────────────────────
select pg_temp.rewrite('public.request_usage_record_delete(uuid, text)', array[
  [$o$p_reason text DEFAULT ''::text)$o$, $n$p_reason text DEFAULT ''::text, p_request_id uuid DEFAULT NULL::uuid)$n$],
  [$o$v_has_policy boolean; v_event uuid;
begin$o$, $n$v_has_policy boolean; v_event uuid; v_done jsonb;
        v_digest text := md5(jsonb_build_array(auth.uid(), p_record_id, btrim(coalesce(p_reason, '')))::text);
begin$n$],
  [$o$  if v_rec.id is null then raise exception 'unknown usage record'; end if;
$o$, $n$  if v_rec.id is null then
    -- without a rule the first press took the record out: the same person, asking the same under the same id, gets its answer
    select r.outcome into v_done from public.command_request r
      join public.members m on m.workspace_id = r.workspace_id and m.user_id = auth.uid() and m.status = 'active'
     where r.request_id = p_request_id and r.command = 'request_usage_record_delete' and r.digest = v_digest;
    if v_done is not null then return (v_done ->> 'id')::uuid; end if;
    raise exception 'unknown usage record' using errcode = 'DKN02', detail = 'record';
  end if;
$n$],
  [$o$  v_has_policy := exists ($o$, $n$  if p_request_id is not null then
    v_done := public.command_request_begin(v_rec.workspace_id, p_request_id, 'request_usage_record_delete', v_digest);
    if v_done is not null then return (v_done ->> 'id')::uuid; end if;
  else
    perform public.request_not_waiting(v_rec.workspace_id, 'usage_record_delete', v_rec.member_id,
      jsonb_build_object('record_id', p_record_id, 'reason', btrim(coalesce(p_reason, ''))));
  end if;
  v_has_policy := exists ($n$],
  [$o$  return v_event;$o$, $n$  if p_request_id is not null then
    perform public.command_request_end(v_rec.workspace_id, p_request_id, jsonb_build_object('id', v_event));
  end if;
  return v_event;$n$]], true);
revoke execute on function public.request_usage_record_delete(uuid, text, uuid) from public, anon;
grant execute on function public.request_usage_record_delete(uuid, text, uuid) to authenticated;

-- ── a notice of an incident ─────────────────────────────────────────────────────────────────────────────────
select pg_temp.rewrite('public.record_privacy_incident(uuid, text, text)', array[
  [$o$p_note text DEFAULT ''::text)$o$, $n$p_note text DEFAULT ''::text, p_request_id uuid DEFAULT NULL::uuid)$n$],
  [$o$  v_told integer;
begin$o$, $n$  v_told integer;
  v_done jsonb;
begin$n$],
  [$o$  if p_kind is null or p_kind not in$o$, $n$  if p_request_id is not null then
    v_done := public.command_request_begin(p_workspace_id, p_request_id, 'record_privacy_incident',
      md5(jsonb_build_array(auth.uid(), p_kind, v_note)::text));
    if v_done is not null then return (v_done ->> 'told')::integer; end if;
  end if;
  if p_kind is null or p_kind not in$n$],
  [$o$  return v_told;$o$, $n$  if p_request_id is not null then
    perform public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('told', v_told));
  end if;
  return v_told;$n$]], true);
revoke execute on function public.record_privacy_incident(uuid, text, text, uuid) from public, anon;
grant execute on function public.record_privacy_incident(uuid, text, text, uuid) to authenticated;

select public.set_deskilo_schema_version(1582);
