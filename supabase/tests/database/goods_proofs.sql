-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The proofs of goods invoiced without VAT (1489): which papers are enough, who records and withdraws one, what stays as it was,
-- and what stands in "What needs you". Rolled back.
begin;
select plan(67);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000a1b5' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the answer of [p_sql] as user n, or ERR, the code and its detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;

-- ── which papers are enough ──
create temp table goods_proof_case (no int, way text, sender text, alone boolean, papers text, missing text, label text);
insert into goods_proof_case values
-- BEGIN GOODS PROOF CASES (number, way, who sends, whether the buyer's confirmation is enough alone, kind:issuer of each paper, what is missing, why)
  (1, 'union', 'business', false, '', 'two_papers', 'nothing is there'),
  (2, 'union', 'business', false, 'transport:Nord Fracht', 'second_paper', 'one paper is not enough'),
  (3, 'union', 'business', false, 'transport:Nord Fracht,carrier_invoice:Nord Fracht', 'second_paper', 'nor are two of one issuer'),
  (4, 'union', 'business', false, 'transport:Nord Fracht,carrier_invoice: nord  FRACHT', 'second_paper', 'also when its name is written in another way'),
  (5, 'union', 'business', false, 'transport:Nord Fracht,payment:Banque du Sud', '', 'two of two issuers are enough'),
  (6, 'union', 'carrier_business', false, 'insurance:Assur,warehouse:Lager Nord', '', 'whichever papers they are'),
  (7, 'union', 'customer', false, 'transport:Nord Fracht,payment:Banque du Sud', 'customer_statement', 'a customer who sends the goods also says so in writing'),
  (8, 'union', 'carrier_customer', false, '', 'two_papers,customer_statement', 'and one who orders the carrier'),
  (9, 'union', 'customer', false, 'transport:Nord Fracht,authority:Zoll,customer_statement:Hafen', '', 'with it the proof is complete'),
  (10, 'union', 'business', false, 'transport:Nord Fracht,customer_statement:Hafen', 'second_paper', 'the word of the customer is no second paper'),
  (11, 'union', 'business', true, 'arrival_confirmation:Hafen', '', 'the confirmation of arrival alone is enough where the country takes it'),
  (12, 'union', 'customer', true, 'arrival_confirmation:Hafen', '', 'whoever sends the goods'),
  (13, 'union', 'business', false, 'arrival_confirmation:Hafen', 'two_papers', 'and nowhere else'),
  (14, 'export', 'business', false, '', 'exit_certificate', 'goods that leave the Union need the paper of their exit'),
  (15, 'export', 'business', false, 'exit_certificate:Douane', '', 'which is enough'),
  (16, 'export', 'carrier_business', true, 'other_accepted:Douane', '', 'as is another one that the authority accepts')
-- END GOODS PROOF CASES
;
select is(array_to_string(public.goods_proof_missing(c.way, c.sender, c.alone,
    (select coalesce(jsonb_agg(jsonb_build_object('kind', split_part(p, ':', 1), 'issuer', split_part(p, ':', 2))), '[]'::jsonb)
       from unnest(string_to_array(nullif(c.papers, ''), ',')) p)), ','), c.missing, 'case ' || c.no || ': ' || c.label)
  from goods_proof_case c order by c.no;

-- ── the business: 1 owner, 2 who issues invoices, 3 who sees the finances, 4 an ordinary member; 9 is no member ──
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'proofs' || n || '@example.test', '', now(), now(), now()
  from unnest(array[1, 3, 4, 9]) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions, vat_regime, vat_id)
values (pg_temp.u(101), 'Proofs', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "standaloneInvoicing": true}', '{}', 'vat_registered', 'FR40303265045');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01');
insert into public.members (id, workspace_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(210), pg_temp.u(101), false, false, 'active', '2026-01-01');
create function pg_temp.today() returns date language sql stable security definer as $$ select public.workspace_today(pg_temp.u(101)) $$;
-- an issued invoice: its lines go [p_ways], each 'kind:to:sender:day'
create function pg_temp.invoice(n int, p_ways text[], p_total int default 3000, p_from text default 'FR', p_credit_of int default null) returns void language plpgsql as $f$
begin
  set local session_replication_role = replica;
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, issued_at, period, title, lines, total_cents, currency, member_name, member_address,
                               workspace_name, workspace_address, issuer_name, signature, credit_of_invoice_id, company_id)
  values (pg_temp.u(n), pg_temp.u(101), pg_temp.u(210), pg_temp.u(201), 'F-' || n, now(), to_char(date '2000-01-01' + make_interval(months => n), 'YYYY-MM'), 'Goods',
    (select coalesce(jsonb_agg(jsonb_build_object('label', 'Mugs', 'amount_cents', p_total, 'commercial', jsonb_build_object('supply', 'goods', 'tax_facts',
        jsonb_build_object('free_of_vat', jsonb_build_object('kind', split_part(w, ':', 1), 'from', p_from, 'to', split_part(w, ':', 2),
          'sender', split_part(w, ':', 3), 'delivered_on', split_part(w, ':', 4)))))), '[{"label": "Desk", "amount_cents": 100}]'::jsonb) from unnest(p_ways) w),
    p_total, 'EUR', 'Hafen GmbH', '', 'Proofs', '', 'Proofs', 'x', pg_temp.u(p_credit_of), (select m.company_id from public.members m where m.id = pg_temp.u(201)));
  set local session_replication_role = origin;
end $f$;
-- records a paper as user n; what is then missing, or the refusal
create function pg_temp.paper(n int, p_invoice int, p_kind text, p_issuer text, p_reference text default 'R-1', p_on date default '2026-02-01', p_to text default null, p_note text default '')
returns text language sql as $$
  select case when v like 'ERR%' then v else (select string_agg((w ->> 'to') || ' ' || (w ->> 'missing'), '; ' order by w ->> 'to') from jsonb_array_elements(v::jsonb -> 'ways') w) end
    from pg_temp.run_as(n, format('select public.record_goods_proof_v1(%L, %L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_invoice), p_to, p_kind, p_issuer, p_reference, p_on, p_note)) v
$$;
create function pg_temp.read(n int, p_invoice int) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.invoice_goods_proofs_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(p_invoice)))
$$;
-- the numbers of the invoices whose proofs are missing, as user n
create function pg_temp.waiting(n int) returns text language sql as $$
  select case when v like 'ERR%' then v else coalesce((select string_agg((i ->> 'number') || ' ' || (i ->> 'day') || case when (i ->> 'due')::boolean then ' due' else '' end, ', ' order by o)
                                                         from jsonb_array_elements(v::jsonb) with ordinality x (i, o)), 'none') end
    from pg_temp.run_as(n, format('select public.goods_proofs_missing_v1(%L)::text', pg_temp.u(101))) v
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $$ begin
  perform pg_temp.invoice(301, array['union:DE:business:2026-01-20']);
  perform pg_temp.invoice(302, array['export:CH:business:2026-01-31']);
  perform pg_temp.invoice(303, array[]::text[]);
  perform pg_temp.invoice(304, array['union:DE:customer:2025-12-31', 'union:DE:customer:2025-12-31', 'union:AT:customer:2025-12-31']);
  perform pg_temp.invoice(305, array['union:FR:business:2026-01-20'], 3000, 'DE');
end $$;
create temp table before_it as select i.id, md5(i::text) hash from public.invoices i where i.workspace_id = pg_temp.u(101);

-- ── reading ──
select is((select concat_ws('|', w ->> 'kind', w ->> 'from', w ->> 'to', w ->> 'sender', w ->> 'delivered_on', w ->> 'day', w ->> 'due', w ->> 'missing') from jsonb_array_elements(pg_temp.read(1, 301)::jsonb -> 'ways') w),
  'union|FR|DE|business|2026-01-20|2026-02-10|true|["two_papers"]', 'inside the Union the papers are there by the 10th of the month after the delivery');
select is((select concat_ws('|', w ->> 'kind', w ->> 'day', w ->> 'due', w ->> 'missing') from jsonb_array_elements(pg_temp.read(1, 302)::jsonb -> 'ways') w),
  'export|2026-01-31|false|["exit_certificate"]', 'for an export the day of the delivery stands there, and no time limit');
select is(pg_temp.read(1, 303)::jsonb -> 'ways', '[]'::jsonb, 'an invoice with VAT has nothing to prove');
select is(jsonb_array_length(pg_temp.read(1, 304)::jsonb -> 'ways'), 2, 'each country the goods went to is proved by itself');
select is(pg_temp.read(4, 301), 'ERR DKN01', 'an ordinary member does not read the proofs');
select is(pg_temp.read(9, 301), 'ERR DKN01', 'nor does a stranger');
select is(pg_temp.read(1, 999), 'ERR DKB02', 'an invoice that is not there is refused');
update public.workspaces set role_permissions = '{"member": ["viewFinances"]}' where id = pg_temp.u(101);
select is(left(pg_temp.read(3, 301), 1), '{', 'who sees the finances reads them');
select is((pg_temp.read(3, 301)::jsonb -> 'may')::text, 'false', 'and is told that recording is not theirs');
select is(pg_temp.paper(3, 301, 'transport', 'Nord Fracht'), 'ERR DKN01', 'who only sees the finances records nothing');
select is(pg_temp.waiting(3), 'F-304 2026-01-10 due, F-302 2026-01-31, F-301 2026-02-10 due, F-305 2026-02-10 due', 'the invoices with something missing, the earliest day first');
update public.workspaces set role_permissions = '{}' where id = pg_temp.u(101);
select is(pg_temp.waiting(4), 'ERR DKN01', 'an ordinary member is told of none');

-- ── recording ──
select is(pg_temp.paper(1, 301, 'mystery', 'Nord Fracht'), 'ERR DKQ25 kind', 'a paper is of a known kind');
select is(pg_temp.paper(1, 301, 'exit_certificate', 'Douane'), 'ERR DKQ25 kind', 'and one that proves this way');
select is(pg_temp.paper(1, 301, 'arrival_confirmation', 'Hafen'), 'ERR DKQ25 kind', 'the confirmation of arrival counts only where the country takes it');
select is(pg_temp.paper(1, 301, 'transport', ' '), 'ERR DKQ25 issuer', 'it says who issued it');
select is(pg_temp.paper(1, 301, 'transport', 'Nord Fracht', ' '), 'ERR DKQ25 reference', 'and its number');
select is(pg_temp.paper(1, 301, 'transport', 'Nord Fracht', 'R-1', null), 'ERR DKQ25 day', 'and its day');
select is(pg_temp.paper(1, 301, 'transport', 'Nord Fracht', 'R-1', pg_temp.today() + 1), 'ERR DKQ25 day', 'which is not to come');
select is(pg_temp.paper(1, 301, 'transport', 'Nord Fracht', 'R-1', '2026-02-01', null, repeat('x', 501)), 'ERR DKQ25 note', 'a note is short');
select is(pg_temp.paper(1, 304, 'transport', 'Nord Fracht'), 'ERR DKQ25 way', 'with two countries it says which one the paper is for');
select is(pg_temp.paper(1, 303, 'transport', 'Nord Fracht'), 'ERR DKQ25 way', 'an invoice with VAT takes no paper');
select is(pg_temp.paper(1, 304, 'transport', 'Nord Fracht', p_to => 'AT'), 'AT ["second_paper", "customer_statement"]; DE ["two_papers", "customer_statement"]', 'and proves that one alone');
select is(pg_temp.paper(1, 304, 'customer_statement', 'Hafen GmbH', '', p_to => 'AT'), 'AT ["second_paper"]; DE ["two_papers", "customer_statement"]', 'what the customer writes needs no number');
select is(pg_temp.paper(1, 301, 'transport', 'Nord Fracht', 'CMR 12'), 'DE ["second_paper"]', 'a first paper');
select is(pg_temp.paper(1, 301, 'transport', 'Nord Fracht', 'CMR 12'), 'DE ["second_paper"]', 'sent twice');
select is((select count(*)::int from public.goods_proof_records r where r.invoice_id = pg_temp.u(301)), 1, 'is kept once');
select is(pg_temp.paper(1, 301, 'payment', 'Banque du Sud', 'V-7'), 'DE []', 'a second one of another issuer completes it');
select is(pg_temp.paper(1, 305, 'arrival_confirmation', 'Hafen SARL', ''), 'FR []', 'a seller in Germany needs the confirmation of arrival alone');
select is(pg_temp.waiting(1), 'F-304 2026-01-10 due, F-302 2026-01-31', 'complete ones are no longer asked for');
select is(pg_temp.run_as(1, format('select public.workspace_waiting_v1(%L, array[''goodsProofs''])::text', pg_temp.u(101)))::jsonb, '{"failed": [], "figures": {"goodsProofs": {"count": 2}}}'::jsonb,
  'What needs you counts the same invoices');

-- ── withdrawing ──
create function pg_temp.withdraw(n int, p_reference text, p_reason text) returns text language sql as $$
  select case when v like 'ERR%' then v else (v::jsonb #> '{ways,0,missing}')::text end
    from pg_temp.run_as(n, format('select public.withdraw_goods_proof_v1(%L, %L, %L)::text', pg_temp.u(101), (select id from public.goods_proof_records where reference = p_reference), p_reason)) v
$$;
select is(pg_temp.withdraw(1, 'V-7', ' '), 'ERR DKQ25 reason', 'a paper is withdrawn with a reason');
select is(pg_temp.withdraw(4, 'V-7', 'A wrong number'), 'ERR DKN01', 'by who may record one');
select is(pg_temp.withdraw(1, 'V-7', 'A wrong number'), '["second_paper"]', 'and then it is missing again');
select is(pg_temp.withdraw(1, 'V-7', 'Another word'), '["second_paper"]', 'a second time changes nothing');
select is((select concat_ws('|', r ->> 'reference', r ->> 'withdrawn_reason', (r ->> 'withdrawn_on')::date = pg_temp.today()) from jsonb_array_elements(pg_temp.read(1, 301)::jsonb -> 'records') r where r ->> 'withdrawn_on' is not null),
  'V-7|A wrong number|t', 'it stays readable with its reason');
select throws_ok($$update public.goods_proof_records set issuer = 'Other' where reference = 'CMR 12'$$, 'DKQ25', null, 'nothing recorded is changed');
select throws_ok($$delete from public.goods_proof_records where reference = 'CMR 12'$$, 'DKQ25', null, 'or deleted');

-- ── what asks for nothing, and what stays ──
select is((select count(*)::int from before_it b join public.invoices i on i.id = b.id where md5(i::text) <> b.hash), 0, 'no invoice changed by a paper, a missing one or a withdrawn one');
do $$ begin perform pg_temp.invoice(306, array['export:CH:business:2026-01-31'], -1000, 'FR', 302); end $$;
select is(pg_temp.waiting(1), 'F-304 2026-01-10 due, F-302 2026-01-31, F-301 2026-02-10 due', 'an invoice credited in part still asks, and its credit note does not');
do $$ begin perform pg_temp.invoice(307, array['export:CH:business:2026-01-31'], -2000, 'FR', 302); end $$;
select is(pg_temp.waiting(1), 'F-304 2026-01-10 due, F-301 2026-02-10 due', 'one that is credited in full asks for nothing');
set local session_replication_role = replica;
update public.invoices set voided_at = now() where id = pg_temp.u(304);
set local session_replication_role = origin;
select is(pg_temp.waiting(1), 'F-301 2026-02-10 due', 'nor does a cancelled one');
select is((pg_temp.read(1, 304)::jsonb -> 'asks')::text, 'false', 'and its page says so');
select is(pg_temp.paper(1, 304, 'transport', 'Nord Fracht', p_to => 'DE'), 'ERR DKQ25 closed', 'so it takes no paper either');

-- ── the people ──
do $$ begin perform public.member_records_erase(pg_temp.u(101), pg_temp.u(210)); end $$;
select is((select count(*)::int from public.goods_proof_records r where r.invoice_id = pg_temp.u(301)), 2, 'erasing the customer keeps the proofs of its invoices');
select is((select decision from public.member_column_decisions where table_name = 'goods_proof_records' and column_name = 'recorded_by_member_id'), 'stays', 'a joined record keeps who recorded');
update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"billingCustomers": true}' where id = pg_temp.u(101);
-- a record without an account recorded a paper, and is joined to another one
insert into public.members (id, workspace_id, is_owner, is_admin, status, joined_at) values (pg_temp.u(211), pg_temp.u(101), false, false, 'exited', '2026-01-01');
insert into public.goods_proof_records (workspace_id, invoice_id, country_to, kind, issuer, reference, paper_on, note, recorded_by_member_id, recorded_on)
values (pg_temp.u(101), pg_temp.u(301), 'DE', 'insurance', 'Assur', 'J-1', '2026-02-01', '', pg_temp.u(211), '2026-02-02');
create temp table joined as select pg_temp.run_as(1, format('select public.records_join_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(203), pg_temp.u(211),
  pg_temp.run_as(1, format('select public.records_join_preview_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(203), pg_temp.u(211)))::jsonb -> 'one_stays' ->> 'revision', pg_temp.u(901))) said;
select is((select joined_into from public.members where id = pg_temp.u(211)), pg_temp.u(203), 'two records of a person are joined: ' || (select left(said, 120) from joined));
select is((select recorded_by_member_id from public.goods_proof_records where reference = 'J-1'), pg_temp.u(211), 'and the paper still says which record recorded it');

-- ── an invoice or a business that goes takes its papers along ──
select isnt((select count(*)::int from public.goods_proof_records r where r.invoice_id = pg_temp.u(304)), 0, 'an invoice with papers');
-- an issued invoice has a guard of its own that keeps it; it is set aside here to look at the one of the papers
alter table public.invoices disable trigger user;
delete from public.invoices where id = pg_temp.u(304);
select is((select count(*)::int from public.goods_proof_records r where r.invoice_id = pg_temp.u(304)), 0, 'takes them along when it is deleted');
-- the business goes with its last owner
alter table public.members disable trigger members_protect_last_owner;
delete from public.workspaces where id = pg_temp.u(101);
select is((select count(*)::int from public.goods_proof_records r where r.workspace_id = pg_temp.u(101)), 0, 'and so does a business');
alter table public.members enable trigger members_protect_last_owner;
alter table public.invoices enable trigger user;
select * from finish();
rollback;
