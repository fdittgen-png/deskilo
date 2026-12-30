-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What Me counts opens: each kind of my_waiting_v1, each right that can count it, and the list behind it read as the same
-- person. The orders with other servers: every waiting one is in the list, the oldest first, and a document has its status
-- however old it is. Each also after the right is taken away. Rolled back.
begin;
select plan(35);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005757' || lpad(n::text, 4, '0'))::uuid;
$$;
-- a statement as person n: its answer, or ERR and the code
create function pg_temp.run_as(n int, p_sql text, p_delegated boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- what the business counts for person n; the parts of other servers stand beside the kinds
create function pg_temp.kinds_of(n int) returns jsonb language sql as $f$
  select (e - 'other_servers' - 'workspace_id' - 'failed')
         || coalesce((select jsonb_object_agg('other_servers.' || p.key, p.value) from jsonb_each(e -> 'other_servers') p where jsonb_typeof(p.value) = 'object'), '{}')
    from jsonb_array_elements(pg_temp.run_as(n, 'select public.my_waiting_v1()::text')::jsonb) e where e ->> 'workspace_id' = pg_temp.u(101)::text;
$f$;
create function pg_temp.n_of(n int, kind text) returns int language sql as $f$ select (pg_temp.kinds_of(n) -> kind ->> 'count')::int $f$;
-- from now on members and administrators hold these rights and no other; without one, none
create function pg_temp.may(variadic p_rights text[] default '{}') returns void language sql as $f$
  update public.workspaces set role_permissions = jsonb_build_object('member', to_jsonb(p_rights), 'admin', to_jsonb(p_rights)) where id = pg_temp.u(101);
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'opens-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(w), 'Business ' || w, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case w when 101 then 1 else 5 end), 'dev',
       (select jsonb_object_agg(feature_key, true) from public.feature_registry_entries where countries is null)
  from generate_series(101, 102) w;
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));
-- person 1 owns the business, 2 is a member, 3 administers it, 4 asks to join; 5 owns the other one
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', now()),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', now()),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active', now()),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'pending', now()),
  (pg_temp.u(205), pg_temp.u(102), pg_temp.u(5), true, true, 'active', now())
on conflict (workspace_id, user_id) do update set id = excluded.id, is_owner = excluded.is_owner, is_admin = excluded.is_admin, status = excluded.status;
delete from public.events where workspace_id in (pg_temp.u(101), pg_temp.u(102));
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, created_at) values
  (pg_temp.u(301), pg_temp.u(101), 'expense', 'submitted', pg_temp.u(202), pg_temp.u(202), '{"amount_cents": 1200}', 'pending', now() - interval '2 days'),
  (pg_temp.u(302), pg_temp.u(101), 'member_join', 'submitted', pg_temp.u(204), pg_temp.u(204), '{}', 'pending', now() - interval '1 day');
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(411), pg_temp.u(102), 'S-1', 'Mine'), (pg_temp.u(412), pg_temp.u(101), 'S-1', 'Theirs'),
  (pg_temp.u(413), pg_temp.u(101), 'S-2', 'Far away'), (pg_temp.u(414), pg_temp.u(101), 'S-3', 'Far and new');
-- the other business asks for two links; two more are agreed, over which its order came
insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, requested_at, decided_at) values
  (pg_temp.u(401), pg_temp.u(102), pg_temp.u(205), pg_temp.u(101), 'requested', pg_temp.u(451), now() - interval '6 days', null),
  (pg_temp.u(402), pg_temp.u(101), pg_temp.u(202), pg_temp.u(102), 'confirmed', pg_temp.u(452), now() - interval '6 days', now());
insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_at, decided_at) values
  (pg_temp.u(403), pg_temp.u(102), 'supplier', pg_temp.u(411), pg_temp.u(101), 'confirmed', pg_temp.u(453), now() - interval '6 days', now());
insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, state, currency, created_by_member_id, sent_at, sent_via) values
  (pg_temp.u(501), pg_temp.u(102), 2026, 1, pg_temp.u(411), 'sent', 'EUR', pg_temp.u(205), now(), 'print'),
  (pg_temp.u(502), pg_temp.u(101), 2026, 1, pg_temp.u(413), 'sent', 'EUR', pg_temp.u(201), now(), 'print'),
  (pg_temp.u(503), pg_temp.u(101), 2026, 2, pg_temp.u(413), 'sent', 'EUR', pg_temp.u(201), now(), 'print');
insert into public.interworkspace_orders (workspace_id, buyer_workspace_id, billing_link_id, party_link_id, origin, purchase_order_id, document_revision, payload, digest, proposed_request_id)
values (pg_temp.u(101), pg_temp.u(102), pg_temp.u(402), pg_temp.u(403), 'purchase_order', pg_temp.u(501), 1, '{"lines": []}', 'd', pg_temp.u(454));
insert into public.einvoice_inbox (workspace_id, syntax, document_hash, source_xml, invoice_number, issue_date, currency, supplier_name, net_cents, tax_cents, gross_cents, status)
values (pg_temp.u(101), 'ubl', repeat('a', 64), '<i/>', 'F-1', date '2026-10-01', 'EUR', 'ACME', 100, 20, 120, 'received');
-- a customer (51) and a supplier (52) on other servers with a message that did not arrive, and one of each (53, 54) to agree to
insert into public.remote_business_links (link_id, workspace_id, inviting, side, supplier_id, member_id, state, peer_origin, peer_name, active_at, out_secret_id, attention, attention_at) values
  (pg_temp.u(51), pg_temp.u(101), true, 'seller', null, pg_temp.u(202), 'active', 'https://b.example.org', 'Buyer GmbH', now(), public.remote_link_secret_put(repeat('a', 64)), 'refused', now() - interval '3 days'),
  (pg_temp.u(52), pg_temp.u(101), true, 'buyer', pg_temp.u(413), null, 'active', 'https://c.example.org', 'Seller GmbH', now(), public.remote_link_secret_put(repeat('c', 64)), 'refused', now() - interval '4 days'),
  (pg_temp.u(53), pg_temp.u(101), true, 'seller', null, pg_temp.u(203), 'waiting_us', 'https://d.example.org', 'New buyer', null, null, null, null),
  (pg_temp.u(54), pg_temp.u(101), true, 'buyer', pg_temp.u(414), null, 'waiting_us', 'https://e.example.org', 'New seller', null, null, null, null);
-- 101 orders of the customer to look at, the one with the highest id waiting longest; 150 that are over
insert into public.remote_orders (id, workspace_id, link_id, generation, side, state, reason, acted_at)
select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, pg_temp.u(101), pg_temp.u(51), 1, 'seller',
       case when n <= 101 then 'check' else 'withdrawn' end, case when n <= 101 then 'order_differs' end, now() - n * interval '1 minute'
  from generate_series(1, 251) n;
-- of the two to the supplier one waits; the confirmed one stands after everything else
insert into public.remote_orders (id, workspace_id, link_id, generation, side, state, reason, purchase_order_id, acted_at) values
  ('00000000-0000-0000-0000-000000000900', pg_temp.u(101), pg_temp.u(52), 1, 'buyer', 'check', 'order_differs', pg_temp.u(502), now() - interval '1 day'),
  ('ffffffff-0000-0000-0000-000000000901', pg_temp.u(101), pg_temp.u(52), 1, 'buyer', 'confirmed', null, pg_temp.u(503), now() - interval '9 days');

-- the list behind each kind: how many of its rows wait, read by the person themselves
create temp table lists (kind text primary key, counts text not null);
insert into lists values
  ('requests', $q$select count(*) from public.events where workspace_id = %1$L and status = 'pending' and type <> 'member_join'$q$),
  ('joins', $q$select count(*) from public.events where workspace_id = %1$L and status = 'pending' and type = 'member_join'$q$),
  ('links', $q$select count(*) from jsonb_array_elements(public.billing_party_links_asked_v1(%1$L) || public.party_links_asked_v1(%1$L)) e where e ->> 'state' = 'requested'$q$),
  ('invoices', $q$select count(*) from public.einvoice_inbox where workspace_id = %1$L and status = 'received'$q$),
  ('orders', $q$select count(*) from jsonb_array_elements(public.counterparts_v1(%1$L)) e where (e ->> 'can_answer')::boolean$q$),
  ('other_servers.agree', $q$select count(*) from public.remote_links_v1(%1$L) r, jsonb_array_elements(r -> 'links') e where (r ->> 'may_agree')::boolean and e ->> 'state' = 'waiting_us'$q$),
  ('other_servers.messages', $q$select count(*) from public.remote_links_v1(%1$L) r, jsonb_array_elements(r -> 'links') e where e ->> 'attention' is not null$q$),
  ('other_servers.orders', $q$select count(*) from jsonb_array_elements(public.remote_orders_v1(%1$L)) e where e ->> 'state' = 'open' or e ->> 'state' = 'check' and not e ? 'seen_at'$q$);
-- which rights count which kind, and for whom: 3 administers, 2 does not
create temp table counted (kind text references lists(kind), person int, rights text[]);
insert into counted values
  ('requests', 3, '{viewFinances}'), ('joins', 3, '{manageMembers}'), ('links', 3, '{manageMembers}'),
  ('invoices', 2, '{approveExpenses,viewFinances}'), ('orders', 2, '{issueInvoices}'),
  ('other_servers.agree', 3, '{managePurchases}'), ('other_servers.agree', 3, '{manageBillingCustomers}'),
  ('other_servers.messages', 2, '{managePurchases}'), ('other_servers.messages', 2, '{manageBillingCustomers}'),
  ('other_servers.orders', 2, '{managePurchases}'), ('other_servers.orders', 2, '{issueInvoices}');
-- what person n counts of a kind and what its list shows them; a list that refuses them shows none
create function pg_temp.both(n int, p_kind text) returns text language sql as $f$
  select coalesce(pg_temp.n_of(n, p_kind), 0) || ' '
         || case when s.said like 'ERR %' then '0' else s.said end
    from (select pg_temp.run_as(n, format(l.counts, pg_temp.u(101))) as said from lists l where l.kind = p_kind) s;
$f$;

-- ── each kind, each right ───────────────────────────────────────────────────────────────────────────────────────────
select is((select string_agg(k, ',' order by k collate "C") from jsonb_object_keys(pg_temp.kinds_of(1)) k),
          (select string_agg(kind, ',' order by kind collate "C") from lists), 'every kind that is counted has its list in this test');
create temp table seen (kind text, person int, rights text[], said text, after text);
do $do$
declare c record;
begin
  for c in select * from counted loop
    perform pg_temp.may(variadic c.rights);
    insert into seen (kind, person, rights, said) values (c.kind, c.person, c.rights, pg_temp.both(c.person, c.kind));
    perform pg_temp.may();
    update seen s set after = pg_temp.both(c.person, c.kind) where s.kind = c.kind and s.person = c.person and s.rights = c.rights;
  end loop;
end $do$;
select is((select string_agg(kind || ' ' || rights::text || ' ' || said, '; ' order by kind, rights) from seen where split_part(said, ' ', 1) <> split_part(said, ' ', 2)), null,
          'with each right the count is what the list shows');
select is((select string_agg(kind || ' ' || rights::text, '; ' order by kind, rights) from seen where said like '0 %'), null, 'and each of them counts something');
-- the asked links are read by every administrator; the page that shows them opens with managing the members, so only that counts them
select is((select string_agg(kind || ' ' || rights::text || ' ' || after, '; ' order by kind, rights) from seen where after <> '0 0' and (kind <> 'links' or after not like '0 %')), null,
          'after the right is taken away nothing is counted and nothing shown');
-- every right there is, alone: nothing is counted that does not open
create temp table alone (rights text, person int, kind text, said text);
do $do$
declare r text; n int;
begin
  for r in select distinct x from public.workspaces w, lateral unnest(array['viewFinances', 'manageMembers', 'manageIntegrations', 'approveExpenses', 'issueInvoices',
      'managePurchases', 'manageBillingCustomers', 'manageBilling', 'manageServices', 'manageStock', 'workspaceSettings']) x loop
    perform pg_temp.may(r);
    foreach n in array array[2, 3] loop
      insert into alone select r, n, l.kind, pg_temp.both(n, l.kind) from lists l where pg_temp.n_of(n, l.kind) > 0;
    end loop;
  end loop;
end $do$;
select is((select string_agg(rights || ' ' || person || ' ' || kind || ' ' || said, '; ' order by rights, person, kind) from alone where split_part(said, ' ', 1) <> split_part(said, ' ', 2)), null,
          'no right alone counts something its list does not show');

-- ── a received invoice file: counted in Me, shown under What needs you, and decided, by the same people ─────────────
-- what What needs you counts of received invoices for person n
create function pg_temp.needs(n int) returns int language sql as $f$
  select coalesce(sum((p.value ->> 'count')::int), 0)::int
    from jsonb_each(pg_temp.run_as(n, format('select (public.workspace_waiting_v1(%L, array[''eInvoiceInbox'', ''linkedInvoices'']) -> ''figures'')::text', pg_temp.u(101)))::jsonb) p;
$f$;
-- whether person n may decide about the file: the refusal without a reason comes after the question of the right
create function pg_temp.may_decide(n int) returns boolean language plpgsql as $f$
declare v text := 'decided'; v_file uuid := (select id from public.einvoice_inbox where workspace_id = pg_temp.u(101));
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  begin
    perform public.reject_einvoice(v_file, '');
  exception when others then
    v := sqlerrm;
  end;
  perform set_config('request.jwt.claims', '', true);
  return v like '%needs a reason%' and pg_temp.run_as(n, format('select public.einvoice_inbox_entry_v1(%L)::text', v_file)) not like 'ERR %';
end $f$;
create temp table files (rights text, me int, needs int, decides boolean);
do $do$
declare a text[]; b text[]; c text[];
begin
  foreach a slice 1 in array array[['approveExpenses'], ['']] loop
    foreach b slice 1 in array array[['viewFinances'], ['']] loop
      foreach c slice 1 in array array[['manageIntegrations'], ['']] loop
        perform pg_temp.may(variadic array_remove(a || b || c, ''));
        insert into files values (array_to_string(array_remove(a || b || c, ''), '+'), coalesce(pg_temp.n_of(2, 'invoices'), 0), pg_temp.needs(2), pg_temp.may_decide(2));
      end loop;
    end loop;
  end loop;
end $do$;
select is((select string_agg(format('%s: %s %s %s', rights, me, needs, decides), '; ' order by rights collate "C") from files where not (me = needs and (me = 1) = decides)), null,
          'with each of the three rights, alone and together, the file is counted for whom it is shown and who decides about it');
select is((select string_agg(rights, '; ' order by rights collate "C") from files where me = 1), 'approveExpenses+viewFinances; approveExpenses+viewFinances+manageIntegrations', 'who approves expenses and sees the finances; the connections to other systems change nothing');

-- ── orders with other servers: who answers them ─────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.may('issueInvoices'); end $do$;
select is(pg_temp.n_of(2, 'other_servers.orders'), 101, 'with the right to invoice alone the order is counted');
select is(pg_temp.run_as(2, format('select jsonb_array_length(public.remote_orders_v1(%L)) >= 101', pg_temp.u(101))), 'true', 'and opens');
select is(pg_temp.kinds_of(2) ? 'other_servers.messages' or pg_temp.kinds_of(2) ? 'other_servers.agree', false, 'the connections are not theirs');
select is(pg_temp.n_of(3, 'other_servers.agree'), null, 'the administrator without the right to the page counts no agreement');
do $do$ begin perform pg_temp.may('manageBillingCustomers'); end $do$;
select is(pg_temp.n_of(2, 'other_servers.orders'), null, 'with the right to the customers alone no order is counted');
select is(pg_temp.n_of(2, 'other_servers.messages'), 1, 'but the message that did not arrive');
select is(pg_temp.n_of(2, 'other_servers.agree'), null, 'who does not administer is not asked to agree');
select is(pg_temp.n_of(3, 'other_servers.agree'), 1, 'the administrator is, on the side they may open');

-- ── what the released app reads, and where a line leads ─────────────────────────────────────────────────────────────
create function pg_temp.servers(n int) returns jsonb language sql as $f$
  select e -> 'other_servers' from jsonb_array_elements(pg_temp.run_as(n, 'select public.my_waiting_v1()::text')::jsonb) e where e ->> 'workspace_id' = pg_temp.u(101)::text;
$f$;
select is(pg_temp.servers(1) ->> 'count', '106', 'the one count of before is the sum: 2 to agree to, 2 messages, 102 orders');
select is((pg_temp.servers(1) ->> 'since')::timestamptz, now() - interval '4 days', 'since the oldest of them all');
select is((select sum((p.value ->> 'count')::int)::int from jsonb_each(pg_temp.servers(1)) p where jsonb_typeof(p.value) = 'object'), 106, 'and the parts make it up');
select is(pg_temp.servers(1) #>> '{orders,side}', null, 'orders of both sides name none');
select is(pg_temp.servers(3) #>> '{messages,side}', 'seller', 'a part of one side names it');
select is(pg_temp.servers(3) #>> '{messages,record}', pg_temp.u(202)::text, 'and the one record it is about');
do $do$ begin perform pg_temp.may('managePurchases'); end $do$;
select is(pg_temp.servers(2) -> 'orders' ->> 'record', pg_temp.u(502)::text, 'one order leads to its document');
do $do$ begin perform pg_temp.may(); end $do$;
select is(pg_temp.servers(2), null, 'without a right the kind stays on the server');

-- ── the list: every waiting one, the oldest first ───────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.may('issueInvoices'); end $do$;
create temp table listed as select e, i from (select pg_temp.run_as(2, format('select public.remote_orders_v1(%L)::text', pg_temp.u(101))) as said) a,
  jsonb_array_elements(a.said::jsonb) with ordinality x(e, i);
select is((select count(*)::int from listed where e ->> 'state' = 'check'), pg_temp.n_of(2, 'other_servers.orders'), '101 wait: all are in the list, as many as are counted');
select is((select right(e ->> 'id', 3) from listed where i = 1), '101', 'the one that waits longest is the first');
select is((select bool_and((e ->> 'state' = 'check') = (i <= 101)) from listed), true, 'what is over stands after what waits');
select is((select count(*)::int from listed where e ->> 'state' = 'withdrawn'), 100, 'and the limit counts for that alone');

-- ── the status beside a document ────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.about(n int, p_documents text) returns text language sql as $f$
  select pg_temp.run_as(n, format('select string_agg(e ->> ''state'', '','' order by e ->> ''state'') from jsonb_array_elements(public.remote_orders_v1(%L, p_documents => %s)) e', pg_temp.u(101), p_documents));
$f$;
select is(pg_temp.about(2, format('array[%L]::uuid[]', pg_temp.u(503))), 'null', 'the documents of the other side stay closed');
do $do$ begin perform pg_temp.may('managePurchases'); end $do$;
insert into public.remote_orders (id, workspace_id, link_id, generation, side, state, acted_at)
select ('11111111-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, pg_temp.u(101), pg_temp.u(52), 1, 'buyer', 'withdrawn', now() from generate_series(1, 120) n;
select is(pg_temp.run_as(2, format('select count(*) from jsonb_array_elements(public.remote_orders_v1(%L)) e where e ->> ''purchase_order_id'' = %L', pg_temp.u(101), pg_temp.u(503))), '0', 'a document outside the hundred');
select is(pg_temp.about(2, format('array[%L]::uuid[]', pg_temp.u(503))), 'confirmed', 'has its status');
select is(pg_temp.about(2, format('array[%L, %L]::uuid[]', pg_temp.u(502), pg_temp.u(503))), 'check,confirmed', 'every document that is asked for');
select is(pg_temp.about(2, '''{}''::uuid[]'), 'null', 'none asked for, none answered');
select is(pg_temp.about(2, 'array(select gen_random_uuid() from generate_series(1, 201))'), 'ERR DKU07', 'more than two hundred at once are refused');
select is(pg_temp.run_as(2, format('select public.remote_orders_v1(%L)::text', pg_temp.u(101)), true), 'ERR DKN01', 'an assistant reads none');
do $do$ begin perform pg_temp.may(); end $do$;
select is(pg_temp.about(2, format('array[%L]::uuid[]', pg_temp.u(503))), 'ERR DKN01', 'nor who has the right no longer');

select * from finish();
rollback;
