-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A business that charges no VAT has rates it never chose, the one of 20 % as its default, and uses none of them. Started from each
-- ready-made configuration it writes a quote, issues an invoice and takes a booking with a deposit. The till, the accessories of a
-- month and the work of a project follow the same rule. Charging VAT again finds every rate as it was. A charge recorded while
-- VAT was charged keeps it: the invoice is refused, and the refusal names the line and the rate. Rolled back.
begin;
select plan(37);

create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00016050' || lpad(n::text, 4, '0'))::uuid $$;
-- as person n: the statement's text, or the refusal's state and detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || ' ' || coalesce(nullif(d, ''), sqlerrm);
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(nullif(v, ''), 'ok');
end $f$;
-- a step of the fixture that was refused stops the file with its reason
create function pg_temp.must(p_answer text) returns text language plpgsql as $f$
begin
  if p_answer like 'ERR%' then raise exception 'the fixture was refused: %', p_answer; end if;
  return p_answer;
end $f$;
-- the four rates of the country, the one of 20 % as the default
create function pg_temp.rates(p_ws uuid) returns void language sql as $$
  insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
  values (p_ws, 'Normal', 20, 'S', true, true, '2000-01-01'), (p_ws, 'Intermediate', 10, 'S', false, true, '2000-01-01'),
         (p_ws, 'Reduced', 5.5, 'S', false, true, '2000-01-01'), (p_ws, 'Particular', 2.1, 'S', false, true, '2000-01-01') $$;
create function pg_temp.rate(p_ws uuid, p_percent numeric) returns uuid language sql as $$
  select id from public.vat_rates where workspace_id = p_ws and percent = p_percent $$;
create function pg_temp.says_vat(p_ws uuid, p_regime text) returns void language sql as $$
  update public.workspaces set vat_regime = p_regime, vat_regime_confirmed_at = now() where id = p_ws $$;
-- rate, category and tax of each group of an invoice
create function pg_temp.vat_of(p_totals jsonb) returns text language sql as $$
  select string_agg(trim_scale((t ->> 'percent')::numeric) || ' ' || (t ->> 'category') || ' ' || (t ->> 'vat_cents'), ', ' order by (t ->> 'percent')::numeric)
    from jsonb_array_elements(p_totals) t $$;
create function pg_temp.line(p_rate uuid default null) returns jsonb language sql as $$
  select jsonb_strip_nulls(jsonb_build_object('line_id', gen_random_uuid(), 'description', 'Work', 'quantity', '1', 'unit_price', '100',
    'basis', 'net', 'supply', 'general', 'base_quantity', '1', 'vat_rate_id', p_rate,
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'))) $$;
-- an invoice of the lines issued by person 1: what VAT it has, or the refusal
create function pg_temp.invoice(p_ws uuid, p_customer uuid, p_lines jsonb) returns text language plpgsql as $f$
declare v_draft jsonb; v text;
begin
  v_draft := pg_temp.must(pg_temp.run_as(1, format('select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, %L, %L, %L::jsonb)::text',
    p_ws, p_customer, public.workspace_today(p_ws), public.workspace_today(p_ws) + 30, '', '', p_lines)))::jsonb;
  v := pg_temp.run_as(1, format('select public.issue_standalone_invoice_v1(%L, %L, %L, %L)::text', p_ws, v_draft ->> 'draft_id', v_draft ->> 'revision', gen_random_uuid()));
  if v like 'ERR%' then return v; end if;
  return (select pg_temp.vat_of(i.vat_totals) from public.invoices i where i.id = (v::jsonb ->> 'invoice_id')::uuid);
end $f$;
-- a quote of the lines sent by person 1: the VAT it says, or the refusal
create function pg_temp.quote(p_ws uuid, p_customer uuid, p_lines jsonb) returns text language plpgsql as $f$
declare v_id text; v text;
begin
  v_id := pg_temp.must(pg_temp.run_as(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, %L, %L, %L, %L::jsonb)::text',
    p_ws, p_customer, '', '', '', p_lines)))::jsonb ->> 'quote_id';
  v := pg_temp.run_as(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', p_ws, v_id));
  if v like 'ERR%' then return v; end if;
  return (select pg_temp.vat_of(r.frozen #> '{totals,vat_totals}') from public.customer_quote_revisions r where r.quote_id = v_id::uuid);
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'without-vat-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 2) n;
update public.profiles set display_name = 'Person', street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR' where id in (pg_temp.u(1), pg_temp.u(2));

-- ── from each ready-made configuration ──
create temp table made (kind text primary key, id uuid, customer uuid, service uuid, teacher uuid);
-- the business [n] of the kind [k] with a customer, and a service that asks for a deposit
create function pg_temp.starts(k text, n int) returns void language plpgsql as $f$
declare v uuid; c uuid; s uuid; t uuid; j jsonb;
begin
    select jsonb_build_object('kind', b.code, 'more_kinds', '', 'profile_version', b.profile_version, 'profile_digest', b.profile_digest, 'flags', b.feature_profile, 'language', 'fr')
      into j from public.business_kinds b where b.code = k;
    v := (pg_temp.must(pg_temp.run_as(1, format('select public.create_business_v1(%L, %L, %L, %L, %L, %L, false, %L, %L::jsonb, %L::jsonb, null, %L::jsonb)::text',
      pg_temp.u(100 + n), 'Without VAT ' || n, 'FR', 'EUR', 'Europe/Paris', 'dev',
      (select x.id from public.workspace_templates x where x.key = case k when 'association' then 'association_fr' else 'ready_' || k end and x.visibility = 'builtin'),
      '{}', j, '{"regime": "exempt"}')))::jsonb ->> 'workspace_id')::uuid;
    perform pg_temp.rates(v);
    update public.workspaces set street = '1 rue du Test', city = 'Paris', postal_code = '75001', legal_id = '30326504500017',
      role_permissions = role_permissions || '{"member": ["makeReservations"]}',
      feature_flags = feature_flags || '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "services": true,
        "sessions": true, "sessionAppointments": true, "onlinePayments": true}' where id = v;
    delete from public.validation_policies where workspace_id = v;
    c := pg_temp.must(pg_temp.run_as(1, format('select public.billing_customer_create_v1(%L, %L::jsonb)::text', v,
      '{"first_name": "Une", "last_name": "Cliente", "street": "2 rue du Test", "city": "Paris", "postal_code": "75002", "country_code": "FR"}')))::uuid;
    insert into public.services (workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, session_deposit_percent)
    values (v, 'Massage of one hour', 6000, 60, 'appointment', 1, 'online', 25) returning id into s;
    insert into public.session_practitioners (workspace_id, display_name) values (v, 'Somebody') returning id into t;
    insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (v, t, s);
    insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends, available) select v, t, d, '09:00', '17:00', true from generate_series(1, 7) d;
    insert into public.members (workspace_id, user_id, status, joined_at) values (v, pg_temp.u(2), 'active', '2026-01-01');
    insert into made values (k, v, c, s, t);
end $f$;
select pg_temp.starts('studio', 1);
select pg_temp.starts('practice', 2);
select pg_temp.starts('salon', 3);
select pg_temp.starts('shop', 4);
select pg_temp.starts('service', 5);
select pg_temp.starts('freelancer', 6);
select pg_temp.starts('association', 7);
create function pg_temp.b(p_kind text) returns made language sql as $$ select m from made m where m.kind = p_kind $$;
grant all on made to authenticated;

select is(pg_temp.quote(id, customer, jsonb_build_array(pg_temp.line())), '0 E 0', kind || ': sends a quote without VAT') from made order by kind;
select is(pg_temp.invoice(id, customer, jsonb_build_array(pg_temp.line() || jsonb_build_object('service_id', service))), '0 E 0', kind || ': issues an invoice for a service') from made order by kind;
-- person 2 in a business
create function pg_temp.who(p_ws uuid) returns uuid language sql as $$ select id from public.members where workspace_id = p_ws and user_id = pg_temp.u(2) $$;
-- person 2 books an appointment: what VAT the invoice of the deposit has, or the refusal
create function pg_temp.books(m made) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(2, format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text',
    m.id, gen_random_uuid(), m.service, m.teacher, (public.workspace_today(m.id) + 3 + time '10:00') at time zone 'Europe/Paris', pg_temp.who(m.id)));
  if v like 'ERR%' then return v; end if;
  return (select d.amount_minor || ' ' || pg_temp.vat_of(i.vat_totals) from public.session_deposits d join public.invoices i on i.id = d.invoice_id where d.workspace_id = m.id);
end $f$;
select is(pg_temp.books(m), '1500 0 E 0', kind || ': takes a booking with a deposit') from made m order by kind;

-- ── there and back ──
create temp table before as select jsonb_agg(to_jsonb(r) order by r.id) as rates from public.vat_rates r where r.workspace_id = (pg_temp.b('freelancer')).id;
select is(public.workspace_default_vat_rate_id((pg_temp.b('freelancer')).id), null, 'a small business uses no default rate');
select is(public.draft_line_rate_id((pg_temp.b('freelancer')).id, jsonb_build_object('vat_rate_id', pg_temp.rate((pg_temp.b('freelancer')).id, 10))), null, 'nor a rate that a line names');
select is(pg_temp.invoice((m).id, (m).customer, jsonb_build_array(pg_temp.line(pg_temp.rate((m).id, 10)))), '0 E 0', 'a line that names a rate is without VAT too') from (select pg_temp.b('freelancer') m) x;
select pg_temp.says_vat((pg_temp.b('freelancer')).id, 'not_subject');
select is(public.workspace_default_vat_rate_id((pg_temp.b('freelancer')).id), null, 'nor does a business outside VAT');
update public.workspaces set vat_id = 'FR40303265045' where id = (pg_temp.b('freelancer')).id;
select pg_temp.says_vat((pg_temp.b('freelancer')).id, 'vat_registered');
select is(public.workspace_default_vat_rate_id((pg_temp.b('freelancer')).id), pg_temp.rate((pg_temp.b('freelancer')).id, 20), 'once it charges VAT the default is the one it had');
select is(pg_temp.invoice((m).id, (m).customer, jsonb_build_array(pg_temp.line(), pg_temp.line(pg_temp.rate((m).id, 10)))), '10 S 1000, 20 S 2000',
  'and the lines have the default and their own rate') from (select pg_temp.b('freelancer') m) x;

-- ── a charge recorded with VAT ──
-- person 1 enters a service for person 2, and it goes on the account as an accepted one does
create function pg_temp.charged(p_ws uuid, p_service uuid) returns void language plpgsql as $f$
declare e public.events; v text;
begin
  v := pg_temp.must(pg_temp.run_as(1, format('select public.record_service_charge(%L, %L, %L, 1)::text', p_ws, pg_temp.who(p_ws), p_service)));
  select * into e from public.events where id = v::uuid;
  perform public.event_ledger_entry(e);
end $f$;
do $$
declare m made := pg_temp.b('freelancer'); svc uuid;
begin
  insert into public.services (workspace_id, name, price_cents, vat_rate_id) values (m.id, 'Free first', 1000, pg_temp.rate(m.id, 5.5)) returning id into svc;
  perform pg_temp.charged(m.id, svc);
  perform pg_temp.says_vat(m.id, 'exempt');
  perform pg_temp.charged(m.id, svc);
end $$;
select is((select string_agg(trim_scale(coalesce(l.vat_percent, 0))::text, ',' order by l.vat_percent desc nulls last) from public.ledger_entries l
   where l.workspace_id = (pg_temp.b('freelancer')).id and l.kind = 'charge' and l.description like 'Free first%'),
  '5.5,0', 'what was charged with VAT keeps it, what is charged now has none');
create temp table refused as select pg_temp.run_as(1, format('select public.create_invoice(%L, %L, %L)::text', (m).id,
   (select x.id from public.members x where x.workspace_id = (m).id and x.user_id = pg_temp.u(2)), to_char(public.workspace_today((m).id), 'YYYY-MM'))) as said from (select pg_temp.b('freelancer') m) x;
select matches((select said from refused), '^ERR DKI01 .*vat_charged_not_registered', 'the invoice with it is refused, with the key an older app knows');
select matches((select said from refused), 'line_[12]_vat_charged:5[.]5(,|$)', 'and the refusal names the line and the rate');
select is((select count(*)::int from regexp_matches((select said from refused), '_vat_charged:', 'g')), 1, 'and no line without VAT');
select is(public.invoice_lines_charged_vat(array['buyer_name'], '[{"vat_percent": 20}]'), '{}'::text[], 'a line is named only where its VAT is the cause');
select is(public.invoice_lines_charged_vat(array['vat_charged_not_registered'], '[{"vat_percent": 0}, {"vat_percent": 20.00}, {}, {"vat_percent": 5.5}]'),
  array['line_2_vat_charged:20', 'line_4_vat_charged:5.5'], 'each line with VAT is named, by its place');

-- ── the till, the accessories, the work of a project ──
select is((public.counter_line_compute((pg_temp.b('salon')).id, pg_temp.line(pg_temp.rate((pg_temp.b('salon')).id, 20)), 1, 'EUR', public.workspace_today((pg_temp.b('salon')).id)) #>> '{line,vat_percent}')::numeric,
  0::numeric, 'a receipt of the till is without VAT');
create temp table seated as select gen_random_uuid() as level, gen_random_uuid() as office, gen_random_uuid() as desk, gen_random_uuid() as seat, gen_random_uuid() as thing;
do $$
declare w uuid := (pg_temp.b('service')).id; x seated; who uuid; d date := date_trunc('month', public.workspace_today(w)::timestamp)::date;
begin
  select * into x from seated;
  select m.id into who from public.members m where m.workspace_id = w and m.user_id = pg_temp.u(2);
  update public.workspaces set feature_flags = feature_flags || '{"accessorySupplements": true}' where id = w;
  -- turning it on dates it today; the booking below is of the first of the month
  update public.workspaces set accessory_supplements_since = '2000-01-01' where id = w;
  -- written past the guards of the editor and of a booking, which are not what this file reads
  set local session_replication_role = replica;
  insert into public.levels (id, workspace_id, company_id, name) values (x.level, w, w, 'L');
  insert into public.offices (id, workspace_id, company_id, level_id, name, x, y, w, h) values (x.office, w, w, x.level, 'O', 0, 0, 10, 10);
  insert into public.desks (id, workspace_id, company_id, office_id, x, y, w, h) values (x.desk, w, w, x.office, 1, 1, 4, 2);
  insert into public.seats (id, workspace_id, company_id, desk_id, x, y) values (x.seat, w, w, x.desk, 1, 1);
  insert into public.accessories (id, workspace_id, company_id, name, supplement_cents, vat_rate_id) values (x.thing, w, w, 'Monitor', 300, pg_temp.rate(w, 20));
  insert into public.seat_accessories (workspace_id, company_id, seat_id, accessory_id) values (w, w, x.seat, x.thing);
  insert into public.reservations (workspace_id, company_id, member_id, seat_id, starts_at, ends_at, status)
  values (w, w, who, x.seat, (d + time '09:00') at time zone 'Europe/Paris', (d + time '11:00') at time zone 'Europe/Paris', 'reserved');
  set local session_replication_role = origin;
end $$;
-- the rates of the accessories of this month
create function pg_temp.accessories() returns text language plpgsql as $f$
declare v uuid := (pg_temp.b('service')).id; found_ text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  select string_agg((l ->> 'vat_percent')::numeric::int || ' ' || (l ->> 'amount_cents'), ',') into found_
    from jsonb_array_elements(public.invoice_lines_for(pg_temp.who(v), to_char(public.workspace_today(v), 'YYYY-MM'))) l where l ->> 'kind' = 'accessories';
  perform set_config('request.jwt.claims', '', true);
  return found_;
end $f$;
select is(pg_temp.accessories(), '0 300', 'an accessory with a rate of its own is without VAT');
select pg_temp.says_vat((pg_temp.b('service')).id, 'vat_registered');
select is(pg_temp.accessories(), '20 300', 'and has it again once VAT is charged');
select is(public.project_bill_line('House', jsonb_populate_record(null::public.project_entries, jsonb_build_object('workspace_id', (m).id, 'kind', 'Time', 'label', 'Plaster',
   'minutes', 60, 'cost_net', 50, 'day', public.workspace_today((m).id)))) - 'description' - 'quantity' - 'unit',
  '{"net_cents": 5000, "tax_cents": 1000, "gross_cents": 6000, "tax_rate_percent": 20}'::jsonb,
  'the bill of a supplier still counts the VAT the supplier charges') from (select pg_temp.b('salon') m) x;

select * from finish();
rollback;
