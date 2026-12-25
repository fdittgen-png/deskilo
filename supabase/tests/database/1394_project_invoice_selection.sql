-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The person who invoices a project chooses the work that goes on this invoice. What was not chosen, and what was taken out
-- of a draft again, is offered next time, exactly once; what stands in a draft or on an invoice is refused by name, with the
-- draft it is in. The partners' work of one supplier becomes one bill draft with a line each. Rolled back.
begin;
select plan(54);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001394' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(n int, more jsonb default '{}') returns void language sql as $f$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated') || more)::text, true);
$f$;
-- what the operation answers, or the code and the detail (without one, the sentence) of its refusal
create function pg_temp.got(op text, data jsonb, w int default 101) returns text language plpgsql as $f$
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
-- a choice of entries as the app sends it
create function pg_temp.choice(p int, request int, chosen int[], more jsonb default '{}') returns jsonb language sql stable as $f$
  select jsonb_build_object('project', pg_temp.u(p), 'request_id', pg_temp.u(request),
    'entries', coalesce((select jsonb_agg(pg_temp.u(n)) from unnest(chosen) n), '[]')) || more
$f$;
-- a time of a day, an hour at 90.00 unless the case says otherwise
create function pg_temp.work(n int, p int, day date, more jsonb default '{}') returns void language sql as $f$
  select public.project_work_v1(pg_temp.u(101), 'add', jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(p), 'kind', 'Time',
    'label', 'Work ' || n, 'day', day, 'minutes', 60, 'sell', 90) || more)
$f$;
-- the entries of a project with their states, as the list answers them to whoever asks
create function pg_temp.listed(p int) returns table (n int, facts jsonb) language sql volatile as $f$
  select right(e ->> 'id', 4)::int, e from jsonb_array_elements(public.project_work_v1(pg_temp.u(101), 'list', '{}') -> 'entries') e
   where e ->> 'project' = pg_temp.u(p)::text
$f$;
create function pg_temp.states(p int) returns text language sql volatile as $f$
  select string_agg(n || ' ' || coalesce(facts ->> 'state', '-'), ', ' order by n) from pg_temp.listed(p)
$f$;
-- what the lines of a draft come to before VAT
create function pg_temp.net(p_draft uuid) returns numeric language sql stable as $f$
  select sum(round((l ->> 'quantity')::numeric * (l ->> 'unit_price')::numeric, 2))
    from public.standalone_invoice_drafts d, jsonb_array_elements(d.lines) l where d.id = p_draft
$f$;
create function pg_temp.sales(p int) returns jsonb language sql volatile as $f$
  select public.project_work_v1(pg_temp.u(101), 'overview', jsonb_build_object('project', pg_temp.u(p))) -> 'sales'
$f$;
create function pg_temp.issued(p_draft uuid) returns uuid language sql as $f$
  update public.standalone_invoice_drafts set due_on = public.workspace_today(workspace_id) + 30 where id = p_draft;
  select (public.issue_standalone_invoice_v1(pg_temp.u(101), p_draft, d.revision, gen_random_uuid()) ->> 'invoice_id')::uuid
    from public.standalone_invoice_drafts d where d.id = p_draft
$f$;
-- the draft editor saves the draft without the line of an entry
create function pg_temp.take_out(n int) returns void language sql as $f$
  select public.save_standalone_invoice_draft_v1(d.workspace_id, d.id, d.revision, d.subject_member_id, d.service_date, d.due_on, '', '',
      (select jsonb_agg(l order by o) from jsonb_array_elements(d.lines) with ordinality t(l, o) where l ->> 'line_id' <> e.invoice_line::text))
    from public.project_entries e join public.standalone_invoice_drafts d on d.id = e.invoice where e.id = pg_temp.u(n)
$f$;
create function pg_temp.entry(n int) returns public.project_entries language sql stable as $f$
  select * from public.project_entries where id = pg_temp.u(n)
$f$;
create temporary table made (what text primary key, answer jsonb, n bigint);
create function pg_temp.draft(p_what text) returns uuid language sql stable as $f$
  select (answer ->> 'draft_id')::uuid from made where what = p_what
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'choice1394-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address) values
  (pg_temp.u(101), 'Choice 1394', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "standaloneInvoicing": true, "purchases": true}',
   '{"co_owner": ["issueInvoices"], "admin": ["viewFinances"]}', 'vat_registered', 'FR40303265045', '30326504500014',
   '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas'),
  (pg_temp.u(102), 'Choice 1394 elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{"standaloneInvoicing": true}', '{}', 'not_subject', '', '', '', '', '', '');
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
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(601), pg_temp.u(101), '1', 'Atelier Plume'), (pg_temp.u(602), pg_temp.u(101), '2', 'Studio Nord');
insert into public.freelance_projects (id, workspace_id, customer, title, starts)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(205), 'Project ' || n, '2026-01-05' from generate_series(401, 406) n;
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- ── what is not ticked is offered next time, once ──
do $$ begin
  perform pg_temp.act_as(1, '{"aal": "aal2"}');
  perform pg_temp.work(501, 401, '2026-03-10', '{"minutes": 720}');
  perform pg_temp.work(502, 401, '2026-03-11', '{"minutes": 360}');
  perform pg_temp.work(503, 401, '2026-03-12', '{"minutes": 360}');
end $$;
select is((pg_temp.sales(401) ->> 'ready')::int, 216000, 'the project has 2,160.00 ready');
do $$ begin insert into made (what, answer) values ('first', pg_temp.got('invoice', pg_temp.choice(401, 1, '{502,501}'))::jsonb); end $$;
select is(pg_temp.net(pg_temp.draft('first')), 1620.00, 'the line of 540.00 was not ticked: the draft holds 1,620.00');
select is((select answer ->> 'day' from made where what = 'first'), '2026-03-11', 'on the last day of the chosen work');
select is(pg_temp.states(401), '501 in_review, 502 in_review, 503 ready', 'the list says so of each entry');
select is((select count(*) from public.project_entries e join public.standalone_invoice_drafts d on d.id = e.invoice,
    jsonb_array_elements(d.lines) l where e.project = pg_temp.u(401) and l ->> 'line_id' = e.invoice_line::text
    and l ->> 'description' = 'Project 401 · ' || e.label), 2::bigint, 'each chosen entry names its own line of the draft');
select is(pg_temp.sales(401), '{"planned": 0, "ready": 54000, "in_review": 162000, "invoiced": 0, "paid": 0}', 'the overview counts by the same states');
do $$ begin perform pg_temp.issued(pg_temp.draft('first')); end $$;
select is(pg_temp.states(401), '501 invoiced, 502 invoiced, 503 ready', 'after issue the two are invoiced');
do $$ begin insert into made (what, answer) values ('second', pg_temp.got('invoice', jsonb_build_object('project', pg_temp.u(401)))::jsonb); end $$;
select is(pg_temp.net(pg_temp.draft('second')), 540.00, 'an app that sends no choice takes what is ready: the 540.00');
select is(pg_temp.got('invoice', jsonb_build_object('project', pg_temp.u(401))), 'DKG11 {"field": "entries", "reason": "none_open"}', 'and it is offered once');
do $$ begin perform public.void_invoice((select issued_invoice_id from public.standalone_invoice_drafts where id = pg_temp.draft('first'))); end $$;
select is(pg_temp.states(401), '501 invoiced, 502 invoiced, 503 in_review', 'a voided invoice leaves its work invoiced');

-- ── a line taken out of the draft: the work is ready again ──
do $$ begin
  perform pg_temp.work(n, 402, '2026-03-10') from generate_series(511, 514) n;
  insert into made (what, answer) values ('third', pg_temp.got('invoice', pg_temp.choice(402, 3, '{511,512,513}'))::jsonb);
  perform pg_temp.take_out(512); perform pg_temp.take_out(513);
end $$;
select is(pg_temp.states(402), '511 in_review, 512 ready, 513 ready, 514 ready', 'the entries whose lines were taken out are ready');
select ok((select facts -> 'invoice' = 'null' and not facts ? 'invoice_line' from pg_temp.listed(402) where n = 512)
  and (select facts ->> 'invoice' = pg_temp.draft('third')::text from pg_temp.listed(402) where n = 511),
  'they name no draft, so an app of the last release offers them too; the other names its draft');
select is(pg_temp.sales(402), '{"planned": 0, "ready": 27000, "in_review": 9000, "invoiced": 0, "paid": 0}', 'and count as ready');
select is(pg_temp.got('remove', jsonb_build_object('project', pg_temp.u(402), 'id', pg_temp.u(513))), '{}', 'the old link does not hold one back from being removed');
select is(pg_temp.got('remove', jsonb_build_object('project', pg_temp.u(402), 'id', pg_temp.u(511))), 'DKG11 {"field": "op", "reason": "invalid"}',
  'work in review is not removed');
do $$ begin
  insert into made (what, answer) values ('fourth', pg_temp.got('invoice', pg_temp.choice(402, 4, '{512}'))::jsonb);
  perform pg_temp.issued(pg_temp.draft('third'));
end $$;
select ok(pg_temp.states(402) = '511 invoiced, 512 in_review, 514 ready' and pg_temp.draft('fourth') <> pg_temp.draft('third'),
  'it goes on another draft, and the issue of the first does not touch it');
update public.project_entries set invoice_line = null where id = pg_temp.u(512);
do $$ begin
  update public.standalone_invoice_drafts set lines = '[]' where id = pg_temp.draft('fourth');
end $$;
select is(pg_temp.states(402), '511 invoiced, 512 in_review, 514 ready', 'an entry of before this release names no line and follows its draft as a whole');

-- ── who is not ready is named, all of them, and nothing is written ──
do $$ begin
  perform pg_temp.work(521, 403, '2026-03-10');
  perform pg_temp.work(522, 403, '2026-03-10', '{"kind": "Event", "at_time": "2026-03-10T09:00:00+01", "sell": null}');
  perform pg_temp.work(523, 403, '2026-03-10');
  perform pg_temp.work(524, 403, '2026-03-10');
  update public.project_entries set billable = false where id = pg_temp.u(523);
  insert into made (what, answer) values ('fifth', pg_temp.got('invoice', pg_temp.choice(403, 5, '{524}'))::jsonb);
  insert into made (what, n) select 'drafts', count(*) from public.standalone_invoice_drafts;
end $$;
select is(substr(pg_temp.got('invoice', pg_temp.choice(403, 6, '{521,522,523,524,514,599}')), 7)::jsonb, jsonb_build_object('field', 'entries', 'reason', 'not_ready',
    'entries', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', pg_temp.u(n), 'state', s, 'draft', d)) order by n) from (values
      (514, 'unknown', null), (522, 'unknown', null), (523, 'not_billable', null), (524, 'in_review', pg_temp.draft('fifth')), (599, 'unknown', null)) v(n, s, d))),
  'of another project, an event, not billable, in review and unknown: each is named with its state, a draft with its id');
select is(substr(pg_temp.got('invoice', pg_temp.choice(401, 7, '{501}')), 7)::jsonb, jsonb_build_object('field', 'entries', 'reason', 'not_ready',
    'entries', jsonb_build_array(jsonb_build_object('id', pg_temp.u(501), 'state', 'invoiced', 'draft', pg_temp.draft('first')))), 'what is invoiced names its draft');
select ok((select count(*) from public.standalone_invoice_drafts) = (select n from made where what = 'drafts') and pg_temp.states(403)
  = '521 ready, 522 -, 523 not_billable, 524 in_review', 'nothing was written');
select is(pg_temp.got('invoice', pg_temp.choice(403, 8, '{}')), 'DKG11 {"field": "entries", "reason": "none_open"}', 'an empty choice is refused');
select ok((pg_temp.got('invoice', pg_temp.choice(403, 9, '{521}'))::jsonb) ? 'draft_id', 'the one that is ready goes by itself');
select is(pg_temp.sales(403), '{"planned": 0, "ready": 0, "in_review": 18000, "invoiced": 0, "paid": 0}', 'work that is not billable is no sale');

-- ── the same request, the same entries, two people ──
do $$ begin
  perform pg_temp.work(n, 404, '2026-03-10') from generate_series(531, 533) n;
  insert into made (what, answer) values ('sixth', pg_temp.got('invoice', pg_temp.choice(404, 10, '{531,532}'))::jsonb);
end $$;
select is(pg_temp.got('invoice', pg_temp.choice(404, 10, '{532,531,531}'))::jsonb, (select answer || '{"replayed": true, "bills": []}' from made where what = 'sixth'),
  'the same request again gets the first answer, in whatever order the entries stand');
select is(left(pg_temp.got('invoice', pg_temp.choice(404, 10, '{531,533}')), 5), 'DKG30', 'with another choice it is another request');
do $$ begin perform pg_temp.act_as(2, '{"aal": "aal2"}'); end $$;
select is(substr(pg_temp.got('invoice', pg_temp.choice(404, 11, '{531}')), 7)::jsonb #>> '{entries,0,draft}', pg_temp.draft('sixth')::text,
  'a second person who sends the same entry is told the draft it is in');
do $$ begin perform pg_temp.act_as(1, '{"aal": "aal2"}'); end $$;

-- ── one invoice takes a hundred lines ──
insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, sell)
select pg_temp.u(1000 + n), pg_temp.u(101), pg_temp.u(405), 'Sale', 'Piece ' || n, date '2026-02-01' + n, 1, 10 from generate_series(1, 101) n;
select is(pg_temp.got('invoice', pg_temp.choice(405, 12, array(select generate_series(1001, 1101)))), 'DKG11 {"most": 100, "field": "entries", "reason": "too_many"}',
  'more than a hundred chosen entries are refused');
do $$ begin insert into made (what, answer) values ('hundred', pg_temp.got('invoice', jsonb_build_object('project', pg_temp.u(405)))::jsonb); end $$;
select ok((select jsonb_array_length(answer -> 'lines') from made where what = 'hundred') = 100
  and (select array_agg(n) from pg_temp.listed(405) where facts ->> 'state' = 'ready') = '{1101}', 'without a choice the oldest hundred go, the rest stays ready');

-- ── the partners' work: one bill draft of each supplier ──
do $$ begin
  perform pg_temp.work(n, 406, date '2026-03-01' + n - 540, jsonb_build_object('minutes', 960, 'supplier', pg_temp.u(601), 'cost_net', 70)) from generate_series(541, 545) n;
  perform pg_temp.work(546, 406, '2026-03-20', jsonb_build_object('supplier', pg_temp.u(602), 'cost_net', 50));
  perform pg_temp.work(547, 406, '2026-03-21', jsonb_build_object('supplier', pg_temp.u(602), 'cost_net', 50));
  perform pg_temp.work(548, 406, '2026-03-22');
  insert into made (what, answer) values ('plume', pg_temp.got('invoice', pg_temp.choice(406, 20, '{541,542,543}'))::jsonb);
end $$;
create function pg_temp.bill_of(n int) returns public.purchase_documents language sql stable as $f$
  select d.* from public.purchase_documents d where d.id = (pg_temp.entry(n)).bill
$f$;
select ok((select count(*) = 3 and sum(net_cents) = 336000 and sum(tax_cents) = 67200 and count(distinct purchase_id) = 1 from public.purchase_lines
    where purchase_id = (pg_temp.entry(541)).bill), 'three entries of one supplier: one bill draft with three lines, 3,360.00 before VAT');
select ok((select b.service_from = '2026-03-02' and b.service_to = '2026-03-04' and b.state = 'draft' from pg_temp.bill_of(543) b)
  and (select answer -> 'bills' = jsonb_build_array((pg_temp.entry(541)).bill) from made where what = 'plume'), 'over the days of the work, and the answer names it');
-- the person writes the head and one line further before more work comes
update public.purchase_documents set original_reference = 'AP-77', original_date = '2026-03-05', received_on = '2026-03-06', due_on = '2026-04-05'
 where id = (pg_temp.entry(541)).bill;
insert into public.purchase_lines (workspace_id, purchase_id, line_no, description, quantity, unit, gross_cents, recognition_kind)
select pg_temp.u(101), (pg_temp.entry(541)).bill, 4, 'Travel', 2, 'piece', 5000, 'operating';
create function pg_temp.kept(p_bill uuid, most int) returns jsonb language sql stable as $f$
  select jsonb_build_object('head', (select to_jsonb(d) - array['revision', 'service_to', 'modified_datetime', 'modified_by_user'] from public.purchase_documents d where d.id = p_bill),
    'lines', (select jsonb_agg(to_jsonb(l) - array['id', 'created_datetime', 'modified_datetime', 'created_by_user', 'modified_by_user'] order by line_no)
      from public.purchase_lines l where l.purchase_id = p_bill and line_no <= most))
$f$;
do $$ begin
  insert into made (what, answer) values ('head', pg_temp.kept((pg_temp.entry(541)).bill, 4));
  insert into made (what, answer) values ('more', pg_temp.got('invoice', pg_temp.choice(406, 21, '{544,546}'))::jsonb);
end $$;
select ok((pg_temp.entry(544)).bill = (pg_temp.entry(541)).bill and (pg_temp.entry(546)).bill <> (pg_temp.entry(541)).bill
  and (select count(*) = 5 from public.purchase_lines where purchase_id = (pg_temp.entry(541)).bill), 'the open draft takes the next line, another supplier gets a bill of their own');
select is(pg_temp.kept((pg_temp.entry(541)).bill, 4), (select answer from made where what = 'head'), 'its head and its lines stay as they were');
select ok((select service_from = '2026-03-02' and service_to = '2026-03-05' from pg_temp.bill_of(541)), 'over the wider days');
do $$ begin insert into made (what, answer) values ('later', pg_temp.got('invoice', pg_temp.choice(406, 22, '{547}', '{"bills": false}'))::jsonb); end $$;
select ok((pg_temp.entry(547)).bill is null and (select answer -> 'bills' = '[]' from made where what = 'later'), 'who wants no bill gets none');
select is(pg_temp.got('bill', jsonb_build_object('project', pg_temp.u(406), 'id', pg_temp.u(547))), '{}', 'it is made later, by itself');
select ok((pg_temp.entry(547)).bill <> (pg_temp.entry(546)).bill and (pg_temp.entry(547)).invoice = pg_temp.draft('later'), 'as a bill of its own, and the invoice stays');
do $$ begin
  perform pg_temp.take_out(544);
  insert into made (what, answer) values ('again', pg_temp.got('invoice', pg_temp.choice(406, 23, '{544}'))::jsonb);
end $$;
select ok((select count(*) = 5 from public.purchase_lines where purchase_id = (pg_temp.entry(544)).bill) and (select answer -> 'bills' = '[]' from made where what = 'again'),
  'work invoiced again after its line was taken out is not billed a second time');
do $$ begin
  update public.project_entries set billable = false where id = pg_temp.u(545);
  insert into made (what, answer) select 'bill ' || o, pg_temp.got('bill', jsonb_build_object('project', pg_temp.u(406), 'id', pg_temp.u(n)))::jsonb
    from unnest(array[545, 548, 548]) with ordinality t(n, o);
end $$;
select ok((pg_temp.entry(545)).invoice is null and (pg_temp.entry(545)).bill is not null, 'work that is not billable costs all the same: only the bill is made');
select ok((select bool_and(answer = '{}') from made where what like 'bill %') and pg_temp.states(406) like '%548 in_review%' and (select count(*) = 1 from public.standalone_invoice_drafts d,
    jsonb_array_elements(d.lines) l where l ->> 'description' = 'Project 406 · Work 548'), 'one entry by itself becomes a draft, once');

-- ── a bill that is full or was handed in takes nothing more; the maker's own bill waits for another person ──
insert into public.purchase_lines (workspace_id, purchase_id, line_no, description, gross_cents)
select pg_temp.u(101), (pg_temp.entry(541)).bill, n, 'Line ' || n, 100 from generate_series(6, 200) n;
do $$ begin
  perform pg_temp.work(n, 406, '2026-03-25', jsonb_build_object('supplier', pg_temp.u(601), 'cost_net', 70)) from generate_series(551, 553) n;
  perform pg_temp.got('invoice', pg_temp.choice(406, 24, '{551}'));
end $$;
select is((pg_temp.entry(551)).bill, (pg_temp.entry(545)).bill, 'a bill of two hundred lines is full: the next line goes on the open draft with room');
-- the person writes the supplier's number and date, and hands the bill in
create function pg_temp.hand_in(n int) returns void language sql as $f$
  update public.purchase_documents set original_date = '2026-03-28', original_reference = 'S-' || n, due_on = '2026-04-28' where id = (pg_temp.entry(n)).bill;
  select public.submit_purchase_v1(pg_temp.u(101), b.id, b.revision, gen_random_uuid()) from pg_temp.bill_of(n) b
$f$;
do $$ begin
  perform pg_temp.hand_in(551);
  perform pg_temp.got('invoice', pg_temp.choice(406, 25, '{552}'));
  perform pg_temp.hand_in(552);
end $$;
select ok((pg_temp.entry(552)).bill <> (pg_temp.entry(551)).bill, 'a bill that was handed in takes no further line');
select is((pg_temp.bill_of(552)).state, 'pending', 'the bill its maker hands in waits for another person');

-- ── who may ──
do $$ begin perform pg_temp.act_as(2, '{"aal": "aal2"}'); end $$;
select ok((select count(*) = 1 and bool_and(not facts ?| array['supplier', 'bill', 'cost', 'cost_net']) from pg_temp.listed(406)),
  'who may not manage purchases sees no work of a supplier and no key of it');
select is(substr(pg_temp.got('invoice', pg_temp.choice(406, 26, '{553}')), 7)::jsonb -> 'entries', jsonb_build_array(jsonb_build_object('id', pg_temp.u(553), 'state', 'supplier')),
  'and does not invoice it: the entry is named as a supplier''s');
do $$ begin perform pg_temp.act_as(1, '{"aal": "aal2"}'); perform pg_temp.work(554, 406, '2026-03-26'); perform pg_temp.act_as(2, '{"aal": "aal2"}');
  insert into made (what, answer) values ('colleague', pg_temp.got('invoice', jsonb_build_object('project', pg_temp.u(406)))::jsonb); end $$;
select ok((select jsonb_array_length(answer -> 'lines') = 1 and not answer ? 'bills' from made where what = 'colleague') and (pg_temp.entry(553)).invoice is null,
  'without a choice it is left out');
create function pg_temp.door(n int, more jsonb default '{"aal": "aal2"}') returns text language sql volatile as $f$
  select pg_temp.act_as(n, more);
  select left(pg_temp.got('invoice', pg_temp.choice(406, 30, '{553}')), 5) || ' ' || left(pg_temp.got('bill', jsonb_build_object('project', pg_temp.u(406), 'id', pg_temp.u(553))), 5);
$f$;
select is(pg_temp.door(3), 'P0001 P0001', 'who sees the finances and may not invoice is refused');
select is(pg_temp.door(4), 'P0001 P0001', 'so is a member');
select is(pg_temp.door(5), 'P0001 P0001', 'so is the owner of another business');
select is(pg_temp.door(1, '{"aal": "aal2", "client_id": "assistant"}'), 'DKN01 DKN01', 'so is an assistant');
select ok((pg_temp.entry(553)).invoice is null and (pg_temp.entry(553)).bill is null, 'none of them wrote anything');
select is(pg_temp.door(1), '{"day {}', 'the owner may');
select ok((select bool_and(not has_function_privilege(r, f, 'execute')) from unnest(array['anon', 'authenticated']) r,
  unnest(array['public.project_entry_state(uuid, uuid)', 'public.project_invoice_entries(uuid, text, jsonb, public.freelance_projects, boolean)']) f),
  'no client asks for the states or makes a draft past the one door');

-- ── a closed project says since when; work of tomorrow without its line is planned again ──
do $$ begin perform pg_temp.act_as(1, '{"aal": "aal2"}'); update public.freelance_projects set closed_on = '2026-05-01' where id = pg_temp.u(401);
  perform pg_temp.work(561, 402, public.workspace_today(pg_temp.u(101)) + 1); perform pg_temp.work(562, 402, public.workspace_today(pg_temp.u(101)) + 1);
  perform pg_temp.got('invoice', pg_temp.choice(402, 31, '{561,562}')); perform pg_temp.take_out(561); end $$;
select ok(public.project_work_v1(pg_temp.u(101), 'overview', jsonb_build_object('project', pg_temp.u(401))) ->> 'closed_on' = '2026-05-01'
  and not public.project_work_v1(pg_temp.u(101), 'overview', jsonb_build_object('project', pg_temp.u(402))) ? 'closed_on', 'a closed project says since when');
select is((pg_temp.sales(402) ->> 'planned')::int, 9000, 'work of tomorrow whose line was taken out is planned again');

select * from finish();
rollback;
