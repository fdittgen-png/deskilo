-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who works alone also finishes what is their own around a bill: the payment, the offset and the reversal of their own
-- claim, their credit note, their held bill, and the payment of a bill they approved where the business wants another
-- person to pay. Each is done and recorded while nobody else can do it, refused with the names of who can as soon as
-- somebody can, and done again once that person is gone.
begin;
select plan(58);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000543920'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@alone.test','',now(),now(),now()
  from unnest(array['a1','a2']) suffix;
update public.profiles p set display_name = n.name
  from (values ('a1', 'Olga'), ('a2', 'Marc')) n(suffix, name)
 where p.id = ('00000000-0000-4000-8000-0000543920'||n.suffix)::uuid;

create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000543920' || p)::uuid;
$$;
-- the statement [p_sql] asked by the person [p_user], through an assistant when [p_delegated]
create function pg_temp.as_user(p_user text, p_sql text, p_delegated boolean default false) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return v;
end;
$$;
-- the refusal of it, as code, words and detail; an empty object when it was done
create function pg_temp.refused(p_user text, p_sql text, p_delegated boolean default false) returns jsonb language plpgsql as $$
declare v_detail text;
begin
  perform pg_temp.as_user(p_user, p_sql, p_delegated);
  return '{}';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  reset role;
  return jsonb_build_object('code', sqlstate, 'words', sqlerrm,
    'detail', case when v_detail like '{%' then v_detail::jsonb else to_jsonb(v_detail) end);
end;
$$;

create function pg_temp.ws() returns uuid language sql as $$ select current_setting('t.a')::uuid; $$;
create function pg_temp.me(p_user text default 'a1') returns uuid language sql security definer as $$
  select id from public.members where user_id = pg_temp.u(p_user) and workspace_id = pg_temp.ws();
$$;
do $$
begin
  perform set_config('t.a', pg_temp.as_user('a1',
    $q$select to_jsonb(public.create_workspace('Works alone', 'FR', 'EUR', 'Europe/Paris', 'prod', false, null))$q$) #>> '{}', true);
end;
$$;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb)
       || '{"moneyTab": true, "services": true, "supplyExpenses": true, "purchases": true, "invoicing": true, "configurableSettings": true,
          "numberSequences": true, "vatManagement": true, "vatDeclarations": true, "inputVat": true}',
       street = '1 rue du Pilote', city = 'Pézenas', postal_code = '34120', vat_regime = 'vat_registered', vat_id = 'FR12345678901'
 where id = pg_temp.ws();
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.ws();
-- the owner has had this plan since the first day, not from today
select set_config('deskilo.term_change_applying', 'on', true);
update public.members set subscription_pct = 1, joined_at = '2026-01-01', customer_capacity = 'consumer' where id = pg_temp.me();
select set_config('deskilo.term_change_applying', '', true);
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, subscription_pct, joined_at, customer_capacity) values
 (pg_temp.ws(), pg_temp.u('a2'), false, true, 'exited', 1, '2026-01-01', 'consumer');
insert into public.vat_rates (workspace_id, label, percent, is_default) values (pg_temp.ws(), 'Synthetic standard', 20, true);
delete from public.fee_bands where workspace_id = pg_temp.ws();
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) values (pg_temp.ws(), 0, 100, 3500, 1000);
update public.profiles set first_name = 'Synthetic', last_name = 'Owner', country_code = 'FR', street = '2 rue du Test', city = 'Pézenas',
       postal_code = '34120' where id = pg_temp.u('a1');
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u('f1'), pg_temp.ws(), '1', 'ACME Sarl');

-- the second person is there with every right (a co-owner), is there as an administrator with what the matrix gives, or is gone
create function pg_temp.second(p text) returns void language sql security definer as $$
  -- who left comes back through an invitation, which this setting stands for
  select set_config('deskilo.member_return', id::text, true) from public.members where user_id = pg_temp.u('a2') and workspace_id = pg_temp.ws();
  update public.members set is_admin = true, status = case when p = 'gone' then 'exited' else 'active' end,
         co_owner = case when p = 'co-owner' then 'active' else 'none' end
   where user_id = pg_temp.u('a2') and workspace_id = pg_temp.ws();
$$;
create function pg_temp.setting(p_key text, p_units int) returns void language sql security definer as $$
  delete from public.setting_values where workspace_id = pg_temp.ws() and key = p_key;
  insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.ws(), p_key, to_jsonb(p_units));
$$;

-- the owner's own approved expense of 300.00, and three of their invoices of 35.00
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at) values
 (pg_temp.u('e1'), pg_temp.ws(), 'expense', 'submitted', pg_temp.me(), pg_temp.me(), '{"amount_cents": 30000, "category": "cleaning", "note": "Cleaning"}',
  'confirmed', now() - interval '2 days');
insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, event_id, created_at) values
 (pg_temp.ws(), pg_temp.me(), 'credit', 'expense', 30000, 'Cleaning', '2026-09', pg_temp.u('e1'), now() - interval '1 day');
create function pg_temp.invoice(p_period text) returns text language sql as $$
  select pg_temp.as_user('a1', format('select to_jsonb(public.create_invoice(%L, %L, %L))', pg_temp.ws(), pg_temp.me(), p_period)) #>> '{}';
$$;
select set_config('t.i6', pg_temp.invoice('2026-06'), true), set_config('t.i7', pg_temp.invoice('2026-07'), true),
       set_config('t.i8', pg_temp.invoice('2026-08'), true);
select set_config('t.claim', (select o.id::text from public.purchase_obligations o where o.creditor_member_id = pg_temp.me()), true);

create function pg_temp.rev(p_ob text) returns int language sql security definer as $$
  select revision from public.purchase_obligations where id = p_ob::uuid;
$$;
create function pg_temp.pay(p_amount int, p_request uuid default gen_random_uuid(), p_rev int default null) returns text language sql as $$
  select format('select public.record_member_reimbursement_v1(%L, %L, %s, %s, %L, %L, ''bank_transfer'', ''wire'')', pg_temp.ws(),
    current_setting('t.claim'), p_amount, coalesce(p_rev, pg_temp.rev(current_setting('t.claim'))), p_request, (now() at time zone 'Europe/Paris')::date - 1);
$$;
create function pg_temp.reverse(p_allocation text) returns text language sql as $$
  select format('select public.reverse_purchase_allocation_v1(%L, %L, %s, ''paid twice'', %L)', pg_temp.ws(), p_allocation,
    pg_temp.rev(current_setting('t.claim')), gen_random_uuid());
$$;
create function pg_temp.offset_by(p_invoice text) returns text language sql as $$
  select format('select public.offset_member_claim_v1(%L, %L, %L, 3500, %s, %L)', pg_temp.ws(), current_setting('t.claim'), current_setting(p_invoice),
    pg_temp.rev(current_setting('t.claim')), gen_random_uuid());
$$;
-- what the payable [p_ob] tells the owner about their own next step on it
create function pg_temp.own(p_ob text) returns jsonb language sql as $$
  select nullif(r #> '{obligation,own}', 'null'::jsonb) from jsonb_array_elements(
    pg_temp.as_user('a1', format('select public.purchase_payables_page_v1(%L, null, 200) -> ''rows''', pg_temp.ws()))) r
   where r #>> '{obligation,id}' = p_ob;
$$;
create function pg_temp.draft(p_json jsonb) returns text language sql as $$
  select pg_temp.as_user('a1', format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)', pg_temp.ws(), gen_random_uuid(),
    jsonb_build_object('supplier_id', pg_temp.u('f1'), 'payer_kind', 'unpaid') || p_json)) ->> 'purchase_id';
$$;
-- a bill of [p_gross] captured, sent and, alone, approved by the owner; answers its payable
create function pg_temp.approved(p_ref text, p_gross int) returns text language plpgsql as $$
declare v_id text;
begin
  v_id := pg_temp.draft(jsonb_build_object('kind', 'bill', 'original_date', public.workspace_today(pg_temp.ws()::uuid), 'original_reference', p_ref,
    'lines', jsonb_build_array(jsonb_build_object('description', 'Goods', 'gross_cents', p_gross))));
  perform pg_temp.as_user('a1', format('select public.submit_purchase_v1(%L, %L, 1, %L)', pg_temp.ws(), v_id, gen_random_uuid()));
  return pg_temp.as_user('a1', format('select public.decide_purchase_v1(%L, %L, 1, true, '''', %L)', pg_temp.ws(), v_id, gen_random_uuid())) ->> 'obligation_id';
end;
$$;
create function pg_temp.credit(p_ref text, p_ob text) returns text language sql as $$
  select pg_temp.draft(jsonb_build_object('kind', 'credit_note', 'original_reference', p_ref,
    'original_document_id', (select purchase_id from public.purchase_obligations where id = p_ob::uuid),
    'lines', jsonb_build_array(jsonb_build_object('description', 'Returned', 'gross_cents', 700))));
$$;
create function pg_temp.apply(p_credit text) returns text language sql as $$
  select format('select public.apply_supplier_credit_note_v1(%L, %L, 1, %L)', pg_temp.ws(), p_credit, gen_random_uuid());
$$;
create function pg_temp.hold(p_ob text) returns void language sql security definer as $$
  update public.purchase_obligations set state = 'held', hold_reason = 'variance', hold_expected_cents = 100 where id = p_ob::uuid;
$$;
create function pg_temp.release(p_ob text) returns text language sql as $$
  select format('select public.release_purchase_hold_v1(%L, %L, %s, ''agreed by phone'', %L)', pg_temp.ws(), p_ob, pg_temp.rev(p_ob), gen_random_uuid());
$$;
create function pg_temp.pay_bill(p_ob text, p_amount int) returns text language sql as $$
  select format('select public.record_supplier_payment_v1(%L, %L, %s, %s, %L, %L, ''bank_transfer'', ''wire'')', pg_temp.ws(), p_ob, p_amount,
    pg_temp.rev(p_ob), gen_random_uuid(), (now() at time zone 'Europe/Paris')::date - 1);
$$;
-- the decisions recorded as taken alone since the last look, told apart by their ids and in the order of their words, as
-- all of them carry the time of this transaction: what, how much, in which currency
create function pg_temp.since() returns text language plpgsql security definer as $$
declare
  v_seen uuid[] := coalesce(nullif(current_setting('t.seen', true), ''), '{}')::uuid[];
  v_new text;
  v_all uuid[];
begin
  select coalesce(string_agg(e.words, ', ' order by e.words collate "C") filter (where e.id <> all (v_seen)), ''),
         coalesce(array_agg(e.id), '{}')
    into v_new, v_all
    from (select x.id, concat_ws(' ', x.payload ->> 'what', x.payload ->> 'amount_cents', x.payload ->> 'currency',
                                 x.status) as words
            from public.events x where x.workspace_id = pg_temp.ws() and x.type = 'sole_decision') e;
  perform set_config('t.seen', v_all::text, true);
  return v_new;
end;
$$;

-- ── 1. the owner's own claim ────────────────────────────────────────────
select is(pg_temp.own(current_setting('t.claim')), '{"rule": "sole", "offset_rule": "sole", "who": [], "more": 0}'::jsonb,
  'the claim says that its owner may settle it, being the only one who can');
select set_config('t.q', gen_random_uuid()::text, true);
select set_config('t.p', pg_temp.as_user('a1', pg_temp.pay(1000, current_setting('t.q')::uuid))::text, true);
select is(current_setting('t.p')::jsonb #>> '{obligation,paid_cents}', '1000', 'alone, the owner records the payment of their own claim');
select is(pg_temp.since(), 'claim_paid 1000 EUR applied', 'and it is recorded');
select is(pg_temp.as_user('a1', pg_temp.pay(1000, current_setting('t.q')::uuid, 1)), current_setting('t.p')::jsonb, 'the request sent again answers the same');
select is(pg_temp.since(), '', 'and records nothing');
select is(pg_temp.as_user('a1', pg_temp.reverse(current_setting('t.p')::jsonb ->> 'allocation_id')) #>> '{obligation,paid_cents}', '0',
  'alone, the owner reverses that payment');
select is(pg_temp.since(), 'payment_reversed 1000 EUR applied', 'which is recorded');
select is(pg_temp.as_user('a1', pg_temp.offset_by('t.i6')) ->> 'resolution', 'exact', 'alone, the owner offsets the claim against their own invoice');
select is(pg_temp.since(), 'claim_offset 3500 EUR applied', 'which is recorded');

select pg_temp.second('administrator');
select is(pg_temp.own(current_setting('t.claim')) ->> 'rule', 'sole', 'an administrator without the right to record payments does not count');
select set_config('t.p', pg_temp.as_user('a1', pg_temp.pay(1000))::text, true);
select is(pg_temp.since(), 'claim_paid 1000 EUR applied', 'so the owner still settles their own claim');

select pg_temp.second('co-owner');
select is(pg_temp.refused('a1', pg_temp.pay(1000)),
  '{"code": "DKX11", "words": "another person must record the payment of your own claim",
    "detail": {"problem": "self", "who": ["Marc"], "more": 0, "limit": 0}}'::jsonb, 'with a co-owner the payment is refused and names them');
select is(pg_temp.refused('a1', pg_temp.reverse(current_setting('t.p')::jsonb ->> 'allocation_id')) #> '{detail,who}', '["Marc"]'::jsonb, 'so is the reversal');
select is(pg_temp.refused('a1', pg_temp.offset_by('t.i7')) #> '{detail,who}', '["Marc"]'::jsonb, 'and the offset');
select is(pg_temp.own(current_setting('t.claim')), '{"rule": null, "offset_rule": null, "who": ["Marc"], "more": 0}'::jsonb, 'the claim says for whom it waits');
select is(pg_temp.refused('a1', pg_temp.pay(1000), true) #> '{detail}', '{"problem": "self", "who": [], "more": 0, "limit": 0}'::jsonb,
  'an assistant is refused and told no names');
select pg_temp.setting('purchase.single_approval_below_units', 100);
select is(pg_temp.refused('a1', pg_temp.pay(1000)) ->> 'code', 'DKX11', 'a part of 10.00 of a claim of 300.00 is not below an amount of 100');
select pg_temp.setting('purchase.single_approval_below_units', 301);
select is(pg_temp.refused('a1', pg_temp.pay(1000)), '{}'::jsonb, 'a claim below the amount is');
select pg_temp.setting('purchase.single_approval_below_units', 0);
select is(pg_temp.refused('a2', pg_temp.pay(1000)), '{}'::jsonb, 'the co-owner pays the owner''s claim');
select is(pg_temp.since(), '', 'none of it is a decision taken alone');

update public.workspaces set role_permissions = '{"admin": ["recordOutgoingPayments"]}' where id = pg_temp.ws();
select pg_temp.second('administrator');
select is(pg_temp.refused('a1', pg_temp.pay(1000)) ->> 'code', 'DKX11', 'an administrator who may record payments counts for a payment');
select is(pg_temp.own(current_setting('t.claim')) - 'who', '{"rule": null, "offset_rule": "sole", "more": 0}'::jsonb,
  'but not for an offset, which also settles an invoice');
select is(pg_temp.refused('a1', pg_temp.offset_by('t.i7')), '{}'::jsonb, 'so the owner offsets');
select is(pg_temp.since(), 'claim_offset 3500 EUR applied', 'which is recorded');
update public.workspaces set role_permissions = '{}' where id = pg_temp.ws();
select pg_temp.second('gone');
select is(pg_temp.refused('a1', pg_temp.reverse(current_setting('t.p')::jsonb ->> 'allocation_id')), '{}'::jsonb, 'alone again, the owner reverses');
select is(pg_temp.refused('a1', pg_temp.pay(500)), '{}'::jsonb, 'pays');
select is(pg_temp.refused('a1', pg_temp.offset_by('t.i8')), '{}'::jsonb, 'and offsets');
select is(pg_temp.since(), 'claim_offset 3500 EUR applied, claim_paid 500 EUR applied, payment_reversed 1000 EUR applied', 'each recorded once');

-- ── 2. a credit note ────────────────────────────────────────────────────
select set_config('t.o1', pg_temp.approved('B-1', 14400), true);
select set_config('t.c1', pg_temp.credit('AV-1', current_setting('t.o1')), true), set_config('t.c2', pg_temp.credit('AV-2', current_setting('t.o1')), true);
select is(pg_temp.since(), 'bill_approved 14400 EUR applied', 'a bill approved alone');
select is(pg_temp.as_user('a1', format('select public.purchase_decision_state_v1(%L, %L)', pg_temp.ws(), current_setting('t.c1'))) ->> 'rule', 'sole',
  'the page of an own credit note says that its reader may apply it');
select is(pg_temp.as_user('a1', pg_temp.apply(current_setting('t.c1'))) ->> 'state', 'approved', 'alone, the owner applies their credit note');
select is(pg_temp.since(), 'credit_applied 700 EUR applied', 'which is recorded');
select pg_temp.second('co-owner');
select is(pg_temp.refused('a1', pg_temp.apply(current_setting('t.c2'))),
  '{"code": "DKX11", "words": "another person must apply a credit note you captured",
    "detail": {"problem": "self", "who": ["Marc"], "more": 0, "limit": 0}}'::jsonb, 'with a co-owner it is refused and names them');
select pg_temp.second('gone');
select is(pg_temp.refused('a1', pg_temp.apply(current_setting('t.c2'))), '{}'::jsonb, 'alone again, it is applied');
select is(pg_temp.since(), 'credit_applied 700 EUR applied', 'and recorded');

-- ── 3. a held bill ──────────────────────────────────────────────────────
select pg_temp.hold(current_setting('t.o1'));
select pg_temp.second('co-owner');
select is(pg_temp.own(current_setting('t.o1')) - 'offset_rule', '{"rule": null, "who": ["Marc"], "more": 0}'::jsonb, 'an own held bill waits for the co-owner');
select is(pg_temp.refused('a1', pg_temp.release(current_setting('t.o1'))),
  '{"code": "DKX11", "words": "another person releases a bill you submitted",
    "detail": {"problem": "self", "who": ["Marc"], "more": 0, "limit": 0}}'::jsonb, 'whoever sent it does not release it');
select pg_temp.second('gone');
select is(pg_temp.own(current_setting('t.o1')) ->> 'rule', 'sole', 'alone, its owner may');
select is(pg_temp.as_user('a1', pg_temp.release(current_setting('t.o1'))) #>> '{obligation,state}', 'open', 'and does');
select is(pg_temp.since(), 'hold_released 14400 EUR applied', 'which is recorded');
select is(pg_temp.own(current_setting('t.o1')), null, 'an open bill nobody has to check is no decision of one''s own');

-- ── 4. the payment another person records from an amount on ──────────────
select pg_temp.setting('purchase.payment_checker_from_units', 100);
select is(pg_temp.refused('a1', pg_temp.pay_bill(current_setting('t.o1'), 1000)), '{}'::jsonb, 'alone, whoever approved the bill records its payment');
select is(pg_temp.since(), 'bill_paid 1000 EUR applied', 'which is recorded');
select pg_temp.second('co-owner');
select pg_temp.setting('purchase.single_approval_below_units', 1000);
select is(pg_temp.refused('a1', pg_temp.pay_bill(current_setting('t.o1'), 1000)),
  '{"code": "DKX11", "words": "another person than the approver records the payments of a payable this size",
    "detail": {"problem": "self", "who": ["Marc"], "more": 0}}'::jsonb,
  'with a co-owner it is refused, whatever amount one person may approve');
select is(pg_temp.own(current_setting('t.o1')) - 'offset_rule', '{"rule": null, "who": ["Marc"], "more": 0}'::jsonb, 'and the bill says so before it is tried');
select pg_temp.setting('purchase.payment_checker_from_units', 0);
select is(pg_temp.refused('a1', pg_temp.pay_bill(current_setting('t.o1'), 1000)), '{}'::jsonb, 'without that rule the owner pays it');
select is(pg_temp.since(), '', 'which is no exception');
select pg_temp.setting('purchase.payment_checker_from_units', 100);
select pg_temp.second('gone');
select is(pg_temp.refused('a1', pg_temp.pay_bill(current_setting('t.o1'), 1000)), '{}'::jsonb, 'alone again, the owner pays under the rule');
select is(pg_temp.since(), 'bill_paid 1000 EUR applied', 'and it is recorded');

-- ── 5. the amount is one of the business's own currency ─────────────────
-- a business that has recorded money keeps its currency: the guard is passed by, so that the documents turn foreign
create function pg_temp.business_in(p_currency text) returns void language plpgsql as $$
begin
  set local session_replication_role = replica;
  update public.workspaces set currency_code = p_currency where id = pg_temp.ws();
  set local session_replication_role = origin;
end;
$$;
-- what the owner is answered by [p_sql], undone again: done, or the code of the refusal
create function pg_temp.would(p_sql text) returns text language plpgsql as $$
begin
  perform pg_temp.as_user('a1', p_sql);
  raise exception 'done' using errcode = 'UNDO1';
exception when others then
  reset role;
  return case when sqlstate = 'UNDO1' then 'done' else sqlstate || case when sqlstate like 'DK%' then '' else ' ' || sqlerrm end end;
end;
$$;
-- the same step beside a co-owner while the business counts in euros, then in dollars (the document stays in euros, so it
-- is foreign with the same number), and in dollars once the owner is alone
create function pg_temp.measured(p_sql text) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.second('co-owner');
  v := pg_temp.would(p_sql);
  perform pg_temp.business_in('USD');
  v := v || ', ' || pg_temp.would(p_sql);
  perform pg_temp.second('gone');
  v := v || ', ' || pg_temp.would(p_sql);
  perform pg_temp.business_in('EUR');
  return v;
end;
$$;
select set_config('t.i9', pg_temp.invoice('2026-05'), true), set_config('t.c3', pg_temp.credit('AV-3', current_setting('t.o1')), true),
       set_config('t.p', pg_temp.as_user('a1', pg_temp.pay(1000))::text, true);
select pg_temp.setting('purchase.single_approval_below_units', 1000);
select is(pg_temp.measured(pg_temp.pay(1000)), 'done, DKX11, done', 'a claim: below the amount, foreign with the same number, foreign and alone');
select is(pg_temp.measured(pg_temp.reverse(current_setting('t.p')::jsonb ->> 'allocation_id')), 'done, DKX11, done', 'the reversal of its payment');
select is(pg_temp.measured(pg_temp.offset_by('t.i9')), 'done, DKX11, done', 'its offset');
-- a foreign document with its rate is compared at it: 7.00 at 1.1 are 7.70 dollars, below the 1,000 of the business
select pg_temp.business_in('USD');
select public.purchase_exchange_rate_write(pg_temp.ws(), current_setting('t.c3')::uuid, pg_temp.me(), jsonb_build_object('rate', '1.1', 'rate_date', '2026-05-01',
  'source', (select code from public.exchange_rate_sources where active order by sort_order limit 1)));
select pg_temp.business_in('EUR');
select is(pg_temp.measured(pg_temp.apply(current_setting('t.c3'))), 'done, done, done', 'a credit note, which has a rate');
select is(pg_temp.measured(pg_temp.pay_bill(current_setting('t.o1'), 1000)), 'DKX11, DKX11, done',
  'the payment the business wants another person to record: no amount lifts it, being alone does');
select pg_temp.second('co-owner');
select is(pg_temp.own(current_setting('t.claim')) ->> 'rule', 'limit', 'the claim says that the amount allows it');
select pg_temp.business_in('USD');
select is(pg_temp.own(current_setting('t.claim')), '{"rule": null, "offset_rule": null, "who": ["Marc"], "more": 0}'::jsonb, 'and in another currency that it waits');
select is((select jsonb_build_object('rule', s -> 'rule', 'may_set_limit', s -> 'may_set_limit')
             from pg_temp.as_user('a1', format('select public.purchase_decision_state_v1(%L, %L)', pg_temp.ws(), current_setting('t.c3'))) s),
  '{"rule": "limit", "may_set_limit": true}'::jsonb, 'while the page of the foreign credit note with a rate says that the amount allows it');
select pg_temp.business_in('EUR');
select pg_temp.hold(current_setting('t.o1'));
select is(pg_temp.measured(pg_temp.release(current_setting('t.o1'))), 'done, DKX11, done', 'the release of a held bill');

select * from finish();
rollback;
