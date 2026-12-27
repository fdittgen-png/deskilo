-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A person's own finances say how much of a credit note is still to be paid back: of an invoice that was paid, in part and in
-- full, while a refund waits for its approval, and of two credit notes on one invoice. A credit note that only lowered an
-- unpaid invoice, and one of zero, have nothing to be paid back; every other document says nothing about it. The documents
-- are written by the functions a business uses. A credit note with a rest is never left out with the older settled ones, two
-- currencies stay two amounts, and nobody reads the document of another person. Rolled back.
begin;
select plan(20);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad((907000 + n)::text, 12, '0'))::uuid
$f$;
-- The answer of a statement run as user [n], the deferred checks included, or ERR and what refused it.
create or replace function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
    set constraints all immediate;
    set constraints all deferred;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := concat_ws(' ', 'ERR', sqlstate, sqlerrm, d);
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
-- What a function answered, or a stop of the whole file: a document that was refused proves nothing.
create or replace function pg_temp.answered(p_answer text) returns jsonb language plpgsql as $f$
begin
  if p_answer not like '{%' then raise exception 'fixture: %', p_answer; end if;
  return p_answer::jsonb;
end $f$;
-- Issues an invoice of 100.00 of business [p_ws] to its member [p_who] and keeps it under [p_name].
create or replace function pg_temp.invoice(p_name text, p_who int, p_ws int default 101) returns void language plpgsql as $f$
declare v_draft text;
begin
  v_draft := pg_temp.answered(pg_temp.run_as(1, format($q$select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '', '', %L)::text$q$,
    pg_temp.u(p_ws), pg_temp.u(p_who), public.workspace_today(pg_temp.u(p_ws)), public.workspace_today(pg_temp.u(p_ws)) + 30,
    '[{"description": "Course", "quantity": "10", "unit_price": "10", "basis": "gross", "supply": "general", "unit": {"code": "hour", "label": "Hour", "un_ece_code": "HUR"}}]'))) ->> 'draft_id';
  perform set_config('t.' || p_name, pg_temp.answered(pg_temp.run_as(1, format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text',
    pg_temp.u(p_ws), v_draft, gen_random_uuid()))) ->> 'invoice_id', true);
end $f$;
create or replace function pg_temp.id(p_name text) returns uuid language sql as $f$
  select current_setting('t.' || p_name)::uuid
$f$;
-- Credits [p_tens] times 10.00 of invoice [p_of] and keeps the credit note under [p_name].
create or replace function pg_temp.credit(p_name text, p_of text, p_tens int) returns void language plpgsql as $f$
begin
  perform set_config('t.' || p_name, pg_temp.answered(pg_temp.run_as(1, (
    select format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', i.workspace_id, i.id, gen_random_uuid(),
                  jsonb_build_array(jsonb_build_object('line_id', i.lines #>> '{0,commercial,line_id}', 'quantity', p_tens::text)))
      from public.invoices i where i.id = pg_temp.id(p_of)))) ->> 'invoice_id', true);
end $f$;
-- Matches a transfer of [p_cents] to invoice [p_name].
create or replace function pg_temp.pay(p_name text, p_cents int, p_resolution text default 'exact') returns void language plpgsql as $f$
declare v_ledger uuid; v text;
begin
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
  select i.workspace_id, i.member_id, 'credit', 'payment', p_cents, 'Transfer',
         to_char(public.workspace_today(i.workspace_id), 'YYYY-MM'), public.workspace_today(i.workspace_id)
    from public.invoices i where i.id = pg_temp.id(p_name)
  returning id into v_ledger;
  v := pg_temp.run_as(1, format('select public.match_invoice(%L, %L, %L, %L)::text', pg_temp.id(p_name), v_ledger, p_resolution, 'note'));
  if v like 'ERR%' then raise exception 'fixture: %', v; end if;
end $f$;
-- Pays [p_cents] of credit note [p_name] back.
create or replace function pg_temp.pay_back(p_name text, p_cents int) returns void language plpgsql as $f$
begin
  perform pg_temp.answered(pg_temp.run_as(1, format('select public.request_refund_v1(%L, %L, %L, %L)::text',
    pg_temp.id(p_name), gen_random_uuid(), 'back', p_cents)));
end $f$;
-- The document [p_name] in the finances of user [n].
create or replace function pg_temp.document(n int, p_name text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  select e into v from jsonb_array_elements(pg_temp.answered(pg_temp.run_as(n, 'select public.my_finance_overview_v2()::text')) -> 'invoices') e
   where e ->> 'id' = current_setting('t.' || p_name);
  return v;
end $f$;
-- What user [n] reads of document [p_name]: its amount, its state, what is to pay and what is to be paid back.
create or replace function pg_temp.reads(n int, p_name text) returns text language sql as $f$
  select coalesce((select concat_ws(' ', d ->> 'total_cents', d ->> 'state', d ->> 'still_due_cents',
                                    case when d ? 'refund_due_cents' then coalesce(d ->> 'refund_due_cents', 'null') else 'not said' end)
                     from pg_temp.document(n, p_name) d where d is not null), 'not listed')
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- A business in euro with a member, another member and a customer whose invoices the first one reads through an access, and
-- a business in pounds with the same first member.
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'left-to-pay-back-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(w), 'Left ' || w, 'FR', c, 'Europe/Paris', pg_temp.u(1),
       '{"invoicing": true, "standaloneInvoicing": true, "services": true, "numberSequences": true, "invoiceCreditNotes": true, "moneyTab": true}',
       '{"admin": ["viewFinances", "issueInvoices"]}', 'vat_registered', 'FR40303265045', '30326504500014',
       '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas'
  from (values (101, 'EUR'), (102, 'GBP')) x(w, c);
-- their first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
       (pg_temp.u(211), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(213), pg_temp.u(102), pg_temp.u(3), false, false, 'active', '2026-01-01');
insert into public.members (id, workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy)
values (pg_temp.u(205), pg_temp.u(101), null, false, 'customer', 'delegated', 0, 'blocked');
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, street, city, postal_code, country_code)
values (pg_temp.u(205), pg_temp.u(101), 'Clara', 'Lindner', '2 rue Y', 'Pézenas', '34120', 'FR');
insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id, principal_user_id, accepted_at)
values (pg_temp.u(101), pg_temp.u(205), gen_random_uuid(), pg_temp.u(1), pg_temp.u(3), now());
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'), (pg_temp.u(102), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id in (pg_temp.u(3), pg_temp.u(4));
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));

-- ── an invoice of 100.00 paid in full, then a credit note of 20.00 ──
do $$ begin
  perform pg_temp.invoice('paid', 203); perform pg_temp.pay('paid', 10000); perform pg_temp.credit('paid_note', 'paid', 2);
end $$;
select is(pg_temp.reads(3, 'paid_note'), '-2000 open 0 2000', 'the invoice was paid: the credit note is to be paid back');
select is(pg_temp.reads(3, 'paid'), '10000 paid 0 null', 'and the invoice says nothing about it');

-- ── the same on an invoice nobody paid ──
do $$ begin perform pg_temp.invoice('unpaid', 203); perform pg_temp.credit('unpaid_note', 'unpaid', 2); end $$;
select is(pg_temp.reads(3, 'unpaid') || ', ' || pg_temp.reads(3, 'unpaid_note'), '10000 open 8000 null, -2000 open 0 0',
  'the credit note is off the invoice, and nothing is to be paid back');

-- ── paid back in part, then in full ──
do $$ begin
  perform pg_temp.invoice('parts', 203); perform pg_temp.pay('parts', 10000); perform pg_temp.credit('parts_note', 'parts', 2);
  perform pg_temp.pay_back('parts_note', 500);
end $$;
select is(pg_temp.reads(3, 'parts_note'), '-2000 refunded 0 1500', 'paid back in part: the rest is to be paid back');
do $$ begin perform pg_temp.pay_back('parts_note', 1500); end $$;
select is(pg_temp.reads(3, 'parts_note'), '-2000 refunded 0 0', 'paid back in full: nothing is left');

-- ── two credit notes on one invoice ──
do $$ begin
  perform pg_temp.invoice('two', 203); perform pg_temp.pay('two', 10000);
  perform pg_temp.credit('two_a', 'two', 2); perform pg_temp.credit('two_b', 'two', 3);
end $$;
select is(pg_temp.reads(3, 'two_a') || ', ' || pg_temp.reads(3, 'two_b'), '-2000 open 0 2000, -3000 open 0 3000', 'each is to be paid back whole');
do $$ begin perform pg_temp.pay_back('two_a', 2000); end $$;
select is(pg_temp.reads(3, 'two_a') || ', ' || pg_temp.reads(3, 'two_b'), '-2000 refunded 0 0, -3000 open 0 3000', 'one paid back leaves the other as it was');
do $$ begin
  perform pg_temp.invoice('shared', 203); perform pg_temp.pay('shared', 8000, 'under_accepted');
  perform pg_temp.credit('shared_a', 'shared', 2); perform pg_temp.credit('shared_b', 'shared', 3);
end $$;
select is((pg_temp.document(3, 'shared_a') ->> 'refund_due_cents')::int + (pg_temp.document(3, 'shared_b') ->> 'refund_due_cents')::int, 3000,
  '80.00 paid and 50.00 credited of 100.00: 30.00 is to be paid back on both together, once');

-- ── a refund that waits for a second person ──
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'invoice_payment', 1);
do $$ begin perform pg_temp.pay_back('paid_note', 2000); end $$;
select is(pg_temp.reads(3, 'paid_note'), '-2000 awaiting_validation 0 0', 'it waits, and is not to be paid back a second time');
do $$ begin perform pg_temp.run_as(2, format('select public.respond_to_event(%L, false)::text', e.id))
  from public.events e where e.workspace_id = pg_temp.u(101) and e.status = 'pending'; end $$;
select is(pg_temp.reads(3, 'paid_note'), '-2000 open 0 2000', 'refused: it is to be paid back again');
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- ── a credit note of zero, and an invoice of zero ──
do $$ declare v uuid; begin
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, issued_at, credit_of_invoice_id)
  values (pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'LEFT-ZERO', 'Goods', '[]'::jsonb, 0, 'EUR', 'Ana', 'Left', 'Owner', 'sig', now(), pg_temp.id('two'))
  returning id into v;
  perform set_config('t.zero_note', v::text, true);
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, issued_at)
  values (pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'LEFT-FREE', 'Free', '[]'::jsonb, 0, 'EUR', 'Ana', 'Left', 'Owner', 'sig', now())
  returning id into v;
  perform set_config('t.zero_invoice', v::text, true);
end $$;
select is(pg_temp.reads(3, 'zero_note'), '0 open 0 0', 'nothing is to be paid back on a credit note of zero');
select is(pg_temp.reads(3, 'zero_invoice'), '0 open 0 null', 'an invoice of zero says nothing about it');

-- ── another business in another currency ──
do $$ begin
  perform pg_temp.invoice('pounds', 213, 102); perform pg_temp.pay('pounds', 10000); perform pg_temp.credit('pounds_note', 'pounds', 4);
end $$;
select is(pg_temp.reads(3, 'pounds_note') || ' ' || (pg_temp.document(3, 'pounds_note') ->> 'currency') || ', '
          || pg_temp.reads(3, 'two_b') || ' ' || (pg_temp.document(3, 'two_b') ->> 'currency'),
  '-4000 open 0 4000 GBP, -3000 open 0 3000 EUR', 'pounds and euro are two amounts');

-- ── read through an access to the invoices, and by nobody else ──
do $$ begin
  perform pg_temp.invoice('held', 205); perform pg_temp.pay('held', 10000); perform pg_temp.credit('held_note', 'held', 2);
  perform pg_temp.invoice('other', 204); perform pg_temp.pay('other', 10000); perform pg_temp.credit('other_note', 'other', 2);
end $$;
select is(pg_temp.reads(3, 'held_note') || ' ' || (pg_temp.document(3, 'held_note') ->> 'access'), '-2000 open 0 2000 billing_grant',
  'the holder of an access reads what is to be paid back to the customer');
select is(pg_temp.reads(4, 'other_note') || ', ' || pg_temp.reads(3, 'other_note') || ', ' || pg_temp.reads(4, 'paid_note') || ', ' || pg_temp.reads(4, 'held_note'),
  '-2000 open 0 2000, not listed, not listed, not listed', 'nobody reads the credit note of another person');
update public.billing_access_grants set revoked_at = now(), revoked_by_user_id = pg_temp.u(1) where workspace_id = pg_temp.u(101);
select is(pg_temp.reads(3, 'held_note'), 'not listed', 'nor does the holder of an access that was taken back');

-- ── more settled documents than an answer carries ──
do $$ begin perform pg_temp.pay_back('two_b', 1000); end $$;
insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                             member_name, workspace_name, issuer_name, signature, issued_at)
select pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'LEFT-S' || n, 'Settled', '[]'::jsonb, 100, 'EUR', 'Ana', 'Left', 'Owner', 'sig', now() + make_interval(secs => n)
  from generate_series(1, 300) n;
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
select workspace_id, id, 100, 'exact', 'confirmed' from public.invoices where workspace_id = pg_temp.u(101) and number like 'LEFT-S%';
select is(pg_temp.reads(3, 'two_b'), '-3000 refunded 0 2000', 'an older credit note with a rest to pay back is still answered');
select is(pg_temp.reads(3, 'two_a'), 'not listed', 'an older one that was paid back in full is left out');
select is((pg_temp.answered(pg_temp.run_as(3, 'select public.my_finance_overview_v2()::text')) ->> 'settled_cut'), 'true', 'and the answer says so');

select ok(not exists (select 1 from jsonb_array_elements(pg_temp.answered(pg_temp.run_as(3, 'select public.my_finance_overview_v2()::text')) -> 'invoices') e
                       where (e ->> 'refund_due_cents' is not null) is distinct from ((e ->> 'total_cents')::int < 0 or (e ->> 'credits_invoice')::boolean)),
  'every credit note says what is to be paid back and no other document does');

select * from finish();
rollback;
