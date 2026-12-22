-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4173 (G6, leaf 3): the red and blue walkthrough, as v2.2 runs it. One mug in two colours is separate stock. One invoice
-- sells 2 red and 1 blue: each colour leaves once, at the issue, with a sale of its own linked to the invoice; the issue
-- replayed under its request id moves nothing more. Then red alone comes back (1 of 2): red's sale names its return, blue's
-- none; a second return of 2 red is refused (only 1 can still come back) and blue is never touched. After every step each
-- balance of the item (colour, place) is the signed sum of its movements. (Goods that leave before their invoice, on a
-- delivery of their own, are #4561: in v2.2 goods leave at the issue.) Rolled back.
begin;
select plan(10);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004433' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
-- the answer of a statement run as a user, or ERR, its code and its detail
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
create function pg_temp.loc(p_code text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = p_code
$f$;
create function pg_temp.place(p_kind text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = p_kind order by created_datetime limit 1
$f$;
create function pg_temp.on_hand(p_item int, p_code text default 'MAIN') returns numeric language sql stable as $f$
  select coalesce(sum(quantity), 0) from public.stock_balances where item_id = pg_temp.u(p_item) and location_id = pg_temp.loc(p_code)
$f$;
create function pg_temp.goods(p_item int, p_qty text, p_extra jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_object('description', 'Goods', 'quantity', p_qty, 'unit_price', '10', 'basis', 'net',
    'supply', 'goods', 'item_id', pg_temp.u(p_item), 'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
    || p_extra
$$;
create function pg_temp.save(p_lines jsonb, p_subject int default 203) returns uuid language plpgsql as $f$
begin
  return (pg_temp.run_as(1, format($$select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '', '', %L)::text$$,
    pg_temp.u(101), pg_temp.u(p_subject), pg_temp.today(), pg_temp.today() + 30, p_lines))::jsonb ->> 'draft_id')::uuid;
end $f$;
create function pg_temp.issue(p_draft uuid, p_req int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text', pg_temp.u(101), p_draft, pg_temp.u(p_req)))
$$;
create function pg_temp.preview(p_draft uuid) returns jsonb language sql as $$
  select pg_temp.run_as(1, format('select public.preview_standalone_invoice_v1(%L, %L, 1)::text', pg_temp.u(101), p_draft))::jsonb
$$;
create function pg_temp.mv(p_req int, p_lines jsonb, p_reason text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_lines, p_reason))
$$;
create function pg_temp.invoices() returns int language sql stable as $$
  select count(*)::int from public.invoices where workspace_id = pg_temp.u(101)
$$;
create function pg_temp.dim(p_req int, p_body text) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.save_item_dimension_v1(%L, null, null, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_body))
$f$;
create function pg_temp.variants(p_req int, p_body text) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.save_item_variants_v1(%L, %L, 1, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(401), pg_temp.u(p_req), p_body))
$f$;
create function pg_temp.red() returns uuid language sql stable as $f$ select current_setting('t.vr')::uuid $f$;
create function pg_temp.blue() returns uuid language sql stable as $f$ select current_setting('t.vb')::uuid $f$;
-- what a variant holds at a place (MAIN, or the customer's by its kind)
create function pg_temp.held(p_variant uuid, p_where text) returns text language sql stable as $f$
  select trim_scale(coalesce(sum(b.quantity), 0))::text from public.stock_balances b join public.stock_locations l on l.id = b.location_id
   where b.item_id = pg_temp.u(401) and b.variant_id = p_variant and (l.code = p_where or l.kind = p_where)
$f$;
-- the sale of a colour on invoice i
create function pg_temp.sale(p_invoice uuid, p_variant uuid) returns uuid language sql stable as $f$
  select id from public.stock_movements where invoice_id = p_invoice and reason = 'sale' and variant_id = p_variant
$f$;
-- a return of a sale (request p_req; its return and line ids p_req + 1000 and + 2000: u() keeps four digits)
create function pg_temp.back(p_req int, p_sale uuid, p_qty text) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.stock_return_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    pg_temp.u(p_req + 1000), 'customer', jsonb_build_array(jsonb_build_object('return_line_id', pg_temp.u(p_req + 2000),
      'source_movement_id', p_sale, 'quantity', p_qty, 'location', pg_temp.loc('MAIN')))))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'redblue' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Red and blue 4173', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "services": true, "stockManagement": true, "stockLots": true, "stockTags": true, "stockTakeOut": true, "stockReturns": true}',
        '{"admin": ["manageStock"]}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id = pg_temp.u(3);
update public.profiles set display_name = 'Jan Berger', company = 'Berger GmbH', street = 'Hauptstr. 1',
       postal_code = '10115', city = 'Berlin', country_code = 'DE', vat_id = 'DE123456789'
 where id = pg_temp.u(4);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'),
       (pg_temp.u(302), pg_temp.u(101), 'Reduced 5.5 %', 5.5, 'S', false, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode, vat_rate_id) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true, 'none', pg_temp.u(301));
-- ── one mug, red and blue ──
select is((pg_temp.dim(701, '{"name": "Colour", "values": [{"label": "Red"}, {"label": "Blue"}]}')::jsonb ->> 'revision'), '1',
  'fixture: the colours');
select set_config('t.colour', (select id::text from public.item_dimensions where workspace_id = pg_temp.u(101) and name = 'Colour'), false);
select is((pg_temp.variants(711, format('[{"values": {"%s": "%s"}, "price_cents": 1100}, {"values": {"%s": "%s"}}]',
            current_setting('t.colour'), (select id from public.item_dimension_values where label = 'Red' and dimension_id = current_setting('t.colour')::uuid),
            current_setting('t.colour'), (select id from public.item_dimension_values where label = 'Blue' and dimension_id = current_setting('t.colour')::uuid)))::jsonb
          ->> 'revision'), '2', 'fixture: the mug in red and in blue');
select set_config('t.vr', (select id::text from public.item_variants where item_id = pg_temp.u(401) and price_cents = 1100), false);
select set_config('t.vb', (select id::text from public.item_variants where item_id = pg_temp.u(401) and price_cents is null), false);
select ok(pg_temp.mv(901, jsonb_build_array(
  jsonb_build_object('item_id', pg_temp.u(401), 'variant_id', pg_temp.red(), 'quantity', '3', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(401), 'variant_id', pg_temp.blue(), 'quantity', '3', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'))),
  'receipt') like '{%', 'fixture: 3 red and 3 blue at MAIN');

-- every balance of the mug against the signed sum of its movements, per colour and place: the rows that disagree
create function pg_temp.disagree() returns int language sql stable as $f$
  with s as (
    select variant_id, loc, sum(q) as q from (
      select variant_id, to_location_id as loc, quantity as q from public.stock_movements where item_id = pg_temp.u(401)
      union all
      select variant_id, from_location_id, -quantity from public.stock_movements where item_id = pg_temp.u(401)) x
    group by variant_id, loc)
  select count(*)::int from s full join (select variant_id, location_id as loc, sum(quantity) as q from public.stock_balances
                                          where item_id = pg_temp.u(401) group by variant_id, location_id) b
    on b.variant_id is not distinct from s.variant_id and b.loc = s.loc
   where coalesce(s.q, 0) <> coalesce(b.q, 0)
$f$;
grant execute on function pg_temp.disagree() to authenticated;

-- ── one invoice, 2 red and 1 blue: each colour leaves once ──
select set_config('d.a', pg_temp.save(jsonb_build_array(pg_temp.goods(401, '2', jsonb_build_object('variant_id', pg_temp.red())),
                                                         pg_temp.goods(401, '1', jsonb_build_object('variant_id', pg_temp.blue()))))::text, false);
select set_config('i.a', pg_temp.issue(current_setting('d.a')::uuid, 702), false);
select set_config('i.id', current_setting('i.a')::jsonb ->> 'invoice_id', false);
select is((select string_agg(case when variant_id = pg_temp.red() then 'red' else 'blue' end || ' ' || trim_scale(quantity)::text, ', ' order by variant_id = pg_temp.red() desc)
             from public.stock_movements where invoice_id = current_setting('i.id')::uuid and reason = 'sale'),
  'red 2, blue 1', 'the invoice is issued: red and blue each leave with a sale of their own, linked to it');
select is(pg_temp.issue(current_setting('d.a')::uuid, 702)::jsonb ->> 'invoice_id'
          || ' ' || (select count(*) from public.stock_movements where invoice_id = current_setting('i.id')::uuid),
  current_setting('i.id') || ' 2', 'the issue replayed answers the same invoice and moves nothing more');
select is(pg_temp.held(pg_temp.red(), 'MAIN') || ' ' || pg_temp.held(pg_temp.blue(), 'MAIN') || ' ' || pg_temp.disagree(), '1 2 0',
  'MAIN holds 1 red and 2 blue, and every balance is the sum of its movements');

-- ── red alone comes back ──
select ok(pg_temp.back(731, pg_temp.sale(current_setting('i.id')::uuid, pg_temp.red()), '1') like '{%', 'one red mug comes back to MAIN');
select is((select string_agg(case when m.variant_id = pg_temp.red() then 'red' else 'blue' end || ':' || coalesce(sum_back, '0'), ' ' order by m.variant_id = pg_temp.red() desc)
             from public.stock_movements m
             left join lateral (select trim_scale(sum(r.quantity))::text as sum_back from public.stock_reversals r where r.source_movement_id = m.id) r on true
            where m.invoice_id = current_setting('i.id')::uuid and m.reason = 'sale'),
  'red:1 blue:0', 'red''s sale names the one that came back; blue''s names none');
select is(pg_temp.back(732, pg_temp.sale(current_setting('i.id')::uuid, pg_temp.red()), '2') like 'ERR DKG17%', true,
  'two more red are refused: only one red of the sale can still come back');
select is(pg_temp.held(pg_temp.red(), 'MAIN') || ' ' || pg_temp.held(pg_temp.blue(), 'MAIN') || ' | '
          || pg_temp.held(pg_temp.red(), 'customer') || ' ' || pg_temp.held(pg_temp.blue(), 'customer') || ' | ' || pg_temp.disagree(),
  '2 2 | 1 1 | 0', 'red reconciles: 2 at MAIN and 1 with the customer; blue is untouched; every balance is the sum of its movements');

select * from finish();
rollback;
