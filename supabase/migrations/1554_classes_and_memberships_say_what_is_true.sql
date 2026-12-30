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

do $patch$
declare
  v_def text := pg_get_functiondef('public.session_entitlement_sell_core(uuid, uuid, uuid, uuid, text, public.members)'::regprocedure);
begin
  -- a document is due within a year of its issue, so a term that ends with a month ends there at the latest
  v_def := pg_temp.anchor_replace(v_def, $a$p_holder, v_today, v_today, '', '',$a$, $a$p_holder, v_today,
                                                       (select least(d.due_on, v_today + 365)
                                                          from public.invoice_terms_due(p_workspace_id, p_holder, v_today) d), '', '',$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$    -- feature, the subject, the essentials) still refuse it, only the caller's issuing right is not asked
$a$, $a$    -- feature, the subject, the essentials) still refuse it, only the caller's issuing right is not asked. Due today
    -- whatever the terms say: the place it is bought for is held for minutes, not for days
$a$);
  if v_def is null then
    raise exception 'session_entitlement_sell_core: the anchor is not there exactly once' using errcode = 'DKG11';
  end if;
  execute v_def;
end $patch$;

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
-- BEGIN UPGRADE 1554_classes_and_memberships_say_what_is_true.sql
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

select public.set_deskilo_schema_version(1554);
