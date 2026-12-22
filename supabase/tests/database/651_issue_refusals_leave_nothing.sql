-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4162 (leaf 1): a customer invoice whose treatment this server does not support is refused at the ISSUE, before
-- anything is written. Not only the preview (473, 557): the authenticated issue itself answers with its DKI01 detail,
-- and the business is left exactly as it was: no invoice, no number taken, no receipt of the command, no stock
-- movement, no row of any table of the business. The refusals are the issuer's own, in this order
-- (standalone_invoice_issue_core): a sales-tax seller (issuing_gate_of), a line of a supply kind the line rule does not
-- read (standalone_invoice_line_v1, 0996), goods to a buyer abroad (standalone_invoice_goods_input, 0942), all before
-- next_document_number; and a shortage, which the stock path finds after the number, rolls the number back with the
-- rest. A supported line first proves the snapshot moves when something is written. Rolled back.
begin;
select plan(17);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004162' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today(p_ws int default 101) returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(p_ws))
$$;
-- the answer of a statement run as a user, or ERR, its SQLSTATE and its detail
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
-- every row the business owns, table by table: what a refused issue must leave unchanged
create function pg_temp.state(p_ws int) returns text language plpgsql stable as $f$
declare r record; n bigint; v text := '';
begin
  for r in select c.table_name from information_schema.columns c
             join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name
            where c.table_schema = 'public' and c.column_name = 'workspace_id' and t.table_type = 'BASE TABLE'
            order by c.table_name loop
    execute format('select count(*) from public.%I where workspace_id = $1', r.table_name) into n using pg_temp.u(p_ws);
    if n > 0 then v := v || r.table_name || '=' || n || ' '; end if;
  end loop;
  return v;
end $f$;
create function pg_temp.line(p_supply text default 'general') returns jsonb language sql as $$
  select jsonb_build_object('description', 'Consulting', 'quantity', '1.5', 'unit_price', '80', 'basis', 'net',
    'supply', p_supply, 'base_quantity', '1', 'unit', jsonb_build_object('code', 'hour', 'label', 'h', 'un_ece_code', 'HUR'))
$$;
create function pg_temp.goods(p_qty text) returns jsonb language sql as $$
  select jsonb_build_object('description', 'Mugs', 'quantity', p_qty, 'unit_price', '10', 'basis', 'net',
    'supply', 'goods', 'item_id', pg_temp.u(401), 'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
$$;
create function pg_temp.save(p_ws int, p_actor int, p_lines jsonb, p_subject int) returns uuid language plpgsql as $f$
begin
  return (pg_temp.run_as(p_actor, format($$select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '', '', %L)::text$$,
    pg_temp.u(p_ws), pg_temp.u(p_subject), pg_temp.today(p_ws), pg_temp.today(p_ws) + 30, p_lines))::jsonb ->> 'draft_id')::uuid;
end $f$;
create function pg_temp.issue(p_ws int, p_actor int, p_draft uuid, p_req int) returns text language sql as $$
  select pg_temp.run_as(p_actor, format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text',
    pg_temp.u(p_ws), p_draft, pg_temp.u(p_req)))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the fixture: a French business with goods in stock, a French and a German customer; an American business ──
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'issue-refusal-' || n || '@example.invalid', '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Refusals 4162', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "services": true, "stockManagement": true}',
        '{"admin": ["manageStock"]}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               street, city, postal_code, address)
values (pg_temp.u(102), 'Sales tax 4162', 'US', 'USD', 'America/New_York', pg_temp.u(5),
        '{"invoicing": true, "standaloneInvoicing": true, "salesTax": true}',
        '1 Main St', 'Albany', '12207', '1 Main St, Albany, NY 12207');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(102);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
       (pg_temp.u(205), pg_temp.u(102), pg_temp.u(5), true, true, 'active', '2026-01-01'),
       (pg_temp.u(206), pg_temp.u(102), pg_temp.u(3), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id = pg_temp.u(3);
update public.profiles set display_name = 'Jan Berger', company = 'Berger GmbH', street = 'Hauptstr. 1',
       postal_code = '10115', city = 'Berlin', country_code = 'DE', vat_id = 'DE123456789'
 where id = pg_temp.u(4);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01')
on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode, vat_rate_id)
values (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true, 'none', pg_temp.u(301));
select ok(pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(901),
  jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '5',
    'from', (select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = 'supplier' order by created_datetime limit 1),
    'to', (select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN'))), 'receipt')) like '{%',
  'fixture: 5 mugs are received');

-- ── the measure moves: a supported line issues and the business changes ──
select set_config('d.ok', pg_temp.save(101, 1, jsonb_build_array(pg_temp.line()), 203)::text, false);
select set_config('s.ok', pg_temp.state(101), false);
select ok(pg_temp.issue(101, 1, current_setting('d.ok')::uuid, 701) like '{%', 'a supported line issues');
select isnt(pg_temp.state(101), current_setting('s.ok'),
  'and the snapshot of the business moves: an issue that writes is seen');

-- ── a line of a supply kind the line rule does not read ──
select set_config('d.a', pg_temp.save(101, 1, jsonb_build_array(pg_temp.line('digital')), 203)::text, false);
select set_config('s.a', pg_temp.state(101), false);
select is(pg_temp.issue(101, 1, current_setting('d.a')::uuid, 702), 'ERR DKI01 line_1_supply',
  'a supply kind the line rule does not read is refused at the issue, DKI01');
select is(pg_temp.state(101), current_setting('s.a'),
  'and leaves the business as it was: no invoice, no number, no receipt, no row');

-- ── goods to a buyer abroad ──
select set_config('d.b', pg_temp.save(101, 1, jsonb_build_array(pg_temp.goods('1')), 204)::text, false);
select set_config('s.b', pg_temp.state(101), false);
select is(pg_temp.issue(101, 1, current_setting('d.b')::uuid, 703), 'ERR DKI01 line_1_goods_cross_border',
  'goods to a buyer in another country are refused at the issue, DKI01');
select is(pg_temp.state(101), current_setting('s.b'),
  'and leave the business as it was: no invoice, no number, no stock movement');

-- ── a shortage: the stock path refuses after the number, and the number goes back with the rest ──
select set_config('d.c', pg_temp.save(101, 1, jsonb_build_array(pg_temp.goods('9')), 203)::text, false);
select set_config('s.c', pg_temp.state(101), false);
select set_config('n.c', coalesce((select next_value::text from public.number_sequences
                                    where workspace_id = pg_temp.u(101) and journal = 'invoice'), '-'), false);
select is(pg_temp.issue(101, 1, current_setting('d.c')::uuid, 704), 'ERR DKI01 line_1_stock_not_enough',
  'nine mugs of five are refused at the issue, DKI01');
select is(coalesce((select next_value::text from public.number_sequences
                     where workspace_id = pg_temp.u(101) and journal = 'invoice'), '-'), current_setting('n.c'),
  'the number the issue took is given back');
select is(pg_temp.state(101), current_setting('s.c'),
  'and the business is as it was: no invoice, no movement, no receipt');
select is((select count(*)::int from public.stock_movements where workspace_id = pg_temp.u(101) and invoice_id is not null), 0,
  'no sale movement names an invoice');

-- ── a seller that adds sales tax to net amounts ──
select is(public.issuing_gate_of('US') ->> 'tax_system', 'sales_tax', 'fixture: the United States are a sales-tax system');
select set_config('d.d', pg_temp.save(102, 5, jsonb_build_array(pg_temp.line()), 206)::text, false);
select ok(current_setting('d.d') <> '', 'fixture: the American business saves a draft');
select set_config('s.d', pg_temp.state(102), false);
select ok(pg_temp.issue(102, 5, current_setting('d.d')::uuid, 705) like 'ERR DKI01 %sales_tax_unsupported%',
  'a sales-tax seller is refused at the issue, DKI01 sales_tax_unsupported');
select is(pg_temp.state(102), current_setting('s.d'),
  'and its business is as it was: no invoice, no number, no receipt');

-- ── nothing of the refusals is left anywhere ──
select is((select count(*)::int from public.financial_command_receipts
            where request_id in (pg_temp.u(702), pg_temp.u(703), pg_temp.u(704), pg_temp.u(705))), 0,
  'no refused request is recorded as a command, so a retry is a fresh attempt');
select is((select count(*)::int from public.invoices where workspace_id in (pg_temp.u(101), pg_temp.u(102))), 1,
  'the one supported line is the only invoice of the two businesses');

select * from finish();
rollback;
