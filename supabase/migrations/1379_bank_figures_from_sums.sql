-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one internal function; bank_statement_counts restated and kpi_bank_movements patched, both with the answers they had)
--
-- The bank figures of the reports are worked out from sums, as the list of statements is: 24 months with 10 000 movements
-- took ten seconds when they asked movement by movement, and a signed-in person's request is stopped after eight.
-- The rule for many movements stands once, in bank_lines_standing. The list and the figures both read it.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- Where each movement of the business [p_workspace_id] stands that was booked from [p_from] to [p_to], and what is left of it.
-- It says for every movement what bank_line_status and bank_line_left_cents say for one, but reads each kind of record once
-- for all of them. A new way to settle a movement goes into both; the pgTAP file of the statement counts compares them after
-- every way there is, movement by movement. It says that it returns many rows, so its readers join them as many.
create or replace function public.bank_lines_standing(p_workspace_id uuid, p_from date, p_to date)
returns table (line_id uuid, status text, left_cents bigint)
language sql stable security definer rows 10000 set search_path = public as $fn$
  with moved as materialized (
    select l.id, l.amount_cents, l.state, l.payment_ledger_id, l.outgoing_payment_id, l.invoice_id
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id and l.booking_date between p_from and p_to
  ), received as materialized (
    -- the customers' payments made from money in: the one it names itself, and those beside it
    select m.id as line_id, m.payment_ledger_id as ledger_id from moved m where m.payment_ledger_id is not null
    union all
    select r.line_id, r.payment_ledger_id from public.bank_line_receipts r join moved m on m.id = r.line_id where m.amount_cents > 0
  ), parts as (
    -- what each record takes of its movement; 'invoice' takes nothing more, it says how much of the payments pays invoices
    select r.line_id, 'customer' as source, le.amount_cents::bigint as cents, false as waits
      from received r join public.ledger_entries le on le.id = r.ledger_id
    union all
    select r.line_id, 'invoice', i.amount_cents, coalesce(e.status = 'pending', false)
      from received r join public.invoice_match_payments i on i.payment_ledger_id = r.ledger_id
      left join public.events e on e.id = i.event_id
    union all
    -- the payment money out names itself, and those beside it
    select m.id, 'paid', p.amount_cents, false from moved m join public.outgoing_payments p on p.id = m.outgoing_payment_id
    union all
    select b.line_id, 'paid', b.amount_cents, false
      from public.bank_line_payments b join moved m on m.id = b.line_id where m.amount_cents < 0
    union all
    select r.line_id, 'refund', r.amount_cents, false
      from public.purchase_supplier_refunds r join moved m on m.id = r.line_id where m.amount_cents > 0
    union all
    -- the entries that stand: an income of money in and a cost of money out take their amount, a fee gives it
    select e.line_id, 'entry', case when (e.direction = 'income') = (m.amount_cents > 0) then e.amount_cents else -e.amount_cents end, false
      from public.bank_line_entries e join moved m on m.id = e.line_id
     where e.undoes_entry_id is null
       and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id)
  ), sums as (
    select p.line_id, sum(p.cents) filter (where p.source <> 'invoice') as taken,
           sum(p.cents) filter (where p.source = 'refund') as refunded,
           -- empty, not zero, where nothing is booked or no invoice is paid
           sum(p.cents) filter (where p.source = 'entry') as booked,
           sum(p.cents) filter (where p.source = 'invoice') as invoiced, bool_or(p.waits) as waits
      from parts p group by p.line_id
  ), summed as (
    select m.*, (abs(m.amount_cents) - coalesce(s.taken, 0))::bigint as left_cents, coalesce(s.refunded, 0) as refunded,
           s.booked, s.invoiced, s.waits
      from moved m left join sums s on s.line_id = m.id
  )
  select x.id, case
           when x.outgoing_payment_id is not null or (x.amount_cents < 0 and x.booked is not null) then
             case when x.left_cents > 0 then x.state else 'reconciled' end
           -- money out that names a credit note paid it back
           when x.amount_cents < 0 and x.invoice_id is not null then 'reconciled'
           when x.amount_cents > 0 and x.refunded >= x.amount_cents then 'matched'
           when x.payment_ledger_id is not null then
             case when x.waits then 'pending'
                  when x.invoiced >= x.amount_cents - coalesce(x.booked, 0) then 'matched'
                  else 'recorded' end
           when x.amount_cents > 0 and x.state = 'open' and x.left_cents <= 0 then 'matched'
           else x.state end, x.left_cents
    from summed x;
$fn$;
revoke execute on function public.bank_lines_standing(uuid, date, date) from public, anon, authenticated;

-- How many movements each statement of the business [p_workspace_id] holds, and how many of them are still to do: open, to
-- review, or with money left over by the customers it was given to, for that is nobody's credit.
-- restates 1378
create or replace function public.bank_statement_counts(p_workspace_id uuid)
returns table (statement_id uuid, lines bigint, open bigint)
language sql stable security definer set search_path = public as $fn$
  select l.statement_id, count(*),
         count(*) filter (where x.status in ('open', 'review') or (l.payment_ledger_id is not null and x.left_cents > 0))
    from public.bank_lines_standing(p_workspace_id, '-infinity', 'infinity') x
    join public.bank_statement_lines l on l.id = x.line_id
   group by l.statement_id;
$fn$;
revoke execute on function public.bank_statement_counts(uuid) from public, anon, authenticated;

-- The figures read where the movements of their months stand from there. Nothing else of them changes.
do $patch$
declare
  v text := pg_temp.anchor_replace(pg_get_functiondef('public.kpi_bank_movements(uuid, text, text)'::regprocedure),
$a$           public.bank_line_status(l) as status,
           exists (select 1 from public.bank_line_closures c
                    where c.id = l.closure_id and c.ending = 'set_aside' and c.kind = 'own_transfer') as own_transfer,
           least(public.bank_line_left_cents(l), abs(l.amount_cents)) as left_cents
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id and l.booking_date between v_start and v_cut
$a$,
$b$           x.status,
           exists (select 1 from public.bank_line_closures c
                    where c.id = l.closure_id and c.ending = 'set_aside' and c.kind = 'own_transfer') as own_transfer,
           least(x.left_cents, abs(l.amount_cents)) as left_cents
      from public.bank_lines_standing(p_workspace_id, v_start, v_cut) x
      join public.bank_statement_lines l on l.id = x.line_id
$b$);
begin
  if v is null then raise exception 'kpi_bank_movements is not as expected' using errcode = 'P0001'; end if;
  execute v;
end
$patch$;

select public.set_deskilo_schema_version(1379);
