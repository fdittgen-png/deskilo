-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The currency of an order written before the currency was stated (1243): a revision whose header has no `currency`
-- reads the currency its frozen totals name, else the business's, and no such row is rewritten. An amendment of such an
-- order carries that currency into its draft's header; the list answers the currency of every revision; an order made
-- from a quote is in the business's currency, as the quote is. Rolled back.
begin;
select plan(9);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00050784' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of business ws: workspace_today is not the caller's to execute, so the fixture reads it as its owner
create function pg_temp.today_of(ws int) returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(ws))
$$;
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
create function pg_temp.code(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then split_part(p_answer, ' ', 2) else 'ok' end
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'ordercurrencyread' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Order currency readers 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "billingCustomers": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id = pg_temp.u(3);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
delete from public.validation_policies where workspace_id = pg_temp.u(101);

create function pg_temp.lines() returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('description', 'Linen apron', 'quantity', '2', 'unit_price', '20',
    'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))
$$;
-- the order as its reader answers it to the issuer
create function pg_temp.read(p_o uuid) returns jsonb language sql as $$
  select pg_temp.run_as(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), p_o))::jsonb
$$;
-- an accepted quote of the business, by its owner; returns its id
create function pg_temp.quote() returns text language plpgsql as $f$
declare v_customer text; v_q text;
begin
  v_customer := pg_temp.run_as(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101)));
  v_q := pg_temp.run_as(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, 'BUYER-1', 'PO-77', 'Back door', %L::jsonb)::text$s$,
    pg_temp.u(101), v_customer, pg_temp.lines()))::jsonb ->> 'quote_id';
  perform pg_temp.run_as(1, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(101), v_q));
  perform pg_temp.run_as(1, format(
    $s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today_of(101), 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q));
  return v_q;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- two orders confirmed before the currency was stated, written as they were: a header without `currency`. The first
-- froze totals naming CHF (the business's currency of that day); the second froze totals naming none.
insert into public.customer_orders (id, workspace_id, subject_member_id, status, reference)
values (pg_temp.u(401), pg_temp.u(101), pg_temp.u(203), 'confirmed', 'ORD-OLD-1'),
       (pg_temp.u(402), pg_temp.u(101), pg_temp.u(203), 'confirmed', 'ORD-OLD-2');
insert into public.customer_order_revisions (order_id, workspace_id, revision, status, ordered_on, lines, header, frozen,
                                             content_digest, confirmed_at)
values (pg_temp.u(401), pg_temp.u(101), 1, 'confirmed', '2026-01-05', pg_temp.lines(), '{}',
        jsonb_build_object('lines_input', pg_temp.lines(), 'lines', '[]'::jsonb, 'header', '{}'::jsonb,
                           'totals', '{"total_cents": 4800, "currency": "CHF"}'::jsonb), 'old-1', now()),
       (pg_temp.u(402), pg_temp.u(101), 1, 'confirmed', '2026-01-05', pg_temp.lines(), '{}',
        jsonb_build_object('lines_input', pg_temp.lines(), 'lines', '[]'::jsonb, 'header', '{}'::jsonb,
                           'totals', '{"total_cents": 4800}'::jsonb), 'old-2', now());

-- ── U4: a revision written before reads the currency of its totals, else the business's ──
select is(pg_temp.read(pg_temp.u(401)) #>> '{revisions,0,currency}', 'CHF',
  'a confirmed revision without a currency key reads the currency its frozen totals name');
select is(pg_temp.read(pg_temp.u(402)) #>> '{revisions,0,currency}', 'EUR',
  'one whose totals name none reads the business''s currency');
select is((select count(*)::int from public.customer_order_revisions
            where order_id in (pg_temp.u(401), pg_temp.u(402)) and header ? 'currency'), 0,
  'reading rewrites none of them');
select is(pg_temp.code(pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text',
  pg_temp.u(101), pg_temp.u(401)))), 'ok', 'fixture: the order frozen in CHF is amended');
select is((select header ->> 'currency' from public.customer_order_revisions where order_id = pg_temp.u(401) and revision = 2),
  'CHF', 'its amended draft states the currency the order was confirmed in');
select is(pg_temp.read(pg_temp.u(401)) #>> '{revisions,1,currency}', 'CHF', 'and its JSON says so');

-- ── the list says the currency of every revision ──
select is((select string_agg(o ->> 'reference' || ':' || (o #>> '{revisions,0,currency}'), ',' order by o ->> 'reference')
             from jsonb_array_elements(pg_temp.run_as(1, format('select public.customer_orders_v1(%L)::text',
                    pg_temp.u(101)))::jsonb) o),
  'ORD-OLD-1:CHF,ORD-OLD-2:EUR', 'each row of the list says its own currency');

-- ── an order made from a quote is in the business's currency ──
select set_config('o.q', pg_temp.run_as(1, format('select public.create_order_from_quote_v1(%L, %L)::text',
  pg_temp.u(101), pg_temp.quote()))::jsonb ->> 'order_id', false);
select is((select header ->> 'currency' from public.customer_order_revisions
            where order_id = current_setting('o.q')::uuid and revision = 1), 'EUR',
  'the order of an accepted quote states the business''s currency');
select is(pg_temp.read(current_setting('o.q')::uuid) #>> '{revisions,0,currency}', 'EUR', 'and its JSON says EUR');

select * from finish();
rollback;
