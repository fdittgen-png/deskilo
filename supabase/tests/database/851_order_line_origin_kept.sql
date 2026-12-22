-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The origin of an order line is kept (1256), as the real roles. A save that changes a line's origin, or names a quote
-- on a line that had none (in a draft, or in a new order), is refused; a line that came from the quote may be removed,
-- its link with it. An amendment carries every origin, and the confirmation freezes them. The quote an order was made
-- from never changes. Rolled back.
begin;
select plan(16);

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
-- the code of what [p_sql] raises as the owner of the fixture, or ok
create function pg_temp.try(p_sql text) returns text language plpgsql as $f$
begin
  execute p_sql;
  return 'ok';
exception when others then
  return 'ERR ' || sqlstate;
end $f$;
-- the draft's lines as stored, the origin of the line [p_desc] replaced by [p_origin]
create function pg_temp.with_origin(p_order text, p_desc text, p_origin jsonb) returns jsonb language sql as $$
  select jsonb_agg(case when e ->> 'description' = p_desc then e || jsonb_build_object('origin', p_origin) else e end
                   order by e ->> 'line_no')
    from jsonb_array_elements((pg_temp.draft(p_order)).lines) e
$$;

do $setup$ begin
  perform set_config('q.a', pg_temp.quote(), false);
  perform set_config('q.b', pg_temp.quote(), false);
  perform set_config('o.a', pg_temp.as_user(1, format($s$select public.create_order_from_quote_v1(%L, %L) ->> 'order_id'$s$,
    pg_temp.u(101), current_setting('q.a'))), false);
  perform set_config('t.aprons', (select l ->> 'line_id' from jsonb_array_elements((pg_temp.draft(current_setting('o.a'))).lines) l
                                   where l ->> 'description' = 'Aprons'), false);
end $setup$;
select ok(current_setting('o.a') ~ '^[0-9a-f-]{36}$', 'the order of the accepted quote is made');

-- ── L3: a changed or a new origin is refused ──
select is(pg_temp.save(current_setting('o.a'), pg_temp.with_origin(current_setting('o.a'), 'Mugs',
  jsonb_build_object('kind', 'quote', 'id', current_setting('q.a'), 'revision', 1, 'line_id', current_setting('t.aprons')))),
  'ERR DKQ06', 'a line naming another quote line than its own is refused');
select is(pg_temp.save(current_setting('o.a'), pg_temp.with_origin(current_setting('o.a'), 'Mugs', 'null'::jsonb)),
  'ERR DKQ06', 'a line dropping its origin by name is refused');
select is(pg_temp.save(current_setting('o.a'), pg_temp.with_origin(current_setting('o.a'), 'Mugs',
  (select l -> 'origin' from jsonb_array_elements((pg_temp.draft(current_setting('o.a'))).lines) l where l ->> 'description' = 'Mugs'))
  || jsonb_build_array(pg_temp.line('Extra', '1', '5') || jsonb_build_object('origin',
       jsonb_build_object('kind', 'quote', 'id', current_setting('q.a'), 'revision', 1, 'line_id', current_setting('t.aprons'))))),
  'ERR DKQ06', 'a line added by hand naming a quote line is refused');
select is(pg_temp.as_user(1, format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, pg_temp.today(), null, '', '', %L::jsonb)::text$s$,
    pg_temp.u(101), (select subject_member_id from public.customer_orders where id = current_setting('o.a')::uuid),
    jsonb_build_array(pg_temp.line('Aprons', '1', '40') || jsonb_build_object('origin',
      jsonb_build_object('kind', 'quote', 'id', current_setting('q.a'), 'revision', 1, 'line_id', gen_random_uuid())))::text)),
  'ERR DKQ06', 'a new order naming a quote line on its line is refused');
select unalike(pg_temp.save(current_setting('o.a'), pg_temp.with_origin(current_setting('o.a'), 'Mugs',
  (select l -> 'origin' from jsonb_array_elements((pg_temp.draft(current_setting('o.a'))).lines) l where l ->> 'description' = 'Mugs'))),
  'ERR%', 'a line naming its own origin, as stored, is saved');
select unalike(pg_temp.save(current_setting('o.a'),
  (select jsonb_agg(e - 'origin' order by e ->> 'line_no') from jsonb_array_elements((pg_temp.draft(current_setting('o.a'))).lines) e
    where e ->> 'description' <> 'Tea towels') || jsonb_build_array(pg_temp.line('Extra', '1', '5'))),
  'ERR%', 'a line from the quote is removed and one is added by hand');
select is((select string_agg(e ->> 'description' || ':' || (e ? 'origin')::text, ',' order by e ->> 'description')
            from jsonb_array_elements((pg_temp.draft(current_setting('o.a'))).lines) e),
  'Aprons:true,Extra:false,Mugs:true', 'the removed line took its link with it, the hand-made line names no quote');

-- ── L4: amended and confirmed, every origin stays ──
do $confirm$
declare v public.customer_order_revisions;
begin
  v := pg_temp.draft(current_setting('o.a'));
  perform set_config('t.origins', (select jsonb_object_agg(l ->> 'line_id', l -> 'origin')
    from jsonb_array_elements(v.lines) l where l ? 'origin')::text, false);
  perform set_config('t.confirm', pg_temp.as_user(1, format($s$select public.confirm_customer_order_v1(%L, %L, %s, %s)::text$s$,
    pg_temp.u(101), current_setting('o.a'), v.revision, v.draft_version)), false);
end $confirm$;
select unalike(current_setting('t.confirm'), 'ERR%', 'the order is confirmed');
select is((select (select jsonb_object_agg(l ->> 'line_id', l -> 'origin') from jsonb_array_elements(r.frozen -> 'lines_input') l
                    where l ? 'origin')::text
             from public.customer_order_revisions r where r.order_id = current_setting('o.a')::uuid and r.status = 'confirmed'),
  current_setting('t.origins'), 'the confirmed revision froze every origin');
select is((select jsonb_object_agg(x.key, x.value -> 'line_id') from public.customer_order_revisions r,
                  jsonb_each(public.customer_order_line_origins(
                    (select o from public.customer_orders o where o.id = current_setting('o.a')::uuid), r.lines)) x
            where r.order_id = current_setting('o.a')::uuid and r.status = 'confirmed')::text,
  (select jsonb_object_agg(x.key, x.value -> 'line_id') from jsonb_each(current_setting('t.origins')::jsonb) x)::text,
  'the confirmed revision is read with the origins it froze');
select unalike(pg_temp.as_user(1, format($s$select public.amend_customer_order_v1(%L, %L)::text$s$,
  pg_temp.u(101), current_setting('o.a'))), 'ERR%', 'the order is amended');
select is((select jsonb_object_agg(l ->> 'line_id', l -> 'origin') from jsonb_array_elements((pg_temp.draft(current_setting('o.a'))).lines) l
            where l ? 'origin')::text,
  current_setting('t.origins'), 'the amended draft keeps every origin');

-- ── L5: the quote of an order never changes ──
select is(pg_temp.try(format($s$update public.customer_orders set origin_quote_id = %L where id = %L$s$,
  current_setting('q.b'), current_setting('o.a'))), 'ERR DKQ05', 'the order cannot be moved to another quote');
select is(pg_temp.try(format($s$update public.customer_orders set origin_quote_id = null where id = %L$s$,
  current_setting('o.a'))), 'ERR DKQ05', 'nor lose its quote');
select is((select origin_quote_id::text from public.customer_orders where id = current_setting('o.a')::uuid),
  current_setting('q.a'), 'the order still names the quote it was made from');

select * from finish();
rollback;
