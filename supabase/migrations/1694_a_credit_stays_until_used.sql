-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no call changes its name or its parameters; a credit line of a new invoice and two lists of movements name one thing more)
--
-- A credit is used up by the invoice that holds it, and by nothing else (#5943).
--
-- 1. credit_held_by says which standing invoice holds a credit entry. Everything that asked for an invoice of the same member and
--    month made after the credit asks it instead. A new invoice names the entry on its line; an older one is read by its wording.
-- 2. A month never turns a credit into a document: where the credits of a kind are larger than its charges, all of them stay on
--    the account. What takes the place of a document that holds credits states its month as it is.
-- 3. An approved expense is a credit of its customer until it is paid back, on the account and on the customer statement.
-- 4. Nobody is reminded of an invoice while their account is even or in their favour. Money that is not theirs to spend does not
--    count: a payment of an order that is not invoiced yet, and a credit whose payment waits for a decision.
--
-- No stored row changes.

create or replace function pg_temp.credit_patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    if (length(v) - length(replace(v, p_pairs[i][1], ''))) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DKG11';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;
revoke execute on function pg_temp.credit_patch(text, text[]) from public, anon;

-- 1. Which invoice holds a credit
create function public.credit_held_by(p_credit_id uuid, p_at timestamptz default 'infinity')
 returns uuid
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select i.id
    from public.ledger_entries le
    join public.invoices i on i.workspace_id = le.workspace_id and i.member_id = le.member_id and i.period = le.period
   where le.id = p_credit_id and le.kind = 'credit' and le.allocation_mode = 'legacy'
     and i.credit_of_invoice_id is null
     and i.issued_at < p_at and (i.voided_at is null or i.voided_at >= p_at)
     and exists (
       select 1 from jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) l
        where l ->> 'kind' = le.category
          and case when jsonb_typeof(l -> 'amount_cents') = 'number' then (l ->> 'amount_cents')::numeric < 0 else false end
          and case when l ? 'credit_id' then l ->> 'credit_id' = le.id::text
                   -- An older line names no entry. One that reads like no credit of the month does not say whose it is: then the
                   -- credit counts as used up, as it did when that invoice was made.
                   else i.issued_at >= le.created_at
                    and (l ->> 'label' is not distinct from le.description
                         or not exists (select 1 from public.ledger_entries o
                                         where o.member_id = le.member_id and o.period = le.period and o.kind = 'credit'
                                           and o.category = le.category and o.allocation_mode = 'legacy'
                                           and o.created_at <= i.issued_at and o.description = l ->> 'label')) end)
   order by i.issued_at, i.id
   limit 1;
$function$;
revoke execute on function public.credit_held_by(uuid, timestamptz) from public, anon, authenticated;
comment on function public.credit_held_by(uuid, timestamptz) is
  'The invoice that stood just before the instant and holds the credit entry as a line below zero; null while the credit is unused.';

create function public.purchase_credit_paid(p_credit_id uuid, p_at timestamptz)
 returns bigint
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(sum(a.amount_cents), 0)::bigint
    from public.purchase_obligations o
    join public.purchase_settlement_allocations a on a.workspace_id = o.workspace_id and a.obligation_id = o.id
   where o.legacy_member_credit_id = p_credit_id and coalesce(a.happened_at, a.created_datetime) < p_at;
$function$;
revoke execute on function public.purchase_credit_paid(uuid, timestamptz) from public, anon, authenticated;
comment on function public.purchase_credit_paid(uuid, timestamptz) is
  'What was paid back of an approved expense just before the instant.';

-- restates 1281
create or replace function public.payment_left_cents(p_ledger_id uuid)
 returns bigint
 language sql
 stable
 set search_path to 'public'
as $function$
  select case
           when exists (select 1 from public.ledger_credit_moves m
                         where le.id in (m.from_credit_id, m.reversal_ledger_id)) then 0
           when public.credit_held_by(le.id) is not null then 0
           else le.amount_cents - public.payment_used_cents(le.id)
                - case when le.category = 'expense' then public.purchase_credit_paid(le.id) else 0 end
         end::bigint
    from public.ledger_entries le where le.id = p_ledger_id and le.kind = 'credit';
$function$;
revoke execute on function public.payment_left_cents(uuid) from public, anon;

-- restates 1319
create or replace function public.match_credit_taken_by(p_event_id uuid)
 returns text
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select i.number
    from public.invoice_match_payments p
    join public.ledger_entries le on le.id = p.credit_ledger_id
    join public.invoices i on i.workspace_id = le.workspace_id
   where p.event_id = p_event_id
     and (exists (select 1 from public.invoice_match_payments u where u.payment_ledger_id = le.id and u.invoice_id = i.id)
          or i.id = public.credit_held_by(le.id))
   order by i.issued_at, i.id
   limit 1;
$function$;
revoke execute on function public.match_credit_taken_by(uuid) from public, anon;

select pg_temp.credit_patch('public.match_invoice_part(public.members, uuid, uuid, text, text, integer, uuid)', array[
  array['  if exists (
    select 1 from public.invoices i
    where v_payment.allocation_mode = ''legacy'' and i.member_id = v_payment.member_id
      and i.period = v_payment.period
      and i.voided_at is null
      and i.issued_at > v_payment.created_at) then',
'  if public.credit_held_by(v_payment.id) is not null then']]);

select pg_temp.credit_patch('public.move_payment_credit_v1(uuid, uuid, text, uuid)', array[
  array['  if exists (select 1 from public.invoices i
              where v_credit.allocation_mode = ''legacy'' and i.member_id = v_credit.member_id and i.period = v_credit.period
                and i.voided_at is null) then',
'  if public.credit_held_by(p_credit_id) is not null then']]);

-- a payment moved to another customer after the invoice it was announced for is not received for that invoice any more
do $do$
declare
  v text := pg_get_functiondef('public.invoice_payment_received(uuid)'::regprocedure);
  v_old text := 'and l.amount_cents - public.payment_used_cents(l.id) > 0)';
begin
  if (length(v) - length(replace(v, v_old, ''))) <> 2 * length(v_old) then
    raise exception 'invoice_payment_received: the anchor is not there twice' using errcode = 'DKG11';
  end if;
  execute replace(v, v_old, 'and not exists (select 1 from public.ledger_credit_moves cm where cm.from_credit_id = l.id)
       ' || v_old);
end
$do$;

-- 2. The lines of a month
select pg_temp.credit_patch('public.invoice_lines_for(uuid, text)', array[
  array['    select kind, category, description, text_facts,
', '    select le.id as entry_id, kind, category, description, text_facts,
'],
  array['      || case when v_row.sells is null then ''{}''::jsonb else jsonb_build_object(''sells'', v_row.sells) end);',
'      || case when v_row.sells is null then ''{}''::jsonb else jsonb_build_object(''sells'', v_row.sells) end
      -- the entry a credit line uses up: credit_held_by reads it
      || case when v_row.kind = ''credit'' then jsonb_build_object(''credit_id'', v_row.entry_id) else ''{}''::jsonb end);']]);

-- restates 1319
create or replace function public.invoice_lines_for(p_member_id uuid, p_period text, p_kind text)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v_out jsonb;
begin
  select coalesce(jsonb_agg(t.line order by t.ord), '[]'::jsonb) into v_out
    from jsonb_array_elements(public.invoice_lines_for(p_member_id, p_period)) with ordinality as t(line, ord)
   where p_kind = 'full' or (p_kind = 'subscription') = (t.line ->> 'kind' is not distinct from 'subscription');
  -- A document never pays out a credit: credits larger than the charges all stay on the account. Where a standing invoice holds
  -- one of them already, the month reads as it was invoiced, and so does what takes the place of that invoice.
  if (select coalesce(sum((l ->> 'amount_cents')::bigint), 0) from jsonb_array_elements(v_out) l) < 0
     and not exists (select 1 from jsonb_array_elements(v_out) l where public.credit_held_by((l ->> 'credit_id')::uuid) is not null) then
    select coalesce(jsonb_agg(t.line order by t.ord), '[]'::jsonb) into v_out
      from jsonb_array_elements(v_out) with ordinality as t(line, ord) where (t.line ->> 'amount_cents')::bigint >= 0;
  end if;
  return v_out;
end;
$function$;
revoke execute on function public.invoice_lines_for(uuid, text, text) from public, anon;

select pg_temp.credit_patch('public.preview_invoice(uuid, uuid, text)', array[
  array['public.invoice_lines_for(p_member_id, p_period);', 'public.invoice_lines_for(p_member_id, p_period, ''full'');']]);
select pg_temp.credit_patch('public.preview_invoices_v1(uuid, text, uuid[])', array[
  array['public.invoice_lines_for(v_id, p_period);', 'public.invoice_lines_for(v_id, p_period, ''full'');']]);

-- An invoice without the expenses of its month pays none of them back, so nothing of them can be paid twice.
select pg_temp.credit_patch('public.invoices_reimbursement_guard()', array[
  array['if v_expected <> v_actual then', 'if v_actual <> 0 and v_expected <> v_actual then']]);

-- 3. An approved expense is a credit until it is paid back
-- restates 0467
create or replace function public.purchase_obligation_invoice(p_ob public.purchase_obligations)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select jsonb_build_object('id', i.id, 'number', i.number, 'issued_at', i.issued_at, 'total_cents', i.total_cents)
    from public.invoices i
   where i.id = public.credit_held_by(p_ob.legacy_member_credit_id)
     -- a claim paid back whole before the month was invoiced is settled by its payments
     and exists (select 1 from public.ledger_entries c
                  where c.id = p_ob.legacy_member_credit_id and c.amount_cents > public.purchase_credit_paid(c.id));
$function$;
revoke execute on function public.purchase_obligation_invoice(public.purchase_obligations) from public, anon;

select pg_temp.credit_patch('public.member_account(uuid)', array[
  array['  select coalesce(sum(le.amount_cents - public.payment_used_cents(le.id)), 0) into v_credit',
'  -- An approved expense waits in the same way and counts with what is not paid back.
  select coalesce(sum(le.amount_cents - public.payment_used_cents(le.id)
                      - case when le.category = ''expense'' then public.purchase_credit_paid(le.id) else 0 end), 0) into v_credit'],
  array['le.category in (''payment'', ''adjustment'')
    and (le.category', 'le.category in (''payment'', ''adjustment'', ''expense'')
    and (le.category'],
  array['    and not exists (
      select 1 from public.invoices i
      where le.allocation_mode = ''legacy'' and i.member_id = le.member_id
        and i.period = le.period
        and i.voided_at is null
        and i.issued_at > le.created_at);', '    -- a payment that went to another customer is theirs
    and not exists (select 1 from public.ledger_credit_moves cm where le.id in (cm.from_credit_id, cm.reversal_ledger_id))
    and public.credit_held_by(le.id) is null;']]);

select pg_temp.credit_patch('public.customer_statement_items_of(uuid, uuid[], timestamptz)', array[
  array['           le.amount_cents - coalesce(sp.cents, 0) as left_cents',
'           le.amount_cents - coalesce(sp.cents, 0)
             - case when le.category = ''expense'' then public.purchase_credit_paid(le.id, p_cutoff) else 0 end as left_cents'],
  array['le.category in (''payment'', ''adjustment'')
       and le.created_at', 'le.category in (''payment'', ''adjustment'', ''expense'')
       and le.created_at'],
  array['       and not exists (select 1 from public.invoices i
                        where le.allocation_mode = ''legacy'' and i.workspace_id = p_workspace_id and i.member_id = le.member_id
                          and i.period = le.period and i.issued_at > le.created_at
                          and i.issued_at < p_cutoff
                          and (i.voided_at is null or i.voided_at >= p_cutoff))',
'       and public.credit_held_by(le.id, p_cutoff) is null']]);

select pg_temp.credit_patch('public.customer_statement_moves(uuid, uuid, jsonb, jsonb, timestamptz, text)', array[
  array['                          where x.workspace_id = p_workspace_id and x.member_id = le.member_id
                            and x.period = le.period and x.issued_at = p_at) then ''applied''',
'                          where x.id = public.credit_held_by(le.id, p_at + make_interval(secs => 0.000001)) and x.issued_at = p_at) then ''applied''
            when abs(m.na) < abs(m.pa) and public.purchase_credit_paid(m.id, p_at + make_interval(secs => 0.000001))
                                            <> public.purchase_credit_paid(m.id, p_at) then ''refunded''']]);

select pg_temp.credit_patch('public.customer_statement_period_v1(uuid, uuid, date, date)', array[
  array['      select cm.moved_at from public.ledger_credit_moves cm',
'      select coalesce(a.happened_at, a.created_datetime) from public.purchase_obligations o
        join public.purchase_settlement_allocations a on a.workspace_id = o.workspace_id and a.obligation_id = o.id
        join public.ledger_entries le on le.id = o.legacy_member_credit_id
       where o.workspace_id = p_workspace_id and le.member_id = any (public.member_records(p_member_id))
      union all
      select cm.moved_at from public.ledger_credit_moves cm']]);

select pg_temp.credit_patch('public.period_check_moves(uuid, timestamptz, timestamptz)', array[
  array['le.kind = ''credit'' and le.category in (''payment'', ''adjustment'')', 'le.kind = ''credit'' and le.category in (''payment'', ''adjustment'', ''expense'')
       -- an expense that came and went onto an invoice between the two instants is told by that invoice alone
       and (le.category <> ''expense'' or le.created_at < p_a or public.credit_held_by(le.id, p_b) is null)'],
  array['  ), matches as (', '  ), paid_back as materialized (
    -- an approved expense paid back to its customer, in whole or in part, and a payment of it taken back
    select m.id as money_id, a.amount_cents::bigint as amount, coalesce(a.happened_at, a.created_datetime) as at
      from money m join public.purchase_obligations o on o.legacy_member_credit_id = m.id
      join public.purchase_settlement_allocations a on a.workspace_id = o.workspace_id and a.obligation_id = o.id
     where m.category = ''expense''
  ), matches as ('],
  array['as rest_a,', '- coalesce((select sum(pb.amount) from paid_back pb where pb.money_id = m.id and pb.at < p_a), 0) as rest_a,'],
  array['as rest_b
', '- coalesce((select sum(pb.amount) from paid_back pb where pb.money_id = m.id and pb.at < p_b), 0) as rest_b
'],
  array['        select bool_or(i.issued_at < p_a and (i.voided_at is null or i.voided_at >= p_a)) as at_a,
               bool_or(i.issued_at < p_b and (i.voided_at is null or i.voided_at >= p_b)) as at_b
          from public.invoices i
         where m.allocation_mode = ''legacy'' and i.workspace_id = p_workspace_id and i.member_id = m.member_id and i.period = m.period
           and i.issued_at > m.created_at) x on true',
'        select public.credit_held_by(m.id, p_a) is not null as at_a, public.credit_held_by(m.id, p_b) is not null as at_b) x on true'],
  array['    select m.id, case when m.id in (select b.kept_id from backed b)', '    select m.id, case when m.category = ''expense'' or m.id in (select b.kept_id from backed b)'],
  array['    union all select b.money_id, ''freed'', b.back_at, b.amount from backed b',
'    union all select b.money_id, ''freed'', b.back_at, b.amount from backed b
    union all select pb.money_id, ''refunded'', pb.at, -pb.amount from paid_back pb']]);

select pg_temp.credit_patch('public.period_check_receivables(uuid, uuid, timestamptz, timestamptz)', array[
  array['(''credit'', ''deducted'')', '(''credit'', ''deducted''), (''credit'', ''refunded'')']]);

-- 4. No reminder while nothing is owed on the whole
create function public.customer_owes_nothing(p_invoice_id uuid, p_at timestamptz)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce((
    select sum(x.amount_cents) <= 0
      from public.invoices i
     cross join lateral public.customer_statement_items(i.workspace_id, i.member_id, p_at + make_interval(secs => 0.000001)) x
     where i.id = p_invoice_id and x.currency = i.currency
       -- a credit that came with a payment still to be decided is nobody's yet
       and not (x.kind = 'credit' and public.match_credit_waits(x.item_id))
       -- a payment of an order belongs to that order until the order is invoiced or cancelled
       and not (x.kind = 'credit' and exists (
             select 1 from public.ledger_entries le
               join public.customer_order_payments op on op.event_id = le.event_id
               join public.customer_orders o on o.workspace_id = op.workspace_id and o.id = op.order_id
              where le.id = x.item_id and o.status in ('draft', 'confirmed')))), false);
$function$;
revoke execute on function public.customer_owes_nothing(uuid, timestamptz) from public, anon, authenticated;
comment on function public.customer_owes_nothing(uuid, timestamptz) is
  'Whether all invoices and all free credits of the customer of an invoice, in its currency, come to zero or to an amount in their favour.';

select pg_temp.credit_patch('public.invoice_dunning_state_core(uuid, timestamptz)', array[
  array['  v_level := case
    when v_phase <> ''overdue''',
'  -- While the customer owes nothing on the whole, nobody asks them for one of the invoices. Read only where a reminder could follow.
  if v_phase = ''overdue'' and v_hold is null and public.customer_owes_nothing(p_invoice_id, p_at) then
    v_hold := ''in_credit'';
  end if;

  v_level := case
    when v_phase <> ''overdue''']]);

-- The two ways to send one by hand refuse it too. They may send before the invoice is overdue, so they ask for themselves.
select pg_temp.credit_patch('public.record_invoice_reminder(uuid, uuid)', array[
  array['  if v_state ->> ''hold'' in (''dispute'', ''identity_error'', ''insolvency'', ''other'', ''mixed_currency'', ''pending_payment'') then',
'  if v_state ->> ''hold'' is null and public.customer_owes_nothing(p_invoice_id, public.business_now(v_invoice.workspace_id)) then
    v_state := v_state || ''{"hold": "in_credit"}'';
  end if;
  if v_state ->> ''hold'' in (''dispute'', ''identity_error'', ''insolvency'', ''other'', ''mixed_currency'', ''pending_payment'', ''in_credit'') then']]);
select pg_temp.credit_patch('public.begin_reminder_email_v1(uuid, uuid, integer, text, uuid)', array[
  array['  if v_state ->> ''hold'' in (''dispute'', ''identity_error'', ''insolvency'', ''other'', ''mixed_currency'', ''pending_payment'') then',
'  if v_state ->> ''hold'' is null and public.customer_owes_nothing(p_invoice_id, public.business_now(p_workspace_id)) then
    v_state := v_state || ''{"hold": "in_credit"}'';
  end if;
  if v_state ->> ''hold'' in (''dispute'', ''identity_error'', ''insolvency'', ''other'', ''mixed_currency'', ''pending_payment'', ''in_credit'') then']]);

select public.set_deskilo_schema_version(1694);
