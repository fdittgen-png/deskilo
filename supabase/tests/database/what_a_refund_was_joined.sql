-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A customer who was joined into another record: the online payment stays with the record that paid it, and its page, what the provider
-- reported, the answers and the documents to choose from are found under the one that stays. Rolled back.
begin;
select plan(7);

create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00015744' || lpad(n::text, 4, '0'))::uuid; $$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'answer-joined@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(101), 'Joined', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"billingCustomers": true, "invoicing": true, "onlinePayments": true, "moneyTab": true, "invoiceCreditNotes": true}');
-- 201 the owner; 301 paid and goes, 302 stays, 303 is another customer, 304 a third record of the same one
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.members (id, workspace_id, status) select pg_temp.u(n), pg_temp.u(101), 'customer' from generate_series(301, 304) n;
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, company, street, postal_code, city, country_code)
select pg_temp.u(n), pg_temp.u(101), 'Sophie', 'Martin', 'Martin SARL', '1 rue Haute', '69001', 'Lyon', 'FR' from generate_series(301, 304) n;
insert into public.payment_intents (id, workspace_id, member_id, provider, order_id, period, amount_cents, currency, status)
values (pg_temp.u(501), pg_temp.u(101), pg_temp.u(301), 'stripe', 'joined', '2026-12', 10000, 'EUR', 'created');
do $$ begin perform public.settle_online_payment('stripe', 'joined', 'cap-joined', 10000); end $$;
-- an invoice and its credit note: of the record that goes, of the one that stays and of the other customer
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                             issuer_name, signature, kind, issued_at, vat_totals, parties, source, service_date, due_on, credit_of_invoice_id)
select pg_temp.u(v.id), pg_temp.u(101), pg_temp.u(v.m), pg_temp.u(201), v.number, 't', '[]', v.cents, 'EUR', 'P', 'Joined', 'O', 'sig', 'full', now(),
       '[]', '{}', 'standalone', current_date, current_date, pg_temp.u(v.of) -- utc-date: the days of these invoices decide nothing here
  from (values (401, 301, 'G-1', 5000, null), (402, 301, 'G-2', -5000, 401), (403, 302, 'S-1', 5000, null), (404, 302, 'S-2', -5000, 403),
               (405, 303, 'O-1', 5000, null), (406, 303, 'O-2', -5000, 405)) v(id, m, number, cents, of);
do $$ begin
  perform public.payment_adjustment_put_v1(pg_temp.u(501), 'refund', 're_1', 'done', 2000, 'EUR', '2027-01-03T10:00:00Z');
  perform public.payment_adjustment_put_v1(pg_temp.u(501), 'refund', 're_2', 'done', 3000, 'EUR', '2027-01-09T10:00:00Z');
end $$;

-- The owner says of the record [p_number] what it was, naming the credit note [p_note].
create function pg_temp.say(p_number text, p_note int) returns void language plpgsql as $$
declare v_id uuid := (select id from public.payment_adjustments where provider_number = p_number);
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  perform public.payment_adjustment_say_v1(v_id, 'credit_note', 'done', p_credit_note_id => pg_temp.u(p_note), p_owes => 'no');
end $$;
-- The payment as the owner reads it.
create function pg_temp.page() returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  set local role authenticated;
  v := public.payment_adjustments_v1(pg_temp.u(101), pg_temp.u(501)) -> 0;
  reset role;
  return v;
end $$;
create function pg_temp.joins(p_stays int, p_goes int) returns void language plpgsql as $$
declare v_revision text := public.records_join_preview_v1(pg_temp.u(101), pg_temp.u(p_stays), pg_temp.u(p_goes)) -> 'one_stays' ->> 'revision';
begin
  perform public.records_join_v1(pg_temp.u(101), pg_temp.u(p_stays), pg_temp.u(p_goes), v_revision, gen_random_uuid());
end $$;
grant execute on all functions in schema pg_temp to authenticated;

do $$ begin perform pg_temp.say('re_1', 402); end $$;
select is(jsonb_path_query_array(pg_temp.page(), '$.choices.credit_notes[*].number'), '["G-2"]'::jsonb, 'before, the payment knows the credit notes of the one who paid');
select lives_ok('select pg_temp.joins(302, 301)', 'the two are joined');
select is(pg_temp.page() ->> 'member_id', pg_temp.u(302)::text, 'the payment is that of the record that stays: a new invoice goes there');
do $$ begin perform pg_temp.say('re_2', 404); end $$;
select is((select jsonb_agg(concat_ws(' ', r ->> 'amount_cents', r #>> '{answers,0,credit_note_number}', r ->> 'waits') order by o)
             from jsonb_array_elements(pg_temp.page() -> 'records') with ordinality x(r, o)), '["2000 G-2 false", "3000 S-2 false"]'::jsonb,
  'both records are there: what was said before stands, and a credit note of the one that stays can be named');
select is((select string_agg(n ->> 'number', ' ' order by n ->> 'number' collate "C") from jsonb_array_elements(pg_temp.page() #> '{choices,credit_notes}') n), 'G-2 S-2',
  'to choose from are the credit notes of both records, and none of another customer');
select lives_ok('select pg_temp.joins(304, 302)', 'the one that stayed is joined into a third');
select is(pg_temp.page() ->> 'member_id', pg_temp.u(304)::text, 'the payment is found under the last one');
select * from finish();
rollback;
