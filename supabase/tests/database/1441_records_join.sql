-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Two records of one person or company are joined (1441): the invoices of before stay as they are, the statement adds up over
-- both, what lies ahead moves, every reason against it is said at once, and the joining is taken back until something is used.
begin;
select plan(96);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00001436' || lpad(n::text, 4, '0'))::uuid;
$$;
-- 1 the owner, 2 who manages the customers only, 3 a member with a login, 4 another one, 5 the owner of another business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'join-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags)
select pg_temp.u(w), 'Join ' || w, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(o), '{"member": ["makeReservations"]}',
       '{"billingCustomers": true, "managedProfiles": true, "sessions": true, "customRoles": true, "invoicing": true, "standaloneInvoicing": true, "clientRecords": true}'
  from (values (101, 1), (102, 5)) x(w, o);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active'), (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active'),
  (pg_temp.u(205), pg_temp.u(102), pg_temp.u(5), true, true, 'active');
do $$ declare r uuid; begin
  insert into public.workspace_roles (workspace_id, key, permissions) values (pg_temp.u(101), 'customers', array['manageBillingCustomers']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(202));
end $$;
-- 301 to 308 customers; 309 a customer of the other business
insert into public.members (id, workspace_id, status) select pg_temp.u(n), pg_temp.u(case when n = 309 then 102 else 101 end), 'customer' from generate_series(301, 309) n;
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, company, vat_id, country_code)
select pg_temp.u(n), pg_temp.u(case when n = 309 then 102 else 101 end), 'Sophie', 'Martin ' || n,
       case when n = 305 then 'Martin SARL' else '' end, case n when 306 then 'FR11111111111' when 307 then 'FR22222222222' else '' end, 'FR'
  from generate_series(301, 309) n;
insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                             workspace_name, issuer_name, signature, issued_at)
select pg_temp.u(101), pg_temp.u(m), pg_temp.u(201), no, 'Goods', '[]'::jsonb, c, 'EUR', 'Sophie', 'Join', 'Owner', 'sig', now() - interval '5 days'
  from (values (301, 'J-1', 5000), (302, 'J-2', 7000), (303, 'J-3', 1000)) x(m, no, c);
insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode)
values (pg_temp.u(101), pg_temp.u(302), 'credit', 'payment', 2000, 'Bank transfer', '2026-01', 'explicit');
insert into public.customer_contacts (id, workspace_id, member_id, name, email, preferred) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(301), 'Paul', 'paul@example.test', true),
  (pg_temp.u(402), pg_temp.u(101), pg_temp.u(302), 'PAUL', 'Paul@example.test', false),
  (pg_temp.u(403), pg_temp.u(101), pg_temp.u(302), 'Lea', 'lea@example.test', true);
insert into public.standalone_invoice_drafts (id, workspace_id, subject_member_id, lines)
values (pg_temp.u(404), pg_temp.u(101), pg_temp.u(302), '[]'::jsonb);
create temp table before as select i.id, to_jsonb(i) as j from public.invoices i where i.workspace_id = pg_temp.u(101);
create temp table le_before as select l.id, to_jsonb(l) as j from public.ledger_entries l where l.workspace_id = pg_temp.u(101);

-- One call as somebody: the answer, or the code with its detail.
create function pg_temp.q(n int, p_sql text) returns jsonb language plpgsql as $$
declare v jsonb; v_detail text; begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', pg_temp.u(n)::text, true);
  execute p_sql into v; return v;
exception when others then get stacked diagnostics v_detail = pg_exception_detail;
  return jsonb_build_object('code', sqlstate, 'detail', case when v_detail like '{%' then v_detail::jsonb else to_jsonb(v_detail) end, 'said', sqlerrm);
end $$;
create function pg_temp.preview(p_stays int, p_goes int, p_as int default 1) returns jsonb language sql as $$
  select pg_temp.q(p_as, format('select public.records_join_preview_v1(%L, %L, %L)', pg_temp.u(101), pg_temp.u(p_stays), pg_temp.u(p_goes)));
$$;
create function pg_temp.joins(p_stays int, p_goes int, p_req int, p_rev text default null, p_as int default 1) returns jsonb language sql as $$
  select pg_temp.q(p_as, format('select public.records_join_v1(%L, %L, %L, %L, %L)', pg_temp.u(101), pg_temp.u(p_stays), pg_temp.u(p_goes),
    coalesce(p_rev, pg_temp.preview(p_stays, p_goes) -> 'one_stays' ->> 'revision'), pg_temp.u(p_req)));
$$;
create function pg_temp.due(n int) returns bigint language sql as $$
  select sum(amount_cents)::bigint from public.customer_statement_items(pg_temp.u(101), pg_temp.u(n), 'infinity');
$$;
create function pg_temp.reasons(p_stays int, p_goes int) returns text language sql as $$
  select string_agg(x, ',') from jsonb_array_elements_text(pg_temp.preview(p_stays, p_goes) -> 'one_stays' -> 'refused') x;
$$;

-- the list
create function pg_temp.undecided() returns text language sql as $$
  select string_agg(distinct c, ' ' order by c) from (
    select k.conrelid::regclass::text || '.' || a.attname as c from pg_constraint k
      join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[array_upper(k.conkey, 1)]
     where k.contype = 'f' and k.confrelid = 'public.members'::regclass
    union all
    select c.relname || '.' || a.attname from pg_attribute a join pg_class c on c.oid = a.attrelid
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and a.attnum > 0 and not a.attisdropped
       and a.atttypid = 'uuid'::regtype and a.attname ~ 'member(_id)?$'
    union all
    -- a name that a decided column without a key has already; the four named here hold another kind of record or an account
    select c.relname || '.' || a.attname from pg_attribute a join pg_class c on c.oid = a.attrelid
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and a.attnum > 0 and not a.attisdropped and a.atttypid = 'uuid'::regtype
       and not exists (select 1 from pg_constraint k where k.contype = 'f' and k.conrelid = c.oid and a.attnum = any (k.conkey))
       and a.attname in (select d.column_name from public.member_column_decisions d
                          where not exists (select 1 from pg_constraint k join pg_attribute b on b.attrelid = k.conrelid and b.attnum = any (k.conkey)
                                             where k.contype = 'f' and k.confrelid = 'public.members'::regclass and b.attname = d.column_name
                                               and k.conrelid = to_regclass('public.' || d.table_name)))
       and c.relname || '.' || a.attname not in ('sample_data_records.record_id', 'client_record_reads.record_id', 'client_record_disposals.record_id', 'setting_values.changed_by')) x
   where not exists (select 1 from public.member_column_decisions d where d.table_name || '.' || d.column_name = x.c);
$$;
select is(pg_temp.undecided(), null, 'every column that refers to a member has its decision');
create table public.made_here (id uuid primary key, guest uuid references public.members (id), helper_member_id uuid, sold_by uuid);
select is(pg_temp.undecided(), 'made_here.guest made_here.helper_member_id made_here.sold_by', 'a new column without one is named: by its key, by its ending, by a name that is used for it elsewhere');
drop table public.made_here;
select is((select string_agg(d.table_name || '.' || d.column_name, ' ') from public.member_column_decisions d
            where not exists (select 1 from pg_attribute a where a.attrelid = to_regclass('public.' || d.table_name)
                                and a.attname = split_part(d.column_name, '->', 1) and not a.attisdropped)), null, 'every decision names a column that exists');

-- the preview
select is(pg_temp.preview(301, 302) -> 'one_stays' -> 'moves', '{"contacts": 1, "drafts": 1}'::jsonb, 'the preview counts what moves: a contact both have stays');
select is(pg_temp.preview(301, 302) -> 'one_stays' -> 'stay', '{"invoices": 1, "past_classes": 0}'::jsonb, 'and what stays');
select is(pg_temp.preview(301, 302) -> 'one_stays' -> 'open', '{"EUR": 5000}'::jsonb, 'and what is open: the invoice less the credit');
select is(pg_temp.preview(301, 302) -> 'differs' -> 'last_name', '{"one": "Martin 301", "other": "Martin 302"}'::jsonb, 'a field that differs is shown twice');
select is(pg_temp.preview(301, 302) -> 'one_stays' -> 'refused', '[]'::jsonb, 'nothing stands against it');
select is(pg_temp.preview(301, 302, 2) ->> 'code', 'DKN01', 'the right to manage customers alone is not enough');
select is(pg_temp.preview(301, 302, 3) ->> 'code', 'DKN01', 'a member may not ask');
select is(pg_temp.preview(301, 309) ->> 'code', 'DKQ06', 'a record of another business is unknown');

-- refused
select is(pg_temp.reasons(301, 301), 'same_record', 'the same record twice');
select is(pg_temp.reasons(203, 204), 'both_login,member_goes', 'both have a login');
select is(pg_temp.reasons(301, 203), 'login_goes,member_goes', 'the one with the login is the one that stays');
select is(pg_temp.reasons(301, 305), 'person_and_company', 'a person and a company');
select is(pg_temp.reasons(306, 307), 'vat_id', 'different VAT numbers');
insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, state, request_id, requested_at)
select pg_temp.u(101), pg_temp.u(n), pg_temp.u(102), 'requested', pg_temp.u(n + 500), now() from (values (303), (304)) x(n);
select is(pg_temp.reasons(303, 304), 'both_linked', 'each is linked to another business');
select set_config('deskilo.role_link', 'on', true);
insert into public.session_practitioners (id, workspace_id, member_id, display_name) values (pg_temp.u(501), pg_temp.u(101), pg_temp.u(306), 'S');
select is(pg_temp.reasons(307, 306), 'teaches,vat_id', 'one of them teaches, and every reason is said at once');
select is(pg_temp.joins(307, 306, 601) -> 'detail', '{"reasons": ["teaches", "vat_id"]}'::jsonb, 'the joining refuses with the same reasons');
select is(pg_temp.joins(307, 306, 602) ->> 'code', 'DKU22', 'under one code');
select is(pg_temp.joins(301, 302, 603, 'old') ->> 'code', 'DKU23', 'a revision that is old');

-- joined
create temp table done as select pg_temp.joins(301, 302, 604) as j, pg_temp.preview(301, 302) as p, null::text as rev limit 0;
create temp table rev as select pg_temp.preview(301, 302) -> 'one_stays' ->> 'revision' as r;
insert into done (j) select pg_temp.joins(301, 302, 604, (select r from rev));
select is((select j -> 'moves' from done), '{"contacts": 1, "drafts": 1}'::jsonb, 'the joining says what moved');
select is(pg_temp.joins(301, 302, 604, (select r from rev)) - 'replayed', (select j from done), 'the same request asked twice gives the first answer');
select is((select count(*)::int from public.record_joinings where workspace_id = pg_temp.u(101)), 1, 'and joins once');
select is((select count(*)::int from before b join public.invoices i on i.id = b.id and to_jsonb(i) = b.j), 3, 'the invoices of before are byte for byte the same');
select is((select count(*)::int from le_before b join public.ledger_entries l on l.id = b.id and to_jsonb(l) = b.j), 1, 'and so are the entries');
select is(pg_temp.due(301), 10000::bigint, 'the statement adds up over both: 50 and 70 less the credit of 20');
select is((select count(*) - count(distinct item_id) from public.customer_statement_items(pg_temp.u(101), pg_temp.u(301), 'infinity')), 0::bigint, 'each amount once');
-- the readers of money
create function pg_temp.account(n int) returns jsonb language sql as $$
  select pg_temp.q(1, format('select public.member_account(%L)', pg_temp.u(n)));
$$;
create function pg_temp.pay_id() returns uuid language sql as $$ select id from le_before $$;
create function pg_temp.inv(p_no text) returns uuid language sql as $$ select id from public.invoices where number = p_no and workspace_id = pg_temp.u(101) $$;
select is(pg_temp.account(301) - 'open_invoices', '{"credit_cents": 2000, "open_total_cents": 12000, "refunds_due_cents": 0, "net_position_cents": -10000}'::jsonb, 'the account holds what both have open and the credit of the other');
select is((select string_agg(x ->> 'number', ',' order by x ->> 'number') from jsonb_array_elements(pg_temp.account(301) -> 'open_invoices') x), 'J-1,J-2', 'each invoice once, by its own number');
create temp table period as select pg_temp.q(1, format('select public.customer_statement_period_v1(%1$L, %2$L, public.workspace_today(%1$L) - 30, public.workspace_today(%1$L) + 1)', pg_temp.u(101), pg_temp.u(301))) -> 'currencies' -> 0 as j;
select is((select jsonb_build_array(j -> 'opening_cents', j -> 'closing_cents', (select jsonb_agg(m -> 'what' order by m ->> 'what') from jsonb_array_elements(j -> 'movements') m)) from period), '[0, 10000, ["invoice", "invoice", "payment"]]'::jsonb, 'the statement for a period adds up over both, a line for each document at the moment it was made');
select is((select string_agg(distinct r.member_id::text, ',') from public.business_receivable_rows(pg_temp.u(101)) r where r.number in ('J-1', 'J-2')), pg_temp.u(301)::text, 'what is open here is listed under the record that stays');
select is(jsonb_array_length(pg_temp.q(1, format('select public.payment_invoice_capacity_v1(%L, %L)', pg_temp.u(101), pg_temp.pay_id()))), 2, 'a payment of one is offered the invoices of both');
select is(pg_temp.q(1, format('select to_jsonb(1) from (select public.match_invoice(%L, %L, ''under_accepted'', ''over both'')) x', pg_temp.inv('J-1'), pg_temp.pay_id())) ->> 'said', null, 'the payment of the record that went settles an invoice of the one that stays');
select is(pg_temp.account(301) - 'open_invoices', '{"credit_cents": 0, "open_total_cents": 10000, "refunds_due_cents": 0, "net_position_cents": -10000}'::jsonb, 'the credit is used and the invoice is smaller by it');
select is(pg_temp.due(301), 10000::bigint, 'and the statement says the same');
select is((select string_agg(name, ',' order by name collate "C") from public.customer_contacts where member_id = pg_temp.u(301)), 'Lea,Paul', 'the contact moved, the one both have did not');
select is((select count(*)::int from public.customer_contacts where member_id = pg_temp.u(301) and preferred), 1, 'the record that stays keeps its preferred contact');
select is((select subject_member_id from public.standalone_invoice_drafts where id = pg_temp.u(404)), pg_temp.u(301), 'the draft moved');
select is((select status from public.members where id = pg_temp.u(302)), 'customer', 'the status of the record that went is as before');
select ok(not public.billing_customer_ok(pg_temp.u(101), pg_temp.u(302)), 'it is not invoiced any more');
select ok(not public.session_bookable(pg_temp.u(101), pg_temp.u(302)), 'nor booked for');
select ok(not pg_temp.q(1, format('select public.billing_customers_v1(%L)', pg_temp.u(101))) @> jsonb_build_array(jsonb_build_object('member_id', pg_temp.u(302))), 'nor offered as a customer');
select is(pg_temp.q(1, format('select to_jsonb(public.billing_access_invite_v1(%L, %L, %L)::text)', pg_temp.u(101), pg_temp.u(302), pg_temp.u(631))) ->> 'code', 'DKH02', 'nor given an access to its invoices');
insert into public.take_on_batches (id, workspace_id, kind, file_name, sha256)
select pg_temp.u(n), pg_temp.u(101), 'customers', 'x', repeat((n - 640)::text, 64) from generate_series(641, 642) n;
insert into public.take_on_rows (id, workspace_id, batch_id, line, key, data, verdict, record_id)
values (pg_temp.u(643), pg_temp.u(101), pg_temp.u(641), 1, 'K-1', '{}', 'accepted', pg_temp.u(302)), (pg_temp.u(644), pg_temp.u(101), pg_temp.u(642), 1, 'K-1', '{}', null, null);
do $$ declare b public.take_on_batches; begin
  select * into b from public.take_on_batches where id = pg_temp.u(642);
  perform public.take_on_known(b, array[pg_temp.u(644)]);
end $$;
select is((select verdict || ' ' || record_id from public.take_on_rows where id = pg_temp.u(644)), 'known ' || pg_temp.u(301), 'a file that names it again means the one that stays');
select is(pg_temp.reasons(303, 302), 'joined', 'nor joined again');
select set_config('deskilo.customer_handover', 'on', true);
select throws_ok(format('update public.members set status = ''active'' where id = %L', pg_temp.u(302)), 'DKU22', null, 'nor made a member');
select set_config('deskilo.customer_handover', '', true);
select throws_ok(format('update public.members set joined_into = null where id = %L', pg_temp.u(302)), 'DKU22', null, 'the mark is written by the commands alone');

-- a chain
delete from public.billing_party_links where workspace_id = pg_temp.u(101);
select is(pg_temp.joins(303, 301, 605) ->> 'stays', pg_temp.u(303)::text, 'the record that stayed is joined into a third');
select is(pg_temp.due(303), 11000::bigint, 'the third holds all three');
select is(array_length(public.member_records(pg_temp.u(303)), 1), 3, 'and its records are three');
-- 302's own contact and draft moved on to 303, so the first joining cannot be taken back before the second
select is(pg_temp.q(1, format('select public.records_separate_v1(%L, %L, %L)', pg_temp.u(101), (select j ->> 'id' from done), pg_temp.u(606))) ->> 'code', 'DKU24', 'the first joining waits for the second');

-- separated
create function pg_temp.apart(p_goes int, p_req int) returns jsonb language sql as $$
  select pg_temp.q(1, format('select public.records_separate_v1(%L, %L, %L)', pg_temp.u(101),
    (select id from public.record_joinings where goes_id = pg_temp.u(p_goes) order by separated_at desc nulls first limit 1), pg_temp.u(p_req)));
$$;
select is(pg_temp.apart(301, 607) ->> 'goes', pg_temp.u(301)::text, 'the last joining is taken back');
select is(pg_temp.due(301), 10000::bigint, 'and the one before it is whole again');
update public.customer_contacts set name = 'Lea B' where id = pg_temp.u(403);
select is(pg_temp.apart(302, 608) -> 'detail', '{"used": ["customer_contacts"]}'::jsonb, 'what moved and was changed since stops it, by name');
update public.customer_contacts set name = 'Lea' where id = pg_temp.u(403);
select is(pg_temp.apart(302, 609) ->> 'goes', pg_temp.u(302)::text, 'without a change it is taken back');
select is((select preferred::text || member_id from public.customer_contacts where id = pg_temp.u(403)), 'true' || pg_temp.u(302), 'the contact returns as it was');

-- who does not see everything: 4 manages the members and the customers, without personal data and without finances
do $$ declare r uuid; begin
  insert into public.workspace_roles (workspace_id, key, permissions) values (pg_temp.u(101), 'both', array['manageBillingCustomers', 'manageMembers']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(204));
  update public.profiles set first_name = 'Ines', last_name = 'Secret', phone = '+33612345678', email = 'ines@example.test' where id = pg_temp.u(3);
end $$;
create temp table less as select pg_temp.preview(203, 302, 4) as j;
select is((select j ->> 'code' from less), null, 'whoever manages the members and the customers may ask');
select ok((select j::text !~* 'secret|33612345678|ines@' from less), 'a detail of an account they do not read is in no part of the answer');
select ok((select j -> 'not_shown' ?& array['last_name', 'phone', 'email'] from less), 'its field is named as not shown');
select ok((select not (j -> 'differs' ?| array['last_name', 'phone', 'email']) from less), 'and is not said to differ');
select ok(pg_temp.preview(203, 302, 1) -> 'differs' -> 'last_name' ->> 'one' = 'Secret', 'who reads personal data sees it');
select is((select jsonb_build_array(j -> 'one_stays' -> 'open', j -> 'one_stays' -> 'stay' -> 'invoices') from less), '[null, null]'::jsonb, 'open amounts and numbers of invoices are not shown without the finances');
select is(pg_temp.preview(203, 302, 1) -> 'one_stays' -> 'stay' ->> 'invoices', '1', 'and are shown with them');
select is((select j -> 'one_stays' -> 'revision' from less), 'null'::jsonb, 'where a detail that decides is not shown there is no revision: it would change with what is hidden');
-- a detail that decides and is not read
create function pg_temp.why(p_stays int, p_goes int, p_as int) returns jsonb language sql as $$
  select pg_temp.preview(p_stays, p_goes, p_as) -> 'one_stays' -> 'refused';
$$;
update public.profiles set vat_id = 'FR11111111111' where id = pg_temp.u(3);
select is(pg_temp.why(203, 306, 4), '["details_not_seen", "teaches"]'::jsonb, 'a VAT number that is not read and is the same: one neutral reason');
select is(pg_temp.why(203, 307, 4), '["details_not_seen"]'::jsonb, 'one that differs: the same reason');
select is(pg_temp.why(203, 307, 1), '["vat_id"]'::jsonb, 'who reads both is told which detail');
select is(pg_temp.joins(203, 307, 621, pg_temp.preview(203, 307) -> 'one_stays' ->> 'revision', 4) -> 'detail', '{"reasons": ["details_not_seen"]}'::jsonb, 'the joining says the same as the preview');
select is(pg_temp.preview(307, 203, 4) -> 'one_stays' -> 'refused' ? 'details_not_seen', true, 'also when it is the one that goes');
update public.profiles set vat_id = '' where id = pg_temp.u(3);

-- nobody joins or separates their own record
update public.members set user_id = null where id = pg_temp.u(204);
insert into public.members (id, workspace_id, user_id, status) values (pg_temp.u(210), pg_temp.u(101), pg_temp.u(4), 'active');
insert into public.workspace_role_members (workspace_id, role_id, member_id)
select pg_temp.u(101), r.id, pg_temp.u(210) from public.workspace_roles r where r.workspace_id = pg_temp.u(101) and r.key = 'both';
select is(pg_temp.why(210, 304, 4), '["own_record"]'::jsonb, 'their own record as the one that stays');
select ok(pg_temp.why(304, 210, 4) ? 'own_record', 'and as the one that goes');
select is(pg_temp.joins(210, 304, 622, 'x', 4) -> 'detail', '{"reasons": ["own_record"]}'::jsonb, 'the joining refuses it');
select is(pg_temp.why(210, 304, 1), '[]'::jsonb, 'somebody else may');
insert into public.billing_access_grants (workspace_id, financial_subject_id, inviter_user_id, code, request_id, expires_at)
values (pg_temp.u(101), pg_temp.u(304), pg_temp.u(1), 'join-code-1441-back', pg_temp.u(702), now() + interval '5 days');
select is(pg_temp.joins(210, 304, 623) ->> 'goes', pg_temp.u(304)::text, 'and joins them');
select is((select count(*)::int from public.billing_access_grants where financial_subject_id = pg_temp.u(304) and revoked_at is null), 0, 'an access somebody had to their invoices ends with it');
create function pg_temp.back(p_goes int, p_as int, p_req int) returns jsonb language sql as $$
  select pg_temp.q(p_as, format('select public.records_separate_v1(%L, %L, %L)', pg_temp.u(101),
    (select id from public.record_joinings where goes_id = pg_temp.u(p_goes) and separated_at is null), pg_temp.u(p_req)));
$$;
select is(pg_temp.back(304, 4, 624) -> 'detail', '{"reasons": ["own_record"]}'::jsonb, 'their own is not separated by them');
select is(pg_temp.back(304, 1, 625) ->> 'returned', '0', 'and by somebody else it is');
select is((select count(*) || ' ' || count(*) filter (where revoked_at is null) from public.billing_access_grants where financial_subject_id = pg_temp.u(304)), '1 0', 'and an access that ended stays ended, none is made anew');

-- a person with a login, a customer joined into them, and one that was joined into that customer before
insert into public.customer_addresses (workspace_id, member_id, label, recipient, street, postal_code, city, country_code)
select pg_temp.u(101), pg_temp.u(n), 'Home', 'Sophie', 'Street ' || n, '75001', 'Paris', 'FR' from (values (302), (308)) x(n);
insert into public.billing_access_grants (workspace_id, financial_subject_id, inviter_user_id, code, request_id, expires_at)
values (pg_temp.u(101), pg_temp.u(302), pg_temp.u(1), 'join-code-1441', pg_temp.u(701), now() + interval '5 days');
create temp table j1 as select pg_temp.joins(302, 308, 611, pg_temp.preview(302, 308) -> 'one_stays' ->> 'revision', 4) as j;
select is((select j ->> 'goes' from j1), pg_temp.u(308)::text, 'the first joining');
select is((select j -> 'stay' -> 'invoices' from j1), 'null'::jsonb, 'the answer of the joining has no number of invoices without the finances either');
create temp table j2 as select pg_temp.q(1, format('select public.records_join_v1(%L, %L, %L, %L, %L)', pg_temp.u(101), pg_temp.u(203), pg_temp.u(302),
  pg_temp.preview(203, 302, 1) -> 'one_stays' ->> 'revision', pg_temp.u(612))) as j;
select is((select j ->> 'goes' from j2), pg_temp.u(302)::text, 'then the customer into the member');
select is((select count(*)::int from public.billing_access_grants where financial_subject_id = pg_temp.u(302) and revoked_at is null), 0, 'an access to the invoices of the record that goes ended');
select is(public.member_record_kept(pg_temp.u(308)), pg_temp.u(203), 'the chain leads to the member');
select is((select string_agg(concat_ws(' ', x ->> 'number', x ->> 'access', x ->> 'financial_subject_id'), ',') from jsonb_array_elements(pg_temp.q(3, 'select public.my_finance_overview_v2()') -> 'invoices') x),
          'J-2 member ' || pg_temp.u(203), 'the person finds the invoice of the joined record among their own');
select is((select string_agg(x ->> 'number', ',') from public.members m, jsonb_array_elements(public.mcp_read_v1(pg_temp.u(101), m, 'list_my_invoices', '{}') -> 'items') x where m.id = pg_temp.u(203)), 'J-2', 'and so does an assistant asked for them');
select ok(pg_temp.q(3, format('select to_jsonb(public.may_view_invoice(%L))', pg_temp.inv('J-2'))) = 'true', 'and may open it');
select is(pg_temp.q(3, format('select to_jsonb(public.check_payment_claim(%L, %L, array[%L::uuid], null, ''EUR'')::text)', pg_temp.u(101), pg_temp.u(203), pg_temp.inv('J-2'))) ->> 'code', null, 'and may pay it');
create temp table mine as select pg_temp.q(3, format('select public.export_my_data(%L)', pg_temp.u(101))) as j;
select is((select jsonb_array_length(jsonb_path_query_array(j, '$.invoices[*].number')) from mine), 1, 'the export of the person holds the invoice of the joined record');
select is(pg_temp.q(1, format('select to_jsonb(public.record_rights_request(%L, %L, ''access'', ''x'', now()))', pg_temp.u(101), pg_temp.u(308))) ->> 'code', null, 'a request about a joined record is taken');
select is((select r.member_id from public.rights_requests r where r.workspace_id = pg_temp.u(101)), pg_temp.u(203), 'and is about the person');
select is(pg_temp.q(3, format('select to_jsonb(1) from (select public.erase_my_membership(%L)) x', pg_temp.u(101))), '1'::jsonb, 'the person is erased');
select is((select count(*)::int from public.customer_addresses where member_id in (pg_temp.u(203), pg_temp.u(302), pg_temp.u(308))), 0, 'the addresses of all three are gone');
select is((select string_agg(first_name || last_name || (archived_at is not null), ',') from public.billing_parties where member_id in (pg_temp.u(302), pg_temp.u(308))),
  '-true,-true', 'their details are gone and their billing records closed');
select is((select count(*)::int from before b join public.invoices i on i.id = b.id and to_jsonb(i) = b.j), 3, 'the issued documents stay as they were');
select is((select string_agg(status, ',') from public.members where id in (pg_temp.u(302), pg_temp.u(308))), 'customer,customer', 'and nothing else of the records changes its meaning');

select * from finish();
rollback;
