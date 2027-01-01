-- SPDX-License-Identifier: AGPL-3.0-or-later
-- "Invoiced" is one amount: every figure that says what a business invoiced in some months answers the same, credit notes taken off.
-- An invoice counts in its billing month, else in the month it was issued on the clock of the business; a credit note in the month it
-- was issued. New York, so that the last evening of a month there is already the next month in UTC:
--   A   300.00  the month of May of a member, issued on 1 June        F  400.00  May, voided, and its credit note f, which is not
--   B   950.00  a standalone invoice of 9 May                         G  370.00  the settlement of A and D, issued on 15 June
--   c  -100.00  the credit note of B, 20 May                          H  200.00  a standalone invoice of 12 June
--   D    70.00  a standalone invoice of 31 May, 23:30                 j  -10.00  a credit note of H of July that carries the month May
--   e   -50.00  the credit note of A, issued on 10 June               K, L       9.00 euros and 5.00 dollars, both of August
-- May: 300 + 950 - 100 + 70 = 1,220.00. June: 200 - 50 = 150.00. July: -10.00.
-- A second business, also in New York, for two months beside each other:
--   M  100.00  the membership of January, issued on 1 February        r  -10.00  credited of R on 2 February
--   R   30.00  a room on 31 January, 23:30, paid on 5 February
-- January: 130.00. February: -10.00, and 30.00 came in.
begin;
select plan(40);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-1570' || lpad(n::text, 8, '0'))::uuid;
$$;
create function pg_temp.flags() returns jsonb language sql immutable as $$
  select jsonb_object_agg(f, true) from unnest(array['moneyTab', 'invoicing', 'workspaceStatus', 'workspaceOverview', 'purchases', 'purchaseAnalytics',
    'supplyExpenses', 'inputVat', 'standaloneInvoicing', 'billingCustomers', 'salesOrders', 'spaceRental', 'multiSite', 'organisation']) f;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(i), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'u' || i || '@invoiced-1570.test', '', now(), now(), now()
  from generate_series(1, 3) i;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags) values
  (pg_temp.u(10), 'One amount', 'FR', 'EUR', 'America/New_York', pg_temp.u(1), 'dev',
   pg_temp.flags()),
  (pg_temp.u(11), 'Another', 'FR', 'EUR', 'America/New_York', pg_temp.u(3), 'dev', '{}'),
  (pg_temp.u(12), 'Two months', 'FR', 'EUR', 'America/New_York', pg_temp.u(1), 'dev', pg_temp.flags());
-- a house of an organisation: the page over its houses says the amount too
insert into public.organisations (id, name, head_workspace_id) values (pg_temp.u(50), 'One', pg_temp.u(10)), (pg_temp.u(52), 'Two', pg_temp.u(12));
update public.workspaces w set organisation_id = o.id from public.organisations o where o.head_workspace_id = w.id and w.id in (pg_temp.u(10), pg_temp.u(12));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(21), pg_temp.u(10), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(22), pg_temp.u(10), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(23), pg_temp.u(11), pg_temp.u(3), true, true, 'active'),
  (pg_temp.u(24), pg_temp.u(12), pg_temp.u(1), true, true, 'active');

-- One invoice as it is stored, with one line of a service, free of VAT, so that its net is its total.
create function pg_temp.invoice(n int, p_member int, p_total int, p_period text, p_issued timestamptz, p_credits int default null,
                                p_kind text default 'full', p_voided timestamptz default null, p_settled_by int default null,
                                p_currency text default 'EUR') returns void language sql as $$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, issued_at, period, kind, vat_totals, credit_of_invoice_id, voided_at,
                               settled_by_invoice_id)
  select pg_temp.u(n), m.workspace_id, m.id, m.id, 'N-' || n, 'T',
          jsonb_build_array(jsonb_build_object('kind', 'service', 'label', 'Work', 'amount_cents', p_total, 'net_cents', p_total)),
          p_total, p_currency, 'Name', 'One amount', 'Owner', 'sig', p_issued, p_period, p_kind,
          jsonb_build_array(jsonb_build_object('percent', 0, 'category', 'Z', 'gross_cents', p_total, 'net_cents', p_total, 'vat_cents', 0)),
          case when p_credits is not null then pg_temp.u(p_credits) end, p_voided, case when p_settled_by is not null then pg_temp.u(p_settled_by) end
    from public.members m where m.id = pg_temp.u(p_member);
$$;
select pg_temp.invoice(107, 22, 37000, null, '2025-06-15T10:00:00Z', p_kind => 'settlement');
select pg_temp.invoice(101, 22, 30000, '2025-05', '2025-06-01T12:00:00Z', p_settled_by => 107);
select pg_temp.invoice(102, 22, 95000, null, '2025-05-09T10:00:00Z');
select pg_temp.invoice(103, 22, -10000, null, '2025-05-20T10:00:00Z', p_credits => 102);
select pg_temp.invoice(104, 22, 7000, null, '2025-06-01T03:30:00Z', p_settled_by => 107);
select pg_temp.invoice(105, 22, -5000, null, '2025-06-10T10:00:00Z', p_credits => 101);
select pg_temp.invoice(106, 22, 40000, null, '2025-05-11T10:00:00Z', p_voided => '2025-05-13T10:00:00Z');
select pg_temp.invoice(116, 22, -40000, null, '2025-05-12T10:00:00Z', p_credits => 106);
select pg_temp.invoice(108, 21, 20000, null, '2025-06-12T10:00:00Z');
select pg_temp.invoice(109, 21, -1000, '2025-05', '2025-07-02T10:00:00Z', p_credits => 108);
select pg_temp.invoice(110, 22, 900, null, '2025-08-03T10:00:00Z');
select pg_temp.invoice(111, 22, 500, null, '2025-08-04T10:00:00Z', p_currency => 'USD');
select pg_temp.invoice(121, 24, 10000, '2026-01', '2026-02-01T15:00:00Z');
select pg_temp.invoice(122, 24, 3000, null, '2026-02-01T04:30:00Z');
select pg_temp.invoice(123, 24, -1000, null, '2026-02-02T15:00:00Z', p_credits => 122);
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period)
values (pg_temp.u(61), pg_temp.u(12), pg_temp.u(24), 'credit', 'payment', 3000, 'bank transfer', '2026-02');
insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, matched_at)
values (pg_temp.u(12), pg_temp.u(122), pg_temp.u(61), 3000, 'exact', '2026-02-05T15:00:00Z');
-- no payment term is kept for the invoices of May: they fall due on no known day
delete from public.invoice_maturities where invoice_id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(104));
-- everything was sold for one project, so its sales are what the business invoiced
insert into public.freelance_projects (id, workspace_id, customer, title, starts) values
  (pg_temp.u(40), pg_temp.u(10), pg_temp.u(22), 'The work', '2025-01-01'), (pg_temp.u(41), pg_temp.u(12), pg_temp.u(24), 'The rooms', '2025-01-01');
insert into public.customer_orders (id, workspace_id, subject_member_id, reference, status, order_type, project_id)
select pg_temp.u(200 + n), p.workspace_id, p.customer, 'O-' || n, 'invoiced', 'project', p.id
  from unnest(array[1, 2, 4, 6, 8, 10, 11, 21, 22]) n join public.freelance_projects p on p.id = pg_temp.u(case when n < 20 then 40 else 41 end);
-- which order an invoice belongs to is written by its issuing alone, with a revision and a draft that no figure reads
set local session_replication_role = replica;
insert into public.customer_order_invoicings (order_id, workspace_id, revision_id, draft_id, invoice_id, invoiced_by_member_id, company_id)
select o.id, o.workspace_id, gen_random_uuid(), gen_random_uuid(), pg_temp.u(100 + n), pg_temp.u(21), o.company_id
  from unnest(array[1, 2, 4, 6, 8, 10, 11, 21, 22]) n join public.customer_orders o on o.id = pg_temp.u(200 + n);
set local session_replication_role = origin;

-- What each figure says the business ws invoiced from p_from to p_to, credit notes taken off, in minor units.
create function pg_temp.said(ws uuid, p_from text, p_to text) returns table (reader text, minor text) language plpgsql as $$
declare
  f jsonb := public.kpi_finance_summary(ws, p_from, p_to);
  s jsonb := public.workspace_status(ws, p_from, p_to);
  q jsonb := public.kpi_sales_quality(ws, p_from, p_to);
begin
  return query values
    ('the overview', ((f ->> 'invoiced_minor')::bigint - (f ->> 'credit_notes_minor')::bigint)::text),
    ('the status', ((s #>> '{revenue,invoiced_cents}')::bigint - (s #>> '{revenue,credit_notes_cents}')::bigint)::text),
    ('the kinds of the status', (select sum(k.value::bigint)::text from jsonb_each_text(s #> '{revenue,by_kind}') k)),
    ('the members of the status', (select sum((m ->> 'invoiced_cents')::bigint)::text from jsonb_array_elements(s -> 'members') m)),
    ('the sales', q #>> '{revenue,gross_minor}'),
    ('the months of the sales', (select sum((m ->> 'gross_minor')::bigint)::text from jsonb_array_elements(q #> '{revenue,months}') m)),
    ('the customers', public.kpi_customer_quality(ws, p_from, p_to) #>> '{concentration,net_minor}'),
    ('the result', public.kpi_costs_summary(ws, p_from, p_to) ->> 'net_sales_minor'),
    ('the projects', public.kpi_project_margin(ws, p_from, p_to) ->> 'sales_minor'),
    ('the houses', (select h #>> '{figures,invoiced,minor}' from public.workspaces w
       cross join lateral jsonb_array_elements(public.organisation_overview_v1(w.organisation_id, p_from, p_to) -> 'houses') h
      where w.id = ws and h ->> 'workspace_id' = ws::text));
end $$;
-- The readers whose answer differs from p_minor, with what they say; empty when all agree.
create function pg_temp.others(p_from text, p_to text, p_minor bigint, p_business int default 10) returns text language sql as $$
  select coalesce(string_agg(s.reader || ' ' || coalesce(s.minor, 'nothing'), ', ' order by s.reader collate "C"), '')
    from pg_temp.said(pg_temp.u(p_business), p_from, p_to) s where s.minor is distinct from p_minor::text;
$$;
-- The documents behind the amount of one month, with their amounts.
create function pg_temp.documents(p_business int, p_month text) returns text language sql as $$
  select string_agg(right(i.id::text, 3) || ' ' || i.total_cents, ', ' order by i.id) from public.invoiced_in(pg_temp.u(p_business), p_month, p_month) i;
$$;
do $$ begin perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true); end $$;

-- ── one amount ──
select is(pg_temp.others('2025-05', '2025-05', 122000), '', 'May: the month of a member, two standalone invoices and a credit note, the same in every figure');
select is(pg_temp.others('2025-06', '2025-06', 15000), '', 'June: a standalone invoice less the credit note of an invoice of May; the settlement counts nothing again');
select is(pg_temp.others('2025-07', '2025-07', -1000), '', 'July: a credit note counts when it was issued, whatever month it carries');
select is(pg_temp.others('2025-05', '2025-07', 136000), '', 'the three months are the sum of their months');

-- ── two months beside each other ──
select is(pg_temp.others('2026-01', '2026-01', 13000, 12), '', 'January: its membership, though issued in February, and the room of its last evening');
select is(pg_temp.others('2026-02', '2026-02', -1000, 12), '', 'February: what was credited, below zero');
select is(pg_temp.others('2026-01', '2026-02', 12000, 12), '', 'the two together');
select is((select t #>> '{invoiced,minor}' from jsonb_array_elements(public.organisation_overview_v1(pg_temp.u(52), '2026-01', '2026-02') -> 'totals') t), '12000',
  'the total over the houses of an organisation');
select is(pg_temp.documents(12, '2026-01'), '121 10000, 122 3000', 'January: these two documents and no others');
select is(pg_temp.documents(12, '2026-02'), '123 -1000', 'February: the credit note');
select is((select string_agg(m.key || ' ' || (public.kpi_finance_summary(pg_temp.u(12), m.key, m.key) ->> 'collected_minor'), ', ' order by m.key)
             from unnest(array['2026-01', '2026-02']) m(key)), '2026-01 0, 2026-02 3000', 'the money of the room came in in February');
select is((select string_agg(right(l.invoice_id::text, 3) || ' ' || l.period || ' ' || l.gross, ', ' order by l.invoice_id) from public.kpi_sales_lines(pg_temp.u(12), '2026-01', '2026-02') l),
  '121 2026-01 10000, 122 2026-01 3000, 123 2026-02 -1000', 'the lines behind the sales are of the same documents');

-- ── the parts of it ──
select is(j ->> 'invoiced_minor' || ' in ' || (j ->> 'invoices') || ', ' || (j ->> 'credit_notes_minor'), '132000 in 3, 10000',
  'the overview says the invoices, and the credit notes apart') from public.kpi_finance_summary(pg_temp.u(10), '2025-05', '2025-05') j;
select is(j #>> '{revenue,invoiced_cents}' || ' ' || (j #>> '{revenue,credit_notes_cents}'), '132000 10000', 'the status says the same two')
  from public.workspace_status(pg_temp.u(10), '2025-05', '2025-05') j;
select is((select string_agg(m ->> 'invoiced_cents', ' ' order by m ->> 'member_id') from jsonb_array_elements(j -> 'members') m), '20000 -5000',
  'June of each member in the status') from public.workspace_status(pg_temp.u(10), '2025-06', '2025-06') j;
select is(j #> '{credit,months}', '[{"month": "2025-05", "credited_minor": "10000", "written_off_minor": "0"}, {"month": "2025-06", "credited_minor": "5000", "written_off_minor": "0"}, {"month": "2025-07", "credited_minor": "1000", "written_off_minor": "0"}]',
  'a credit note stands in the month it was issued') from public.kpi_customer_quality(pg_temp.u(10), '2025-05', '2025-07') j;
select is((select string_agg(m ->> 'month' || ' ' || (m ->> 'gross_minor'), ', ' order by m ->> 'month') from jsonb_array_elements(j #> '{revenue,months}') m),
  '2025-05 122000, 2025-06 15000, 2025-07 -1000', 'the months of the sales') from public.kpi_sales_quality(pg_temp.u(10), '2025-05', '2025-07') j;
select is(j #>> '{payment,cohorts,unknown_due,count}', '3', 'an invoice without a due date is looked for in its month, a standalone one too')
  from public.kpi_customer_quality(pg_temp.u(10), '2025-05', '2025-05') j;

-- ── the month of an invoice ──
select is((select string_agg(right(l.invoice_id::text, 3) || ' ' || coalesce(l.period, 'none'), ', ' order by l.invoice_id) from public.kpi_sales_lines(pg_temp.u(10), '2025-05', '2025-08') l),
  '101 2025-05, 102 2025-05, 103 2025-05, 104 2025-05, 105 2025-06, 108 2025-06, 109 2025-07, 110 2025-08, 111 2025-08', 'every line of a sale says its month');
select is((select count(*)::int from public.invoiced_in(pg_temp.u(10), '2025-05', '2025-08') m join public.invoices i on i.id = m.id
            where m.month is distinct from public.invoice_month(i.period, i.credit_of_invoice_id, i.issued_at, 'America/New_York')
               or m.month not between '2025-05' and '2025-08'), 0, 'who counts and in which month is one rule');
select is(public.invoice_month('2025-05', null, '2025-06-01T12:00:00Z', 'America/New_York'), '2025-05', 'the billing month comes first');
select is(public.invoice_month(null, null, '2025-06-01T03:30:00Z', 'America/New_York'), '2025-05', 'the last evening of May in New York');
select is(public.invoice_month(null, null, '2025-06-01T03:30:00Z', 'UTC'), '2025-06', '... is June in UTC');
select is(public.invoice_month('', null, '2025-05-31T22:30:00Z', 'Europe/Paris'), '2025-06', 'an empty month is none');
select is(public.invoice_month('2025-05', pg_temp.u(108), '2025-07-02T10:00:00Z', 'America/New_York'), '2025-07', 'a credit note: when it was issued');
select is((select string_agg(right(m.id::text, 3), ' ' order by m.id) from public.invoiced_in(pg_temp.u(10), '2025-05', '2025-06') m),
  '101 102 103 104 105 108', 'a voided invoice, its credit note and a settlement are not among them, and none stands there twice');
select is((select count(*)::int from public.invoiced_in(pg_temp.u(11), '2025-05', '2025-08')), 0, 'nothing of one business is in another');

-- ── the last half hour of a month, where the day begins before UTC and where it ends after it ──
-- 23:30 on 31 March and half an hour into April in Auckland; 23:30 on 30 April and half an hour into May in Honolulu. Each stands in
-- another month when it is read in the other place. The last two are a settlement and what was credited of it.
do $$ begin perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(3), 'role', 'authenticated')::text, true); end $$;
select pg_temp.invoice(131, 23, 100, null, '2026-03-31T10:30:00Z');
select pg_temp.invoice(132, 23, 200, null, '2026-03-31T11:30:00Z');
select pg_temp.invoice(137, 23, 700, null, '2026-06-03T10:00:00Z', p_kind => 'settlement');
select pg_temp.invoice(133, 23, 300, null, '2026-05-01T09:30:00Z', p_settled_by => 137);
select pg_temp.invoice(134, 23, 400, null, '2026-05-01T10:30:00Z', p_settled_by => 137);
select pg_temp.invoice(138, 23, -50, null, '2026-06-04T10:00:00Z', p_credits => 137);
create function pg_temp.months(p_zone text) returns text language plpgsql as $$
begin
  update public.workspaces set timezone = p_zone where id = pg_temp.u(11);
  return (select string_agg(right(m.id::text, 3) || ' ' || m.month, ', ' order by m.id) from public.invoiced_in(pg_temp.u(11), '2026-03', '2026-06') m);
end $$;
select is(pg_temp.months('Pacific/Auckland'), '131 2026-03, 132 2026-04, 133 2026-05, 134 2026-05, 138 2026-06', 'in Auckland the half hours of 31 March and 1 April are two months');
select is(pg_temp.documents(11, '2026-03'), '131 100', '... and March alone holds the first of them');
select is(pg_temp.months('Pacific/Honolulu'), '131 2026-03, 132 2026-03, 133 2026-04, 134 2026-05, 138 2026-06', 'in Honolulu those of 30 April and 1 May are');
select is(pg_temp.documents(11, '2026-04'), '133 300', '... and April alone holds the first of these');
select is(pg_temp.documents(11, '2026-06'), '138 -50', 'what is credited of a settlement is taken off, the settlement itself counts nothing');
do $$ begin perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true); end $$;

-- ── two currencies ──
select is(j ->> 'net_minor', null, 'August has euros and dollars: no sum of the sales') from (select public.kpi_sales_quality(pg_temp.u(10), '2025-08', '2025-08') -> 'revenue' as j) x;
select ok((public.kpi_finance_summary(pg_temp.u(10), '2025-08', '2025-08') -> 'reasons') ? 'currency_mix', 'the overview says so');
select ok((public.kpi_costs_summary(pg_temp.u(10), '2025-08', '2025-08') -> 'reasons') ? 'currency_mix', 'the result says so');
select ok((public.kpi_customer_quality(pg_temp.u(10), '2025-08', '2025-08') -> 'reasons') ? 'currency_mix', 'the customers say so');
select is(j ->> 'sales_minor' || ' ' || (j ->> 'other_currency'), '900 1', 'the projects count the other currency apart') from public.kpi_project_margin(pg_temp.u(10), '2025-08', '2025-08') j;

-- ── who may ask ──
select ok(not has_function_privilege('authenticated', 'public.invoiced_in(uuid, text, text)', 'execute')
  and not has_function_privilege('anon', 'public.invoiced_in(uuid, text, text)', 'execute'), 'only the figures ask which invoices count');
do $$ begin perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(2), 'role', 'authenticated')::text, true); end $$;
select throws_ok(format('select public.workspace_status(%L, ''2025-05'', ''2025-05'')', pg_temp.u(10)), 'DKN01', null, 'a member still reads no status');
do $$ begin perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true); end $$;
select throws_ok(format('select public.workspace_status(%L, ''2025-13'', ''2025-13'')', pg_temp.u(10)), 'DKN02', null, 'a month that does not exist is refused');

select * from finish();
rollback;
