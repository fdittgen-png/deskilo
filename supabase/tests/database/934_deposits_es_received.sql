-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Deposit invoices in Spain (1478): money received on an order gets its deposit invoice, in the month of the money; an invoice that
-- asks for a deposit before the money stays refused, with what the app does instead. Nothing here adds a row to the reference: the
-- walks run with the real one. The fixture is that of 933. Rolled back.
begin;
select plan(17);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00570020' || lpad(n::text, 4, '0'))::uuid;
$$;
-- runs p_sql as user n; a refusal reads as ERR, its code and its detail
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
-- a step of the fixture: refused, it stops the file
create function pg_temp.must(n int, p_sql text) returns text language plpgsql as $f$
declare v text := pg_temp.run_as(n, p_sql);
begin
  if v like 'ERR %' then raise exception 'fixture step refused (%): %', v, p_sql; end if;
  return v;
end $f$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'depcountry' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner and issuer; 2 an admin who only reads the finances; 3 a coworker; 4 the owner of another business
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
select pg_temp.u(w.id), w.name, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(w.owner), 'prod',
       '{"invoicing": true, "bankImport": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true, "invoiceCreditNotes": true, "accountingBook": true, "vatManagement": true, "vatDeclarations": true, "customerQuotes": true}'::jsonb,
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', '{"admin": ["viewFinances"], "member": ["makeReservations"]}'::jsonb
  from (values (101, 'Deposits by country', 1), (102, 'Another business', 4)) w(id, name, owner);
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where vat_regime_confirmed_at is null;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'),
       (pg_temp.u(302), pg_temp.u(101), 'Réduit 10 %', 10, 'S', false, true, '2000-01-01');
-- no approval policy: a payment assigned to an invoice stands at once
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- a new customer of the business; answers its subject
create function pg_temp.customer(p_company text) returns text language sql as $$
  select pg_temp.must(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101),
    jsonb_build_object('company', p_company, 'street', '1 rue du Port', 'postal_code', '34120', 'city', 'Pezenas',
      'country_code', 'FR') || case when p_company = 'Atelier Lumi' then '{"vat_id": "FR12345678901"}'::jsonb else '{}'::jsonb end))
$$;
-- the statement that records p_cents of order p_o under request p_r, in business p_w
create function pg_temp.pay_sql(p_o text, p_cents int, p_r int, p_w int default 101) returns text language sql as $$
  select format('select public.record_order_payment_v1(%L, %L, %s, ''bank_transfer'', nullif(current_setting(''lo.paid_on'', true), '''')::date, ''Deposit'', %L)::text',
    pg_temp.u(p_w), p_o, p_cents, pg_temp.u(p_r))
$$;
create function pg_temp.pay(p_o text, p_cents int, p_r int) returns text language sql as $$
  select pg_temp.run_as(1, pg_temp.pay_sql(p_o, p_cents, p_r))
$$;
-- the statement that accepts payment p_event
create function pg_temp.accept_sql(p_event text) returns text language sql as $$
  select format('select public.respond_to_event(%L, true)::text', p_event)
$$;
-- Payment p_event confirmed by the second validator, user 2; answers its credit on the customer's account. The customer has
-- no login, so nobody waits for its own yes.
create function pg_temp.confirmed(p_event text) returns uuid language plpgsql as $f$
declare v_id uuid;
begin
  -- called without the two helpers above: the confirmation makes the deposit invoice inside a trigger, and the engine that
  -- runs this file on a developer's machine has a small stack
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(2), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  perform public.respond_to_event(p_event::uuid, true);
  execute 'reset role';
  select id into strict v_id from public.ledger_entries
   where event_id = p_event::uuid and kind = 'credit' and category = 'payment';
  return v_id;
end $f$;
-- the payment of order p_o as user 1 reads it, and its advance alone
create function pg_temp.payment(p_o text) returns jsonb language sql as $$
  select pg_temp.must(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), p_o))::jsonb -> 'payment'
$$;
create function pg_temp.advance(p_o text) returns text language sql as $$ select pg_temp.payment(p_o) ->> 'advance_minor' $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- a confirmed order over the lines [p_lines]; answers its id
create function pg_temp.new_order(p_lines jsonb, p_type text default 'sales') returns text language plpgsql as $f$
declare v_o text;
begin
  v_o := pg_temp.must(1, format('select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, ''PO-12'', '''', %L::jsonb, %L::jsonb)::text',
    pg_temp.u(101), current_setting('lo.customer'), p_lines, jsonb_build_object('order_type', p_type)))::jsonb ->> 'order_id';
  perform pg_temp.must(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o));
  return v_o;
end $f$;
-- a line of [p_gross] with its VAT, at the rate [p_rate], goods or a service
create function pg_temp.line(p_gross text, p_rate int default 301, p_supply text default 'general') returns jsonb language sql as $$
  select jsonb_build_object('description', 'Line ' || p_gross, 'quantity', '1', 'unit_price', p_gross, 'basis', 'gross',
    'supply', p_supply, 'base_quantity', '1', 'vat_rate_id', pg_temp.u(p_rate),
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
$$;
-- a payment of order [p_o] recorded and accepted; answers its credit
create function pg_temp.paid(p_o text, p_cents int, p_r int) returns uuid language sql as $$
  select pg_temp.confirmed(pg_temp.must(1, pg_temp.pay_sql(p_o, p_cents, p_r)))
$$;
-- the final invoice of order [p_o]; answers its id, or the refusal
create function pg_temp.final_invoice(p_o text, p_r int) returns text language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.must(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_o, pg_temp.today(), pg_temp.today() + 30))::jsonb;
  if jsonb_array_length(v #> '{preview,missing}') > 0 then return 'missing ' || (v #>> '{preview,missing}'); end if;
  v := pg_temp.must(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L, %L)::text', pg_temp.u(101), p_o,
         v ->> 'draft_revision', pg_temp.u(p_r), v ->> 'review_digest'))::jsonb;
  return v ->> 'invoice_id';
end $f$;
-- why a payment on order [p_o] makes no deposit invoice, as its page reads it before the payment is recorded
create function pg_temp.told(p_o text) returns text language sql as $$
  select coalesce(pg_temp.payment(p_o) ->> 'deposits_none_reason', 'none') || ' ' || (pg_temp.payment(p_o) ->> 'deposits_apply')
$$;
-- the payments of this month without a document, as they stand beside the VAT return: amount and reason
create function pg_temp.listed() returns text language sql as $$
  select pg_temp.run_as(1, format('select coalesce(string_agg(amount_cents || '' '' || reason, '', '' order by day, amount_cents), ''nothing'')
    from public.order_payments_left_out_v1(%L, %L, %L)', pg_temp.u(101), pg_temp.today() - 30, pg_temp.today()))
$$;

-- the business moves to [p_country], with a customer of that country; what follows is made there
create function pg_temp.move_to(p_country text, p_vat_id text) returns void language plpgsql as $f$
begin
  alter table public.workspaces disable trigger user;
  update public.workspaces set country_code = p_country, vat_id = p_vat_id where id = pg_temp.u(101);
  alter table public.workspaces enable trigger user;
  perform set_config('lo.customer', pg_temp.must(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101),
    jsonb_build_object('company', 'Kunde ' || p_country, 'street', 'Weg 1', 'postal_code', '1010', 'city', 'Ort', 'country_code', p_country)
      || case when p_country = 'ES' then '{"vat_id": "ESA58818501"}'::jsonb else '{}'::jsonb end)), true);
end $f$;
-- a quote over [p_lines] the customer accepted; answers its id
create function pg_temp.accepted_quote(p_lines jsonb) returns text language plpgsql as $f$
declare v_q text;
begin
  v_q := pg_temp.must(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, ''B'', ''PO'', '''', %L::jsonb)::text', pg_temp.u(101),
    current_setting('lo.customer'), p_lines))::jsonb ->> 'quote_id';
  perform pg_temp.must(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_q));
  perform pg_temp.must(1, format('select public.record_customer_quote_decision_v1(%L, %L, 1, ''accepted'', %L, ''email'', ''mail'')::text', pg_temp.u(101), v_q, pg_temp.today()));
  return v_q;
end $f$;
-- what a deposit is answered in [p_country] on a quote, on an order and for an appointment
create function pg_temp.answered_in(p_country text, p_vat_id text) returns text language plpgsql as $f$
declare v_said text;
begin
  begin
    perform pg_temp.move_to(p_country, p_vat_id);
    v_said := left(pg_temp.run_as(1, format('select public.prepare_quote_deposit_v1(%L, %L, 25, null, %L)::text', pg_temp.u(101),
        pg_temp.accepted_quote(jsonb_build_array(pg_temp.line('1200'))), pg_temp.today() + 10)), 9)
      || ', ' || left(pg_temp.run_as(1, format('select public.prepare_order_deposit_v1(%L, %L, 25, null, %L)::text', pg_temp.u(101),
        pg_temp.new_order(jsonb_build_array(pg_temp.line('1200'))), pg_temp.today() + 10)), 9)
      || ', ' || public.deposit_invoice_supported(pg_temp.u(101))::text;
    raise exception 'back' using errcode = 'P0777', detail = v_said;
  exception when sqlstate 'P0777' then get stacked diagnostics v_said = pg_exception_detail; end;
  return v_said;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;


-- the return of the business as a list: the day counted from today, the rate and the amount with VAT, of the invoices [p_ids]
create function pg_temp.stated(p_ids text[]) returns text language sql as $$
  select coalesce(string_agg((p.tax_point - pg_temp.today()) || ': ' || p.percent || '% ' || p.gross_cents || '/' || (p.gross_cents - p.net_cents), ', '
           order by p.tax_point, p.percent desc, p.gross_cents desc), 'nothing')
    from public.vat_return_parts(pg_temp.u(101), '2000-01-01', '2100-01-01') p where p.invoice_id::text = any (p_ids)
$$;
-- a deposit of [p_percent] per cent asked on a quote or on an order; answers its invoice
create function pg_temp.asked(p_kind text, p_id text, p_percent int, p_r int) returns text language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.must(1, format('select public.prepare_%s_deposit_v1(%L, %L, %s, null, %L)::text', p_kind, pg_temp.u(101), p_id, p_percent, pg_temp.today() + 10))::jsonb;
  return pg_temp.must(1, format('select public.issue_%s_deposit_v1(%L, %L, %s, %L%s)::text', p_kind, pg_temp.u(101), p_id, v ->> 'draft_revision', pg_temp.u(p_r),
    case when p_kind = 'order' then ', null' else '' end))::jsonb ->> 'invoice_id';
end $f$;
-- [p_cents] of invoice [p_i] came in [p_ago] days before today
create function pg_temp.money(p_i text, p_cents int, p_ago int, p_r int) returns void language sql as $$
  select pg_temp.must(1, format('select public.take_invoice_payment_v1(%L, %L, %s, ''bank_transfer'', %L, '''', %L)::text', pg_temp.u(101), p_i, p_cents,
    pg_temp.today() - p_ago, pg_temp.u(p_r)))
$$;
-- the accounts of the business, so that its documents can be posted
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default)
select pg_temp.u(21), pg_temp.u(101), 'Main', '30326504500014', 'FR', true
 where not exists (select 1 from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default);
do $map$
declare r record;
begin
  for r in select * from (values ('customers', '411', 'asset'), ('bank', '512', 'asset'), ('revenue', '706', 'income'), ('revenue_goods', '707', 'income'),
                                 ('vat_output', '44571', 'liability'), ('vat_pending', '44574', 'liability')) x(role, code, kind) loop
    perform pg_temp.must(1, format('select public.save_book_mapping(%1$L, %2$L, %3$L, (public.save_book_account(%1$L, %2$L, null, %4$L, %4$L, %5$L, true, ''manual'', 0) ->> ''id'')::uuid, ''2020-01-01'', 0)::text',
      pg_temp.u(101), s.id, r.role, r.code, r.kind)) from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default;
  end loop;
end $map$;
-- the VAT the entries of the business put on its account of output VAT: the day counted from today and the amount
create function pg_temp.booked() returns text language sql as $$
  select coalesce(string_agg(d.day || ': ' || d.vat, ', ' order by d.day), 'nothing') from (
    select (p ->> 'date')::date - pg_temp.today() as day, sum((l ->> 'credit_cents')::bigint - (l ->> 'debit_cents')::bigint) as vat
      from jsonb_array_elements(pg_temp.must(1, format('select public.compute_postings(%L, %L, %L, %L)::text', pg_temp.u(101),
             (select s.id from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default), pg_temp.today() - 120, pg_temp.today() + 1))::jsonb -> 'postings') p,
           jsonb_array_elements(p -> 'lines') l
     where l ->> 'role' = 'vat_output' group by 1 having sum((l ->> 'credit_cents')::bigint - (l ->> 'debit_cents')::bigint) <> 0) d
$$;
-- the VAT of the return over all documents of the business, day by day, as [booked] writes it
create function pg_temp.returned() returns text language sql as $$
  select coalesce(string_agg(d.day || ': ' || d.vat, ', ' order by d.day), 'nothing') from (
    select p.tax_point - pg_temp.today() as day, sum(p.gross_cents - p.net_cents) as vat
      from public.vat_return_parts(pg_temp.u(101), '2000-01-01', '2100-01-01') p group by 1 having sum(p.gross_cents - p.net_cents) <> 0) d
$$;
-- [booked], or both where the books and the return differ
create function pg_temp.both() returns text language sql as $$
  select case when pg_temp.booked() = pg_temp.returned() then pg_temp.booked() else 'books ' || pg_temp.booked() || ' but return ' || pg_temp.returned() end
$$;
-- the whole of invoice [p_i] given back with a credit note; answers it
create function pg_temp.credited(p_i text, p_r int) returns text language sql as $$
  select pg_temp.must(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), i.id, pg_temp.u(p_r),
    (select jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'quantity', l #>> '{commercial,quantity}')) from jsonb_array_elements(i.lines) l)))::jsonb ->> 'invoice_id'
    from public.invoices i where i.id::text = p_i
$$;
-- the reduced rate of 10 % becomes [p_percent] today
create function pg_temp.rate_becomes(p_percent int) returns void language plpgsql as $f$
begin
  update public.vat_rates set valid_to = pg_temp.today() where id = pg_temp.u(302);
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from, supersedes_id)
  values (pg_temp.u(309), pg_temp.u(101), 'New', p_percent, 'S', false, true, pg_temp.today(), pg_temp.u(302));
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- the days the deposit invoices of the business say their money came in on, in the order of their numbers
create function pg_temp.said_days() returns text language sql as $$
  select string_agg(coalesce(((l #>> '{commercial,deposit,received_on}')::date - pg_temp.today())::text, 'no day'), ', ' order by i.number collate "C")
    from public.invoices i cross join lateral jsonb_array_elements(i.lines) l
   where i.workspace_id = pg_temp.u(101) and l #>> '{commercial,deposit,role}' = 'asked'
$$;
-- the address of the business there or missing
create function pg_temp.address(p_there boolean) returns void language sql as $$
  update public.workspaces set address = case when p_there then 'Weg 1, 1010 Ort' else '' end, street = case when p_there then 'Weg 1' else '' end,
         city = case when p_there then 'Ort' else '' end, postal_code = case when p_there then '1010' else '' end where id = pg_temp.u(101)
$$;
-- what is recorded next came in [p_ago] days before today
create function pg_temp.paid_ago(p_ago int) returns void language sql as $$ select set_config('lo.paid_on', (pg_temp.today() - p_ago)::text, true) $$;
-- the last day of the month before this one, and the first day of this one, in days before today
create function pg_temp.month_end() returns int language sql as $$ select extract(day from pg_temp.today())::int $$;
create function pg_temp.month_start() returns int language sql as $$ select extract(day from pg_temp.today())::int - 1 $$;
-- the return by month, counted from this one: how many documents, the amount with VAT and the VAT
create function pg_temp.by_month() returns text language sql as $$
  select coalesce(string_agg(x.m || ': ' || x.n || ' for ' || x.g || '/' || x.v, ', ' order by x.m), 'nothing')
    from (select (extract(year from p.tax_point) * 12 + extract(month from p.tax_point)
                  - extract(year from pg_temp.today()) * 12 - extract(month from pg_temp.today()))::int as m,
                 count(distinct p.invoice_id) as n, sum(p.gross_cents) as g, sum(p.gross_cents - p.net_cents) as v
            from public.vat_return_parts(pg_temp.u(101), '2000-01-01', '2100-01-01') p group by 1) x
$$;
-- a deposit of 25 % asked on [p_kind] [p_id]: what the server answers
create function pg_temp.ask(p_kind text, p_id text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.prepare_%s_deposit_v1(%L, %L, 25, null, %L)::text', p_kind, pg_temp.u(101), p_id, pg_temp.today() + 10))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
insert into public.vat_rates (id, workspace_id, label, percent, category, exemption_reason, is_default, active, valid_from)
values (pg_temp.u(303), pg_temp.u(101), 'Exento', 0, 'E', 'Art. 20 Ley 37/1992', false, true, '2000-01-01');

-- Spain issues only through its national channel: here the connection stands as tested, as in 933
update public.tax_reference set value = value || '{"national_channel_required": false}'
 where domain = 'issuing_gate' and key = 'gate' and country = 'ES';
do $$ begin perform pg_temp.move_to('ES', 'ESB12345674'); end $$;

select is((select string_agg(key || ' ' || confirmed, ', ' order by key collate "C") from public.tax_reference
            where domain = 'issuing_gate' and country = 'ES' and key in ('quote_deposit', 'order_deposit_received')),
  'order_deposit_received false', 'the reference allows the deposit for money received, not confirmed by a professional, and not the one that is asked');
select is((select string_agg(distinct country collate "C", ',' order by country collate "C") from public.tax_reference where key = 'order_deposit_received'), 'ES', 'no other country is touched');

-- ── before the money ──
savepoint walk;
do $$ begin perform set_config('dc.o', pg_temp.new_order(jsonb_build_array(pg_temp.line('1200'))), true); end $$;
do $$ begin perform set_config('dc.q', pg_temp.accepted_quote(jsonb_build_array(pg_temp.line('1200'))), true); end $$;
select is(pg_temp.ask('order', current_setting('dc.o')), 'ERR DKQ18 {"reason": "received_only", "country": "ES"}', 'on an order a deposit asked before the money is refused, and the reason says what is made');
select is(pg_temp.ask('quote', current_setting('dc.q')), 'ERR DKQ18 {"reason": "received_only", "country": "ES"}', 'on a quote the same');
select is(public.deposit_invoice_supported(pg_temp.u(101)), false, 'for an appointment none is asked');
-- a free invoice has no way to ask: a line that says it asks is an ordinary line, so no deposit comes of it
do $$ begin perform set_config('dc.free', pg_temp.run_as(1, format('select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '''', '''', %L::jsonb)::text',
  pg_temp.u(101), current_setting('lo.customer'), pg_temp.today(), pg_temp.today() + 30,
  jsonb_build_array(pg_temp.line('300') || '{"deposit": {"role": "asked", "for": "service"}}'))), true); end $$;
do $$ declare d public.standalone_invoice_drafts; a public.members;
begin
  select * into d from public.standalone_invoice_drafts where workspace_id = pg_temp.u(101) and deposit_order_id is null and deposit_quote_id is null;
  select * into a from public.members where id = pg_temp.u(201);
  perform public.standalone_invoice_issue_core(pg_temp.u(101), a, d);
end $$;
select is((select count(*) from public.invoices i cross join lateral jsonb_array_elements(i.lines) l
            where i.workspace_id = pg_temp.u(101) and l #>> '{commercial,deposit,role}' = 'asked'), 0::bigint, 'a free invoice becomes no deposit invoice');
select is(pg_temp.told(current_setting('dc.o')), 'none true', 'the order says before a payment that it gets its deposit invoice');
rollback to savepoint walk;

-- ── two payments in two months: the last day of the one before, and the first day of this one ──
savepoint walk;
do $$ begin perform set_config('dc.o', pg_temp.new_order(jsonb_build_array(pg_temp.line('1200'))), true); perform pg_temp.paid_ago(pg_temp.month_end()); end $$;
do $$ begin perform pg_temp.paid(current_setting('dc.o'), 12000, 541); perform pg_temp.paid_ago(pg_temp.month_start()); end $$;
do $$ begin perform pg_temp.paid(current_setting('dc.o'), 24000, 542); perform pg_temp.paid_ago(0); end $$;
select is(pg_temp.by_month() || ' | invoices ' || (select count(*) from public.invoices where workspace_id = pg_temp.u(101)), '-1: 1 for 12000/2000, 0: 1 for 24000/4000 | invoices 2',
  'two payments in two months make two deposit invoices, each in the month of its money');
select is(pg_temp.said_days(), (-pg_temp.month_end()) || ', ' || case when pg_temp.month_start() = 0 then 'no day' else (-pg_temp.month_start())::text end, 'each names the day of its money');
select is(pg_temp.listed(), 'nothing', 'no payment is left beside the return');
do $$ begin perform set_config('dc.f', pg_temp.final_invoice(current_setting('dc.o'), 544), true); end $$;
select is(pg_temp.stated(array[current_setting('dc.f')]) || ' | ' || pg_temp.by_month(), '0: 20% 84000/14000 | -1: 1 for 12000/2000, 0: 2 for 108000/18000',
  'the final invoice takes both off once, in the month of its own day');
rollback to savepoint walk;

-- ── a taxed and an exempt line ──
savepoint walk;
do $$ begin perform set_config('dc.o', pg_temp.new_order(jsonb_build_array(pg_temp.line('900'), pg_temp.line('300', 303))), true); perform pg_temp.paid_ago(pg_temp.month_end()); end $$;
do $$ begin perform pg_temp.paid(current_setting('dc.o'), 12000, 541); perform pg_temp.paid_ago(0); end $$;
select is(pg_temp.stated((select array_agg(id::text) from public.invoices where workspace_id = pg_temp.u(101))),
  (-pg_temp.month_end()) || ': 20% 9000/1500, ' || (-pg_temp.month_end()) || ': 0% 3000/0', 'a taxed and an exempt line share the deposit, on one day');
rollback to savepoint walk;

-- ── a credit note, also after the month was filed ──
savepoint walk;
do $$ begin perform set_config('dc.o', pg_temp.new_order(jsonb_build_array(pg_temp.line('1200'))), true); perform pg_temp.paid_ago(pg_temp.month_end()); end $$;
do $$ begin perform pg_temp.paid(current_setting('dc.o'), 30000, 541); perform pg_temp.paid_ago(0); end $$;
do $$ begin insert into public.book_periods (workspace_id, period_from, period_to, reason)
  values (pg_temp.u(101), date_trunc('month', pg_temp.today() - pg_temp.month_end())::date, pg_temp.today() - pg_temp.month_end(), 'vat_filed'); end $$;
do $$ begin perform set_config('dc.c', pg_temp.credited((select id::text from public.invoices where workspace_id = pg_temp.u(101)), 563), true); end $$;
select is(pg_temp.by_month(), '-1: 1 for 30000/5000', 'a deposit credited after its month was filed stands there as it did');
do $$ begin perform pg_temp.must(1, format('select public.request_refund_v1(%L, %L, ''back'')::text', current_setting('dc.c'), pg_temp.u(564))); end $$;
select is(pg_temp.by_month(), '-1: 1 for 30000/5000, 0: 1 for -30000/-5000', 'and the credit note counts in the month the money went back');
rollback to savepoint walk;

-- ── the VAT rate changes before the final invoice ──
savepoint walk;
do $$ begin perform set_config('dc.o', pg_temp.new_order(jsonb_build_array(pg_temp.line('1000', 302) || '{"basis": "net"}')), true); perform pg_temp.paid_ago(4); end $$;
do $$ begin perform pg_temp.paid(current_setting('dc.o'), 11000, 541); perform pg_temp.paid_ago(0); perform pg_temp.rate_becomes(12); end $$;
select is(pg_temp.final_invoice(current_setting('dc.o'), 544), 'missing ["deposit_exceeds"]', 'after a change of the VAT rate the final invoice is refused');
select is(pg_temp.must(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(101), current_setting('dc.o'), pg_temp.today(), pg_temp.today() + 30))::jsonb ->> 'deposit_rate_changed',
  'true', 'and the answer names the changed rate as the reason');
rollback to savepoint walk;

select is(has_function_privilege('authenticated', 'public.received_deposit_supported(uuid)', 'execute'), false, 'the gate itself is not callable from outside');
select * from finish();
rollback;
