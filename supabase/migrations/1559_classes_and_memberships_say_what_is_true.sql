-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- A pass, and a month of a membership, sold with an invoice ends with that invoice: voided, or credited up to its total, it leaves the
-- pass in the state every app reads already, revoked. The visits made with it keep their use, and what they were worth is decided where
-- it always was (session_sale_credited). A part credited changes nothing. When the credit note itself is voided, the invoice stands again
-- and so does its pass; one that ended with a withdrawal or a hold that ran out stays ended.
-- A pass sold at the desk is due on the day the terms of payment of the customer, else of the business, give: the day any other invoice
-- gets, computed in one place, invoice_terms_due; so is the month of a membership. A place in a class bought online is paid within its
-- hold, so it stays due the same day.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- ── 1. a cancelled invoice ───────────────────────────────────────────────────────────────────────────────────────────
create function public.invoice_cancelled_whole(p_invoice_id uuid) returns boolean
language sql stable security definer set search_path = public as $fn$
  select coalesce((
    select i.voided_at is not null
           or exists (select 1 from public.invoices c where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id
                       and c.voided_at is null having -sum(c.total_cents) >= i.total_cents)
      from public.invoices i where i.id = p_invoice_id), false)
$fn$;
revoke execute on function public.invoice_cancelled_whole(uuid) from public, anon, authenticated;
comment on function public.invoice_cancelled_whole(uuid) is
  'Whether an invoice is cancelled as a whole: voided, or its credit notes that are not voided add up to its total.';

do $patch$
declare
  v_def text := pg_get_functiondef('public.session_entitlements_follow_settlement(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$begin
  if p_invoice_id is null$a$, $a$begin
  -- whether or not the passes are on: a cancelled sale never leaves its pass to be used or waited for
  if public.invoice_cancelled_whole(p_invoice_id) then
    update public.session_entitlements e set state = 'revoked', revision = e.revision + 1
     where e.source_invoice_id = p_invoice_id and e.source_kind = 'sale' and e.state <> 'revoked';
    return;
  end if;
  if p_invoice_id is null$a$);
  if v_def is null then
    raise exception 'session_entitlements_follow_settlement: the anchor is not there exactly once' using errcode = 'DKG11';
  end if;
  execute v_def;
end $patch$;

create function public.session_entitlements_on_cancellation() returns trigger
language plpgsql security definer set search_path = public as $fn$
declare
  v_invoice uuid := coalesce(new.credit_of_invoice_id, new.id);
begin
  if public.invoice_cancelled_whole(v_invoice) then
    perform public.session_entitlements_follow_settlement(new.workspace_id, v_invoice);
  elsif tg_op = 'UPDATE' and new.credit_of_invoice_id is not null
        -- with this credit note the invoice was cancelled as a whole, so it is what ended the pass
        and exists (select 1 from public.invoices i where i.id = v_invoice and i.total_cents <= -new.total_cents
                     - (select coalesce(sum(c.total_cents), 0) from public.invoices c
                         where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id and c.voided_at is null)) then
    -- sold on credit or used already it is valid again, as such a pass never waits for its money; any other waits, and
    -- becomes valid below where the invoice is paid
    update public.session_entitlements e
       set state = case when e.credit_by_member_id is not null or exists (
                          select 1 from public.session_entitlement_uses u where u.entitlement_id = e.id and u.state = 'used')
                        then 'active' else 'pending' end,
           revision = e.revision + 1
     where e.source_invoice_id = v_invoice and e.source_kind = 'sale' and e.state = 'revoked'
       and not exists (select 1 from public.session_withdrawal_notices n where n.entitlement_id = e.id)
       and not exists (select 1 from public.session_place_purchases pp where pp.entitlement_id = e.id and pp.state = 'lapsed');
    perform public.session_entitlements_follow_settlement(new.workspace_id, v_invoice);
  end if;
  return null;
end
$fn$;
revoke execute on function public.session_entitlements_on_cancellation() from public, anon, authenticated;
comment on function public.session_entitlements_on_cancellation() is
  'Ends the pass of an invoice cancelled as a whole, and gives it back when the credit note that cancelled it is voided.';
create trigger session_entitlements_on_credit_note after insert on public.invoices
  for each row when (new.credit_of_invoice_id is not null) execute function public.session_entitlements_on_cancellation();
create trigger session_entitlements_on_void after update of voided_at on public.invoices
  for each row when (old.voided_at is null and new.voided_at is not null) execute function public.session_entitlements_on_cancellation();

-- ── 2. the day an invoice is due ─────────────────────────────────────────────────────────────────────────────────────
create function public.invoice_terms_due(p_workspace_id uuid, p_member_id uuid, p_day date)
returns table(due_on date, basis text, terms_days integer, evidence text)
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_member_profile uuid;
  v_profile public.payment_term_profiles;
begin
  if public.feature_effective(p_workspace_id, 'paymentTermProfiles') then
    select m.payment_term_profile_id into v_member_profile from public.members m where m.id = p_member_id;
    select p.* into v_profile
      from public.payment_term_profiles p
     where p.workspace_id = p_workspace_id
       and (p.id = v_member_profile or v_member_profile is null and p.is_default);
    if v_profile.id is not null then
      due_on := public.payment_term_due_on(p_day, v_profile.due_days, v_profile.end_of_month);
      basis := 'document_term';
      terms_days := due_on - p_day;
      evidence := format('the payment-term profile %s in force at issue', coalesce(nullif(v_profile.label, ''), v_profile.code));
      return next;
      return;
    end if;
  end if;
  terms_days := least(greatest((public.setting_value(p_workspace_id, 'dunning.first_after_days') #>> '{}')::int, 0), 365);
  due_on := p_day + terms_days;
  if public.setting_origin(p_workspace_id, 'dunning.first_after_days') = 'workspace' then
    basis := 'document_term';
    evidence := format('the workspace payment term of %s days in force at issue', terms_days);
  else
    basis := 'default_term';
    evidence := format('no payment term configured; the default of %s days needs review', terms_days);
  end if;
  return next;
end
$fn$;
revoke execute on function public.invoice_terms_due(uuid, uuid, date) from public, anon, authenticated;
comment on function public.invoice_terms_due(uuid, uuid, date) is
  'The day an invoice of that day is due under the terms of payment of the customer, else of the business, with where the term comes from.';

-- the days are read from invoice_terms_due, with the same answer
-- restates 1013
create or replace function public.invoice_maturity_freeze() returns trigger
language plpgsql security definer set search_path = public as $fn$
declare
  v_tz text;
  v_day date;
begin
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz
    from public.workspaces w where w.id = new.workspace_id;
  v_day := (new.issued_at at time zone v_tz)::date;
  if new.source = 'standalone' and new.due_on is not null then
    insert into public.invoice_maturities (workspace_id, invoice_id, due_on, basis, terms_days, evidence)
    values (new.workspace_id, new.id, new.due_on, 'document_term', greatest(new.due_on - v_day, 0),
            'the due date confirmed on the standalone invoice draft');
    return new;
  end if;
  insert into public.invoice_maturities (workspace_id, invoice_id, due_on, basis, terms_days, evidence)
  select new.workspace_id, new.id, d.due_on, d.basis, d.terms_days, d.evidence
    from public.invoice_terms_due(new.workspace_id, new.member_id, v_day) d;
  return new;
end
$fn$;
revoke execute on function public.invoice_maturity_freeze() from public, anon, authenticated;

-- a pass sold at the desk is due by the terms, within the year of its issue a document allows; one bought online the same day
-- restates 1236: 22 of 97 lines change
CREATE OR REPLACE FUNCTION public.session_entitlement_sell_core(p_workspace_id uuid, p_request_id uuid, p_holder uuid, p_product_id uuid, p_credit_reason text, p_actor members)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_e public.session_entitlements;
  v_p public.session_entitlement_products;
  v_credit boolean := p_credit_reason is not null;
  v_me uuid;
  v_today date;
  v_digits int;
  v_line jsonb;
  v_draft jsonb;
  v_d public.standalone_invoice_drafts;
  v_invoice uuid;
  v_line_id uuid;
begin
  if p_actor.id is null then
    select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
    if v_me is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
      perform public.refuse('DKN01', null, 'a pass is sold and handed out by whoever issues the invoices');
    end if;
  end if;
  select * into v_e from public.session_entitlements e where e.workspace_id = p_workspace_id and e.request_id = p_request_id;
  -- a replay answers only the same sale: the same holder, the same product, sold. Otherwise a request id seen once
  -- would hand someone else's pass, or another product's, to whoever repeats it.
  if v_e.id is not null and (v_e.member_id is distinct from p_holder or v_e.product_id is distinct from p_product_id
                             or (v_e.source_kind is distinct from 'sale' and not (v_e.source_kind = 'grant' and v_e.grant_reason is null))) then
    perform public.refuse('DKO10', null, 'this request id already holds another sale');
  end if;
  if v_e.id is not null then
    return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_e.source_invoice_id, 'state', v_e.state, 'replayed', true);
  end if;
  v_p := public.session_entitlement_product_for_sale(p_workspace_id, p_product_id, p_holder);
  if v_p.currency is distinct from (select w.currency_code from public.workspaces w where w.id = p_workspace_id) then
    perform public.refuse('DKO07', '{"reason": "currency"}'::jsonb, 'a product is sold in the business''s currency');
  end if;
  if v_credit then
    if not public.has_permission(p_workspace_id, 'manageBilling') then
      perform public.refuse('DKN01', null, 'a sale on credit is decided by whoever manages the billing');
    end if;
    if btrim(p_credit_reason) = '' then
      perform public.refuse('DKO07', '{"reason": "credit_reason"}'::jsonb, 'a sale on credit says why');
    end if;
  end if;
  v_today := public.workspace_today(p_workspace_id);
  if v_p.price_minor = 0 and p_actor.id is null then
    -- to the same people an invoice could name
    perform public.standalone_invoice_subject(p_workspace_id, p_holder);
    insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                             state, source_kind, granted_by_member_id, request_id)
    values (p_workspace_id, p_holder, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
            v_today + v_p.validity_days - 1, 'active', 'grant', v_me, p_request_id)
    returning * into v_e;
    return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', null, 'state', v_e.state, 'replayed', false);
  end if;
  v_digits := public.currency_minor_digits(v_p.currency);
  -- one pass: quantity 1 at its price as charged; the service of its catalogue mapping, and that service's VAT rate
  v_line := jsonb_strip_nulls(jsonb_build_object(
    'description', v_p.name, 'quantity', '1',
    'unit_price', trim_scale(v_p.price_minor::numeric / power(10::numeric, v_digits))::text,
    'basis', 'gross', 'supply', 'general', 'sells', 'service', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
    'service_id', v_p.catalogue_item_id,
    'vat_rate_id', (select s.vat_rate_id from public.services s
                     where s.workspace_id = p_workspace_id and s.id = v_p.catalogue_item_id)));
  if p_actor.id is null then
    v_draft := public.save_standalone_invoice_draft_v1(p_workspace_id, null, null, p_holder, v_today,
                                                       (select least(d.due_on, v_today + 365)
                                                          from public.invoice_terms_due(p_workspace_id, p_holder, v_today) d), '', '',
                                                       jsonb_build_array(v_line));
    v_invoice := (public.issue_standalone_invoice_v1(p_workspace_id, (v_draft ->> 'draft_id')::uuid,
                                                     (v_draft ->> 'revision')::int, p_request_id) ->> 'invoice_id')::uuid;
  else
    -- the draft and its issue in one step, as the deposit invoice is made: the issuing checks of the core (the
    -- feature, the subject, the essentials) still refuse it, only the caller's issuing right is not asked. Due today
    -- whatever the terms say: the place it is bought for is held for minutes, not for days
    insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
    values (p_workspace_id, p_holder, v_today, v_today, jsonb_build_array(v_line || jsonb_build_object('line_id', gen_random_uuid())))
    returning * into v_d;
    perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
    v_invoice := public.standalone_invoice_issue_core(p_workspace_id, p_actor, v_d);
    perform public.standalone_invoice_goods_post(p_workspace_id, p_actor.id, v_invoice);
  end if;
  select (i.lines -> 0 -> 'commercial' ->> 'line_id')::uuid into v_line_id from public.invoices i where i.id = v_invoice;
  insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                           state, source_kind, source_line_id, source_invoice_id, request_id,
                                           credit_by_member_id, credit_reason)
  values (p_workspace_id, p_holder, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
          v_today + v_p.validity_days - 1, case when v_credit then 'active' else 'pending' end, 'sale', v_line_id,
          v_invoice, p_request_id, case when v_credit then v_me end, case when v_credit then btrim(p_credit_reason) end)
  returning * into v_e;
  return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_invoice, 'state', v_e.state, 'replayed', false);
end;
$function$;
revoke execute on function public.session_entitlement_sell_core(uuid, uuid, uuid, uuid, text, public.members) from public, anon, authenticated;

-- the month of a membership is due by the same terms, and one billed ahead never before its first day. Nothing collects these
-- invoices by itself, so no bill has to keep the day it is made; the months billed until now keep the day they were due
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_subscription_bill(public.session_subscriptions, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$greatest(v_start, public.workspace_today(p_sub.workspace_id)),$a$, $a$greatest(v_start,
          (select least(d.due_on, public.workspace_today(p_sub.workspace_id) + 365)
             from public.invoice_terms_due(p_sub.workspace_id, p_sub.member_id, public.workspace_today(p_sub.workspace_id)) d)),$a$);
  if v_def is null then
    raise exception 'session_subscription_bill: the anchor is not there exactly once' using errcode = 'DKG11';
  end if;
  execute v_def;
end $patch$;

-- ── 3. the passes of invoices cancelled before ───────────────────────────────────────────────────────────────────────
-- BEGIN UPGRADE 1559_classes_and_memberships_say_what_is_true.sql
do $repair$
declare
  v_lets text := coalesce(current_setting('deskilo.rest_lets', true), '');
  v_ended int;
begin
  -- a business at rest takes no write; its passes are put right with the others, and it refuses the next write as before
  perform set_config('deskilo.rest_lets', array_to_string(array(select r.workspace_id from public.businesses_at_rest r), ','), true);
  update public.session_entitlements e set state = 'revoked', revision = e.revision + 1
   where e.source_kind = 'sale' and e.state <> 'revoked' and public.invoice_cancelled_whole(e.source_invoice_id);
  get diagnostics v_ended = row_count;
  perform set_config('deskilo.rest_lets', v_lets, true);
  raise notice 'passes ended with their cancelled invoice: %', v_ended;
end $repair$;
-- END UPGRADE

select public.set_deskilo_schema_version(1559);
