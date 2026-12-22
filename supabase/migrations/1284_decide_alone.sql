-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no signature changes; purchase_obligation_json answers one key more, `own`. A refusal of one's own decision keeps its
--  words and carries the code DKX11 with who can decide; an app of the last release shows its own sentence for it.)
--
-- Whoever works alone finishes every task on bills and claims; as soon as a second person can decide, nobody decides
-- their own unless the business allows it up to an amount.
--
--   * decision_holders lists the other people who can decide: active members with a login who hold the right, read by
--     member_has_permission, which reads the roles as has_permission does for the caller. A person invited who has not
--     joined, a paused or former member, a member without a login and anybody of another business is not one.
--   * may_decide_own answers why a member may decide what is their own: `sole` when there is nobody else, `limit` when the
--     amount is below purchase.single_approval_below_units, null when neither. That limit is in the business's own currency:
--     outside the approval of a bill, a foreign amount is not measured against it. It says nothing about the right itself:
--     every function that asks it has checked the caller's right before.
--   * refuse_own_decision refuses with DKX11 {"problem":"self","who":[names],"more":n,"limit":units}.
--   * record_sole_decision writes the applied event `sole_decision`: who, what, how much, on which document.
--   * purchase_decision_state_v1 is what a bill's page asks, from every entrance: what the reader can do with it now, for
--     whom it waits, and the decisions taken alone.
--
-- The order of two actions at the same moment: each function counts the others in a statement of its own, after the locks
-- it takes on the business and on the document, so a right that was given before that moment counts. A right given after it
-- comes after the decision. Nothing waits for a lock of its own: giving a right never reads a decision.

-- ── 1. the event type ───────────────────────────────────────────────────────────────────────────────────────────────
do $types$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    select pg_get_constraintdef(oid) into v_def from pg_constraint
     where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
    if v_def is null or position('CHECK (' in v_def) <> 1 then
      raise exception 'the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
    end if;
    if position(quote_literal('sole_decision') in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'sole_decision'));
    end if;
  end loop;
end
$types$;

-- recorded once it is done, never waiting; read by whoever reads the money or decides it
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('sole_decision', false, '{viewFinances,approveExpenses}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- ── 2. who can decide ───────────────────────────────────────────────────────────────────────────────────────────────
-- The people of [p_workspace_id] other than [p_except] who can take a decision that asks for [p_permission], and for
-- [p_also] when the decision asks for a second right: active members with a login, by name.
create or replace function public.decision_holders(p_workspace_id uuid, p_permission text, p_except uuid,
  p_also text default null)
returns table(member_id uuid, name text) language sql stable security definer set search_path = public as $fn$
  select m.id, public.account_display_name(m.user_id)
    from public.members m
   where m.workspace_id = p_workspace_id and m.status = 'active' and m.user_id is not null
     and m.id is distinct from p_except
     and public.member_has_permission(m.id, p_permission)
     and (p_also is null or public.member_has_permission(m.id, p_also))
   order by 2, 1;
$fn$;
revoke execute on function public.decision_holders(uuid, text, uuid, text) from public, anon, authenticated;

-- Why the member [p_member_id] may take a decision on what is their own, asked with the right the decision needs:
--   sole   nobody else of the business can take it
--   limit  [p_gross_minor] is below the amount the business lets one person decide; a decision no amount allows passes none
--   null   neither: somebody else decides
-- The limit is an amount in the business's own currency. A caller names the currency of the document in [p_currency], and
-- a foreign amount is not measured against the limit: only being the only one who can lifts the rule then. The approval
-- of a bill names none, there the number alone is compared, as it always was. An assistant acting for a person never
-- decides that person's own. The caller's right is the caller's to check: a member who does not hold it
-- gets null here.
create or replace function public.may_decide_own(p_workspace_id uuid, p_permission text, p_member_id uuid,
  p_gross_minor bigint default null, p_currency text default null, p_also text default null)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_currency text;
begin
  if public.mcp_is_delegated()
     or not exists (select 1 from public.members m
                     where m.id = p_member_id and m.workspace_id = p_workspace_id and m.status = 'active')
     or not public.member_has_permission(p_member_id, p_permission)
     or (p_also is not null and not public.member_has_permission(p_member_id, p_also)) then
    return null;
  end if;
  if not exists (select 1 from public.decision_holders(p_workspace_id, p_permission, p_member_id, p_also)) then
    return 'sole';
  end if;
  select w.currency_code into v_currency from public.workspaces w where w.id = p_workspace_id;
  -- no rate is read here, so an amount in another currency says nothing about the limit
  if coalesce(p_currency, v_currency) = v_currency
     and p_gross_minor < public.purchase_own_limit_units(p_workspace_id) * power(10, public.currency_minor_digits(v_currency))::bigint then
    return 'limit';
  end if;
  return null;
end;
$fn$;
revoke execute on function public.may_decide_own(uuid, text, uuid, bigint, text, text) from public, anon, authenticated;

-- The amount, in whole currency units, below which the business lets one person decide their own; 0 allows none.
create or replace function public.purchase_own_limit_units(p_workspace_id uuid)
returns bigint language sql stable security definer set search_path = public as $fn$
  select coalesce((public.setting_value(p_workspace_id, 'purchase.single_approval_below_units') #>> '{}')::bigint, 0);
$fn$;
revoke execute on function public.purchase_own_limit_units(uuid) from public, anon, authenticated;

-- For whom a decision waits, as {who, more}: at most five names of the people who can take it, and how many more there
-- are (a person without a name counts among those). The names are the ones every member reads in the directory.
create or replace function public.decision_waits_for(p_workspace_id uuid, p_permission text, p_except uuid,
  p_also text default null)
returns jsonb language sql stable security definer set search_path = public as $fn$
  with held as (
    select h.name, row_number() over (order by h.name = '', h.name, h.member_id) as n
      from public.decision_holders(p_workspace_id, p_permission, p_except, p_also) h)
  select jsonb_build_object(
    'who', coalesce(jsonb_agg(held.name order by held.n) filter (where held.n <= 5 and held.name <> ''), '[]'::jsonb),
    'more', count(*) filter (where held.n > 5 or held.name = ''))
    from held;
$fn$;
revoke execute on function public.decision_waits_for(uuid, text, uuid, text) from public, anon, authenticated;

-- Refuses a decision on what is the caller's own: [p_message], with who can take it and, unless no amount lifts the
-- rule ([p_limit_counts] false), the amount the business allows now. An assistant is told no names.
create or replace function public.refuse_own_decision(p_workspace_id uuid, p_permission text, p_member_id uuid,
  p_message text, p_also text default null, p_limit_counts boolean default true)
returns void language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.refuse('DKX11',
    jsonb_build_object('problem', 'self')
      || case when public.mcp_is_delegated() then '{"who": [], "more": 0}'::jsonb
              else public.decision_waits_for(p_workspace_id, p_permission, p_member_id, p_also) end
      || case when p_limit_counts then jsonb_build_object('limit', public.purchase_own_limit_units(p_workspace_id))
              else '{}'::jsonb end,
    p_message);
end;
$fn$;
revoke execute on function public.refuse_own_decision(uuid, text, uuid, text, text, boolean) from public, anon, authenticated;

-- Records that [p_member_id] decided their own as the only one who can: [p_what] was done, for how much, on which
-- purchase document. The caller writes it once, in the transaction of the decision; a repeated request answers before it.
create or replace function public.record_sole_decision(p_workspace_id uuid, p_member_id uuid, p_what text,
  p_amount_minor bigint, p_currency text, p_purchase_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  perform public.record_applied_event(p_workspace_id, 'sole_decision', p_member_id, p_member_id,
    (select jsonb_build_object('what', p_what, 'amount_cents', p_amount_minor, 'currency', p_currency,
                               'purchase_id', p_purchase_id, 'reference', d.original_reference)
       from public.purchase_documents d where d.id = p_purchase_id and d.workspace_id = p_workspace_id));
end;
$fn$;
revoke execute on function public.record_sole_decision(uuid, uuid, text, bigint, text, uuid) from public, anon, authenticated;

-- The decisions somebody took alone on the document [p_purchase_id], newest first, as far as the caller reads such events.
create or replace function public.purchase_sole_decisions(p_workspace_id uuid, p_purchase_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', e.id, 'what', e.payload ->> 'what', 'amount_cents', (e.payload ->> 'amount_cents')::bigint,
           'currency', e.payload ->> 'currency', 'at', e.decided_at,
           'who', (select public.account_display_name(m.user_id) from public.members m where m.id = e.actor_member_id))
         order by e.decided_at desc, e.id), '[]'::jsonb)
    from public.events e
   where e.workspace_id = p_workspace_id and e.type = 'sole_decision'
     and e.payload ->> 'purchase_id' = p_purchase_id::text
     and public.event_readable(e.workspace_id, e.type, e.actor_member_id, e.subject_member_id);
$fn$;
revoke execute on function public.purchase_sole_decisions(uuid, uuid) from public, anon, authenticated;

-- What a payable tells its reader when the next step on it is a decision on what is their own, else null: `rule` is why
-- they may take it (may_decide_own), `offset_rule` the same for an offset, which asks for a second right, and who/more
-- for whom it waits when they may not. Own is the claim of the reader, the held bill they captured or sent, and the bill
-- they approved once the business wants another person to pay it.
create or replace function public.purchase_obligation_own(p_ob public.purchase_obligations)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_permission text := 'recordOutgoingPayments';
  v_amount bigint;
  v_rule text;
  v_checked bigint;
begin
  if p_ob.state = 'cancelled' or public.mcp_is_delegated() then return null; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_ob.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then return null; end if;
  if p_ob.creditor_member_id = v_me then
    v_amount := p_ob.amount_cents; -- the whole claim: a payment in parts is judged as one
  elsif p_ob.state = 'held' then
    if not exists (select 1 from public.purchase_documents d
                    where d.id = p_ob.purchase_id and v_me in (d.submitter_member_id, d.submitted_by_member_id)) then
      return null;
    end if;
    v_permission := 'approveExpenses';
    select coalesce(sum(l.gross_cents), 0)::bigint into v_amount
      from public.purchase_lines l where l.purchase_id = p_ob.purchase_id;
  elsif p_ob.creditor_kind = 'supplier' then
    v_checked := coalesce((public.setting_value(p_ob.workspace_id, 'purchase.payment_checker_from_units') #>> '{}')::bigint, 0);
    if v_checked = 0
       or p_ob.amount_cents < v_checked * power(10, public.currency_minor_digits(
            (select w.currency_code from public.workspaces w where w.id = p_ob.workspace_id)))::bigint
       or not exists (select 1 from public.purchase_documents d
                       where d.id = p_ob.purchase_id and d.decided_by_member_id = v_me) then
      return null;
    end if;
    -- no amount: what one person may approve does not lift the rule on who pays
  else
    return null;
  end if;
  v_rule := public.may_decide_own(p_ob.workspace_id, v_permission, v_me, v_amount, p_ob.currency);
  return jsonb_build_object('rule', v_rule,
      'offset_rule', case when p_ob.creditor_kind = 'member'
        then public.may_decide_own(p_ob.workspace_id, v_permission, v_me, v_amount, p_ob.currency, 'issueInvoices') end)
    || case when v_rule is null then public.decision_waits_for(p_ob.workspace_id, v_permission, v_me)
            else '{"who": [], "more": 0}'::jsonb end;
end;
$fn$;
revoke execute on function public.purchase_obligation_own(public.purchase_obligations) from public, anon, authenticated;

-- ── 3. what a bill's page asks ──────────────────────────────────────────────────────────────────────────────────────
-- What the reader can do now with the bill or credit note [p_purchase_id]: can_approve (for a credit note, apply it to its
-- bill), can_reject, whether it is their own and why they may decide it all the same (rule), and otherwise for whom it
-- waits (who, more). limit is the amount the business lets one person decide, may_set_limit whether the reader can change
-- it. history lists the decisions taken alone. Read by whoever reads the document: the people of the money and of
-- the purchases, whoever submitted it, and the approver while it waits for them.
create or replace function public.purchase_decision_state_v1(p_workspace_id uuid, p_purchase_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid;
  d public.purchase_documents;
  v_decides boolean;
  v_own boolean;
  v_open boolean;
  v_gross bigint;
  v_rule text;
  v_approve boolean;
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'purchases') then
    raise exception 'the decision on this document is not available' using errcode = 'DKN01';
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  select * into d from public.purchase_documents where id = p_purchase_id and workspace_id = p_workspace_id;
  v_decides := public.has_permission(p_workspace_id, 'approveExpenses');
  if v_me is null or d.id is null
     or not (public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'managePurchases')
             or coalesce(d.submitter_member_id = v_me, false)
             or (v_decides and exists (select 1 from public.purchase_approval_eligible(p_workspace_id, v_me) e where e.id = d.id))) then
    raise exception 'the decision on this document is not available' using errcode = 'DKN01';
  end if;
  v_open := (d.kind = 'bill' and d.state = 'pending') or (d.kind = 'credit_note' and d.state = 'draft');
  v_own := coalesce(d.submitter_member_id = v_me, false) or coalesce(d.submitted_by_member_id = v_me, false);
  if v_open and v_own and v_decides then
    select coalesce(sum(l.gross_cents), 0)::bigint into v_gross from public.purchase_lines l where l.purchase_id = d.id;
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, v_gross,
      case when d.kind = 'credit_note' then d.currency end); -- each as the function that decides it asks
  end if;
  v_approve := v_open and v_decides and (not v_own or v_rule is not null);
  return jsonb_build_object(
      'purchase_id', d.id, 'revision', d.revision, 'own', v_own, 'rule', v_rule, 'can_approve', v_approve,
      'can_reject', d.kind = 'bill' and v_open and v_decides and (not v_own or coalesce(v_rule = 'sole', false)),
      'limit', public.purchase_own_limit_units(p_workspace_id),
      'may_set_limit', v_open and v_own and v_decides and public.has_permission(p_workspace_id, 'manageBilling')
                       and public.feature_effective(p_workspace_id, 'configurableSettings')
                       -- the limit would not help a credit note in another currency
                       and (d.kind = 'bill' or d.currency = (select w.currency_code from public.workspaces w where w.id = p_workspace_id)),
      'history', public.purchase_sole_decisions(p_workspace_id, d.id))
    || case when v_open and not v_approve then public.decision_waits_for(p_workspace_id, 'approveExpenses', v_me)
            else '{"who": [], "more": 0}'::jsonb end;
end;
$fn$;
revoke execute on function public.purchase_decision_state_v1(uuid, uuid) from public, anon;
grant execute on function public.purchase_decision_state_v1(uuid, uuid) to authenticated;

-- ── 4. the decisions that ask it ────────────────────────────────────────────────────────────────────────────────────
-- restates 0654: 10 of 21 lines change
-- The bills a member can decide now, their own among them when they are the only one who can.
CREATE OR REPLACE FUNCTION public.purchase_approval_eligible(p_workspace_id uuid, p_member_id uuid)
 RETURNS TABLE(id uuid, created_datetime timestamp with time zone, revision integer, can_approve boolean, can_reject boolean, gross_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- whether the member is the only one who can decide is asked once, not for every bill of theirs
  with alone as materialized (
    select coalesce(public.may_decide_own(p_workspace_id, 'approveExpenses', p_member_id) = 'sole', false) as sole)
  select d.id, d.created_datetime, d.revision, rule.may_approve, not maker.is_maker or alone.sole, totals.gross_cents
    from alone
    cross join public.purchase_documents d
    cross join lateral (select coalesce(sum(l.gross_cents), 0)::bigint as gross_cents
                          from public.purchase_lines l where l.purchase_id = d.id) totals
    cross join lateral (select coalesce(d.submitter_member_id = p_member_id, false)
                               or coalesce(d.submitted_by_member_id = p_member_id, false) as is_maker) maker
    cross join lateral (select case when not maker.is_maker or alone.sole then true
                                    else public.may_decide_own(p_workspace_id, 'approveExpenses', p_member_id,
                                                               totals.gross_cents) is not null end as may_approve) rule
   where d.workspace_id = p_workspace_id and d.kind = 'bill' and d.state = 'pending' and rule.may_approve
$function$;

-- restates 0468: 12 of 117 lines change
-- Whoever sent the bill decides it while nobody else can, and that is recorded.
CREATE OR REPLACE FUNCTION public.decide_purchase_v1(p_workspace_id uuid, p_purchase_id uuid, p_revision integer, p_approve boolean, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  d public.purchase_documents;
  v_gross bigint;
  v_supplier jsonb;
  v_obligation uuid;
  v_result jsonb;
  v_rule text;
begin
  -- Hold the authorization rows for the entire decision transaction. A
  -- revocation and this command serialize on the rows they both update.
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception using errcode = '42501', message = 'purchase decision is not available';
  end if;
  perform 1 from public.workspaces w where w.id = p_workspace_id for share;
  if not found then
    raise exception using errcode = '42501', message = 'purchase decision is not available';
  end if;
  -- The member UPDATE lock also conflicts with the immediate FK KEY SHARE
  -- acquired when a new custom-role assignment is inserted. This prevents a
  -- newly granted role from appearing after the assignment lock scan.
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id
    and m.user_id = auth.uid() for update;
  if v_me is null then
    raise exception using errcode = '42501', message = 'purchase decision is not available';
  end if;
  -- member_custom_permissions reads every role assignment for this member.
  -- Lock definitions first (role deletion cascades to assignments), then
  -- assignments, in a deterministic order before evaluating permission.
  perform r.id from public.workspace_roles r
    join public.workspace_role_members rm on rm.role_id = r.id
   where rm.member_id = v_me order by r.id for share of r;
  perform rm.id from public.workspace_role_members rm
   where rm.member_id = v_me order by rm.id for share;
  if public.feature_effective(p_workspace_id, 'purchases') is not true
      or not coalesce(public.has_permission(p_workspace_id, 'approveExpenses'), false) then
    raise exception using errcode = '42501', message = 'purchase decision is not available';
  end if;
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.has_permission(p_workspace_id, 'approveExpenses') then
    raise exception 'you may not decide purchases';
  end if;
  v_digest := md5(v_me::text || p_purchase_id::text || coalesce(p_revision, 0)::text
                  || coalesce(p_approve, false)::text || btrim(coalesce(p_reason, '')));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'decide', v_digest);
  if v_done is not null then return v_done; end if;

  select * into d from public.purchase_documents
   where id = p_purchase_id and workspace_id = p_workspace_id for update;
  if d.id is null then raise exception 'unknown purchase'; end if;
  if d.kind <> 'bill' then raise exception 'only a supplier bill is decided here'; end if;
  if d.state <> 'pending' then raise exception 'only a purchase awaiting approval is decided'; end if;
  if d.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if d.submitter_member_id = v_me or d.submitted_by_member_id = v_me then
    select coalesce(sum(l.gross_cents), 0)::bigint into v_gross from public.purchase_lines l where l.purchase_id = d.id;
    -- the amount the business allows covers an approval alone: rejecting one's own is for whoever is alone
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, case when p_approve then v_gross end);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
        'another person must decide a purchase you submitted');
    end if;
  end if;
  if p_approve is null then raise exception 'approve or reject'; end if;
  if not p_approve and btrim(coalesce(p_reason, '')) = '' then
    raise exception 'state why it is rejected';
  end if;

  if p_approve then
    select coalesce(sum(gross_cents), 0) into v_gross
      from public.purchase_lines where purchase_id = d.id;
    select jsonb_build_object('supplier_id', s.id, 'supplier_number', s.supplier_number,
                              'name', s.name, 'tax_identifier', s.tax_identifier,
                              'street', s.street, 'postal_code', s.postal_code,
                              'city', s.city, 'country_code', s.country_code,
                              'bank_revision', s.bank_revision)
      into v_supplier from public.suppliers s
     where s.id = d.supplier_id and s.workspace_id = d.workspace_id;
    if v_supplier is null then raise exception 'unknown supplier'; end if;
    update public.purchase_documents
       set state = 'approved', decided_by_member_id = v_me, decided_at = now(),
           supplier_snapshot = v_supplier,
           recipient_snapshot = (select jsonb_build_object('workspace_id', w.id, 'name', w.name,
                                        'country_code', w.country_code)
                                   from public.workspaces w where w.id = d.workspace_id)
     where id = d.id;
    insert into public.purchase_obligations
      (workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency, due_on)
    values (d.workspace_id, d.id, 'supplier', d.supplier_id, v_gross, d.currency, d.due_on)
    returning id into v_obligation;
    -- #4968: a bill whose amount differs from the goods accepted beyond the tolerance stands held
    perform public.purchase_variance_hold(v_obligation);
  else
    update public.purchase_documents
       set state = 'rejected', decided_by_member_id = v_me, decided_at = now(),
           decision_reason = left(btrim(p_reason), 300)
     where id = d.id;
  end if;
  if v_rule = 'sole' then
    perform public.record_sole_decision(p_workspace_id, v_me, case when p_approve then 'bill_approved' else 'bill_rejected' end, v_gross, d.currency, d.id);
  end if;
  v_result := jsonb_build_object('purchase_id', d.id,
    'state', case when p_approve then 'approved' else 'rejected' end,
    'obligation_id', v_obligation);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'decide', v_digest, v_result);
end;
$function$;

-- restates 1152: 14 of 63 lines change
-- The held bill of whoever sent it.
CREATE OR REPLACE FUNCTION public.release_purchase_hold_v1(p_workspace_id uuid, p_obligation_id uuid, p_revision integer, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  o public.purchase_obligations;
  d public.purchase_documents;
  v_result jsonb;
  v_rule text;
  v_gross bigint;
begin
  v_me := public.command_actor(p_workspace_id, 'approveExpenses', 'purchases',
    'releasing a held payable is not available', 'releasing a held payable is not available');
  if p_request_id is null then
    perform public.refuse('DKX11', '{"problem": "request"}'::jsonb, 'a release has its request id');
  end if;
  if btrim(coalesce(p_reason, '')) = '' then
    perform public.refuse('DKX11', '{"problem": "reason"}'::jsonb, 'state why the held payable is released');
  end if;
  v_digest := md5(v_me::text || p_obligation_id::text || coalesce(p_revision, 0)::text || btrim(p_reason));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'release_hold', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into o from public.purchase_obligations
   where id = p_obligation_id and workspace_id = p_workspace_id for update;
  if o.id is null then
    perform public.refuse('DKX11', '{"problem": "unknown"}'::jsonb, 'unknown payable');
  end if;
  if o.state <> 'held' then
    perform public.refuse('DKD01', jsonb_build_object('state', o.state), 'this payable is not held');
  end if;
  if o.revision <> coalesce(p_revision, 0) then
    raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', o.revision)::text;
  end if;
  -- four eyes, as decide_purchase_v1: whoever captured or sent the bill releases it only below the amount the business
  -- allows, or while nobody else may
  select * into d from public.purchase_documents where id = o.purchase_id and workspace_id = p_workspace_id;
  if d.submitter_member_id = v_me or d.submitted_by_member_id = v_me then
    select coalesce(sum(l.gross_cents), 0)::bigint into v_gross from public.purchase_lines l where l.purchase_id = d.id;
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, v_gross, d.currency);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
        'another person releases a bill you submitted');
    end if;
  end if;
  update public.purchase_obligations
     set state = 'open', release_reason = left(btrim(p_reason), 300), released_by_member_id = v_me,
         released_at = now(), revision = revision + 1
   where id = o.id;
  if v_rule = 'sole' then
    perform public.record_sole_decision(p_workspace_id, v_me, 'hold_released', v_gross, d.currency, d.id);
  end if;
  select jsonb_build_object('obligation', public.purchase_obligation_json(po)) into v_result
    from public.purchase_obligations po where po.id = o.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'release_hold', v_digest, v_result);
end;
$function$;

-- restates 0470: 10 of 98 lines change
-- The credit note of whoever captured it.
CREATE OR REPLACE FUNCTION public.apply_supplier_credit_note_v1(p_workspace_id uuid, p_credit_id uuid, p_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  d public.purchase_documents;
  b public.purchase_documents;
  o public.purchase_obligations;
  v_amount bigint;
  v_paid bigint;
  v_alloc uuid;
  v_result jsonb;
  v_rule text;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.feature_effective(p_workspace_id, 'purchases') then
    raise exception 'purchases are switched off in this space';
  end if;
  if not public.has_permission(p_workspace_id, 'approveExpenses') then
    raise exception 'you may not decide purchases';
  end if;
  v_digest := md5(v_me::text || p_credit_id::text || coalesce(p_revision, 0)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'apply_credit', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into d from public.purchase_documents
   where id = p_credit_id and workspace_id = p_workspace_id for update;
  if d.id is null then raise exception 'unknown purchase'; end if;
  if d.kind <> 'credit_note' then raise exception 'only a credit note is applied to a bill'; end if;
  if d.state <> 'draft' then raise exception 'this credit note is already decided' using errcode = 'DKD01'; end if;
  if d.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if d.submitter_member_id = v_me then
    select coalesce(sum(l.gross_cents), 0)::bigint into v_amount from public.purchase_lines l where l.purchase_id = d.id;
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, v_amount, d.currency);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
        'another person must apply a credit note you captured');
    end if;
  end if;
  if d.original_document_id is null then raise exception 'name the bill this credit note reverses'; end if;
  if d.supplier_id is null then raise exception 'a credit note needs its supplier'; end if;

  select * into b from public.purchase_documents
   where id = d.original_document_id and workspace_id = p_workspace_id;
  if b.id is null or b.kind <> 'bill' or b.state <> 'approved' then
    raise exception 'the bill must be approved first';
  end if;
  if b.supplier_id is distinct from d.supplier_id then
    raise exception 'the credit note and its bill have the same supplier';
  end if;
  if b.currency <> d.currency then raise exception 'the credit note is in the currency of its bill'; end if;
  select * into o from public.purchase_obligations
   where purchase_id = b.id and workspace_id = p_workspace_id and creditor_kind = 'supplier'
   for update;
  if o.id is null then raise exception 'the bill has no payable'; end if;
  if o.state <> 'open' then raise exception 'this payable is not open'; end if;

  select coalesce(sum(gross_cents), 0) into v_amount
    from public.purchase_lines where purchase_id = d.id;
  if v_amount <= 0 then raise exception 'a credit note needs an amount'; end if;
  select coalesce(sum(a.amount_cents), 0) into v_paid
    from public.purchase_settlement_allocations a
   where a.workspace_id = o.workspace_id and a.obligation_id = o.id;
  if v_amount > o.amount_cents - v_paid then
    raise exception 'the credit note exceeds what remains of the payable';
  end if;

  update public.purchase_documents
     set state = 'approved', decided_by_member_id = v_me, decided_at = now(),
         submitted_by_member_id = d.submitter_member_id,
         supplier_snapshot = b.supplier_snapshot, recipient_snapshot = b.recipient_snapshot
   where id = d.id;
  insert into public.purchase_settlement_allocations
    (workspace_id, obligation_id, kind, amount_cents, credit_document_id,
     request_id, actor_member_id)
  values (o.workspace_id, o.id, 'credit', v_amount, d.id, p_request_id, v_me)
  returning id into v_alloc;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_rule = 'sole' then
    perform public.record_sole_decision(p_workspace_id, v_me, 'credit_applied', v_amount, d.currency, d.id);
  end if;

  select public.purchase_obligation_json(po) into v_result
    from public.purchase_obligations po where po.id = o.id;
  v_result := jsonb_build_object('allocation_id', v_alloc, 'purchase_id', d.id,
                                 'state', 'approved', 'obligation', v_result);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'apply_credit', v_digest, v_result);
end;
$function$;

-- restates 0469: 11 of 128 lines change
-- A member's own claim offset against their invoice.
CREATE OR REPLACE FUNCTION public.offset_member_claim_v1(p_workspace_id uuid, p_obligation_id uuid, p_invoice_id uuid, p_amount_cents bigint, p_revision integer, p_request_id uuid, p_note text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  o public.purchase_obligations;
  c public.ledger_entries;
  i public.invoices;
  v_match public.invoice_matches;
  v_paid bigint;
  v_due bigint;
  v_resolution text;
  v_note text := btrim(coalesce(p_note, ''));
  v_payment_ledger uuid;
  v_ledger uuid;
  v_alloc uuid;
  v_applied jsonb;
  v_result jsonb;
  v_rule text;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'you may not record outgoing payments';
  end if;
  v_digest := md5(v_me::text || p_obligation_id::text || p_invoice_id::text
                  || coalesce(p_amount_cents, 0)::text || coalesce(p_revision, 0)::text || v_note);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'offset', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into o from public.purchase_obligations
   where id = p_obligation_id and workspace_id = p_workspace_id for update;
  if o.id is null then raise exception 'unknown obligation'; end if;
  if o.creditor_kind <> 'member' then raise exception 'only a member''s claim is offset'; end if;
  -- the amount compared is the whole claim, so that a payment in parts is judged as one; an offset also settles an
  -- invoice, so only a person who holds both rights could do it instead
  if o.creditor_member_id = v_me then
    v_rule := public.may_decide_own(p_workspace_id, 'recordOutgoingPayments', v_me, o.amount_cents, o.currency, 'issueInvoices');
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'recordOutgoingPayments', v_me,
        'another person must offset your own claim', p_also => 'issueInvoices');
    end if;
  end if;
  if o.state <> 'open' then raise exception 'this claim is not open'; end if;
  if o.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if coalesce(p_amount_cents, 0) <= 0 then raise exception 'the amount must be positive'; end if;
  if p_amount_cents > 2147483647 then raise exception 'the amount is too large'; end if;
  if o.legacy_member_credit_id is null then
    raise exception 'the credit of this claim is not identified; review it first';
  end if;
  select * into c from public.ledger_entries where id = o.legacy_member_credit_id;
  v_applied := public.purchase_obligation_invoice(o);
  if v_applied is not null then raise exception 'this claim is already applied to an invoice'; end if;

  select * into i from public.invoices
   where id = p_invoice_id and workspace_id = p_workspace_id;
  if i.id is null or i.member_id <> o.creditor_member_id then
    raise exception 'an invoice of the same member';
  end if;
  if i.currency <> o.currency then raise exception 'an invoice in the currency of the claim'; end if;
  if i.voided_at is not null or i.total_cents <= 0 then
    raise exception 'an open invoice to settle';
  end if;
  if i.settled_by_invoice_id is not null then raise exception 'an open invoice to settle'; end if;
  select * into v_match from public.invoice_matches where invoice_id = i.id;
  v_due := i.total_cents - coalesce(v_match.paid_cents, 0);
  if v_match.invoice_id is not null and
     (v_match.status <> 'confirmed' or v_match.resolution <> 'under_accepted'
      or v_match.writeoff_at is not null) then
    raise exception 'an open invoice to settle';
  end if;
  if p_amount_cents > v_due then raise exception 'the amount exceeds what the invoice still owes'; end if;
  select coalesce(sum(a.amount_cents), 0) into v_paid
    from public.purchase_settlement_allocations a
   where a.workspace_id = o.workspace_id and a.obligation_id = o.id;
  if p_amount_cents > o.amount_cents - v_paid then
    raise exception 'the amount exceeds what remains of the claim';
  end if;
  v_resolution := case when p_amount_cents = v_due then 'exact' else 'under_accepted' end;
  if v_resolution = 'under_accepted' and v_note = '' then
    v_note := 'part offset against an expense claim';
  end if;

  -- 1. the claim falls by the offset, like a cash payment
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period,
     occurred_on, vat_percent)
  values (o.workspace_id, o.creditor_member_id, 'charge', 'reimbursement', p_amount_cents::int,
          left('Offset against ' || i.number, 200), c.period, null, 0)
  returning id into v_ledger;
  -- 2. a registered payment of the same amount, matched to the invoice
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
  values (o.workspace_id, o.creditor_member_id, 'credit', 'payment', p_amount_cents::int,
          left('Offset of an expense claim against ' || i.number, 200),
          to_char(now(), 'YYYY-MM'), null)
  returning id into v_payment_ledger;
  perform public.match_invoice(i.id, v_payment_ledger, v_resolution, v_note);
  if not exists (select 1 from public.invoice_matches im
                  where im.invoice_id = i.id and im.status = 'confirmed') then
    raise exception 'a validation policy holds invoice payments; the offset is refused';
  end if;
  -- 3. the allocation, and the claim moves on
  insert into public.purchase_settlement_allocations
    (workspace_id, obligation_id, kind, amount_cents, invoice_id, ledger_entry_id,
     request_id, actor_member_id)
  values (o.workspace_id, o.id, 'offset', p_amount_cents, i.id, v_ledger, p_request_id, v_me)
  returning id into v_alloc;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_rule = 'sole' then
    perform public.record_sole_decision(p_workspace_id, v_me, 'claim_offset', p_amount_cents, o.currency, o.purchase_id);
  end if;

  select public.purchase_obligation_json(po) into v_result
    from public.purchase_obligations po where po.id = o.id;
  v_result := jsonb_build_object('allocation_id', v_alloc, 'invoice_id', i.id,
                                 'resolution', v_resolution, 'obligation', v_result);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'offset', v_digest, v_result);
end;
$function$;

-- restates 0467: 10 of 106 lines change
-- The payment of a member's own claim.
CREATE OR REPLACE FUNCTION public.record_member_reimbursement_v1(p_workspace_id uuid, p_obligation_id uuid, p_amount_cents bigint, p_revision integer, p_request_id uuid, p_paid_on date, p_method text DEFAULT 'bank_transfer'::text, p_reference text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  o public.purchase_obligations;
  c public.ledger_entries;
  v_tz text;
  v_paid bigint;
  v_payment uuid;
  v_ledger uuid;
  v_alloc uuid;
  v_result jsonb;
  v_rule text;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'you may not record outgoing payments';
  end if;
  v_digest := md5(v_me::text || p_obligation_id::text || coalesce(p_amount_cents, 0)::text
                  || coalesce(p_revision, 0)::text || coalesce(p_paid_on::text, '')
                  || coalesce(p_method, '') || coalesce(p_reference, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'reimburse', v_digest);
  if v_done is not null then return v_done; end if;

  -- The same lock the invoice issue takes: a payment and an invoice of this
  -- workspace never interleave their reads of the member account.
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into o from public.purchase_obligations
   where id = p_obligation_id and workspace_id = p_workspace_id for update;
  if o.id is null then raise exception 'unknown obligation'; end if;
  if o.creditor_kind <> 'member' then
    raise exception 'a supplier is paid once its bill can be submitted';
  end if;
  -- the amount compared is the whole claim, so that a payment in parts is judged as one
  if o.creditor_member_id = v_me then
    v_rule := public.may_decide_own(p_workspace_id, 'recordOutgoingPayments', v_me, o.amount_cents, o.currency);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'recordOutgoingPayments', v_me,
        'another person must record the payment of your own claim');
    end if;
  end if;
  if o.state <> 'open' then raise exception 'this claim is not open'; end if;
  if o.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if coalesce(p_amount_cents, 0) <= 0 then raise exception 'the amount must be positive'; end if;
  if coalesce(p_method, '') not in ('bank_transfer', 'cash', 'card', 'other') then
    raise exception 'unknown payment method';
  end if;
  if p_paid_on is null then raise exception 'state the date the money was paid'; end if;
  select w.timezone into v_tz from public.workspaces w where w.id = p_workspace_id;
  if p_paid_on > (now() at time zone coalesce(nullif(v_tz, ''), 'UTC'))::date then
    raise exception 'a payment dated in the future is not a payment yet';
  end if;
  if o.legacy_member_credit_id is null then
    raise exception 'the credit of this claim is not identified; review it first';
  end if;
  select * into c from public.ledger_entries where id = o.legacy_member_credit_id;
  if public.purchase_obligation_invoice(o) is not null then
    raise exception 'this claim is already applied to an invoice';
  end if;
  select coalesce(sum(a.amount_cents), 0) into v_paid
    from public.purchase_settlement_allocations a
   where a.workspace_id = o.workspace_id and a.obligation_id = o.id;
  if p_amount_cents > o.amount_cents - v_paid then
    raise exception 'the amount exceeds what remains of the claim';
  end if;
  if p_amount_cents > 2147483647 then raise exception 'the amount is too large'; end if;

  insert into public.outgoing_payments
    (workspace_id, payee_kind, payee_member_id, currency, amount_cents, method,
     reported_paid_on, reference, state, actor_member_id, request_id)
  values (o.workspace_id, 'member', o.creditor_member_id, o.currency, p_amount_cents,
          p_method, p_paid_on, left(coalesce(p_reference, ''), 200), 'reported', v_me, p_request_id)
  returning id into v_payment;
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period,
     occurred_on, vat_percent)
  values (o.workspace_id, o.creditor_member_id, 'charge', 'reimbursement', p_amount_cents::int,
          left(coalesce(nullif(p_reference, ''), c.description), 200), c.period, p_paid_on, 0)
  returning id into v_ledger;
  insert into public.purchase_settlement_allocations
    (workspace_id, obligation_id, payment_id, kind, amount_cents, ledger_entry_id,
     request_id, actor_member_id)
  values (o.workspace_id, o.id, v_payment, 'payment', p_amount_cents, v_ledger,
          p_request_id, v_me)
  returning id into v_alloc;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_rule = 'sole' then
    perform public.record_sole_decision(p_workspace_id, v_me, 'claim_paid', p_amount_cents, o.currency, o.purchase_id);
  end if;

  select public.purchase_obligation_json(po) into v_result
    from public.purchase_obligations po where po.id = o.id;
  v_result := jsonb_build_object('payment_id', v_payment, 'allocation_id', v_alloc,
                                 'obligation', v_result);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'reimburse', v_digest, v_result);
end;
$function$;

-- restates 0468: 10 of 82 lines change
-- The reversal of a payment of a member's own claim.
CREATE OR REPLACE FUNCTION public.reverse_purchase_allocation_v1(p_workspace_id uuid, p_allocation_id uuid, p_revision integer, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  a public.purchase_settlement_allocations;
  o public.purchase_obligations;
  c public.ledger_entries;
  v_ledger uuid;
  v_alloc uuid;
  v_result jsonb;
  v_rule text;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'you may not record outgoing payments';
  end if;
  if btrim(coalesce(p_reason, '')) = '' then raise exception 'state why it is reversed'; end if;
  v_digest := md5(v_me::text || p_allocation_id::text || coalesce(p_revision, 0)::text
                  || btrim(p_reason));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'reverse', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into a from public.purchase_settlement_allocations
   where id = p_allocation_id and workspace_id = p_workspace_id;
  if a.id is null then raise exception 'unknown allocation'; end if;
  select * into o from public.purchase_obligations
   where id = a.obligation_id and workspace_id = p_workspace_id for update;
  if a.kind <> 'payment' then raise exception 'only a payment can be reversed'; end if;
  -- the amount compared is the whole claim, so that a payment in parts is judged as one
  if o.creditor_member_id = v_me then
    v_rule := public.may_decide_own(p_workspace_id, 'recordOutgoingPayments', v_me, o.amount_cents, o.currency);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'recordOutgoingPayments', v_me,
        'another person must reverse the payment of your own claim');
    end if;
  end if;
  if o.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if exists (select 1 from public.purchase_settlement_allocations r
              where r.original_allocation_id = a.id) then
    raise exception 'this payment is already reversed';
  end if;
  if o.creditor_kind = 'member' and public.purchase_obligation_invoice(o) is not null then
    raise exception 'this claim is already applied to an invoice';
  end if;
  if o.creditor_kind = 'member' then
    select * into c from public.ledger_entries where id = o.legacy_member_credit_id;
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period,
       occurred_on, vat_percent)
    values (o.workspace_id, o.creditor_member_id, 'credit', 'reimbursement', a.amount_cents::int,
            left(btrim(p_reason), 200), c.period, null, 0)
    returning id into v_ledger;
  end if;
  insert into public.purchase_settlement_allocations
    (workspace_id, obligation_id, payment_id, kind, amount_cents, original_allocation_id,
     ledger_entry_id, reason, request_id, actor_member_id)
  values (o.workspace_id, o.id, a.payment_id, 'reversal', -a.amount_cents, a.id,
          v_ledger, left(btrim(p_reason), 300), p_request_id, v_me)
  returning id into v_alloc;
  update public.outgoing_payments set state = 'reversed', revision = revision + 1
   where id = a.payment_id;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_rule = 'sole' then
    perform public.record_sole_decision(p_workspace_id, v_me, 'payment_reversed', a.amount_cents, o.currency, o.purchase_id);
  end if;

  select public.purchase_obligation_json(po) into v_result
    from public.purchase_obligations po where po.id = o.id;
  v_result := jsonb_build_object('allocation_id', v_alloc, 'obligation', v_result);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'reverse', v_digest, v_result);
end;
$function$;

-- restates 0468: 10 of 95 lines change
-- A payment recorded by whoever approved the bill.
CREATE OR REPLACE FUNCTION public.record_supplier_payment_v1(p_workspace_id uuid, p_obligation_id uuid, p_amount_cents bigint, p_revision integer, p_request_id uuid, p_paid_on date, p_method text DEFAULT 'bank_transfer'::text, p_reference text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  o public.purchase_obligations;
  v_tz text;
  v_paid bigint;
  v_payment uuid;
  v_alloc uuid;
  v_result jsonb;
  v_rule text;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'you may not record outgoing payments';
  end if;
  v_digest := md5(v_me::text || p_obligation_id::text || coalesce(p_amount_cents, 0)::text
                  || coalesce(p_revision, 0)::text || coalesce(p_paid_on::text, '')
                  || coalesce(p_method, '') || coalesce(p_reference, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'pay_supplier', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into o from public.purchase_obligations
   where id = p_obligation_id and workspace_id = p_workspace_id for update;
  if o.id is null then raise exception 'unknown obligation'; end if;
  if o.creditor_kind <> 'supplier' then
    raise exception 'a member is reimbursed through the claim';
  end if;
  -- #4968: nothing is paid on a payable held for a variance until it is released
  if o.state = 'held' then
    perform public.refuse('DKX10', jsonb_build_object('obligation_id', o.id, 'hold_reason', o.hold_reason),
      'this payable is held until a person who approves expenses releases it');
  end if;
  if o.state <> 'open' then raise exception 'this payable is not open'; end if;
  if coalesce((public.setting_value(p_workspace_id, 'purchase.payment_checker_from_units') #>> '{}')::bigint, 0) > 0
     and o.amount_cents >= (public.setting_value(p_workspace_id, 'purchase.payment_checker_from_units') #>> '{}')::bigint * power(10, public.currency_minor_digits((select w.currency_code from public.workspaces w where w.id = p_workspace_id)))::bigint
     and exists (select 1 from public.purchase_documents pd
                  where pd.id = o.purchase_id and pd.decided_by_member_id = v_me) then
    -- the business's own rule: the amount somebody may approve alone does not lift it, being the only one who can does
    v_rule := public.may_decide_own(p_workspace_id, 'recordOutgoingPayments', v_me);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'recordOutgoingPayments', v_me,
        'another person than the approver records the payments of a payable this size', p_limit_counts => false);
    end if;
  end if;
  if o.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if coalesce(p_amount_cents, 0) <= 0 then raise exception 'the amount must be positive'; end if;
  if coalesce(p_method, '') not in ('bank_transfer', 'cash', 'card', 'other') then
    raise exception 'unknown payment method';
  end if;
  if p_paid_on is null then raise exception 'state the date the money was paid'; end if;
  select w.timezone into v_tz from public.workspaces w where w.id = p_workspace_id;
  if p_paid_on > (now() at time zone coalesce(nullif(v_tz, ''), 'UTC'))::date then
    raise exception 'a payment dated in the future is not a payment yet';
  end if;
  select coalesce(sum(a.amount_cents), 0) into v_paid
    from public.purchase_settlement_allocations a
   where a.workspace_id = o.workspace_id and a.obligation_id = o.id;
  if p_amount_cents > o.amount_cents - v_paid then
    raise exception 'the amount exceeds what remains of the payable';
  end if;
  if p_amount_cents > 2147483647 then raise exception 'the amount is too large'; end if;

  insert into public.outgoing_payments
    (workspace_id, payee_kind, payee_supplier_id, currency, amount_cents, method,
     reported_paid_on, reference, state, actor_member_id, request_id)
  values (o.workspace_id, 'supplier', o.creditor_supplier_id, o.currency, p_amount_cents,
          p_method, p_paid_on, left(coalesce(p_reference, ''), 200), 'reported', v_me, p_request_id)
  returning id into v_payment;
  insert into public.purchase_settlement_allocations
    (workspace_id, obligation_id, payment_id, kind, amount_cents, request_id, actor_member_id)
  values (o.workspace_id, o.id, v_payment, 'payment', p_amount_cents, p_request_id, v_me)
  returning id into v_alloc;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_rule = 'sole' then
    perform public.record_sole_decision(p_workspace_id, v_me, 'bill_paid', p_amount_cents, o.currency, o.purchase_id);
  end if;

  select public.purchase_obligation_json(po) into v_result
    from public.purchase_obligations po where po.id = o.id;
  v_result := jsonb_build_object('payment_id', v_payment, 'allocation_id', v_alloc,
                                 'obligation', v_result);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'pay_supplier', v_digest, v_result);
end;
$function$;

-- restates 1152: 1 of 57 lines change
-- A payable says whether its next step is the reader's own decision, and who else can take it.
CREATE OR REPLACE FUNCTION public.purchase_obligation_json(p_ob purchase_obligations)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv jsonb := public.purchase_obligation_invoice(p_ob);
  v_paid bigint;
  v_applied bigint;
begin
  select coalesce(sum(a.amount_cents), 0) into v_paid
    from public.purchase_settlement_allocations a
   where a.workspace_id = p_ob.workspace_id and a.obligation_id = p_ob.id;
  v_applied := case when v_inv is null then 0 else p_ob.amount_cents - v_paid end;
  return jsonb_build_object(
    'id', p_ob.id, 'purchase_id', p_ob.purchase_id,
    'creditor_kind', p_ob.creditor_kind,
    'creditor_id', coalesce(p_ob.creditor_member_id, p_ob.creditor_supplier_id),
    'amount_cents', p_ob.amount_cents, 'currency', p_ob.currency,
    'due_on', p_ob.due_on, 'state', p_ob.state, 'hold_reason', p_ob.hold_reason,
    'hold_expected_cents', p_ob.hold_expected_cents,
    'release_reason', p_ob.release_reason, 'released_at', p_ob.released_at,
    'revision', p_ob.revision,
    'paid_cents', v_paid,
    'creditor_name', (select s.name from public.suppliers s
                       where s.workspace_id = p_ob.workspace_id and s.id = p_ob.creditor_supplier_id),
    'mine', exists (select 1 from public.members m
                     where m.workspace_id = p_ob.workspace_id and m.id = p_ob.creditor_member_id
                       and m.user_id = auth.uid()),
    'own', public.purchase_obligation_own(p_ob),
    'applied_cents', v_applied,
    'remaining_cents', case when p_ob.state = 'cancelled' then 0
                            else p_ob.amount_cents - v_paid - v_applied end,
    'applied_invoice', v_inv,
    'allocations', coalesce((select jsonb_agg(jsonb_build_object(
        'id', a.id, 'kind', a.kind, 'amount_cents', a.amount_cents,
        'payment_id', a.payment_id, 'original_allocation_id', a.original_allocation_id,
        'paid_on', coalesce(p.reported_paid_on,
                            (a.created_datetime at time zone 'UTC')::date),
        'method', case when a.kind in ('offset', 'credit') then a.kind else p.method end,
        'reference', case a.kind
                       when 'offset' then (select i.number from public.invoices i
                                            where i.id = a.invoice_id)
                       when 'credit' then (select d.original_reference
                                             from public.purchase_documents d
                                            where d.id = a.credit_document_id)
                       else p.reference end,
        'reversed', exists (select 1 from public.purchase_settlement_allocations r
                             where r.original_allocation_id = a.id))
        order by a.created_datetime, a.id)
        from public.purchase_settlement_allocations a
        left join public.outgoing_payments p
          on p.workspace_id = a.workspace_id and p.id = a.payment_id
       where a.workspace_id = p_ob.workspace_id and a.obligation_id = p_ob.id), '[]'::jsonb));
end;
$function$;

select public.set_deskilo_schema_version(1284);
