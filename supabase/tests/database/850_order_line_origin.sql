-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The quote line each order line came from (1256), as the real roles. An order made from an accepted quote shares its
-- quote's line identities (shown first), and every line names its quote, the accepted revision and the quote line.
-- The order's lines are renumbered and reordered freely: each keeps its origin, and the order's JSON still gives the
-- quote's number and the quote's own line numbers. Two lines with one number are refused, as before. An order made
-- before the lines named their origin is read through the accepted revision of its quote, and no row is rewritten for
-- it. Rolled back.
begin;
select plan(19);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00005077' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the business: workspace_today is not the caller's to execute (0766), so the fixture reads it as its owner
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'lineorigin' || n || '@example.test', '', now(), now(), now() from generate_series(1, 1) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'Line origin 5077', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas', '{}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01')
on conflict do nothing;

create function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  execute 'reset role';
  return 'ERR ' || sqlstate;
end $f$;

create function pg_temp.line(p_desc text, p_qty text, p_price text) returns jsonb language sql as $$
  select jsonb_build_object('description', p_desc, 'quantity', p_qty,
    'unit_price', p_price, 'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
$$;
-- a quote of three lines, sent and accepted. Returns its id.
create function pg_temp.quote() returns text language plpgsql as $f$
declare v_customer text; v_q text;
begin
  v_customer := pg_temp.as_user(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101)));
  v_q := pg_temp.as_user(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, 'BUYER-1', 'PO-77', '', %L::jsonb)::text$s$,
    pg_temp.u(101), v_customer, jsonb_build_array(pg_temp.line('Aprons', '3', '40'), pg_temp.line('Mugs', '6', '9.5'),
                                                   pg_temp.line('Tea towels', '2', '12'))::text))::jsonb ->> 'quote_id';
  perform pg_temp.as_user(1, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(101), v_q));
  perform pg_temp.as_user(1, format(
    $s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q));
  return v_q;
end $f$;
-- the order's working draft, read as its owner
create function pg_temp.draft(p_order text) returns public.customer_order_revisions language sql as $$
  select * from public.customer_order_revisions where order_id = p_order::uuid and status = 'draft'
$$;
-- saves the order's draft with [p_lines], at the version it holds; the answer, or the refusal's code
create function pg_temp.save(p_order text, p_lines jsonb) returns text language plpgsql as $f$
begin
  return pg_temp.as_user(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %s, %L, pg_temp.today(), null, '', '', %L::jsonb)::text$s$,
    pg_temp.u(101), p_order, (pg_temp.draft(p_order)).draft_version,
    (select subject_member_id from public.customer_orders where id = p_order::uuid), p_lines::text));
end $f$;
-- the draft's lines as an app sends them back (no origin: it does not know the key), [p_numbers] by description
create function pg_temp.renumbered(p_order text, p_numbers jsonb) returns jsonb language sql as $$
  select jsonb_agg((e - 'origin') || jsonb_build_object('line_no', p_numbers ->> (e ->> 'description'))
                   order by p_numbers ->> (e ->> 'description'))
    from jsonb_array_elements((pg_temp.draft(p_order)).lines) e
$$;
-- the line origins the order's JSON gives for its working draft
create function pg_temp.origins(p_order text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.as_user(1, format($s$select public.customer_order_v1(%L, %L)::text$s$, pg_temp.u(101), p_order))::jsonb;
  return (select r -> 'line_origins' from jsonb_array_elements(v -> 'revisions') r where r ->> 'status' = 'draft');
end $f$;
-- each draft line's origin line id and the quote's own number for it, by description
create function pg_temp.shown(p_order text) returns text language sql as $$
  select string_agg(e ->> 'description' || ':' || (o -> (e ->> 'line_id') ->> 'quote_reference' = q.reference)::text
                    || ':' || (o -> (e ->> 'line_id') ->> 'quote_line_no'), ',' order by e ->> 'description')
    from jsonb_array_elements((pg_temp.draft(p_order)).lines) e,
         (select pg_temp.origins(p_order) o) x,
         public.customer_orders co join public.customer_quotes q on q.id = co.origin_quote_id
   where co.id = p_order::uuid
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$ begin
  perform set_config('q.a', pg_temp.quote(), false);
  perform set_config('q.b', pg_temp.quote(), false);
  perform set_config('o.a', pg_temp.as_user(1, format($s$select public.create_order_from_quote_v1(%L, %L) ->> 'order_id'$s$,
    pg_temp.u(101), current_setting('q.a'))), false);
end $setup$;
select ok(current_setting('o.a') ~ '^[0-9a-f-]{36}$', 'the order of the accepted quote is made');

-- ── L1: the ids are shared, and each line names its quote line ──
select is((select jsonb_agg(l ->> 'line_id' order by l ->> 'line_id') from jsonb_array_elements((pg_temp.draft(current_setting('o.a'))).lines) l),
          (select jsonb_agg(l ->> 'line_id' order by l ->> 'line_id') from public.customer_quote_revisions r,
                  jsonb_array_elements(r.lines) l where r.quote_id = current_setting('q.a')::uuid and r.revision = 1),
  'an order line shares the identity of the quote line it was copied from');
select is((select count(*)::int from jsonb_array_elements((pg_temp.draft(current_setting('o.a'))).lines) l
            where l -> 'origin' = jsonb_build_object('kind', 'quote', 'id', current_setting('q.a'), 'revision', 1,
                                                     'line_id', l ->> 'line_id')), 3,
  'each of the three lines names the quote, its accepted revision and the quote line');
select is(pg_temp.shown(current_setting('o.a')), 'Aprons:true:0010,Mugs:true:0020,Tea towels:true:0030',
  'the JSON gives each line the quote''s number and the quote line''s own number');
select is((select count(*)::int from jsonb_each(pg_temp.origins(current_setting('o.a'))) x
            where (x.value ->> 'inferred')::boolean), 0, 'the stored origins are not inferred');

-- ── L2: renumbered and reordered, the origins stay ──
do $before$ begin
  perform set_config('t.before', (select jsonb_object_agg(l ->> 'line_id', l -> 'origin')
    from jsonb_array_elements((pg_temp.draft(current_setting('o.a'))).lines) l)::text, false);
end $before$;
select unalike(pg_temp.save(current_setting('o.a'),
  pg_temp.renumbered(current_setting('o.a'), '{"Aprons": "0010", "Mugs": "0015", "Tea towels": "0020"}')),
  'ERR%', '10, 20, 30 renumbered 10, 15, 20 is saved');
select is((select string_agg(l ->> 'description' || '=' || (l ->> 'line_no'), ',' order by l ->> 'line_no')
            from jsonb_array_elements((pg_temp.draft(current_setting('o.a'))).lines) l),
  'Aprons=0010,Mugs=0015,Tea towels=0020', 'the new numbers are kept');
select unalike(pg_temp.save(current_setting('o.a'),
  pg_temp.renumbered(current_setting('o.a'), '{"Aprons": "0020", "Mugs": "0015", "Tea towels": "0010"}')),
  'ERR%', 'the first and the last line swap places');
select is((select string_agg(l ->> 'description', ',' order by l ->> 'line_no')
            from jsonb_array_elements((pg_temp.draft(current_setting('o.a'))).lines) l),
  'Tea towels,Mugs,Aprons', 'the lines stand in their new order');
select is((select jsonb_object_agg(l ->> 'line_id', l -> 'origin')
            from jsonb_array_elements((pg_temp.draft(current_setting('o.a'))).lines) l)::text,
  current_setting('t.before'), 'every line keeps its identity and its origin');
select is(pg_temp.shown(current_setting('o.a')), 'Aprons:true:0010,Mugs:true:0020,Tea towels:true:0030',
  'the JSON still gives the quote''s number and the quote''s own line numbers');

-- ── L6: two lines with one number in a revision are refused, as before ──
select is(pg_temp.save(current_setting('o.a'),
  pg_temp.renumbered(current_setting('o.a'), '{"Aprons": "0010", "Mugs": "0010", "Tea towels": "0020"}')),
  'ERR DKQ06', 'two lines with one number are refused');
select is(pg_temp.save(current_setting('o.a'),
  pg_temp.renumbered(current_setting('o.a'), '{"Aprons": "0010", "Mugs": "010", "Tea towels": "0020"}')),
  'ERR DKQ06', 'a number written with fewer zeros is the same number');

-- ── L7: an order made before the lines named their origin ──
do $legacy$
declare v_o text;
begin
  v_o := pg_temp.as_user(1, format($s$select public.create_order_from_quote_v1(%L, %L) ->> 'order_id'$s$,
    pg_temp.u(101), current_setting('q.b')));
  perform set_config('o.b', v_o, false);
  -- the lines as 1120 wrote them: no origin key
  update public.customer_order_revisions r set lines = (select jsonb_agg(e - 'origin' order by i)
                                                         from jsonb_array_elements(r.lines) with ordinality t(e, i))
   where r.order_id = v_o::uuid;
end $legacy$;
select is((select count(*)::int from jsonb_array_elements((pg_temp.draft(current_setting('o.b'))).lines) l where l ? 'origin'), 0,
  'the older order''s lines carry no origin');
select is(pg_temp.shown(current_setting('o.b')), 'Aprons:true:0010,Mugs:true:0020,Tea towels:true:0030',
  'its lines are read through the accepted revision of its quote');
select is((select count(*)::int from jsonb_each(pg_temp.origins(current_setting('o.b'))) x
            where (x.value ->> 'inferred')::boolean
              and x.value ->> 'id' = current_setting('q.b') and (x.value ->> 'revision')::int = 1), 3,
  'and each is said to be inferred, from the quote and its accepted revision');
select unalike(pg_temp.save(current_setting('o.b'),
  (pg_temp.draft(current_setting('o.b'))).lines || jsonb_build_array(pg_temp.line('Extra', '1', '5'))),
  'ERR%', 'a line added by hand to the older order is saved');
select is((select count(*)::int from jsonb_array_elements((pg_temp.draft(current_setting('o.b'))).lines) l
            where l ->> 'description' = 'Extra' and pg_temp.origins(current_setting('o.b')) ? (l ->> 'line_id')), 0,
  'and is read as coming from no quote');
select is((select count(*)::int from jsonb_array_elements((pg_temp.draft(current_setting('o.b'))).lines) l where l ? 'origin'), 0,
  'reading and saving the older order wrote no origin into it');

select * from finish();
rollback;
