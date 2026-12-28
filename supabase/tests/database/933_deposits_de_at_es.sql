-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Deposit invoices in Germany, Austria and Spain (1473): which document a payment in advance gets, on which day its VAT is
-- stated in the return, and what the final invoice takes off. Rolled back.
begin;
select plan(3);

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
       '{"invoicing": true, "bankImport": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true, "customerQuotes": true, "invoiceCreditNotes": true}'::jsonb,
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
-- why a payment on order [p_o] makes no deposit invoice, as its page reads it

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
-- Spain issues only through its national channel: here the connection stands as tested, by its own rule (472, 955)
update public.tax_reference set value = value || '{"national_channel_required": false}'
 where domain = 'issuing_gate' and key = 'gate' and country = 'ES';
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

select is(pg_temp.answered_in('DE', 'DE136695976'), 'ERR DKQ18, ERR DKQ18, false', 'Germany: no deposit on a quote, on an order or for an appointment');
select is(pg_temp.answered_in('AT', 'ATU13585627'), 'ERR DKQ18, ERR DKQ18, false', 'Austria: the same');
select is(pg_temp.answered_in('ES', 'ESB12345674'), 'ERR DKQ18, ERR DKQ18, false', 'Spain: the same');
select * from finish();
rollback;
