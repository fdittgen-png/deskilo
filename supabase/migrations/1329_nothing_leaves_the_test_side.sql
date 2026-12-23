-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no signature an app calls changes. An app of the last release shows a practice mail as sent, with the address it went
--  to; it reads the new reason 'test_side' as no reason and still offers its plain button, because the page says that the
--  decision can be taken.)
--
-- What is tried on the test side of a business stays there, and its owner can try everything alone.
--
--   * outgoing_recipient: from the test side a mail goes to the sign-in address of whoever sends it, never to the customer
--     or the supplier. The attempt stores the address and that it was replaced, so a repeated call answers both as they
--     were, also when the business changed its side meanwhile. A missing address of the customer is refused as before.
--   * may_decide_own answers 'test_side' for the owner of a business that only ever was a test side, when neither 'sole'
--     nor 'limit' does. Everything that decides one's own purchase takes it and keeps it in the history.
--   * request_decided_alone and request_has_its_yeses: there the owner's own request needs their yes alone.
--   * workspaces.live_since: a business that was live keeps asking its second person, also after it was switched to test.
--   * record_sole_decision writes that it was the test side.
--   * the directory of the messenger says which side a business is, and lists a pair once.
--
-- The live side answers and refuses as before.

-- ── which side ──────────────────────────────────────────────────────────────────────────────────────────────────────
create or replace function public.is_test_side(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path to 'public'
as $function$
  select exists (select 1 from public.workspaces w where w.id = p_workspace_id and w.environment = 'dev');
$function$;
revoke execute on function public.is_test_side(uuid) from public, anon, authenticated;
comment on function public.is_test_side(uuid) is
  'Whether the business is a test side: what is done there is practice and reaches nobody outside.';

-- ── a business that was live ────────────────────────────────────────────────────────────────────────────────────────
-- A business that was live keeps asking its second person, also after it was switched to test.
alter table public.workspaces add column if not exists live_since timestamptz;
comment on column public.workspaces.live_since is
  'Since when the business was live for the first time; empty for a side that only ever was a test side. Kept by a trigger, never emptied.';
-- A change of the side was never recorded, so a test side of today counts as one that was live and goes on asking its
-- second person; only one that stands beside a live side in its pair is known to have been a test side from the start.
update public.workspaces w set live_since = w.created_at
 where w.environment = 'prod'
    or not exists (select 1 from public.workspaces t where t.pair_id = w.pair_id and t.id <> w.id and t.environment = 'prod');

create or replace function public.workspaces_keep_live_since()
returns trigger language plpgsql set search_path to 'public'
as $function$
begin
  -- only the side itself says it: a value somebody writes is never taken over, on an insert neither
  new.live_since := case when tg_op = 'UPDATE' then old.live_since end;
  if new.live_since is null and new.environment = 'prod' then
    new.live_since := now();
  end if;
  return new;
end;
$function$;
revoke execute on function public.workspaces_keep_live_since() from public, anon, authenticated;
comment on function public.workspaces_keep_live_since() is
  'Keeps since when a business was live: set the first time it is, and never changed after that.';
create trigger workspaces_keep_live_since before insert or update on public.workspaces
  for each row execute function public.workspaces_keep_live_since();

create or replace function public.practises_alone(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path to 'public'
as $function$
  select exists (select 1 from public.workspaces w where w.id = p_workspace_id and w.environment = 'dev' and w.live_since is null);
$function$;
revoke execute on function public.practises_alone(uuid) from public, anon, authenticated;
comment on function public.practises_alone(uuid) is
  'Whether the business only ever was a test side: there its owner takes the second decision too.';

create or replace function public.outgoing_recipient(p_workspace_id uuid, p_recipient text, out address text, out replaced boolean)
language plpgsql stable security definer set search_path to 'public'
as $function$
begin
  address := p_recipient;
  replaced := false;
  -- without an address on file there is nothing to replace: practice is refused where the live side would be
  if p_recipient is null or not public.is_test_side(p_workspace_id) then
    return;
  end if;
  replaced := true;
  address := (select nullif(btrim(u.email), '') from auth.users u
               where u.id = auth.uid()
                 and u.email ~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$'
                 and u.email !~ '[\r\n]');
end;
$function$;
revoke execute on function public.outgoing_recipient(uuid, text) from public, anon, authenticated;
comment on function public.outgoing_recipient(uuid, text) is
  'Where a mail to a customer or supplier goes: to them from the live side, to the sign-in address of whoever sends it from the test side. An empty address means that the sender has none: nothing leaves.';

-- ── a mail keeps where it went ──────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers
alter table public.invoice_email_sends add column recipient_replaced boolean not null default false;
comment on column public.invoice_email_sends.recipient_replaced is
  'Begun on the test side: the address is that of the sender, not of the customer.';
alter table public.reminder_email_sends add column recipient_replaced boolean not null default false;
comment on column public.reminder_email_sends.recipient_replaced is
  'Begun on the test side: the address is that of the sender, not of the customer.';
alter table public.purchase_order_sends add column recipient_replaced boolean not null default false;
comment on column public.purchase_order_sends.recipient_replaced is
  'Begun on the test side: the address is that of the sender, not of the supplier.';

-- restates 0730
create or replace function public.invoice_email_send_json(p_send uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', s.id, 'invoice_id', s.invoice_id, 'kind', s.kind,
    'state', s.state, 'recipient', s.recipient, 'recipient_replaced', s.recipient_replaced, 'language', s.language,
    'provider_id', s.provider_id, 'reason', s.reason,
    'created_at', s.created_datetime, 'finished_at', s.finished_at)
    from public.invoice_email_sends s where s.id = p_send;
$function$;
revoke execute on function public.invoice_email_send_json(uuid) from public, anon;

-- restates 0726
create or replace function public.reminder_email_send_json(p_send uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', s.id, 'invoice_id', s.invoice_id, 'level', s.level,
    'state', s.state, 'recipient', s.recipient, 'recipient_replaced', s.recipient_replaced, 'language', s.language,
    'provider_id', s.provider_id, 'reason', s.reason,
    'created_at', s.created_datetime, 'finished_at', s.finished_at)
    from public.reminder_email_sends s where s.id = p_send;
$function$;
revoke execute on function public.reminder_email_send_json(uuid) from public, anon;

-- restates 0683
create or replace function public.purchase_order_send_json(p_send uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', s.id, 'order_id', s.order_id, 'state', s.state,
    'recipient', s.recipient, 'recipient_replaced', s.recipient_replaced, 'provider_id', s.provider_id, 'reason', s.reason,
    'created_at', s.created_datetime, 'finished_at', s.finished_at)
    from public.purchase_order_sends s where s.id = p_send;
$function$;
revoke execute on function public.purchase_order_send_json(uuid) from public, anon;

-- The text of a function with one passage replaced; an error when the passage is not there exactly once.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception 'an anchor is not found exactly once: %', p_old using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text;
  v_name text;
begin
  -- the invoice and the reminder: one address of the customer, asked for in one line
  foreach v_name in array array['public.begin_invoice_email_v1(uuid, uuid, text, text, uuid)',
                                'public.begin_reminder_email_v1(uuid, uuid, integer, text, uuid)'] loop
    v_def := pg_get_functiondef(v_name::regprocedure);
    v_def := pg_temp.anchor_replace(v_def, '  v_recipient text;', E'  v_recipient text;\n  v_replaced boolean;');
    v_def := pg_temp.anchor_replace(v_def, '  v_recipient := public.invoice_customer_email(p_invoice_id);',
      E'  select o.address, o.replaced into v_recipient, v_replaced\n'
      '    from public.outgoing_recipient(p_workspace_id, public.invoice_customer_email(p_invoice_id)) o;');
    v_def := pg_temp.anchor_replace(v_def, ' recipient, language,', ' recipient, recipient_replaced, language,');
    v_def := pg_temp.anchor_replace(v_def, ' v_recipient, p_language,', ' v_recipient, v_replaced, p_language,');
    execute v_def;
  end loop;

  v_def := pg_get_functiondef('public.begin_purchase_order_send_v1(uuid, uuid, integer, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, '  v_send public.purchase_order_sends;',
    E'  v_send public.purchase_order_sends;\n  v_recipient text;\n  v_replaced boolean;');
  v_def := pg_temp.anchor_replace(v_def, '  if not exists (select 1 from public.purchase_order_mail_settings m',
    E'  select o.address, o.replaced into v_recipient, v_replaced\n'
    '    from public.outgoing_recipient(p_workspace_id, btrim(v_order.recipient_email)) o;\n'
    '  if v_recipient is null then\n'
    '    raise exception ''the order names no address to e-mail it to'' using errcode = ''22023'';\n'
    '  end if;\n'
    '  if not exists (select 1 from public.purchase_order_mail_settings m');
  v_def := pg_temp.anchor_replace(v_def, ' order_id, recipient, actor_member_id)', ' order_id, recipient, recipient_replaced, actor_member_id)');
  v_def := pg_temp.anchor_replace(v_def, ' btrim(v_order.recipient_email), v_me)', ' v_recipient, v_replaced, v_me)');
  execute v_def;
end
$patch$;

-- ── one's own purchase ──────────────────────────────────────────────────────────────────────────────────────────────
-- restates 1295
create or replace function public.may_decide_own(p_workspace_id uuid, p_permission text, p_member_id uuid, p_gross_minor bigint default null, p_currency text default null, p_also text default null)
returns text language plpgsql stable security definer set search_path to 'public'
as $function$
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
  -- somebody else would decide it live; where one only ever practised, the owner takes that second decision too
  if public.practises_alone(p_workspace_id)
     and exists (select 1 from public.members m where m.id = p_member_id and m.is_owner) then
    return 'test_side';
  end if;
  return null;
end;
$function$;
revoke execute on function public.may_decide_own(uuid, text, uuid, bigint, text, text) from public, anon;

do $patch$
declare v_name text;
begin
  foreach v_name in array array[
    'public.decide_purchase_v1(uuid, uuid, integer, boolean, text, uuid)',
    'public.apply_supplier_credit_note_v1(uuid, uuid, integer, uuid)',
    'public.release_purchase_hold_v1(uuid, uuid, integer, text, uuid)',
    'public.record_supplier_payment_v1(uuid, uuid, bigint, integer, uuid, date, text, text)',
    'public.record_member_reimbursement_v1(uuid, uuid, bigint, integer, uuid, date, text, text)',
    'public.offset_member_claim_v1(uuid, uuid, uuid, bigint, integer, uuid, text)',
    'public.reverse_purchase_allocation_v1(uuid, uuid, integer, text, uuid)'] loop
    execute pg_temp.anchor_replace(pg_get_functiondef(v_name::regprocedure),
      '  if v_rule = ''sole'' then', '  if v_rule in (''sole'', ''test_side'') then');
  end loop;
end
$patch$;

-- restates 1295
create or replace function public.purchase_approval_eligible(p_workspace_id uuid, p_member_id uuid)
 RETURNS TABLE(id uuid, created_datetime timestamp with time zone, revision integer, can_approve boolean, can_reject boolean, gross_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- whether the member may decide any bill of their own, being the only one who can or the owner on the test side, is
  -- asked once, not for every bill of theirs: without an amount the limit of the business is no answer
  with alone as materialized (
    select public.may_decide_own(p_workspace_id, 'approveExpenses', p_member_id) is not null as any_amount)
  select d.id, d.created_datetime, d.revision, rule.may_approve, not maker.is_maker or alone.any_amount, totals.gross_cents
    from alone
    cross join public.purchase_documents d
    cross join lateral (select coalesce(sum(l.gross_cents), 0)::bigint as gross_cents
                          from public.purchase_lines l where l.purchase_id = d.id) totals
    cross join lateral (select coalesce(d.submitter_member_id = p_member_id, false)
                               or coalesce(d.submitted_by_member_id = p_member_id, false) as is_maker) maker
    cross join lateral (select case when not maker.is_maker or alone.any_amount then true
                                    else public.may_decide_own(p_workspace_id, 'approveExpenses', p_member_id,
                                                               totals.gross_cents) is not null end as may_approve) rule
   where d.workspace_id = p_workspace_id and d.kind = 'bill' and d.state = 'pending' and rule.may_approve
$function$;
revoke execute on function public.purchase_approval_eligible(uuid, uuid) from public, anon;

-- restates 1295
create or replace function public.purchase_decision_state_v1(p_workspace_id uuid, p_purchase_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  if public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'purchases') then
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
      'can_reject', d.kind = 'bill' and v_open and v_decides and (not v_own
                       -- asked without an amount, as decide_purchase_v1 asks it: no limit lets anybody reject their own
                       or public.may_decide_own(p_workspace_id, 'approveExpenses', v_me) is not null),
      'limit', public.purchase_own_limit_units(p_workspace_id),
      'may_set_limit', v_open and v_own and v_decides and public.has_permission(p_workspace_id, 'manageBilling')
                       and public.feature_effective(p_workspace_id, 'configurableSettings')
                       -- the limit would not help a credit note in another currency
                       and (d.kind = 'bill' or d.currency = (select w.currency_code from public.workspaces w where w.id = p_workspace_id)),
      'history', public.purchase_sole_decisions(p_workspace_id, d.id))
    || case when v_open and not v_approve then public.decision_waits_for(p_workspace_id, 'approveExpenses', v_me)
            else '{"who": [], "more": 0}'::jsonb end
    -- the test side answers who would decide on the live side: the people there are the same
    || case when v_rule = 'test_side'
            then jsonb_build_object('live', public.decision_waits_for(p_workspace_id, 'approveExpenses', v_me))
            else '{}'::jsonb end;
end;
$function$;
revoke execute on function public.purchase_decision_state_v1(uuid, uuid) from public, anon;

-- restates 1295
create or replace function public.purchase_obligation_own(p_ob purchase_obligations)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
            else '{"who": [], "more": 0}'::jsonb end
    || case when v_rule = 'test_side'
            then jsonb_build_object('live', public.decision_waits_for(p_ob.workspace_id, v_permission, v_me))
            else '{}'::jsonb end;
end;
$function$;
revoke execute on function public.purchase_obligation_own(public.purchase_obligations) from public, anon;

-- restates 1295
create or replace function public.purchase_sole_decisions(p_workspace_id uuid, p_purchase_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', e.id, 'what', e.payload ->> 'what', 'amount_cents', (e.payload ->> 'amount_cents')::bigint,
           'currency', e.payload ->> 'currency', 'at', e.decided_at,
           'who', (select public.account_display_name(m.user_id) from public.members m where m.id = e.actor_member_id))
           || case when e.payload -> 'test_side' = 'true'::jsonb then '{"test_side": true}'::jsonb else '{}'::jsonb end
         order by e.decided_at desc, e.id), '[]'::jsonb)
    from public.events e
   where e.workspace_id = p_workspace_id and e.type = 'sole_decision'
     and e.payload ->> 'purchase_id' = p_purchase_id::text
     and public.event_readable(e.workspace_id, e.type, e.actor_member_id, e.subject_member_id);
$function$;
revoke execute on function public.purchase_sole_decisions(uuid, uuid) from public, anon;

-- ── one's own request ───────────────────────────────────────────────────────────────────────────────────────────────
-- restates 1304
create or replace function public.request_decided_alone(p_event events, p_member_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not public.mcp_is_delegated()
     and p_event.actor_member_id = p_member_id
     and exists (select 1 from public.members m
                  where m.id = p_member_id and m.workspace_id = p_event.workspace_id and m.status = 'active' and m.is_owner)
     -- on a side that only ever was a test side the owner is every second person their own request would wait for; the
     -- request was then made there too, so nothing on it has to say when
     and (public.practises_alone(p_event.workspace_id)
          or (coalesce((select vp.required_count from public.effective_validation_policy(p_event.workspace_id, p_event.type) vp), 1) <= 1
              and not exists (select 1 from public.request_deciders(p_event))
              and not (public.request_subject_decides(p_event)
                       and exists (select 1 from public.members m
                                    where m.id = p_event.subject_member_id and m.user_id is not null))));
$function$;
revoke execute on function public.request_decided_alone(public.events, uuid) from public, anon;

-- restates 1310
create or replace function public.request_has_its_yeses(p_event events)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- on a side that only ever was a test side, and so was when the request was made, the owner's own yes is all it needs
  select (public.practises_alone(p_event.workspace_id) and public.request_decided_alone(p_event, p_event.actor_member_id)
          and exists (select 1 from public.event_decisions d
                       where d.event_id = p_event.id and d.decision = 'accept' and d.member_id = p_event.actor_member_id))
      or ((select count(*) from public.event_decisions d where d.event_id = p_event.id and d.decision = 'accept')
           >= greatest(1, coalesce(vp.required_count, 1))
     and (not coalesce(vp.owner_required, false) or exists (
           select 1 from public.event_decisions d join public.members o on o.id = d.member_id
            where d.event_id = p_event.id and d.decision = 'accept' and o.is_owner)))
    from (values (1)) one(n)
    left join public.effective_validation_policy(p_event.workspace_id, p_event.type) vp on true;
$function$;
revoke execute on function public.request_has_its_yeses(public.events) from public, anon;

do $patch$
begin
  execute pg_temp.anchor_replace(pg_get_functiondef('public.request_waits_json(public.events, uuid, boolean)'::regprocedure),
    '    || case when v_away and p_names',
    E'    || case when v_alone and public.is_test_side(p_event.workspace_id) then ''{"test_side": true}''::jsonb else ''{}''::jsonb end\n'
    '    || case when v_away and p_names');
end
$patch$;

-- restates 1295
create or replace function public.record_sole_decision(p_workspace_id uuid, p_member_id uuid, p_what text, p_amount_minor bigint, p_currency text, p_purchase_id uuid, p_event_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    end
    -- read from the business itself, so that no caller has to say it
    || case when public.is_test_side(p_workspace_id) then '{"test_side": true}'::jsonb else '{}'::jsonb end);
end;
$function$;
revoke execute on function public.record_sole_decision(uuid, uuid, text, bigint, text, uuid, uuid) from public, anon;

-- A request to join a class: the owner answers their own on the test side, and the history keeps it.
do $patch$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.session_join_request_decide_v1(uuid, uuid, uuid, boolean, text)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, '  v_event uuid;', E'  v_event uuid;\n  v_own boolean;');
  v_def := pg_temp.anchor_replace(v_def, '  -- nobody approves their own request: neither the person it is for nor who sent it',
    E'  -- nobody approves their own request: neither the person it is for nor who sent it; only the owner, on the test side\n'
    '  v_own := v_me.id = v_r.member_id or v_me.id is not distinct from v_r.requested_by;');
  v_def := pg_temp.anchor_replace(v_def, '  if v_me.id = v_r.member_id or v_me.id is not distinct from v_r.requested_by then',
    '  if v_own and not (v_me.is_owner and public.practises_alone(p_workspace_id)) then');
  v_def := pg_temp.anchor_replace(v_def, '  perform public.session_join_notice(v_r);',
    E'  if v_own then\n'
    '    perform public.record_sole_decision(p_workspace_id, v_me.id,\n'
    '      case when p_accept then ''request_accepted'' else ''request_declined'' end, null, null, null, v_event);\n'
    '  end if;\n'
    '  perform public.session_join_notice(v_r);');
  execute v_def;
end
$patch$;

-- ── the messenger lists a business once ─────────────────────────────────────────────────────────────────────────────
drop function public.personal_directory_relationships(uuid);
create function public.personal_directory_relationships(p_user uuid)
returns table (network_id text, permitted_name text, fresh boolean, environment text, live_side_listed boolean)
language sql stable security definer set search_path to 'public'
as $function$
  select w.network_id, w.name, true, w.environment,
         w.environment = 'dev' and exists (
           select 1 from public.workspaces t
             join public.members mt on mt.workspace_id = t.id and mt.user_id = p_user and mt.status = 'active'
            where t.pair_id = w.pair_id and t.id <> w.id and t.environment = 'prod'
              and public.feature_effective(t.id, 'membersDirectory'))
    from public.members m
    join public.workspaces w on w.id = m.workspace_id
   where m.user_id = p_user and m.status = 'active'
     and public.feature_effective(w.id, 'membersDirectory')
  union
  -- a fact of another installation says nothing about its side
  select f.network_id,
         case when exists (select 1 from public.enrolled_installations e
                            where e.installation_id = f.source_installation_id
                              and e.enabled and e.enrolled_at = f.enrolment_epoch)
              then f.workspace_name end,
         public.membership_fact_in_force(p_user, f.network_id, array['active']), null, false
    from public.membership_facts f
   where f.user_id = p_user and f.status = 'active' and f.members_directory
     and not exists (select 1 from public.workspaces w where w.network_id = f.network_id);
$function$;
revoke execute on function public.personal_directory_relationships(uuid) from public, anon, authenticated, service_role;

-- restates 0570: 5 of 138 lines change
create or replace function public.my_personal_message_directory_v1(p_section text, p_workspace_network_id text DEFAULT NULL::text, p_after_key text DEFAULT NULL::text, p_query text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c_ref constant text := '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  c_uuid constant text := '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  v_me uuid;
  v_size int;
  v_longest int;
  v_query text := lower(btrim(coalesce(p_query, '')));
  v_like text;
  v_fresh boolean;
  v_status text := 'ready';
  v_rows jsonb;
  v_more boolean;
  v_key text;
begin
  perform public.mcp_require_native();
  v_me := auth.uid();
  if p_section is null or p_section not in ('workspaces', 'people', 'groups') then
    raise exception 'the section is workspaces, people or groups' using errcode = '22023';
  end if;
  if (p_section = 'people') <> (p_workspace_network_id is not null) then
    raise exception 'people take one workspace reference, the other sections none'
      using errcode = '22023';
  end if;
  if p_workspace_network_id is not null and p_workspace_network_id !~ c_ref then
    raise exception 'a workspace reference is installation:workspace' using errcode = '22023';
  end if;
  if p_after_key is not null
     and p_after_key !~ (case when p_section = 'workspaces' then c_ref else c_uuid end) then
    raise exception 'the cursor does not belong to this section' using errcode = '22023';
  end if;
  -- Resolved once, before the rows: a missing registry row raises here.
  v_size := (public.setting_value(null::uuid, 'personal.message_directory_page_size') #>> '{}')::int;
  v_longest := (public.setting_value(null::uuid, 'personal.message_directory_query_length') #>> '{}')::int;
  if length(v_query) > v_longest then
    raise exception 'the search is longer than % characters', v_longest using errcode = '22023';
  end if;
  v_like := '%' || replace(replace(replace(v_query, '\', '\\'), '%', '\%'), '_', '\_') || '%';

  if p_section = 'workspaces' then
    v_key := 'network_id';
    select coalesce(jsonb_agg(jsonb_build_object(
             'network_id', x.network_id,
             'installation_id', split_part(x.network_id, ':', 1),
             'workspace_id', split_part(x.network_id, ':', 2),
             'permitted_name', x.permitted_name,
             'environment', x.environment) order by x.network_id collate "C"), '[]'::jsonb)
      into v_rows
      from (select r.network_id, r.permitted_name, r.environment
              from public.personal_directory_relationships(v_me) r
             where r.fresh
               -- the test side of a business whose live side I share: the same people, listed once
               and not r.live_side_listed
               and (p_after_key is null or r.network_id collate "C" > p_after_key collate "C")
               and (v_query = '' or lower(coalesce(r.permitted_name, '')) like v_like escape '\')
             order by r.network_id collate "C"
             limit v_size + 1) x;
    select case when count(*) filter (where not r.fresh) = 0 then 'ready'
                when count(*) filter (where r.fresh) > 0 then 'partial'
                else 'unavailable' end
      into v_status
      from public.personal_directory_relationships(v_me) r;
  elsif p_section = 'people' then
    v_key := 'person_id';
    select bool_or(r.fresh) into v_fresh
      from public.personal_directory_relationships(v_me) r
     where r.network_id = p_workspace_network_id;
    if v_fresh is null then
      raise exception 'not a workspace of yours' using errcode = '42501';
    end if;
    if not v_fresh then
      v_status := 'unavailable';
      v_rows := '[]'::jsonb;
    else
      select coalesce(jsonb_agg(jsonb_build_object(
               'person_id', y.id,
               'personal_home_id', public.installation_id(),
               'context_workspace_ref', p_workspace_network_id,
               'view', y.v - 'user_id') order by y.id), '[]'::jsonb)
        into v_rows
        from (select x.id, x.v
                from (select c.id, public.visible_account(c.id) as v
                        from (select m.user_id as id
                                from public.members m
                                join public.workspaces w on w.id = m.workspace_id
                               where w.network_id = p_workspace_network_id
                                 and m.status = 'active' and m.user_id is not null
                                 and public.feature_effective(w.id, 'membersDirectory')
                              union
                              select f.user_id
                                from public.membership_facts f
                               where f.network_id = p_workspace_network_id and f.status = 'active' and f.members_directory
                                 and public.membership_fact_in_force(f.user_id, f.network_id,
                                                                     array['active'])) c
                       where c.id <> v_me
                         and (p_after_key is null or c.id > p_after_key::uuid)) x
               where (x.v->>'can_message')::boolean
                 and (v_query = ''
                      or lower(coalesce(x.v->'identity'->>'name', '')) like v_like escape '\')
               order by x.id
               limit v_size + 1) y;
    end if;
  else
    v_key := 'group_id';
    select coalesce(jsonb_agg(jsonb_build_object(
             'group_id', x.id,
             'title', x.title,
             'announce_only', x.announce_only,
             'can_write', x.can_write) order by x.id), '[]'::jsonb)
      into v_rows
      from (select g.id, g.title, g.announce_only, (not g.announce_only or gm.is_admin) as can_write
              from public.account_groups g
              join public.account_group_members gm
                on gm.group_id = g.id and gm.user_id = v_me and gm.left_at is null
             where (p_after_key is null or g.id > p_after_key::uuid)
               and (v_query = '' or lower(g.title) like v_like escape '\')
             order by g.id
             limit v_size + 1) x;
  end if;

  v_more := jsonb_array_length(v_rows) > v_size;
  if v_more then
    v_rows := v_rows - v_size;
  end if;
  return jsonb_build_object(
    'schema_version', 1,
    'section', p_section,
    'items', v_rows,
    'next_key', case when v_more then v_rows->(v_size - 1)->>v_key end,
    'has_more', v_more,
    'relationship_status', v_status);
end;
$function$;
revoke execute on function public.my_personal_message_directory_v1(text, text, text, text) from public, anon;

select public.set_deskilo_schema_version(1329);
