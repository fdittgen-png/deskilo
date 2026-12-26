-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A project says where it stands: hours, sales by how far they are, what is unpaid, the next event and, for whoever manages
-- purchases, cost and margin. Each figure is measured against its source: the sales against the net amounts of the lines that
-- were issued, unpaid against the rows of the receivables for the same invoices. A cost typed with VAT takes the margin away
-- instead of making it wrong, work of tomorrow is planned and nothing else, work on a voided or wholly credited invoice is
-- counted apart.
-- Reading writes nothing and takes no lock, a save creates no approval, and the table of rights holds for every operation of
-- the book: the owner, a colleague who sees the finances, a member, another business and an assistant. Rolled back.
begin;
select plan(79);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001387' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(n int, more jsonb default '{}') returns void language sql as $f$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated') || more)::text, true);
$f$;
-- what the operation answers, or the code and the detail (without one, the sentence) of its refusal
create function pg_temp.got(w int, op text, data jsonb) returns text language plpgsql as $f$
declare
  sentence text;
  detail text;
begin
  return public.project_work_v1(pg_temp.u(w), op, data)::text;
exception when others then
  get stacked diagnostics sentence = message_text, detail = pg_exception_detail;
  return sqlstate || ' ' || coalesce(nullif(detail, ''), sentence);
end
$f$;
-- the overview of a project; a refusal is the key refused
create function pg_temp.over(n int, w int default 101) returns jsonb language sql volatile as $f$
  select case when got like '{%' then got::jsonb else jsonb_build_object('refused', got) end
    from pg_temp.got(w, 'overview', jsonb_build_object('project', pg_temp.u(n))) got
$f$;
-- an entry as the app sends it: a time of an hour at 80.00 unless the case says otherwise
create function pg_temp.work(n int, p int, more jsonb default '{}') returns jsonb language sql stable as $f$
  select jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(p), 'kind', 'Time', 'label', 'Work ' || n,
    'day', '2026-03-10', 'minutes', 60, 'sell', 80) || more
$f$;
create function pg_temp.book(n int, more jsonb default '{}') returns jsonb language sql stable as $f$
  select jsonb_build_object('id', pg_temp.u(n), 'title', 'Project ' || n, 'customer', pg_temp.u(205), 'starts', '2026-01-05') || more
$f$;
-- a step of the fixture, which has to succeed
create function pg_temp.must(op text, data jsonb, w int default 101) returns jsonb language sql as $f$
  select public.project_work_v1(pg_temp.u(w), op, data)
$f$;
-- everything open of a project becomes a draft; the draft gets its due day and becomes an invoice
create function pg_temp.drafted(p int) returns uuid language sql as $f$
  select (pg_temp.must('invoice', jsonb_build_object('project', pg_temp.u(p))) ->> 'draft_id')::uuid
$f$;
create function pg_temp.issued(p_draft uuid) returns uuid language sql as $f$
  update public.standalone_invoice_drafts set due_on = public.workspace_today(workspace_id) + 30 where id = p_draft;
  select (public.issue_standalone_invoice_v1(pg_temp.u(101), p_draft, d.revision, gen_random_uuid()) ->> 'invoice_id')::uuid
    from public.standalone_invoice_drafts d where d.id = p_draft
$f$;
-- the owner matches a new payment to an invoice
create function pg_temp.pay(p_invoice uuid, p_cents int, p_resolution text) returns void language plpgsql as $f$
declare v_ledger uuid;
begin
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
  values (pg_temp.u(101), pg_temp.u(205), 'credit', 'payment', p_cents, 'Transfer', '2026-04', '2026-04-10') returning id into v_ledger;
  perform public.match_invoice(p_invoice, v_ledger, p_resolution, 'note');
end
$f$;
create temporary table made (what text primary key, id uuid, n bigint, facts jsonb);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'overview1391-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address) values
  (pg_temp.u(101), 'Overview 1391', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "standaloneInvoicing": true, "purchases": true, "invoiceCreditNotes": true}',
   '{"co_owner": ["issueInvoices"], "admin": ["viewFinances"]}', 'vat_registered', 'FR40303265045', '30326504500014',
   '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas'),
  (pg_temp.u(102), 'Overview 1391 yen', 'FR', 'JPY', 'Asia/Tokyo', pg_temp.u(5), '{"standaloneInvoicing": true}', '{}',
   'not_subject', '', '', '', '', '', '');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(6), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(102), pg_temp.u(5), true, true, 'none', 'active', '2026-01-01');
insert into public.profiles (id, display_name, street, postal_code, city, country_code) values (pg_temp.u(6), 'Ada Payer', '1 rue Haute', '34120', 'Pézenas', 'FR')
  on conflict (id) do update set display_name = excluded.display_name, street = excluded.street, postal_code = excluded.postal_code,
    city = excluded.city, country_code = excluded.country_code;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(301), pg_temp.u(101), 'Standard', 20, 'S', true, true, '2000-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(601), pg_temp.u(101), '1', 'Studio Nord');
do $$ begin
  perform pg_temp.act_as(1, '{"aal": "aal2"}');
  perform pg_temp.must('create', pg_temp.book(401, '{"hours": 25, "budget": 1000}'));
  perform pg_temp.must('create', pg_temp.book(402, '{"budget": 1279.99, "cost_budget": 840}'));
  perform pg_temp.must('create', pg_temp.book(n)) from generate_series(403, 404) n;
end $$;

-- ── a save is no approval, and a project with nothing on it reads as nothing ──
insert into made (what, n) select 'events', count(*) from public.events;
select is(pg_temp.got(101, 'update', pg_temp.book(401, jsonb_build_object('hours', 30, 'budget', 1000, 'lead', pg_temp.u(204), 'supply', 'general',
  'cost_budget', 9000))), '{}', 'the owner changes budgets, lead and kind of service');
select is((select count(*) from public.events), (select n from made where what = 'events'), 'no event waits for an approval because of it');
select is(pg_temp.over(403), '{"minutes_posted": 0, "sales": {"planned": 0, "ready": 0, "in_review": 0, "invoiced": 0, "paid": 0}, "unpaid": 0,
  "cost": 0, "costs_with_vat": 0, "margin": 0}', 'a project without work: every sum is 0, what nobody planned has no key');
select is(pg_temp.over(499), '{"refused": "DKG11 {\"field\": \"project\", \"reason\": \"unknown\"}"}', 'a project that is not there is refused');
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- ── 25 hours at 40.00 on two invoices, one paid and one paid in part ──
do $$ begin
  perform pg_temp.must('add', pg_temp.work(501, 401, '{"minutes": 120, "sell": 40}'));
  insert into made (what, id) values ('first draft', pg_temp.drafted(401));
  perform pg_temp.must('add', pg_temp.work(502, 401, '{"minutes": 1380, "sell": 40}'));
end $$;
select is(pg_temp.over(401) -> 'sales', '{"planned": 0, "ready": 92000, "in_review": 8000, "invoiced": 0, "paid": 0}',
  'open work is ready, work on a draft is in review');
do $$ begin
  insert into made (what, id) values ('first', pg_temp.issued((select id from made where what = 'first draft'))), ('second', pg_temp.issued(pg_temp.drafted(401)));
end $$;
select is(pg_temp.over(401) -> 'sales', '{"planned": 0, "ready": 0, "in_review": 0, "invoiced": 100000, "paid": 0}', 'both drafts are issued');
select is(pg_temp.over(401) -> 'unpaid', '120000', 'nothing is paid yet: unpaid includes the VAT');
do $$ begin
  perform pg_temp.pay((select id from made where what = 'first'), 9600, 'exact');
  perform pg_temp.pay((select id from made where what = 'second'), 10400, 'under_accepted');
end $$;
select is(pg_temp.over(401) -> 'unpaid', '100000', 'one invoice paid, the other in part: 1,000.00 is unpaid');
select is(pg_temp.over(401) -> 'unpaid', (select to_jsonb(sum(r.still_due_cents)::bigint) from public.business_receivable_rows(pg_temp.u(101)) r
  where r.id in (select id from made where what in ('first', 'second'))), 'as the receivables say for the same invoices');
select is(pg_temp.over(401) -> 'sales', '{"planned": 0, "ready": 0, "in_review": 0, "invoiced": 92000, "paid": 8000}',
  'the work of the paid invoice is paid, the other is invoiced');
select is((select jsonb_build_array(o -> 'hours_planned', o -> 'minutes_posted', o -> 'sales_budget', o -> 'budget_state') from pg_temp.over(401) o),
  '[30, 1500, 100000, "within"]', '30 hours planned, 25 posted; sales of exactly the budget are within it');

-- ── 16 hours at 80.00 that cost 52.50 an hour ──
do $$ begin
  perform pg_temp.must('add', pg_temp.work(511, 402, jsonb_build_object('minutes', 960, 'supplier', pg_temp.u(601), 'cost_net', '52.50')));
end $$;
select is((select jsonb_build_array(o -> 'sales' -> 'ready', o -> 'cost', o -> 'margin') from pg_temp.over(402) o), '[128000, 84000, 44000]',
  '1,280.00 of sales, 840.00 of cost, 440.00 of margin');
select is((select jsonb_build_array(o -> 'cost_budget', o -> 'cost_state', o -> 'sales_budget', o -> 'budget_state') from pg_temp.over(402) o),
  '[84000, "within", 127999, "over"]', 'a cost of exactly its budget is within, sales a cent above theirs are over');
insert into made (what, facts) values ('today', pg_temp.over(402));
do $$ begin
  perform pg_temp.must('add', pg_temp.work(512, 402, jsonb_build_object('kind', 'Sale', 'day', public.workspace_today(pg_temp.u(101)) + 1, 'sell', 500,
    'supplier', pg_temp.u(601), 'cost_net', 100)));
  perform pg_temp.must('add', pg_temp.work(515, 402, jsonb_build_object('day', public.workspace_today(pg_temp.u(101)) + 1, 'supplier', pg_temp.u(601),
    'cost_net', 50)));
end $$;
select is(pg_temp.over(402), (select jsonb_set(facts, '{sales,planned}', '58000') from made where what = 'today'),
  'a sale and an hour of tomorrow are planned and in no other figure: not their price, their cost nor the time');
do $$ begin perform pg_temp.must('add', pg_temp.work(513, 402, jsonb_build_object('supplier', pg_temp.u(601), 'cost', 60))); end $$;
select ok((select o -> 'costs_with_vat' = '1' and not o ? 'margin' and o -> 'cost' = '84000' and o -> 'sales' -> 'ready' = '136000'
  from pg_temp.over(402) o), 'a cost typed with VAT is counted, stands in no sum and takes the margin away');
do $$ begin perform pg_temp.must('add', pg_temp.work(514, 402, jsonb_build_object('kind', 'Purchase', 'sell', null, 'supplier', pg_temp.u(601), 'cost_net', '0.01'))); end $$;
select ok((select o -> 'cost' = '84001' and o ->> 'cost_state' = 'over' from pg_temp.over(402) o), 'a purchase is cost; a cent above the cost budget is over');
do $$ begin perform pg_temp.act_as(2); end $$;
select is(pg_temp.over(402), (select jsonb_build_object('minutes_posted', 1020, 'sales_budget', 127999, 'budget_state', 'over', 'unpaid', 0,
  'sales', '{"planned": 58000, "ready": 136000, "in_review": 0, "invoiced": 0, "paid": 0}'::jsonb)),
  'who invoices but does not manage purchases gets no key about cost');

-- ── each amount is the one of its line, and a voided invoice is counted apart ──
do $$ begin
  perform pg_temp.act_as(1, '{"aal": "aal2"}');
  perform pg_temp.must('add', pg_temp.work(520 + n, 404, jsonb_build_object('minutes', m, 'sell', '33.33'))) from (values (1, 20), (2, 50), (3, 7), (4, 1)) c(n, m);
  perform pg_temp.must('add', pg_temp.work(525, 404, '{"kind": "Sale", "sell": "0.01"}'));
  insert into made (what, facts) values ('ready', pg_temp.over(404) -> 'sales' -> 'ready');
  insert into made (what, id) values ('third', pg_temp.issued(pg_temp.drafted(404)));
end $$;
select is((select facts from made where what = 'ready'), (select to_jsonb(sum((l -> 'commercial' -> 'amounts' ->> 'net_minor')::bigint)::bigint)
  from public.invoices i, jsonb_array_elements(i.lines) l where i.id = (select id from made where what = 'third')),
  'what was ready is what the lines of the invoice came to, each rounded once');
select is(pg_temp.over(404) -> 'sales' -> 'invoiced', (select facts from made where what = 'ready'), 'and stays the same once it is invoiced');
do $$ begin perform public.void_invoice((select id from made where what = 'third')); end $$;
select ok((select o -> 'on_void_invoice' = '5' and o -> 'unpaid' = '0' and o -> 'sales' = '{"planned": 0, "ready": 0, "in_review": 0, "invoiced": 0, "paid": 0}'
  from pg_temp.over(404) o), 'work on a voided invoice is in no figure; its five entries are named');

-- ── work on an invoice that was credited: in part it stays invoiced, whole it is counted apart like a voided one ──
create function pg_temp.credit(p_invoice uuid, p_quantity text) returns void language sql as $f$
  select public.issue_invoice_credit_note_v1(pg_temp.u(101), p_invoice, gen_random_uuid(),
    jsonb_build_array(jsonb_build_object('line_id', lines -> 0 #>> '{commercial,line_id}', 'quantity', p_quantity))) from public.invoices where id = p_invoice
$f$;
do $$ begin
  perform pg_temp.must('create', pg_temp.book(406));
  perform pg_temp.must('add', pg_temp.work(526, 406));
  insert into made (what, id) values ('fourth', pg_temp.issued(pg_temp.drafted(406)));
  perform pg_temp.credit((select id from made where what = 'fourth'), '0.5');
end $$;
select ok((select o -> 'sales' -> 'invoiced' = '8000' and o -> 'unpaid' = '4800' and not o ? 'on_void_invoice' from pg_temp.over(406) o),
  'half of it credited: the work is invoiced, and the other half is unpaid');
do $$ begin perform pg_temp.credit((select id from made where what = 'fourth'), '0.5'); end $$;
select ok((select o -> 'on_void_invoice' = '1' and o -> 'unpaid' = '0' and o -> 'sales' = '{"planned": 0, "ready": 0, "in_review": 0, "invoiced": 0, "paid": 0}'
  from pg_temp.over(406) o), 'credited whole: nobody paid it, so it is in no figure and named apart');

-- ── the next event ──
insert into public.project_entries (id, workspace_id, project, kind, label, day, at_time, minutes)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(404), 'Event', 'Visit ' || n, d, (d + time '10:00') at time zone 'Europe/Paris', 45
  from (values (531, -2), (532, 3), (533, 2)) c(n, days), lateral (select public.workspace_today(pg_temp.u(101)) + days) t(d);
select is(pg_temp.over(404) -> 'next', (select jsonb_build_object('id', e.id, 'label', 'Visit 533', 'day', e.day, 'at_time', e.at_time, 'minutes', 45)
  from public.project_entries e where e.id = pg_temp.u(533)), 'the next event is the first one to come, not the one that was');

-- ── reading writes nothing and takes no lock: it answers in a transaction that may do neither ──
create function pg_temp.read_only(n int) returns text language plpgsql as $f$
declare v text;
begin
  begin
    set transaction read only;
    v := pg_temp.over(n)::text;
    raise exception 'back' using errcode = 'P0099';
  exception when sqlstate 'P0099' then null;
  end;
  return v;
end
$f$;
select is(pg_temp.read_only(404), pg_temp.over(404)::text, 'the overview is answered where nothing may be written or locked');

-- ── the table of rights ──
create temporary table asked (o int primary key, op text, data jsonb);
insert into asked values
  (1, 'create', pg_temp.book(405)), (2, 'update', pg_temp.book(405, '{"title": "Rights"}')), (3, 'add', pg_temp.work(541, 405)),
  (4, 'bill', pg_temp.work(541, 405)), (5, 'draft', pg_temp.work(541, 405)), (6, 'convert', pg_temp.work(542, 405)),
  (7, 'invoice', pg_temp.work(542, 405)), (8, 'remove', pg_temp.work(549, 405)), (9, 'list', '{}'),
  (10, 'overview', jsonb_build_object('project', pg_temp.u(405)));
do $$ begin perform pg_temp.act_as(3); end $$;
select ok(public.has_permission(pg_temp.u(101), 'viewFinances') and not public.has_permission(pg_temp.u(101), 'issueInvoices'), 'a colleague sees the finances and issues no invoice');
select is(pg_temp.got(101, op, data), case when op in ('add', 'remove') then 'DKN01 {"reason": "right"}' else 'P0001 admins may not issue invoices here' end, op || ' is refused to who only sees the finances') from asked order by o;
do $$ begin perform pg_temp.act_as(4); end $$;
select is(pg_temp.got(101, op, data), case when op in ('add', 'remove') then 'DKN01 {"reason": "right"}' else 'P0001 admins may not issue invoices here' end, op || ' is refused to a member, also to the lead of a project') from asked order by o;
do $$ begin perform pg_temp.act_as(5); end $$;
select is(pg_temp.got(101, op, data), case when op in ('add', 'remove') then 'DKN01 {"reason": "right"}' else 'P0001 not a member' end, op || ' is refused to another business') from asked order by o;
select is(pg_temp.over(405, 102), pg_temp.over(499, 102), 'under its own name another business finds no such project either');
do $$ begin
  perform pg_temp.act_as(1);
  perform pg_temp.must('create', pg_temp.book(405));
  perform pg_temp.must('add', pg_temp.work(542, 405, jsonb_build_object('kind', 'Event', 'sell', null, 'at_time', '2026-03-10T10:00:00+01')));
end $$;
select ok(pg_temp.got(101, op, data) like '{%', op || ' is the owner''s') from asked order by o;
do $$ begin perform pg_temp.act_as(1, '{"client_id": "assistant"}'); end $$;
select is(pg_temp.got(101, op, data), 'DKN01 not allowed', op || ' writes: an assistant may not') from asked where op not in ('draft', 'list', 'overview') order by o;
select ok(pg_temp.got(101, op, data) like '{%', op || ' reads: an assistant may') from asked where op in ('draft', 'list', 'overview') order by o;
select ok((select bool_and(not has_any_column_privilege(r, t, 'select')) from unnest(array['anon', 'authenticated']) r,
  unnest(array['public.freelance_projects', 'public.project_entries']) t), 'no client reads the two tables themselves');
select ok((select bool_and(not has_function_privilege(r, 'public.project_overview(uuid, uuid)', 'execute')) from unnest(array['anon', 'authenticated']) r),
  'nor asks for an overview past the door of the book');

-- ── in yen an amount is whole yen ──
do $$ begin
  perform pg_temp.act_as(5);
  perform pg_temp.must('create', jsonb_build_object('id', pg_temp.u(410), 'title', 'Tokyo', 'customer', pg_temp.u(206), 'starts', '2026-01-05', 'budget', 2000), 102);
  perform pg_temp.must('add', pg_temp.work(551, 410, '{"minutes": 50, "sell": 1801}'), 102);
end $$;
select ok((select o -> 'sales' -> 'ready' = '1501' and o -> 'sales_budget' = '2000' from pg_temp.over(410, 102) o), '50 minutes at 1801 yen are 1501 yen');

select * from finish();
rollback;
