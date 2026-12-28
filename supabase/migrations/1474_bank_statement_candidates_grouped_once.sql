-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one internal function restated, with the answers it had)
--
-- A statement opens as fast in a database whose tables have no statistics yet: a business that has just been installed or
-- restored, or that took in its first statements. There the server expected one movement where 130 stood, and built the lists
-- of what they could be again for each of them.

-- What the open movements of the statement [p_statement_id] could be, for a person who takes payouts [p_takes_payouts] and
-- pays bills [p_pays_bills]; a movement without any has no list. The rules of one movement stay in bank_line_pairable and
-- bank_line_returnable: each is asked once of a movement that fits, whatever number of movements it fits.
-- restates 1387: 10 of 115 lines change
create or replace function public.bank_statement_candidates(p_statement_id uuid, p_takes_payouts boolean, p_pays_bills boolean)
 RETURNS TABLE(line_id uuid, declared jsonb, refunds jsonb, pairs jsonb, returns jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER ROWS 200
 SET search_path TO 'public'
AS $function$
  with place as materialized (
    select s.workspace_id, (public.setting_value(s.workspace_id, 'bank.match_window_days') #>> '{}')::int as window_days
      from public.bank_statements s where s.id = p_statement_id
  ), asking as materialized (
    select l.id, l.workspace_id, l.bank_account_id, l.amount_cents, l.currency, l.value_date, l.state,
           p_pays_bills and l.state = 'open' and l.amount_cents < 0 and l.outgoing_payment_id is null and l.invoice_id is null as refunds,
           p_takes_payouts and l.state = 'open' and l.amount_cents > 0 and l.payment_ledger_id is null
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id) as declares,
           case when p_pays_bills then public.bank_line_pairable(l) else false end as pairable
      from public.bank_statement_lines l where l.statement_id = p_statement_id
  ), payments as materialized (
    -- the payments customers declared and the business confirmed, of the amount of a movement, that no movement holds and
    -- that were not moved
    select le.id, le.amount_cents, le.occurred_on,
           jsonb_build_object(
             'id', le.id, 'member_id', le.member_id, 'amount_cents', le.amount_cents,
             'payer', coalesce(nullif(m.managed_name, ''),
                               (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id and not public.member_profile_closed(m.id)), ''),
             'paid_on', coalesce(le.occurred_on, public.book_local_day(le.workspace_id, le.created_at)),
             'invoice_numbers', coalesce((select jsonb_agg(i.number order by i.issued_at nulls last, i.number)
                                            from public.invoice_match_payments imp
                                            join public.invoices i on i.id = imp.invoice_id
                                           where imp.payment_ledger_id = le.id), '[]'::jsonb)) as entry
      from place p
      join public.ledger_entries le on le.workspace_id = p.workspace_id
      join public.members m on m.id = le.member_id
     where le.kind = 'credit' and le.category = 'payment' and le.event_id is not null
       and exists (select 1 from asking a where a.declares and a.amount_cents = le.amount_cents)
       and not exists (select 1 from public.bank_statement_lines o where o.payment_ledger_id = le.id)
       and not exists (select 1 from public.ledger_credit_moves mv where mv.from_credit_id = le.id or mv.reversal_ledger_id = le.id)
  ), declared as (
    -- the nearest day first
    select a.id, jsonb_agg(y.entry order by abs(coalesce(y.occurred_on, a.value_date) - a.value_date), y.id) as list
      from asking a join payments y on y.amount_cents = a.amount_cents
     where a.declares
     group by a.id
  ), refunds as (
    -- the credit notes refunded for the amount, that no movement paid back yet, the nearest day first
    select a.id, jsonb_agg(jsonb_build_object(
             'id', i.id, 'number', i.number, 'customer', i.member_name, 'amount_cents', -a.amount_cents,
             'refunded_on', public.book_local_day(i.workspace_id, x.paid_at))
             || case when x.refund_id is null then '{}'::jsonb
                     else jsonb_build_object('refund_id', x.refund_id, 'left_cents', public.credit_note_refund_due_cents(i.id)) end
             order by abs(public.book_local_day(i.workspace_id, x.paid_at) - a.value_date), i.number, x.paid_at, x.refund_id) as list
      from asking a
      join public.bank_refunds_unpaid((select p.workspace_id from place p)) x
        on x.currency = a.currency and x.amount_cents = -a.amount_cents
      join public.invoices i on i.id = x.invoice_id
     where a.refunds
     group by a.id
  ), across as materialized (
    -- the movements of the other accounts that fit one of the statement, before any is asked whether it may be paired
    select o as line from public.bank_statement_lines o cross join place p
     where o.workspace_id = p.workspace_id and exists (
       select 1 from asking a
        where a.pairable and p_takes_payouts and a.bank_account_id <> o.bank_account_id
          and a.amount_cents = -o.amount_cents and a.currency = o.currency
          and abs(o.value_date - a.value_date) <= p.window_days)
  ), sides as materialized (
    select (x.line).id, (x.line).bank_account_id, (x.line).amount_cents, (x.line).currency, (x.line).value_date, (x.line).kind,
           jsonb_build_object(
             'id', (x.line).id, 'statement_id', (x.line).statement_id, 'value_date', (x.line).value_date,
             'amount_cents', (x.line).amount_cents, 'counterparty_name', (x.line).counterparty_name, 'kind', (x.line).kind,
             'account', coalesce((select b.name from public.bank_accounts b where b.id = (x.line).bank_account_id),
                                 (x.line).account)) as entry
      from across x where public.bank_line_pairable(x.line)
  ), pairs as (
    -- the bank's transfers first, the nearest day next
    select a.id, jsonb_agg(s.entry order by (s.kind in ('transfer', 'instantTransfer')) is not true,
                                            abs(s.value_date - a.value_date), s.id) as list
      from asking a cross join place p
      join sides s on s.amount_cents = -a.amount_cents and s.currency = a.currency and s.bank_account_id <> a.bank_account_id
                  and abs(s.value_date - a.value_date) <= p.window_days
     where a.pairable
     group by a.id
  ), earlier as materialized (
    -- the debits of the same account that money in could bring back, before any is asked whether it may come back
    select o as line from public.bank_statement_lines o cross join place p
     where o.workspace_id = p.workspace_id and exists (
       select 1 from asking a
        where a.pairable and a.state = 'open' and a.amount_cents > 0 and a.bank_account_id = o.bank_account_id
          and a.amount_cents = -o.amount_cents and a.currency = o.currency and o.value_date <= a.value_date)
  ), debits as materialized (
    select (x.line).id, (x.line).bank_account_id, (x.line).amount_cents, (x.line).currency, (x.line).value_date,
           jsonb_build_object(
             'id', (x.line).id, 'statement_id', (x.line).statement_id, 'value_date', (x.line).value_date,
             'amount_cents', (x.line).amount_cents, 'counterparty_name', (x.line).counterparty_name,
             'reconciled', (x.line).outgoing_payment_id is not null) as entry
      from earlier x where public.bank_line_returnable(x.line)
  ), returns as (
    -- the nearest day first
    select a.id, jsonb_agg(d.entry order by a.value_date - d.value_date, d.id) as list
      from asking a
      join debits d on d.bank_account_id = a.bank_account_id and d.amount_cents = -a.amount_cents and d.currency = a.currency
                   and d.value_date <= a.value_date
     where a.pairable and a.state = 'open' and a.amount_cents > 0
     group by a.id
  )
  -- Each movement takes its lists out of all of them in one grouping. Joined to the movements one kind after another, a
  -- database without statistics expects one movement and builds every list again for each of them.
  select k.id, (array_agg(k.list) filter (where k.kind = 'declared'))[1], (array_agg(k.list) filter (where k.kind = 'refunds'))[1],
         (array_agg(k.list) filter (where k.kind = 'pairs'))[1], (array_agg(k.list) filter (where k.kind = 'returns'))[1]
    from (select a.id, 'movement' as kind, null::jsonb as list from asking a
          union all select d.id, 'declared', d.list from declared d
          union all select f.id, 'refunds', f.list from refunds f
          union all select p.id, 'pairs', p.list from pairs p
          union all select b.id, 'returns', b.list from returns b) k
   group by k.id;
$function$;
revoke execute on function public.bank_statement_candidates(uuid, boolean, boolean) from public, anon, authenticated;

select public.set_deskilo_schema_version(1474);
