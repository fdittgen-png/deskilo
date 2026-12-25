-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (both settings are off until a business turns them on; an app of the last release then shows the refusal and cannot
-- ask the second person)
--
-- A second person at the till. A business may ask for one before money is given back, or before a till is closed with a
-- cash difference: never (as delivered), always, or above a limit of its own. The second person enters their PIN at the
-- till of the one who asks. Where only one person holds the right, that person decides alone and the log says so.
--   settings                              counter.refund_second_person and counter.difference_second_person, each with its limit;
--                                         security.till_approval_minutes, how long an approval may be used.
--   counter_second_person_approvals       each approval asked for at the till, and each wrong PIN.
--   counter_approver_answer               the one check of an approver and their PIN, for discounts, refunds and closes.
--   counter_second_person                 whether the action may go through; the approval is used up in the same transaction.
--   counter_second_person_approvers_v1    whom the till may ask.
--   counter_second_person_approve_v1      the PIN of the second person, for one request and one amount.
--   counter_refund_v1, counter_invoice_payment_reverse_v1, counter_session_close_v1   take the approval as an optional
--                                         last parameter. A payment of an invoice taken back counts as a refund does.

-- ── settings ─────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('counter.refund_second_person', 'enum', '"off"'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, '["off","always","above"]'::jsonb, 'second person at the till', 'Whether a refund at the till needs a second person who enters their PIN: off = never, always = each refund, above = once more than the limit is given back for one sale, over all its corrections. A payment of an invoice taken back at the till counts as a refund.'),
('counter.refund_second_person_limit_minor', 'int', '0'::jsonb, 0, 100000000, 'currency units', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'second person at the till', 'With "above": the amount, in minor units of the business currency (cents), up to which money is given back for one sale without a second person. A refund of exactly this amount needs none.'),
('counter.difference_second_person', 'enum', '"off"'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, '["off","always","above"]'::jsonb, 'second person at the till', 'Whether a till closed with a cash difference needs a second person who enters their PIN: off = never, always = each difference, above = a difference larger than the limit, too much or too little.'),
('counter.difference_second_person_limit_minor', 'int', '0'::jsonb, 0, 100000000, 'currency units', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'second person at the till', 'With "above": the cash difference, in minor units of the business currency (cents), up to which a till is closed without a second person. A difference of exactly this amount needs none.'),
('security.till_approval_minutes', 'duration', '10'::jsonb, 1, 60, 'minutes', 'security', array['platform'], 'workspaceSettings', null, true, null, 'second person at the till', 'Minutes the approval of a second person for a refund or a cash difference at the till may be used.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── the approvals ────────────────────────────────────────────────────────────
-- amount_minor is what the person entered (the refund, or the counted cash); measured_minor is what the server compares
-- with the limit (all that is given back for the sale, or the difference with its sign). Both must still fit on use.
create table public.counter_second_person_approvals (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  action text not null check (action in ('refund', 'cash_difference')),
  receipt_id uuid references public.counter_receipts(id) on delete cascade,
  session_id uuid references public.counter_till_sessions(id) on delete cascade,
  request_id uuid not null,
  amount_minor bigint not null check (amount_minor >= 0),
  measured_minor bigint not null,
  approver_member_id uuid not null references public.members(id) on delete cascade,
  asked_by_member_id uuid not null references public.members(id) on delete cascade,
  outcome text not null check (outcome in ('approved', 'wrong_pin')),
  decided_at timestamptz not null default now(),
  used_at timestamptz,
  check (used_at is null or outcome = 'approved'),
  check (case action when 'refund' then receipt_id is not null and session_id is null
                     else session_id is not null and receipt_id is null end)
);
select public.ensure_system_columns('counter_second_person_approvals');
create index counter_second_person_approvals_receipt on public.counter_second_person_approvals (receipt_id);
create index counter_second_person_approvals_session on public.counter_second_person_approvals (session_id);
create index counter_second_person_approvals_pin on public.counter_second_person_approvals (approver_member_id, decided_at desc)
  where outcome = 'wrong_pin';
select public.ensure_table_guards('public.counter_second_person_approvals', array['viewFinances']);
-- a row holds the difference before the till is closed: only the functions below and the export read it
revoke all on table public.counter_second_person_approvals from public, anon, authenticated;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('counter_second_person_approvals', 'viewFinances');
-- END EXPORT TABLE ROWS

-- who agreed stays with the refund and with the closed till; who may read the row may read it
-- audience: all row readers
alter table public.counter_refunds
  add column approved_by_member_id uuid references public.members(id) on delete set null,
  add column decided_alone boolean not null default false;
alter table public.counter_payment_reversals
  add column approved_by_member_id uuid references public.members(id) on delete set null,
  add column decided_alone boolean not null default false;
alter table public.counter_till_sessions
  add column difference_approved_by_member_id uuid references public.members(id) on delete set null,
  add column difference_decided_alone boolean not null default false;

-- ── the helpers: nobody calls them but the functions below ───────────────────
-- What the PIN p_pin of the member p_approver_member_id answers for an approval that needs the right p_permission:
-- not_allowed, locked, wrong_pin or approved. The caller writes the row of the last two.
create function public.counter_approver_answer(p_workspace_id uuid, p_approver_member_id uuid, p_permission text, p_pin text)
returns text language plpgsql security definer set search_path to 'public' as $function$
declare
  v_approver public.members;
  v_pin_hash text;
  v_ok boolean;
  v_failures int := (public.setting_value(null, 'security.badge_lockout_failures') #>> '{}')::int;
  v_window int := (public.setting_value(null, 'security.badge_lockout_minutes') #>> '{}')::int;
  v_recent int;
  v_hour int;
  v_day int;
begin
  select * into v_approver from public.members m
   where m.id = p_approver_member_id and m.workspace_id = p_workspace_id and m.status = 'active';
  if v_approver.id is null or not public.member_has_permission(v_approver.id, p_permission) then
    return 'not_allowed';
  end if;
  -- one bcrypt operation for every attempt, a PIN set or not; the dummy is not a credential and matches nothing
  select k.pin_hash into v_pin_hash from public.account_badge_pins k where k.user_id = v_approver.user_id;
  v_ok := coalesce(extensions.crypt(coalesce(p_pin, ''), coalesce(nullif(v_pin_hash, ''),
    '$2a$10$2plMicy7EHI.UoIbbvMoN.1Qo8HHEaVimd3U1x43GzYgUfyETw.H.')) = v_pin_hash, false);
  -- the wrong PINs of this person, for every kind of approval and in every business, lock their approvals as a badge's
  -- lock it: the window, twice as many in an hour, three times as many in a day
  perform pg_advisory_xact_lock(hashtextextended('counter-discount-pin:' || v_approver.user_id::text, 0));
  select count(*) filter (where a.decided_at > now() - make_interval(mins => v_window)),
         count(*) filter (where a.decided_at > now() - make_interval(hours => 1)), count(*)
    into v_recent, v_hour, v_day
    from (select d.approver_member_id, d.decided_at from public.counter_discount_approvals d where d.outcome = 'wrong_pin'
          union all
          select s.approver_member_id, s.decided_at from public.counter_second_person_approvals s where s.outcome = 'wrong_pin') a
    join public.members m on m.id = a.approver_member_id
   where m.user_id = v_approver.user_id and a.decided_at > now() - make_interval(days => 1);
  if v_recent >= v_failures or v_hour >= 2 * v_failures or v_day >= 3 * v_failures then
    return 'locked';
  end if;
  return case when v_ok then 'approved' else 'wrong_pin' end;
end;
$function$;
revoke execute on function public.counter_approver_answer(uuid, uuid, text, text) from public, anon, authenticated;

-- The right the second person of p_action holds; an unknown action is refused.
create function public.counter_second_person_right(p_action text)
returns text language plpgsql immutable set search_path to 'public' as $function$
begin
  case p_action
    when 'refund' then return 'recordOutgoingPayments';
    when 'cash_difference' then return 'viewFinances';
    else perform public.refuse('DKL02', '{"reason": "second_person_shape"}'::jsonb, 'a second person approves a refund or a cash difference');
  end case;
  return null;
end;
$function$;
revoke execute on function public.counter_second_person_right(text) from public, anon, authenticated;

-- All that was given back for the sale that the correction p_correction corrects, over all its corrections.
create function public.counter_sale_given_back(p_correction public.counter_receipts)
returns bigint language sql stable security definer set search_path to 'public' as $function$
  select coalesce(sum(f.amount_minor), 0)::bigint
    from public.counter_refunds f join public.counter_receipts c on c.id = f.receipt_id
   where c.workspace_id = p_correction.workspace_id
     and (c.id = p_correction.id or c.corrects_receipt_id = p_correction.corrects_receipt_id);
$function$;
revoke execute on function public.counter_sale_given_back(public.counter_receipts) from public, anon, authenticated;

-- All that was given back at the till for the invoice p_invoice_id, over all its payments taken back.
create function public.counter_invoice_given_back(p_workspace_id uuid, p_invoice_id uuid)
returns bigint language sql stable security definer set search_path to 'public' as $function$
  select coalesce(sum(x.amount_minor), 0)::bigint from public.counter_payment_reversals x
   where x.workspace_id = p_workspace_id and x.invoice_id = p_invoice_id;
$function$;
revoke execute on function public.counter_invoice_given_back(uuid, uuid) from public, anon, authenticated;

-- Whether the member p_member_id may do p_action on p_subject_id now. {} when no second person is asked for,
-- {"approved_by": member} when the approval p_approval_id fits and is used up here, {"decided_alone": true} when nobody
-- else could approve, which the log records. Otherwise refused, without a figure.
create function public.counter_second_person(p_workspace_id uuid, p_member_id uuid, p_action text, p_subject_id uuid,
  p_request_id uuid, p_amount_minor bigint, p_measured_minor bigint, p_approval_id uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare
  v_key text := case p_action when 'refund' then 'counter.refund_second_person' else 'counter.difference_second_person' end;
  v_mode text := public.setting_value(p_workspace_id, v_key) #>> '{}';
  v_limit bigint := case when v_mode = 'above' then (public.setting_value(p_workspace_id, v_key || '_limit_minor') #>> '{}')::bigint end;
  v_approver uuid;
begin
  if v_mode is null or v_mode = 'off' or p_measured_minor = 0 or abs(p_measured_minor) <= v_limit then
    return '{}'::jsonb;
  end if;
  -- the update holds the row: a second request with the same approval waits here and then finds it used
  update public.counter_second_person_approvals a set used_at = now()
   where a.id = p_approval_id and a.workspace_id = p_workspace_id and a.outcome = 'approved' and a.used_at is null
     and a.decided_at > now() - make_interval(mins => (public.setting_value(null, 'security.till_approval_minutes') #>> '{}')::int)
     and a.action = p_action and coalesce(a.receipt_id, a.session_id) = p_subject_id and a.request_id = p_request_id
     and a.amount_minor = p_amount_minor and a.measured_minor = p_measured_minor and a.asked_by_member_id = p_member_id
  returning a.approver_member_id into v_approver;
  if v_approver is not null then
    return jsonb_build_object('approved_by', v_approver);
  end if;
  if public.may_decide_own(p_workspace_id, public.counter_second_person_right(p_action), p_member_id) in ('sole', 'test_side') then
    perform public.record_applied_event(p_workspace_id, 'sole_decision', p_member_id, p_member_id,
      jsonb_build_object('what', case p_action when 'refund' then 'till_refund' else 'cash_difference' end,
        'amount_cents', case p_action when 'refund' then p_amount_minor else p_measured_minor end,
        'measured_cents', abs(p_measured_minor),
        'currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id),
        'reference', case p_action when 'refund' then (select r.number from public.counter_receipts r where r.id = p_subject_id)
          else (select t.name from public.counter_till_sessions s join public.counter_tills t on t.id = s.till_id where s.id = p_subject_id) end,
        case p_action when 'refund' then 'receipt_id' else 'session_id' end, p_subject_id)
      || case when v_limit is not null then jsonb_build_object('limit_cents', v_limit) else '{}'::jsonb end
      || case when public.is_test_side(p_workspace_id) then '{"test_side": true}'::jsonb else '{}'::jsonb end);
    return '{"decided_alone": true}'::jsonb;
  end if;
  perform public.refuse('DKL24', jsonb_build_object('reason', 'second_person', 'action', p_action), 'a second person approves this at the till');
  return null;
end;
$function$;
revoke execute on function public.counter_second_person(uuid, uuid, text, uuid, uuid, bigint, bigint, uuid) from public, anon, authenticated;

-- The same for a refund, measured by all that is given back for the sale with it. The refunds of one sale wait for each
-- other, so that two at once do not both stay under the limit.
create function public.counter_refund_second_person(p_workspace_id uuid, p_member_id uuid, p_correction public.counter_receipts,
  p_request_id uuid, p_amount_minor bigint, p_approval_id uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
begin
  if coalesce(public.setting_value(p_workspace_id, 'counter.refund_second_person') #>> '{}', 'off') = 'off' then
    return '{}'::jsonb;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('counter-refund-sale:' || coalesce(p_correction.corrects_receipt_id, p_correction.id)::text, 0));
  return public.counter_second_person(p_workspace_id, p_member_id, 'refund', p_correction.id, p_request_id, p_amount_minor,
    public.counter_sale_given_back(p_correction) + p_amount_minor, p_approval_id);
end;
$function$;
revoke execute on function public.counter_refund_second_person(uuid, uuid, public.counter_receipts, uuid, bigint, uuid) from public, anon, authenticated;

-- What the till is told of p_second: who approved, by name, or that it was decided alone.
create function public.counter_second_person_told(p_second jsonb)
returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select case when p_second ? 'approved_by' then jsonb_build_object('approved_by',
                (select public.account_display_name(m.user_id) from public.members m where m.id = (p_second ->> 'approved_by')::uuid))
              else p_second end;
$function$;
revoke execute on function public.counter_second_person_told(jsonb) from public, anon, authenticated;

-- ── whom to ask, and their answer ────────────────────────────────────────────
-- The other members who may approve p_action, for the till to offer.
create function public.counter_second_person_approvers_v1(p_workspace_id uuid, p_action text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_me uuid := public.counter_till_or_finance_actor(p_workspace_id);
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object('member_id', h.member_id, 'name', h.name) order by h.name, h.member_id)
      from public.decision_holders(p_workspace_id, public.counter_second_person_right(p_action), v_me) h), '[]'::jsonb);
end;
$function$;
revoke execute on function public.counter_second_person_approvers_v1(uuid, text) from public, anon;
grant execute on function public.counter_second_person_approvers_v1(uuid, text) to authenticated;

-- The PIN of the second person p_approver_member_id for the request p_request_id: the refund of p_amount_minor on the
-- correction p_subject_id, the payment of an invoice p_subject_id taken back, or the close of the session p_subject_id counted at p_amount_minor. Answers the approval's id,
-- or not_allowed, wrong_pin or locked; never the difference, nor whether one was needed.
create function public.counter_second_person_approve_v1(p_workspace_id uuid, p_request_id uuid, p_action text, p_subject_id uuid,
  p_amount_minor bigint, p_approver_member_id uuid, p_pin text)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare
  v_right text;
  v_me uuid;
  v_receipt public.counter_receipts;
  v_session public.counter_till_sessions;
  v_measured bigint;
  v_answer text;
  v_id uuid;
begin
  if p_action = 'refund' then
    v_me := public.counter_actor(p_workspace_id);
    if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
      raise exception 'not allowed to give money back' using errcode = 'DKN01';
    end if;
  else
    v_me := public.counter_till_or_finance_actor(p_workspace_id);
  end if;
  -- only now: whoever may not ask learns nothing about which actions there are
  v_right := public.counter_second_person_right(p_action);
  if p_request_id is null or p_subject_id is null or p_approver_member_id is null or p_amount_minor is null
     or p_amount_minor < 0 or (p_action = 'refund' and p_amount_minor = 0) then
    perform public.refuse('DKL02', '{"reason": "second_person_shape"}'::jsonb, 'an approval names its request, what it is for, the amount and the second person');
  end if;
  if p_action = 'refund' then
    -- the receipt says what is given back: a correction pays back a sale, a payment of an invoice goes back whole
    select * into v_receipt from public.counter_receipts x where x.id = p_subject_id and x.workspace_id = p_workspace_id;
    if v_receipt.id is null or v_receipt.kind not in ('correction', 'payment') or v_receipt.state <> 'finalized'
       or (v_receipt.kind = 'payment' and (v_receipt.source_kind <> 'invoice' or v_receipt.corrects_receipt_id is not null)) then
      raise exception 'a refund follows a finalized correction or a payment of an invoice' using errcode = 'DKL04';
    end if;
    v_measured := case v_receipt.kind when 'payment' then public.counter_invoice_given_back(p_workspace_id, v_receipt.source_ref::uuid) + v_receipt.total_minor
                    else public.counter_sale_given_back(v_receipt) + p_amount_minor end;
  else
    select * into v_session from public.counter_till_sessions s where s.id = p_subject_id and s.workspace_id = p_workspace_id;
    if v_session.id is null or v_session.state <> 'open' then
      raise exception 'this session is not open' using errcode = 'DKL12',
        detail = jsonb_build_object('reason', case when v_session.id is null then 'session_unknown' else 'closed' end)::text;
    end if;
    if v_session.opened_by_member_id is distinct from v_me and not public.has_permission(p_workspace_id, 'viewFinances') then
      raise exception 'a session is closed by whoever opened it, or by someone who may see the finances' using errcode = 'DKN01';
    end if;
    v_measured := p_amount_minor - (public.counter_session_cash(v_session.id) ->> 'expected_minor')::bigint;
  end if;
  -- the second person is another account than the one who asks
  v_answer := case when exists (select 1 from public.members m where m.id = p_approver_member_id and m.user_id = auth.uid())
                then 'not_allowed'
                else public.counter_approver_answer(p_workspace_id, p_approver_member_id, v_right, p_pin) end;
  if v_answer in ('not_allowed', 'locked') then
    return jsonb_build_object('ok', false, 'reason', v_answer);
  end if;
  insert into public.counter_second_person_approvals (workspace_id, action, receipt_id, session_id, request_id, amount_minor,
                                                      measured_minor, approver_member_id, asked_by_member_id, outcome)
  values (p_workspace_id, p_action, v_receipt.id, v_session.id, p_request_id, p_amount_minor, v_measured,
          p_approver_member_id, v_me, v_answer)
  returning id into v_id;
  if v_answer <> 'approved' then
    return jsonb_build_object('ok', false, 'reason', 'wrong_pin');
  end if;
  return jsonb_build_object('ok', true, 'approval_id', v_id);
end;
$function$;
revoke execute on function public.counter_second_person_approve_v1(uuid, uuid, text, uuid, bigint, uuid, text) from public, anon;
grant execute on function public.counter_second_person_approve_v1(uuid, uuid, text, uuid, bigint, uuid, text) to authenticated;

-- ── the discount's approval goes through the same check of the PIN ───────────
-- its live definition (1055), the check of the approver and the PIN moved to counter_approver_answer
-- restates 1055
CREATE OR REPLACE FUNCTION public.counter_discount_approve_v1(p_workspace_id uuid, p_receipt_id uuid, p_expected_revision integer, p_item_id uuid, p_discount_percent text, p_approver_member_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_rec public.counter_receipts;
  v_pct numeric;
  v_answer text;
  v_id uuid;
  v_qty numeric;
begin
  v_me := public.counter_actor(p_workspace_id);
  if coalesce(p_discount_percent, '') !~ '^[0-9]{1,3}(\.[0-9]{1,2})?$' then
    perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is a percentage');
  end if;
  v_pct := p_discount_percent::numeric;
  if v_pct <= 0 or v_pct > 100 then
    perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is a percentage');
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
    raise exception 'this receipt is not an open draft' using errcode = 'DKL04';
  end if;
  -- the approval is for the sale the till shows: one that changed meanwhile is asked again
  if p_expected_revision is distinct from v_rec.revision then
    raise exception 'this receipt changed meanwhile' using errcode = 'DKL10';
  end if;
  -- the approval covers the quantity the sale holds of the item now, never more
  select sum(l.quantity) into v_qty from public.counter_receipt_lines l where l.receipt_id = v_rec.id and l.item_id = p_item_id;
  if v_qty is null or v_qty <= 0 then
    perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is taken off an item''s price');
  end if;
  v_answer := public.counter_approver_answer(p_workspace_id, p_approver_member_id, 'approveCounterDiscounts', p_pin);
  if v_answer in ('not_allowed', 'locked') then
    return jsonb_build_object('ok', false, 'reason', v_answer);
  end if;
  insert into public.counter_discount_approvals (workspace_id, receipt_id, receipt_revision, item_id, discount_percent,
                                                 quantity, approver_member_id, asked_by_member_id, outcome)
  values (p_workspace_id, v_rec.id, v_rec.revision, p_item_id, v_pct, v_qty, p_approver_member_id, v_me, v_answer)
  returning id into v_id;
  if v_answer <> 'approved' then
    return jsonb_build_object('ok', false, 'reason', 'wrong_pin');
  end if;
  return jsonb_build_object('ok', true, 'approval_id', v_id);
end;
$function$;

revoke execute on function public.counter_discount_approve_v1(uuid, uuid, int, uuid, text, uuid, text) from public, anon;
grant execute on function public.counter_discount_approve_v1(uuid, uuid, int, uuid, text, uuid, text) to authenticated;

-- ── the refund ───────────────────────────────────────────────────────────────
-- one function of this name, so that an app of the last release, which sends four names, still finds it
drop function public.counter_refund_v1(uuid, uuid, uuid, jsonb);
-- restates 1071: 8 of 81 lines change
CREATE OR REPLACE FUNCTION public.counter_refund_v1(p_workspace_id uuid, p_request_id uuid, p_correction_id uuid, p_refunds jsonb, p_approval_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_rec public.counter_receipts;
  v_t jsonb;
  v_sum bigint := 0;
  v_given bigint;
  v_part int;
  v_result jsonb;
  v_session uuid;
  v_till uuid;
  v_tse public.counter_tse_transactions;
  v_second jsonb;
begin
  v_me := public.counter_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'not allowed to give money back' using errcode = 'DKN01';
  end if;
  if p_request_id is null or p_correction_id is null or coalesce(jsonb_typeof(p_refunds), '') <> 'array' or jsonb_array_length(p_refunds) = 0 then
    perform public.refuse('DKL02', '{"reason": "refund_shape"}'::jsonb, 'a refund is recorded with a request id, the correction and its parts');
  end if;
  v_digest := md5(p_correction_id::text || '|' || p_refunds::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_refund', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_correction_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.kind <> 'correction' or v_rec.state <> 'finalized' then
    raise exception 'a refund follows a finalized correction' using errcode = 'DKL04';
  end if;
  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  for v_t in select value from jsonb_array_elements(p_refunds) loop
    if coalesce(v_t ->> 'kind', '') not in ('cash', 'other') or coalesce(v_t ->> 'amount_minor', '') !~ '^[0-9]{1,12}$' or (v_t ->> 'amount_minor')::bigint <= 0 then
      raise exception 'this refund is not taken here' using errcode = 'DKL06', detail = 'refund_part';
    end if;
    v_sum := v_sum + (v_t ->> 'amount_minor')::bigint;
  end loop;
  select coalesce(sum(r.amount_minor), 0), coalesce(max(r.part), 0) into v_given, v_part from public.counter_refunds r where r.receipt_id = v_rec.id;
  if v_given + v_sum > v_rec.total_minor then
    raise exception 'more is refunded than the correction credits' using errcode = 'DKL08',
      detail = jsonb_build_object('reason', 'refund_beyond', 'left', (v_rec.total_minor - v_given)::text)::text;
  end if;
  -- a second person where the business asks for one, decided before the TSE signs anything and before anything is written
  v_second := public.counter_refund_second_person(p_workspace_id, v_me, v_rec, p_request_id, v_sum, p_approval_id);
  -- #4614 -- under Germany's register obligation the money given back is signed by the TSE first: TRANSFER, CASH out of
  -- the drawer, NON_CASH another way; at the till of its cash, else of the original sale
  if public.counter_tse_required(p_workspace_id) then
    v_till := coalesce(
      (select nullif(x ->> 'till_id', '')::uuid from jsonb_array_elements(p_refunds) x
        where x ->> 'kind' = 'cash' and coalesce(x ->> 'till_id', '') <> '' limit 1),
      (select s.till_id from public.counter_receipts o
         join public.counter_till_sessions s on s.workspace_id = o.workspace_id and s.id = o.till_session_id
        where o.workspace_id = p_workspace_id and o.id = v_rec.corrects_receipt_id));
    v_tse := public.counter_tse_transfer_signed(p_workspace_id, p_request_id, v_till, public.counter_tse_transfer_data(
      (select jsonb_object_agg(g.kind, -g.total) from (
         select case when x ->> 'kind' = 'cash' then 'CASH' else 'NON_CASH' end kind, sum((x ->> 'amount_minor')::bigint)::bigint total
           from jsonb_array_elements(p_refunds) x group by 1) g), v_rec.currency));
  end if;
  for v_t in select value from jsonb_array_elements(p_refunds) loop
    v_part := v_part + 1;
    -- cash comes out of a drawer: with the sessions on, each cash part names a till that has an open session, share-locked
    v_session := null;
    if v_t ->> 'kind' = 'cash' and public.feature_effective(p_workspace_id, 'counterTillSessions') then
      v_session := public.counter_open_session(p_workspace_id, v_t ->> 'till_id');
    end if;
    insert into public.counter_refunds (workspace_id, receipt_id, part, kind, amount_minor, request_id, refunded_by_member_id, till_session_id, approved_by_member_id, decided_alone)
    values (p_workspace_id, v_rec.id, v_part, v_t ->> 'kind', (v_t ->> 'amount_minor')::bigint, p_request_id, v_me, v_session,
            (v_second ->> 'approved_by')::uuid, v_second ? 'decided_alone');
  end loop;
  v_result := jsonb_build_object('correction_id', v_rec.id, 'refunded_minor', (v_given + v_sum)::text, 'left_minor', (v_rec.total_minor - v_given - v_sum)::text, 'replayed', false)
    || public.counter_second_person_told(v_second);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_refund', v_digest, v_result);
end;
$function$;
revoke execute on function public.counter_refund_v1(uuid, uuid, uuid, jsonb, uuid) from public, anon;
grant execute on function public.counter_refund_v1(uuid, uuid, uuid, jsonb, uuid) to authenticated;

-- ── a payment of an invoice taken back at the till ───────────────────────────
-- one function of this name, as for the refund
drop function public.counter_invoice_payment_reverse_v1(uuid, uuid, uuid, uuid);
-- its live definition, which carries what 1191 changed in it
-- restates 1174: 9 of 182 lines change
CREATE OR REPLACE FUNCTION public.counter_invoice_payment_reverse_v1(p_workspace_id uuid, p_request_id uuid, p_till_session_id uuid, p_receipt_id uuid, p_approval_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_sess public.counter_till_sessions;
  v_op public.counter_country_operations;
  v_pay_rcpt public.counter_receipts;
  v_ledger public.ledger_entries;
  v_inv public.invoices;
  v_match public.invoice_matches;
  v_pay public.invoice_match_payments;
  v_rest public.invoice_match_payments;
  v_rest_id uuid;
  v_rest_at timestamptz;
  v_first uuid;
  v_event public.events;
  v_number text;
  v_today date;
  v_reversal_ledger uuid;
  v_reversal_event uuid := gen_random_uuid();
  v_receipt uuid;
  v_frozen jsonb;
  v_amount bigint;
  v_left bigint;
  v_second jsonb;
begin
  v_me := public.counter_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'not allowed to give money back' using errcode = 'DKN01';
  end if;
  if p_request_id is null or p_receipt_id is null then
    perform public.refuse('DKL02', '{"reason": "payment_reversal_shape"}'::jsonb,
      'a reversal of a payment is made with a request id and the payment''s receipt');
  end if;
  v_digest := md5(p_receipt_id::text || '|' || coalesce(p_till_session_id::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_invoice_payment_reverse', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- the country first, then the journal, then the drawer: the order of the payment itself (1171)
  v_op := public.counter_require_operation(p_workspace_id, 'settle_invoice');
  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  if public.feature_effective(p_workspace_id, 'counterIscaFr') then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'journal', 'operation', 'settle_invoice'),
      'a journalled till reverses no payment of an invoice yet');
  end if;
  -- #5016 -- the TSE signs the payment; its reversal is not signed yet, so none is made under the register obligation
  if public.counter_tse_required(p_workspace_id) then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse', 'operation', 'settle_invoice'),
      'a German till reverses no payment of an invoice yet');
  end if;
  v_sess := public.counter_payment_session(p_workspace_id, p_till_session_id);

  -- the payment receipt, then its invoice, its match and its part: the lock order of 0660
  select * into v_pay_rcpt from public.counter_receipts r
   where r.id = p_receipt_id and r.workspace_id = p_workspace_id for update;
  if v_pay_rcpt.id is null or v_pay_rcpt.kind <> 'payment' or v_pay_rcpt.state <> 'finalized'
     or v_pay_rcpt.corrects_receipt_id is not null or v_pay_rcpt.source_kind <> 'invoice' then
    raise exception 'this receipt is not a payment of an invoice' using errcode = 'DKL23', detail = 'not_payment';
  end if;
  if exists (select 1 from public.counter_payment_reversals x where x.payment_receipt_id = v_pay_rcpt.id) then
    raise exception 'this payment is already reversed' using errcode = 'DKL23', detail = 'reversed';
  end if;
  select * into v_ledger from public.ledger_entries le
   where le.id = (v_pay_rcpt.frozen #>> '{settles,ledger_id}')::uuid and le.workspace_id = p_workspace_id for update;
  select * into v_inv from public.invoices i
   where i.id = v_pay_rcpt.source_ref::uuid and i.workspace_id = p_workspace_id for update;
  select * into v_match from public.invoice_matches m where m.invoice_id = v_inv.id for update;
  select * into v_pay from public.invoice_match_payments p
   where p.invoice_id = v_inv.id and p.payment_ledger_id = v_ledger.id for update;
  if v_ledger.id is null or v_inv.id is null or v_match.invoice_id is null or v_pay.invoice_id is null then
    raise exception 'this payment no longer settles its invoice' using errcode = 'DKL23', detail = 'unlinked';
  end if;
  select * into v_event from public.events e where e.id = v_pay.event_id;
  if v_match.status is distinct from 'confirmed' or v_event.status is distinct from 'confirmed' then
    raise exception 'this payment awaits its validation: reject it there' using errcode = 'DKL23', detail = 'pending';
  end if;
  if v_pay.resolution = 'over_credit_note' or v_pay.credit_ledger_id is not null
     or v_match.credit_ledger_id is not null or v_match.writeoff_at is not null
     or v_inv.settled_by_invoice_id is not null then
    raise exception 'this payment did more than pay its invoice' using errcode = 'DKL23', detail = 'more_than_payment';
  end if;
  if v_match.paid_cents is distinct from
     (select sum(p.amount_cents) from public.invoice_match_payments p where p.invoice_id = v_inv.id) then
    raise exception 'the payments of this invoice do not add up to its match' using errcode = 'DKL23', detail = 'match_sum';
  end if;
  -- the latest other payment, by its booking date (0101, as 0660 reads it), is what the match is restated from; the
  -- invoice's first payment goes last
  select p.id into v_first from public.invoice_match_payments p where p.invoice_id = v_inv.id order by p.matched_at, p.id limit 1;
  select p.id, case when p.id = v_first then p.matched_at else coalesce(e.decided_at, p.matched_at) end
    into v_rest_id, v_rest_at
    from public.invoice_match_payments p left join public.events e on e.id = p.event_id
   where p.invoice_id = v_inv.id and p.payment_ledger_id <> v_ledger.id
   order by 2 desc, p.id desc limit 1;
  select * into v_rest from public.invoice_match_payments p where p.id = v_rest_id;
  if v_pay.id = v_first and v_rest_id is not null then
    raise exception 'reverse the later payments of this invoice first' using errcode = 'DKL23', detail = 'later_payments';
  end if;
  v_today := public.workspace_today(p_workspace_id);
  if public.book_period_closed(p_workspace_id, v_today)
     or public.book_period_closed(p_workspace_id, v_ledger.occurred_on)
     or public.book_period_closed(p_workspace_id, public.book_local_day(p_workspace_id, v_match.matched_at))
     or (v_rest.invoice_id is not null and public.book_period_closed(p_workspace_id, public.book_local_day(p_workspace_id, v_rest_at))) then
    raise exception 'this payment is dated inside a closed period of the books' using errcode = 'DKL23', detail = 'period_closed';
  end if;

  -- everything is accepted: the number, the offsetting entry, the record, then the part goes
  v_amount := v_pay_rcpt.total_minor;
  -- a second person where the business asks for one: asked before the number is taken, and refused without a figure;
  -- measured is all that goes back for the invoice, whose row is held
  v_second := public.counter_second_person(p_workspace_id, v_me, 'refund', v_pay_rcpt.id, p_request_id, v_amount,
    public.counter_invoice_given_back(p_workspace_id, v_inv.id) + v_amount, p_approval_id);
  v_number := public.next_document_number(p_workspace_id, 'receipt');
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
  values (p_workspace_id, v_ledger.member_id, 'charge', 'refund', v_ledger.amount_cents,
          'Till reversal ' || v_number || ' of payment ' || v_pay_rcpt.number, to_char(v_today, 'YYYY-MM'), v_today)
  returning id into v_reversal_ledger;
  -- the subject is the acting staff member (events_select lets a subject read its events), as 0660 records it
  insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
  values (v_reversal_event, p_workspace_id, 'invoice_payment_reversed', 'created', v_me, v_me,
          jsonb_build_object('invoice_id', v_inv.id, 'number', v_inv.number, 'payment_ledger_id', v_ledger.id,
                             'ledger_reversal_id', v_reversal_ledger, 'amount_cents', v_pay.amount_cents,
                             'resolution', v_pay.resolution, 'original_event_id', v_pay.event_id,
                             'receipt_id', v_pay_rcpt.id),
          'applied', now());
  delete from public.invoice_match_payments p where p.invoice_id = v_inv.id and p.payment_ledger_id = v_ledger.id;
  if v_rest.invoice_id is null then
    delete from public.invoice_matches m where m.invoice_id = v_inv.id;
  else
    update public.invoice_matches
       set paid_cents = paid_cents - v_pay.amount_cents,
           resolution = case when paid_cents - v_pay.amount_cents < v_inv.total_cents
                             then 'under_accepted' else v_rest.resolution end,
           note = coalesce(nullif(v_rest.note, ''), 'Till reversal ' || v_number),
           payment_ledger_id = v_rest.payment_ledger_id,
           event_id = v_rest.event_id,
           by_name = v_rest.by_name,
           matched_at = v_rest_at
     where invoice_id = v_inv.id;
  end if;
  v_left := public.invoice_still_due_cents(v_inv.id);

  v_frozen := jsonb_build_object(
    'version', 1, 'kind', 'payment', 'number', v_number, 'currency', v_pay_rcpt.currency, 'issued_at', now(), 'tax_point', v_today,
    'source', jsonb_build_object('kind', 'invoice', 'ref', v_inv.id),
    'reverses', jsonb_build_object('invoice_id', v_inv.id, 'invoice_number', v_inv.number, 'paid_minor', v_amount::text,
                                   'due_after_minor', v_left::text, 'ledger_id', v_ledger.id,
                                   'ledger_reversal_id', v_reversal_ledger, 'event_id', v_reversal_event),
    'totals', jsonb_build_object('total_minor', v_amount::text, 'tax_minor', '0'),
    'financial_subject_id', v_pay_rcpt.financial_subject_id,
    'operation', jsonb_build_object('country', v_op.country_code, 'operation', v_op.operation, 'regime', v_op.regime,
      'specification', v_op.specification, 'specification_version', v_op.specification_version,
      'effective_from', v_op.effective_from, 'adapter', v_op.adapter, 'confirmed', v_op.confirmed),
    'corrects', jsonb_build_object('receipt_id', v_pay_rcpt.id, 'number', v_pay_rcpt.number));
  insert into public.counter_receipts (workspace_id, state, kind, currency, financial_subject_id, source_kind, source_ref, number,
                                       frozen, total_minor, tax_minor, operation_id, fiscal_assumption, created_by_member_id,
                                       finalized_by_member_id, finalized_at, till_session_id, corrects_receipt_id)
  values (p_workspace_id, 'finalized', 'payment', v_pay_rcpt.currency, v_pay_rcpt.financial_subject_id, 'invoice', v_inv.id::text,
          v_number, v_frozen, v_amount, 0, v_op.id, v_op.regime, v_me, v_me, now(), v_sess.id, v_pay_rcpt.id)
  returning id into v_receipt;
  -- the same tenders, paid back
  insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at,
                                      recorded_by_member_id)
  select p_workspace_id, v_receipt, t.part, t.kind, t.amount_minor, 'accepted', p_request_id, now(), v_me
    from public.counter_tenders t where t.receipt_id = v_pay_rcpt.id and t.state = 'accepted' order by t.part;
  insert into public.counter_payment_reversals (workspace_id, payment_receipt_id, reversal_receipt_id, invoice_id,
                                                payment_ledger_id, ledger_reversal_id, reversal_event_id, amount_minor,
                                                request_id, actor_member_id, approved_by_member_id, decided_alone)
  values (p_workspace_id, v_pay_rcpt.id, v_receipt, v_inv.id, v_ledger.id, v_reversal_ledger, v_reversal_event, v_amount,
          p_request_id, v_me, (v_second ->> 'approved_by')::uuid, v_second ? 'decided_alone');
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_invoice_payment_reverse', v_digest, jsonb_build_object(
    'receipt_id', v_receipt, 'number', v_number, 'corrects_receipt_id', v_pay_rcpt.id, 'invoice_id', v_inv.id,
    'reversed_minor', v_amount::text, 'due_after_minor', v_left::text, 'replayed', false)
    || public.counter_second_person_told(v_second));
end
$function$;
revoke execute on function public.counter_invoice_payment_reverse_v1(uuid, uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.counter_invoice_payment_reverse_v1(uuid, uuid, uuid, uuid, uuid) to authenticated;

-- ── the close ────────────────────────────────────────────────────────────────
drop function public.counter_session_close_v1(uuid, uuid, uuid, bigint, jsonb, text, bigint, boolean, integer, bigint);
-- restates 0907 from its live definition, which carries what 1071 and 1177 changed in it
CREATE OR REPLACE FUNCTION public.counter_session_close_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_counted_minor bigint, p_denominations jsonb, p_difference_reason text, p_banked_minor bigint, p_closed_with_unsent boolean DEFAULT false, p_unsent_count integer DEFAULT NULL::integer, p_unsent_minor bigint DEFAULT NULL::bigint, p_approval_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_session public.counter_till_sessions;
  v_cash jsonb;
  v_diff bigint;
  v_by_denomination boolean;
  v_anyway boolean := coalesce(p_closed_with_unsent, false);
  v_result jsonb;
  v_second jsonb;
begin
  v_me := public.counter_till_or_finance_actor(p_workspace_id);
  if p_request_id is null or p_session_id is null or p_counted_minor is null or p_counted_minor < 0
     or coalesce(p_banked_minor, 0) < 0 or coalesce(p_banked_minor, 0) > p_counted_minor then
    perform public.refuse('DKL02', '{"reason": "close_shape"}'::jsonb, 'a session is closed with a request id, its counted amount and what is banked');
  end if;
  -- #4961: the unsent sales come with the exception only, as a count and its cash or as neither
  if (p_unsent_count is null) <> (p_unsent_minor is null)
     or (p_unsent_count is not null and (not v_anyway or p_unsent_count <= 0 or p_unsent_minor < 0)) then
    perform public.refuse('DKL02', '{"reason": "unsent_shape"}'::jsonb, 'a close anyway names the unsent sales by their number and cash, or neither');
  end if;
  v_by_denomination := coalesce((public.setting_value(p_workspace_id, 'counter.count_by_denomination') #>> '{}')::boolean, false);
  if v_by_denomination and public.counter_denominations_total(p_denominations) is distinct from p_counted_minor then
    raise exception 'the drawer is counted by denomination and adds up' using errcode = 'DKL13', detail = jsonb_build_object('reason', 'denominations')::text;
  end if;
  v_digest := md5(p_session_id::text || '|' || p_counted_minor::text || '|' || coalesce(p_denominations::text, '') || '|' || coalesce(p_difference_reason, '') || '|' || coalesce(p_banked_minor, 0)::text
    || case when v_anyway then '|anyway|' || coalesce(p_unsent_count::text, '') || '|' || coalesce(p_unsent_minor::text, '') else '' end);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_session_close', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- for update: a sale finalized in this session holds it for share, so it lands here only if it committed first
  select * into v_session from public.counter_till_sessions s where s.id = p_session_id and s.workspace_id = p_workspace_id for update;
  if v_session.id is null or v_session.state <> 'open' then
    raise exception 'this session is not open' using errcode = 'DKL12', detail = jsonb_build_object('reason', case when v_session.id is null then 'session_unknown' else 'closed' end)::text;
  end if;
  if v_session.opened_by_member_id is distinct from v_me and not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'a session is closed by whoever opened it, or by someone who may see the finances' using errcode = 'DKN01';
  end if;
  if v_anyway and not public.has_permission(p_workspace_id, 'manageSites') then
    raise exception 'a session is closed while sales wait on a device only by someone who manages the sites' using errcode = 'DKN01';
  end if;
  v_cash := public.counter_session_cash(v_session.id);
  v_diff := p_counted_minor - (v_cash ->> 'expected_minor')::bigint;
  if v_diff <> 0 and btrim(coalesce(p_difference_reason, '')) = '' then
    -- the figure is the expected cash seen through the counted one: only the finances are given it before the close is committed
    raise exception 'a difference is closed with its reason' using errcode = 'DKL13',
      detail = (jsonb_build_object('reason', 'difference_reason')
                || case when public.has_permission(p_workspace_id, 'viewFinances') then jsonb_build_object('difference_minor', v_diff::text) else '{}'::jsonb end)::text;
  end if;
  -- a second person where the business asks for one: the refusal says so without the figure
  v_second := public.counter_second_person(p_workspace_id, v_me, 'cash_difference', v_session.id, p_request_id, p_counted_minor, v_diff, p_approval_id);
  update public.counter_till_sessions set state = 'closed', closed_by_member_id = v_me, closed_at = now(), counted_minor = p_counted_minor,
         counted_denominations = case when v_by_denomination then p_denominations end, expected_minor = (v_cash ->> 'expected_minor')::bigint,
         difference_minor = v_diff, difference_reason = nullif(btrim(coalesce(p_difference_reason, '')), ''), banked_minor = coalesce(p_banked_minor, 0),
         unresolved_card_minor = (v_cash ->> 'unresolved_card_minor')::bigint,
         closed_with_unsent = v_anyway, unsent_count = p_unsent_count, unsent_minor = p_unsent_minor,
         difference_approved_by_member_id = (v_second ->> 'approved_by')::uuid, difference_decided_alone = v_second ? 'decided_alone'
   where id = v_session.id;
  v_result := jsonb_build_object('session_id', v_session.id, 'expected_minor', v_cash ->> 'expected_minor', 'counted_minor', p_counted_minor::text,
    'difference_minor', v_diff::text, 'banked_minor', coalesce(p_banked_minor, 0)::text, 'unresolved_card_minor', v_cash ->> 'unresolved_card_minor', 'replayed', false)
    || case when v_anyway then jsonb_build_object('closed_with_unsent', true, 'unsent_count', p_unsent_count::text, 'unsent_minor', p_unsent_minor::text) else '{}'::jsonb end
    || public.counter_second_person_told(v_second);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_session_close', v_digest, v_result);
end;
$function$;
revoke execute on function public.counter_session_close_v1(uuid, uuid, uuid, bigint, jsonb, text, bigint, boolean, integer, bigint, uuid) from public, anon;
grant execute on function public.counter_session_close_v1(uuid, uuid, uuid, bigint, jsonb, text, bigint, boolean, integer, bigint, uuid) to authenticated;

-- ── the day's report names who agreed to a difference ────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql immutable as $f$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$f$;
do $do$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.counter_day_close_v1'::regproc),
    $o$'unsent_minor', s.unsent_minor::text) else '{}'::jsonb end order by$o$,
    $n$'unsent_minor', s.unsent_minor::text) else '{}'::jsonb end
        || public.counter_second_person_told(case when s.difference_approved_by_member_id is not null
             then jsonb_build_object('approved_by', s.difference_approved_by_member_id)
             when s.difference_decided_alone then '{"decided_alone": true}'::jsonb else '{}'::jsonb end) order by$n$);
  if v_def is null then raise exception 'counter_day_close_v1: the text is not where it was' using errcode = 'DKG07'; end if;
  execute v_def;
end;
$do$;

select public.set_deskilo_schema_version(1372);
