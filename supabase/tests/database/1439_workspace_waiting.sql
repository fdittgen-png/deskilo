-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What waits in one business, in one read: each figure is what the single read of that source gives the same person, a
-- source that is off or closed to them is absent, a refused one is named and the others stand. Rolled back.
begin;
select plan(39);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001439' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as person [n], or the code it is refused with
create function pg_temp.run_as(n int, p_sql text, p_delegated boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when query_canceled or others then
    v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.waiting(n int, p_only text[] default null, p_delegated boolean default false, ws int default 101)
returns jsonb language sql as $f$
  select pg_temp.run_as(n, format('select public.workspace_waiting_v1(%L, %L)::text', pg_temp.u(ws), p_only), p_delegated)::jsonb;
$f$;
-- one row of [p_table]: the columns given, and a plain value in each other column that must have one. The rows are not
-- booked through their functions, so the keys to other tables and the triggers of the table are put aside first
create function pg_temp.put(p_table text, p_row jsonb) returns void language plpgsql as $f$
declare c record; v_row jsonb := p_row;
begin
  for c in select conname from pg_constraint where conrelid = ('public.' || p_table)::regclass and contype = 'f' loop
    execute format('alter table public.%I drop constraint %I', p_table, c.conname);
  end loop;
  execute format('alter table public.%I disable trigger user', p_table);
  for c in select column_name as name, udt_name as t from information_schema.columns
            where table_schema = 'public' and table_name = p_table and not p_row ? column_name and is_generated = 'NEVER'
              and ((is_nullable = 'NO' and column_default is null) or column_name = 'company_id') loop
    v_row := v_row || jsonb_build_object(c.name, case
      when c.t = 'uuid' then to_jsonb(gen_random_uuid()) when c.t in ('int4', 'int8', 'numeric', 'int2') then '1'::jsonb
      when c.t = 'bool' then 'false' when c.t = 'jsonb' then '{}' when c.t like 'timestamp%' then to_jsonb(now())
      when c.t = 'date' then '"2026-12-01"' else to_jsonb(left(md5(random()::text), 8)) end);
  end loop;
  execute format('insert into public.%1$I (%2$s) select %2$s from jsonb_populate_record(null::public.%1$I, $1)', p_table,
    (select string_agg(quote_ident(k), ', ') from jsonb_object_keys(v_row) k)) using v_row;
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 owns the business 101, 2 is a member of it without a right, 3 owned it and is paused, 4 owns 102
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'figures-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags)
select pg_temp.u(w), 'Figures ' || w, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case w when 101 then 1 else 4 end),
       '{"member": ["makeReservations"]}',
       (select jsonb_object_agg(k, true) from unnest(array['moneyTab', 'purchases', 'onlinePayments', 'einvoiceCustomerDelivery',
         'invoicing', 'bankImport', 'vatManagement', 'vatDeclarations', 'accountingBook', 'accountingConnectors', 'memberDataExport', 'stockReorder',
         'stockManagement', 'stockCounts', 'stockCycleCounts', 'sessions', 'services', 'expenses', 'calendar']) k)
  from unnest(array[101, 102]) w;
do $$ begin
  delete from public.members where workspace_id in (pg_temp.u(101), pg_temp.u(102));
  perform pg_temp.put('members', to_jsonb(m)) from (values
    (pg_temp.u(11), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-12-01T08:00:00Z'),
    (pg_temp.u(12), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-12-01T08:00:00Z'),
    (pg_temp.u(13), pg_temp.u(101), pg_temp.u(3), true, true, 'paused', '2026-12-01T08:00:00Z'),
    (pg_temp.u(14), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-12-01T08:00:00Z'),
    (pg_temp.u(15), pg_temp.u(101), pg_temp.u(5), false, false, 'pending', '2026-12-03T08:00:00Z'),
    (pg_temp.u(16), pg_temp.u(101), pg_temp.u(6), false, false, 'pending', '2026-12-02T08:00:00Z'))
    m(id, workspace_id, user_id, is_admin, is_owner, status, created_datetime);
end $$;

do $$
declare ws uuid := pg_temp.u(101); w jsonb := jsonb_build_object('workspace_id', pg_temp.u(101)); h text := repeat('a', 64);
begin
  perform pg_temp.put('payment_intents', w || jsonb_build_object('provider', 'stripe', 'period', '2026-12', 'status', 'reversed',
    'reversed_at', '2026-12-05T10:00:00Z', 'reversal_reviewed_at', case when n = 3 then now() end))
    from generate_series(1, 3) n;
  -- each reversed payment has the record of its refund; the third one was looked at
  insert into public.payment_adjustments (workspace_id, intent_id, provider, kind, state, occurred_at)
  select i.workspace_id, i.id, i.provider, 'refund', 'done', i.reversed_at from public.payment_intents i where i.workspace_id = ws and i.status = 'reversed';
  insert into public.payment_adjustment_answers (workspace_id, adjustment_id, position, what, turns)
  select a.workspace_id, a.id, 1, 'earlier_app', 0 from public.payment_adjustments a join public.payment_intents i on i.id = a.intent_id
   where i.reversal_reviewed_at is not null and i.workspace_id = ws;
  perform pg_temp.put('provider_settlement_reviews', w || jsonb_build_object('provider', 'stripe', 'settlement_id', 's' || n,
    'reason', 'costs_changed') || case when n = 2 then '{"handled_at": "2026-12-05T10:00:00Z", "handled_note": "done"}' else '{}'::jsonb end)
    from generate_series(1, 2) n;
  -- 201 linked and waiting, 202 linked in a draft, 203 a file, 204 linked in an approved purchase, 205 a file looked at,
  -- 206 came both ways, first as a file: it is one of the linked and not one of the files
  perform pg_temp.put('einvoice_inbox', w || jsonb_build_object('id', pg_temp.u(n), 'invoice_number', 'F-' || n,
    'supplier_name', 'Papeterie', 'gross_cents', n, 'currency', 'EUR', 'document_type', '380', 'due_date', '2026-12-31',
    'status', case when n = 205 then 'rejected' else 'received' end, 'decided_at', case when n = 205 then now() end)
    || case when n in (203, 205, 206) then jsonb_build_object('origin', 'file', 'source_xml', 'x', 'syntax', 'ubl', 'document_hash', md5(n::text) || md5(n::text))
              || case when n = 206 then jsonb_build_object('source_invoice_id', gen_random_uuid(), 'link_id', gen_random_uuid(), 'lines', '[]'::jsonb) else '{}'::jsonb end
       else jsonb_build_object('origin', 'linked', 'source_invoice_id', gen_random_uuid(), 'link_id', gen_random_uuid(), 'lines', '[]'::jsonb) end)
    from generate_series(201, 206) n;
  perform pg_temp.put('purchase_documents', w || jsonb_build_object('id', pg_temp.u(n), 'kind', 'bill', 'payer_kind', 'unpaid',
    'currency', 'EUR', 'state', case n when 302 then 'draft' else 'approved' end,
    'approved_event_id', case n when 304 then gen_random_uuid() end)) from unnest(array[302, 304]) n;
  perform pg_temp.put('purchase_sources', w || jsonb_build_object('purchase_id', pg_temp.u(n + 100), 'source_kind', 'inbox',
    'source_id', pg_temp.u(n), 'role', 'origin', 'original_hash', '')) from unnest(array[202, 204]) n;
  perform pg_temp.put('einvoice_deliveries', w || jsonb_build_object('provider', 'fr_pa', 'account_hash', h, 'flow_id', 'f' || n,
    'state', (array['waiting', 'set_aside', 'unreadable'])[n], 'reason', case when n > 1 then 'no_seller' end,
    'file_type', 'xml', 'source_bytes', '\x01', 'document_hash', md5(n::text) || md5(n::text))) from generate_series(1, 3) n;
  perform pg_temp.put('vat_declarations', w || jsonb_build_object('status', (array['draft', 'prepared', 'filed'])[n],
    'created_at', '2026-12-0' || n || 'T08:00:00Z', 'period_start', '2026-0' || n || '-01', 'period_end', '2026-0' || n || '-28'))
    from generate_series(1, 3) n;
  perform pg_temp.put('accounting_connections', w || jsonb_build_object('target_id', 't' || n, 'auth_kind', 'token',
    'status', (array['expired', 'connected', 'revoked'])[n], 'revoked_at', case when n = 3 then now() end)) from generate_series(1, 3) n;
  perform pg_temp.put('rights_requests', w || jsonb_build_object('kind', 'access', 'status', (array['received', 'extended', 'completed'])[n],
    'identity_check', 'authenticated_session', 'received_at', '2026-12-0' || n || 'T08:00:00Z', 'due_on', '2027-01-0' || n,
    'completed_at', case when n = 3 then now() end)
    || case when n = 2 then '{"extended_due_on": "2027-03-01", "extension_reason": "x", "extension_noticed_at": "2026-12-05T10:00:00Z"}' else '{}'::jsonb end)
    from generate_series(1, 3) n;
  perform pg_temp.put('party_links', jsonb_build_object('workspace_id', pg_temp.u(102), 'target_workspace_id', ws,
    'subject_kind', 'supplier', 'supplier_id', gen_random_uuid(), 'state', 'requested', 'requested_at', '2026-12-04T08:00:00Z'));
  perform pg_temp.put('stock_transfers', w || jsonb_build_object('status', (array['loaded', 'partly_received', 'received'])[n],
    'created_datetime', '2026-12-0' || n || 'T08:00:00Z')) from generate_series(1, 3) n;
  perform pg_temp.put('stock_count_plans', w || jsonb_build_object('id', pg_temp.u(n), 'name', 'Shelf ' || n, 'scope_kind', 'places'))
    from unnest(array[400, 410]) n;
  perform pg_temp.put('stock_count_tasks', w || jsonb_build_object('id', pg_temp.u(400 + n), 'plan_id', pg_temp.u(case when n < 3 then 400 else 410 end),
    'due_on', (array['2026-12-01', '2026-12-08', '2026-12-08', '2026-12-01'])[n], 'state', case n when 4 then 'cancelled' else 'open' end))
    from generate_series(1, 4) n;
  perform pg_temp.put('session_bookings', w || jsonb_build_object('member_id', pg_temp.u(12), 'session_id', gen_random_uuid(),
    'state', 'offered', 'offered_until', now() + make_interval(hours => n))) from unnest(array[-1, 2, 5]) n;
  -- the owner and the paused owner are offered one each
  perform pg_temp.put('session_bookings', w || jsonb_build_object('member_id', pg_temp.u(n), 'session_id', gen_random_uuid(),
    'state', 'offered', 'offered_until', now() + interval '3 hours')) from unnest(array[11, 13]) n;
  -- two bills wait for a decision; the draft and the approved ones above do not
  perform pg_temp.put('purchase_documents', w || jsonb_build_object('id', pg_temp.u(n), 'kind', 'bill', 'payer_kind', 'unpaid',
    'currency', 'EUR', 'state', 'pending')) from unnest(array[306, 307]) n;
  -- a statement with a movement to look at, one that resembles another, and a copy that asks nothing
  perform pg_temp.put('bank_statements', w || jsonb_build_object('id', pg_temp.u(500), 'format', 'csv', 'account', 'A1',
    'currency', 'EUR', 'source_sha256', h, 'period_from', '2026-12-01', 'period_to', '2026-12-31'));
  perform pg_temp.put('bank_statement_lines', w || jsonb_build_object('id', pg_temp.u(500 + n), 'statement_id', pg_temp.u(500),
    'account', 'A1', 'position', n, 'booking_date', '2026-12-05', 'value_date', '2026-12-05', 'amount_cents', 100 * n,
    'currency', 'EUR', 'line_hash', md5(n::text) || md5(n::text), 'movement_hash', md5(n::text) || md5(n::text),
    'state', (array['open', 'review', 'duplicate'])[n], 'resembles_line_id', case when n > 1 then pg_temp.u(501) end))
    from generate_series(1, 3) n;
  -- two items at their reorder point, of which one is no longer watched; the shelf is empty since 6 December
  perform pg_temp.put('stock_locations', w || jsonb_build_object('id', pg_temp.u(600), 'kind', 'warehouse', 'code', 'W1'));
  perform pg_temp.put('services', w || jsonb_build_object('id', pg_temp.u(600 + n), 'name', 'Item ' || n)) from generate_series(1, 2) n;
  perform pg_temp.put('stock_reorder_points', w || jsonb_build_object('id', pg_temp.u(610 + n), 'item_id', pg_temp.u(600 + n),
    'site_id', pg_temp.u(600), 'reorder_point', 5, 'active', n = 1)) from generate_series(1, 2) n;
  perform pg_temp.put('events', w || jsonb_build_object('type', 'stock_low', 'action', 'created', 'created_at', '2026-12-06T08:00:00Z',
    'payload', jsonb_build_object('point', pg_temp.u(611))));
  -- two counts wait for a decision, one was refused
  perform pg_temp.put('stock_counts', w || jsonb_build_object('state', case n when 3 then 'rejected' else 'recorded' end,
    'reason', '') || case n when 3 then jsonb_build_object('decided_at', now(), 'decided_by_member_id', pg_temp.u(11)) else '{}'::jsonb end)
    from generate_series(1, 3) n;
end $$;

-- what the app asks for each source today, and what it counts of the answer
create temp table single (source text primary key, asks text not null);
insert into single values
  ('members', $q$select count(*) from public.members where workspace_id = %1$L and status = 'pending'$q$),
  ('reversals', $q$select count(*) from public.payment_adjustments a where a.workspace_id = %1$L and public.payment_adjustment_waits(a)$q$),
  ('purchaseApprovals', $q$select public.purchase_approval_page_v1(%1$L) ->> 'count'$q$),
  ('settlementReviews', $q$select count(*) from public.provider_settlement_reviews where workspace_id = %1$L and handled_at is null$q$),
  -- the entries of the inbox, the purchase each is the evidence of, and the state of that purchase: three reads of the app
  ('linkedInvoices', $q$select count(*) from public.einvoice_inbox i left join public.purchase_sources s on s.workspace_id = i.workspace_id and s.source_kind = 'inbox' and s.source_id = i.id left join public.purchase_documents d on d.id = s.purchase_id where i.workspace_id = %1$L and i.status = 'received' and (i.origin = 'linked' or i.source_invoice_id is not null) and (s.purchase_id is null or d.state not in ('draft', 'pending'))$q$),
  ('eInvoiceInbox', $q$select (select count(*) from public.einvoice_inbox i where i.workspace_id = %1$L and i.status = 'received' and i.origin <> 'linked' and i.source_invoice_id is null) + (select count(*) from public.einvoice_deliveries d where d.workspace_id = %1$L and d.state <> 'filed' and d.state in ('waiting', 'set_aside'))$q$),
  ('bankLines', $q$select coalesce(sum((s ->> 'open')::int), 0) from jsonb_array_elements(public.bank_statements_v1(%1$L)) s$q$),
  ('vatReturns', $q$select count(*) from public.vat_declarations where workspace_id = %1$L and status not in ('filed', 'submitted')$q$),
  ('accountingConnections', $q$select count(*) from jsonb_array_elements(public.accounting_connections_v1(%1$L)) c where c ->> 'revoked_at' is null and c ->> 'status' <> 'connected'$q$),
  ('rightsRequests', $q$select count(*) from public.rights_requests where workspace_id = %1$L and status in ('received', 'extended')$q$),
  ('linkRequests', $q$select jsonb_array_length(public.billing_party_links_asked_v1(%1$L)) + jsonb_array_length(public.party_links_asked_v1(%1$L))$q$),
  ('stockLow', $q$select jsonb_array_length(public.stock_low_v1(%1$L) -> 'rows')$q$),
  ('stockCounts', $q$select count(*) from jsonb_array_elements(public.stock_counts_v1(%1$L)) c where c ->> 'state' = 'recorded'$q$),
  ('stockCountTasks', $q$select count(*) from jsonb_array_elements(public.stock_count_tasks_v1(%1$L)) t where t ->> 'state' = 'open'$q$),
  ('stockTransfers', $q$select count(*) from public.stock_transfers where workspace_id = %1$L and status <> 'received'$q$),
  ('placeOffers', $q$select count(*) from public.session_bookings b join public.members m on m.id = b.member_id where b.workspace_id = %1$L and m.user_id = auth.uid() and b.state = 'offered' and b.offered_until > now()$q$);
-- the sources whose figure is not what the single read gives person [n]: a refused read is a source named as failed
create function pg_temp.differs(n int, p_delegated boolean default false) returns text language sql as $f$
  with f as materialized (select pg_temp.waiting(n, null, p_delegated) as w),
  s as materialized (select source, pg_temp.run_as(n, format(asks, pg_temp.u(101)), p_delegated) as one from single)
  select coalesce(string_agg(s.source || ' ' || s.one || ' / ' || coalesce(f.w -> 'figures' -> s.source ->> 'count', '-'), ', '), '')
    from f, s
   where (f.w -> 'figures' ? s.source and f.w -> 'figures' -> s.source ->> 'count' is distinct from s.one)
      or (f.w -> 'failed' ? s.source and s.one not like 'ERR%');
$f$;
-- the sources absent for person [n] whose single read would count something for them
create function pg_temp.kept_back(n int, p_delegated boolean default false) returns text language sql as $f$
  with f as materialized (select pg_temp.waiting(n, null, p_delegated) as w),
  s as materialized (select source, pg_temp.run_as(n, format(asks, pg_temp.u(101)), p_delegated) as one from single)
  select coalesce(string_agg(s.source || ' ' || s.one, ', ' order by s.source collate "C"), '') from f, s
   where not f.w -> 'figures' ? s.source and not f.w -> 'failed' ? s.source and s.one not like 'ERR%' and s.one <> '0';
$f$;
create temp table said as select n, pg_temp.waiting(n) as w from generate_series(1, 4) n;
create function pg_temp.f(n int, source text) returns jsonb language sql as $f$ select w -> 'figures' -> source from said where said.n = f.n $f$;
create function pg_temp.sources(w jsonb) returns text language sql as $f$
  select coalesce(string_agg(k, ',' order by k collate "C"), '') from jsonb_object_keys(w -> 'figures') k $f$;

select is((select w -> 'failed' from said where n = 1), '[]'::jsonb, 'the owner reads every source');
select is(pg_temp.sources((select w from said where n = 1)),
  'accountingConnections,bankLines,eInvoiceInbox,goodsProofs,linkRequests,linkedInvoices,members,placeOffers,purchaseApprovals,reversals,rightsRequests,settlementReviews,stockCountTasks,stockCounts,stockLow,stockTransfers,vatReturns',
  'and has a figure of each');
select is(pg_temp.differs(1), '', 'each figure of the owner is what the single read gives');
select is((select string_agg(source, ',' order by source collate "C") from single
             where coalesce(pg_temp.f(1, source) ->> 'count', '0') = '0'), null, 'and something waits at each, so no comparison is one of nothing');
select is((select count(*)::int from single), 16, 'the comparison is over every source');
select is(pg_temp.f(1, 'members') - 'waits', '{"count": 2, "since": "2026-12-02T08:00:00+00:00"}', 'two people ask to join, the first since 2 December');
select is((select count(*)::int from jsonb_object_keys(pg_temp.f(1, 'members') -> 'waits')), 2, 'each of them named by id');
select is(pg_temp.f(1, 'reversals') ->> 'count', '2', 'a reversal looked at is not counted');
select is(pg_temp.f(1, 'settlementReviews') ->> 'count', '1', 'a report handled is not counted');
select is(pg_temp.f(1, 'linkedInvoices'), '{"count": 3}', 'three linked invoices wait, the one in a draft does not, and none is described');
select is(pg_temp.f(1, 'eInvoiceInbox') ->> 'count', '3', 'one file and two deliveries');
select is(pg_temp.f(1, 'vatReturns'), '{"count": 2, "since": "2026-12-01T08:00:00+00:00"}', 'two returns are not filed');
select is(pg_temp.f(1, 'accountingConnections') ->> 'count', '1', 'one connection needs a person');
select is(pg_temp.f(1, 'rightsRequests') ->> 'due', '2027-01-01', 'the earliest day an answer is owed');
select is(pg_temp.f(1, 'linkRequests'), '{"count": 1, "since": "2026-12-04T08:00:00+00:00"}', 'one link is asked');
select is(pg_temp.f(1, 'stockTransfers') ->> 'count', '2', 'two transfers are on their way');
select is(pg_temp.f(1, 'stockCountTasks') -> 'days', jsonb_build_array(
  jsonb_build_object('due', '2026-12-01', 'count', 1, 'task', pg_temp.u(401)), jsonb_build_object('due', '2026-12-08', 'count', 2)),
  'the open count tasks by day, a single one by its id');

select is(pg_temp.f(1, 'purchaseApprovals'), '{"count": 2}', 'two bills wait for a decision, a draft and an approved one do not');
select is(pg_temp.f(1, 'bankLines'), '{"count": 2}', 'an open movement and one to look at, not the copy');
select is(pg_temp.f(1, 'stockLow'), '{"count": 1, "since": "2026-12-06T08:00:00+00:00"}', 'one watched item is low, since the day it was said');
select is(pg_temp.f(1, 'stockCounts'), '{"count": 2}', 'two counts wait for a decision, the refused one does not');

select is(pg_temp.differs(2), '', 'each figure of a member is what the single read gives');
select is(pg_temp.f(2, 'placeOffers') ->> 'count', '2', 'the member is offered two places, and one that ran out is not counted');
select is(pg_temp.sources((select w from said where n = 2)), 'placeOffers',
  'a member without the rights has the figure of the places offered to them, and none of the business');
select is((select w -> 'failed' from said where n = 2), '[]'::jsonb, 'and nothing they may not see is named to them');
select is((select w from said where n = 3), '{"figures": {}, "failed": []}', 'a paused owner reads nothing');
select is((select count(*)::int from public.session_bookings where member_id = pg_temp.u(13) and state = 'offered'), 1,
  'although a place is offered to them');
select is((select w from said where n = 4), '{"figures": {}, "failed": []}', 'the owner of another business reads nothing');
select is(pg_temp.differs(1, true), '', 'an assistant reads no figure that its single read does not give');
select is(pg_temp.waiting(1, null, true) -> 'figures', '{"members": {"count": 0, "waits": {}}}',
  'an assistant of the owner has one figure, and it counts nobody: the functions of the business are closed to it');
select is(pg_temp.waiting(1, null, true) -> 'failed', '["linkRequests"]', 'the links asked are refused to it by name');
select is(pg_temp.kept_back(1, true), '', 'and where a figure is absent its single read gives it nothing either');
select is(pg_temp.sources(pg_temp.waiting(1, array['members', 'vatReturns', 'nothing'])), 'members,vatReturns',
  'only the sources named are read, and an unknown name is ignored');
select is(pg_temp.waiting(1, '{}'), '{"figures": {}, "failed": []}', 'no name reads nothing');

do $$ begin
  update public.einvoice_inbox set status = 'rejected', decided_at = now() where id in (pg_temp.u(204), pg_temp.u(206));
end $$;
select is(pg_temp.waiting(1, array['linkedInvoices']) -> 'figures' -> 'linkedInvoices', jsonb_build_object('count', 1, 'document',
  jsonb_build_object('id', pg_temp.u(201), 'number', 'F-201', 'supplier_name', 'Papeterie', 'gross_cents', 201, 'currency', 'EUR',
    'due_date', '2026-12-31', 'document_type', '380')), 'a single linked invoice says which it is');

-- a source that is refused is named; one that breaks for another reason ends the call
create or replace function public.stock_low_v1(p_workspace_id uuid, p_site_id uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $f$
begin raise exception 'refused' using errcode = 'DKN01'; end $f$;
select is(pg_temp.waiting(1) -> 'failed', '["stockLow"]', 'a refused source is named');
select is((pg_temp.waiting(1) -> 'figures') , (select w -> 'figures' from said where n = 1) - 'stockLow'
  || jsonb_build_object('linkedInvoices', pg_temp.waiting(1) -> 'figures' -> 'linkedInvoices'), 'and the others stand');
create or replace function public.stock_low_v1(p_workspace_id uuid, p_site_id uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $f$
begin raise exception 'out of time' using errcode = '57014'; end $f$;
select is(pg_temp.run_as(1, format('select public.workspace_waiting_v1(%L)::text', pg_temp.u(101))), 'ERR 57014',
  'a call that runs out of time ends whole');

do $$ begin
  update public.workspaces set feature_flags = feature_flags || '{"vatDeclarations": false, "stockManagement": false}' where id = pg_temp.u(101);
end $$;
select is(pg_temp.sources(pg_temp.waiting(1)),
  'accountingConnections,bankLines,eInvoiceInbox,goodsProofs,linkRequests,linkedInvoices,members,placeOffers,purchaseApprovals,reversals,rightsRequests,settlementReviews',
  'a function that is off gives no figure, and the stock is not read at all');
select * from finish();
rollback;
