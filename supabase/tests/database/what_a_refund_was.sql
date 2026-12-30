-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the business says a refund, a dispute or a fee of a payment provider was. Each record waits once, until a person says it: a credit note,
-- a refund recorded here, a fee or a sentence, and whether the customer owes the money again. A record the provider turns afterwards waits
-- again, and what was said before stays. Nothing is booked. Rolled back.
begin;
select plan(47);

create function pg_temp.u(n int) returns uuid language sql as $$ select ('00000000-0000-4000-8000-00015743' || lpad(n::text, 4, '0'))::uuid; $$;
-- the payment with the order [p_order], and its record with the number [p_number]
create function pg_temp.pay(p_order text) returns uuid language sql security definer as $$
  select id from public.payment_intents where order_id = p_order; $$;
create function pg_temp.rec(p_number text) returns uuid language sql security definer as $$
  select id from public.payment_adjustments where provider_number = p_number; $$;
-- one report of the provider
create function pg_temp.told(p_order text, p_kind text, p_number text, p_state text, p_cents bigint, p_day text default '2027-01-03') returns text
language sql security definer as $$
  select public.payment_adjustment_put_v1(pg_temp.pay(p_order), p_kind, p_number, p_state, p_cents, 'EUR', (p_day || 'T10:00:00Z')::timestamptz); $$;
create function pg_temp.act_as(p int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(p), 'role', 'authenticated')::text, true); $$;
-- the numbers of the records that wait, as the page of the business 101 reads them for the person [p]
create function pg_temp.waits(p int default 1) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.act_as(p);
  set local role authenticated;
  select string_agg(a.provider_number, ' ' order by a.provider_number collate "C") into v
    from jsonb_array_elements(public.payment_adjustments_v1(pg_temp.u(101))) i, jsonb_array_elements(i -> 'records') r
    join public.payment_adjustments a on a.id = (r ->> 'id')::uuid where (r ->> 'waits')::boolean;
  reset role;
  return v;
end $$;
-- what What needs you counts, and since when
create function pg_temp.needs(p int default 1) returns text language plpgsql as $$
declare v jsonb;
begin
  perform pg_temp.act_as(p);
  set local role authenticated;
  v := public.workspace_waiting_v1(pg_temp.u(101), '{reversals}') #> '{figures,reversals}';
  reset role;
  return (v ->> 'count') || coalesce(' since ' || ((v ->> 'since')::timestamptz at time zone 'UTC')::date, '');
end $$;
-- the person [p] says of the record with the number [p_number] what it was
create function pg_temp.say(p int, p_number text, p_what text, p_state text default 'done', p_owes text default 'no', p_sentence text default null,
  p_note uuid default null, p_refund uuid default null) returns jsonb language plpgsql as $$
declare v jsonb; v_id uuid := pg_temp.rec(p_number);
begin
  perform pg_temp.act_as(p);
  set local role authenticated;
  v := public.payment_adjustment_say_v1(v_id, p_what, p_state, p_note, p_refund, p_sentence, p_owes);
  reset role;
  return v;
end $$;
-- every answer to the record, the newest first
create function pg_temp.answers(p_number text) returns text language sql security definer as $$
  select string_agg(concat_ws(' ', s.what, s.sentence, s.owes), ', ' order by s.position desc) from public.payment_adjustment_answers s
   where s.adjustment_id = pg_temp.rec(p_number); $$;
create function pg_temp.mark(p_order text) returns text language sql security definer as $$
  select case when reversal_reviewed_at is null then 'waits' else 'looked at' end from public.payment_intents where order_id = p_order; $$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'answer' || n || '@example.test', '', now(), now(), now()
  from unnest(array[1, 2, 3, 4]) n;
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(101), 'Answered', 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"systemDate": true}'), (pg_temp.u(102), 'Another', 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3), '{}');
-- 1 the owner, 2 the payer, 4 another plain member; 3 owns the other business
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
       (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active'), (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active');
insert into public.payment_intents (workspace_id, member_id, provider, order_id, period, amount_cents, currency, status)
select pg_temp.u(101), pg_temp.u(202), 'stripe', o, '2026-12', 10000, 'EUR', 'created' from unnest(array['parts', 'dispute', 'old', 'fee', 'bare', 'heard']) o;
do $$ begin
  perform public.settle_online_payment('stripe', i.order_id, 'cap-' || i.order_id, 10000) from public.payment_intents i where i.workspace_id = pg_temp.u(101);
end $$;
-- a credit note of the payer (301) with a refund paid out (401) and one that waits for its approval (402), the invoice it credits (300), and a
-- credit note of somebody else (302)
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                             issuer_name, signature, kind, issued_at, vat_totals, parties, source, service_date, due_on, credit_of_invoice_id)
select pg_temp.u(v.id), pg_temp.u(101), pg_temp.u(v.m), pg_temp.u(201), v.number, 't', '[]', v.cents, 'EUR', 'P', 'Answered', 'O', 'sig', 'full', now(),
       '[]', '{}', 'standalone', current_date, current_date, pg_temp.u(v.of) -- utc-date: the days of these invoices decide nothing here
  from (values (300, 202, 'A-1', 5000, null), (301, 202, 'A-2', -5000, 300), (303, 204, 'A-3', 5000, null), (302, 204, 'A-4', -5000, 303)) v(id, m, number, cents, of);
insert into public.credit_note_refunds (id, workspace_id, invoice_id, member_id, amount_cents, paid_at, way, status, by_name)
values (pg_temp.u(401), pg_temp.u(101), pg_temp.u(301), pg_temp.u(202), 2000, now(), 'transfer', 'confirmed', 'O'),
       (pg_temp.u(402), pg_temp.u(101), pg_temp.u(301), pg_temp.u(202), 500, now(), 'transfer', 'pending', 'O');

-- ── two part refunds ─────────────────────────────────────────────────────
do $$ begin
  perform pg_temp.told('parts', 'refund', 're_1', 'done', 2000);
  perform pg_temp.told('parts', 'refund', 're_2', 'done', 3000, '2027-01-09');
  perform pg_temp.told('parts', 'refund', 're_0', 'failed', 100);
end $$;
select is(pg_temp.waits() || ' / ' || pg_temp.needs(), 're_1 re_2 / 2 since 2027-01-03',
  'two part refunds wait as two, since the oldest day; one that failed waits for nothing');
do $$ begin perform pg_temp.say(1, 're_1', 'credit_note', p_note => pg_temp.u(301)); end $$;
select is(pg_temp.waits() || ' / ' || pg_temp.needs(), 're_2 / 1 since 2027-01-09', 'one said leaves one');
select is(pg_temp.mark('parts'), 'waits', 'a released app lists the payment while a part of it waits');
do $$ begin perform pg_temp.say(1, 're_2', 'credit_note', p_note => pg_temp.u(301)); end $$;
select is(coalesce(pg_temp.waits(), 'nothing') || ' / ' || pg_temp.needs(), 'nothing / 0', 'several records may name the same credit note');
select is(pg_temp.mark('parts'), 'looked at', 'and for a released app the payment is looked at');
do $$ begin perform pg_temp.told('parts', 'refund', 're_3', 'done', 1000, '2027-01-12'); end $$;
select is(pg_temp.waits() || ' ' || pg_temp.mark('parts'), 're_3 waits', 'a further refund waits, for a released app too');
do $$ begin perform pg_temp.say(1, 're_3', 'words', p_sentence => 'agreed on the phone', p_owes => 'undecided'); end $$;
select is(pg_temp.waits() || ' ' || pg_temp.mark('parts'), 're_3 waits', 'not decided yet keeps the record waiting');
do $$ begin perform pg_temp.say(1, 're_3', 'words', p_sentence => ' agreed on the phone ', p_owes => 'yes'); perform pg_temp.say(1, 're_3', 'words', p_sentence => 'agreed on the phone', p_owes => 'yes'); end $$;
select is(pg_temp.answers('re_3'), 'words agreed on the phone yes, words agreed on the phone undecided', 'an answer is changed by a new one, the earlier one stays, and the same one again adds nothing');
select is(coalesce(pg_temp.waits(), 'nothing'), 'nothing', 'and it waits no longer');
do $$ begin perform pg_temp.say(1, 're_3', 'refund', p_refund => pg_temp.u(401)); end $$;
select is((select string_agg(concat_ws(' ', a ->> 'what', a ->> 'refund_cents', a ->> 'said_by'), ', ' order by o)
             from jsonb_array_elements(public.payment_adjustments_v1(pg_temp.u(101), pg_temp.pay('parts')) #> '{0,records}') r,
                  jsonb_array_elements(r -> 'answers') with ordinality x(a, o) where r ->> 'id' = pg_temp.rec('re_3')::text and o = 1),
  'refund 2000 ' || pg_temp.u(201), 'the page reads what it was and who said it');
select is((select jsonb_path_query_array(public.payment_adjustments_v1(pg_temp.u(101), pg_temp.pay('parts')), '$[0].choices.credit_notes[*].number')
         || jsonb_path_query_array(public.payment_adjustments_v1(pg_temp.u(101), pg_temp.pay('parts')), '$[0].choices.refunds[*].cents')), '["A-2", 2000]'::jsonb,
  'to choose from are the credit notes and the paid refunds of this customer');
do $$ begin delete from public.credit_note_refunds where id = pg_temp.u(401); end $$;
select is(pg_temp.waits(), 're_3', 'a refund that is gone names nothing any more: the record waits again');
do $$ begin perform pg_temp.say(1, 're_3', 'fee', p_owes => null); end $$;

-- ── a dispute that turns ─────────────────────────────────────────────────
do $$ begin perform pg_temp.told('dispute', 'dispute', 'dp_1', 'open', 10000); end $$;
select is(pg_temp.waits(), 'dp_1', 'an open dispute waits');
do $$ begin perform pg_temp.say(1, 'dp_1', 'words', 'open', 'undecided', 'the class took place'); perform pg_temp.told('dispute', 'dispute', 'dp_1', 'won', 10000); end $$;
select is(coalesce(pg_temp.waits(), 'nothing'), 'nothing', 'a dispute that was said and is then won waits no longer');
do $$ begin perform pg_temp.told('dispute', 'dispute', 'dp_1', 'lost', 10000); end $$;
select is(pg_temp.waits() || ' ' || pg_temp.mark('dispute'), 'dp_1 waits', 'one that is then lost waits again');
do $$ begin perform pg_temp.say(1, 'dp_1', 'words', 'lost', 'yes', 'the bank decided'); end $$;
select is(coalesce(pg_temp.waits(), 'nothing') || ' / ' || pg_temp.answers('dp_1'), 'nothing / words the bank decided yes, words the class took place undecided',
  'it is said anew, and what was said before stays readable');
do $$ begin perform pg_temp.told('dispute', 'dispute', 'dp_1', 'won', 10000); perform pg_temp.told('dispute', 'dispute', 'dp_1', 'lost', 10000); end $$;
select is(pg_temp.waits(), 'dp_1', 'an answer given before the provider turned the record twice does not count either');

-- ── a fee ────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.told('fee', 'fee', 'txn_1', 'done', 1500); end $$;
select is(pg_temp.waits(), 'dp_1 txn_1', 'a fee waits although the payment stands');
do $$ begin perform pg_temp.say(1, 'txn_1', 'fee', p_owes => null); perform pg_temp.say(1, 'dp_1', 'words', 'lost', 'no', 'goodwill'); end $$;
select is(coalesce(pg_temp.waits(), 'nothing'), 'nothing', 'it is said without a question about the customer');

-- ── a released app ───────────────────────────────────────────────────────
do $$ begin
  perform public.mark_payment_reversed('stripe', 'old', 'charge.dispute.created');
  perform pg_temp.told('old', 'refund', 're_o', 'done', 700);
end $$;
select is(pg_temp.needs(), '2 since ' || least(((now() at time zone 'UTC')::date), date '2027-01-03'), 'a report without a number waits like any other');
do $$ begin perform pg_temp.act_as(1); perform public.review_payment_reversal_v1(pg_temp.pay('old')); end $$;
select is(pg_temp.needs() || ' ' || pg_temp.answers('re_o') || ' ' || pg_temp.mark('old'), '0 earlier_app looked at',
  'an earlier app looks at the payment: each waiting record says so and waits no longer');
do $$ begin perform pg_temp.told('old', 'dispute', 'dp_o', 'won', 900); perform pg_temp.told('old', 'dispute', 'dp_o', 'lost', 900); end $$;
select is(coalesce(pg_temp.waits(), 'nothing') || ' / ' || pg_temp.answers('dp_o'), 'nothing / earlier_app',
  'the number that takes the place of a report without one keeps what was said of it');

-- ── an open page hears of it ─────────────────────────────────────────────
-- The apps hear of a change of the payment's row, and of no other: whether [p_sql] writes it.
create temp table heard (intent uuid);
create function pg_temp.hears() returns trigger language plpgsql security definer as $$ begin insert into heard values (new.id); return null; end $$;
create trigger zz_heard after update on public.payment_intents for each row execute function pg_temp.hears();
create function pg_temp.follows(p_sql text) returns text language plpgsql as $$
begin
  delete from heard;
  execute p_sql;
  return case when exists (select 1 from heard) then 'heard' else 'silent' end;
end $$;
insert into public.credit_note_refunds (id, workspace_id, invoice_id, member_id, amount_cents, paid_at, way, status, by_name)
values (pg_temp.u(403), pg_temp.u(101), pg_temp.u(301), pg_temp.u(202), 700, now(), 'transfer', 'confirmed', 'O');
do $$ begin perform pg_temp.told('heard', 'refund', 're_h1', 'done', 2000); end $$;
select is(concat_ws(' ', pg_temp.follows($$select pg_temp.told('heard', 'refund', 're_h2', 'done', 3000)$$),
                         pg_temp.follows($$select pg_temp.told('heard', 'fee', 'txn_h', 'done', 150)$$),
                         pg_temp.follows($$select pg_temp.told('heard', 'dispute', 'dp_h', 'open', 1000)$$),
                         pg_temp.follows($$select pg_temp.told('heard', 'dispute', 'dp_h', 'won', 1000)$$),
                         pg_temp.follows($$select pg_temp.told('heard', 'dispute', 'dp_h', 'won', 1000)$$)), 'heard heard heard heard silent',
  'a second refund, a fee, a dispute and its end each reach an open page; the same report again does not');
select is(concat_ws(' ', pg_temp.follows($$select pg_temp.say(1, 're_h1', 'refund', p_refund => pg_temp.u(403))$$),
                         pg_temp.follows($$select pg_temp.say(1, 're_h1', 'refund', p_refund => pg_temp.u(403))$$),
                         pg_temp.follows($$select pg_temp.say(1, 're_h2', 'words', p_sentence => 'told nobody')$$),
                         pg_temp.follows($$delete from public.credit_note_refunds where id = pg_temp.u(403)$$)), 'heard silent heard heard',
  'so does each answer while others wait, and a refund that goes from under its answer; the same answer again does not');
select ok(not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename like 'payment_adjustment%')
      and (select to_jsonb(i)::text from public.payment_intents i where order_id = 'heard') !~ 'told nobody|owes',
  'the row the customer hears of carries no answer, and the answers themselves are published to nobody');
drop trigger zz_heard on public.payment_intents;
do $$ begin perform pg_temp.say(1, 're_h1', 'fee', p_owes => null); perform pg_temp.say(1, 'txn_h', 'fee', p_owes => null); end $$;

-- ── what is refused ──────────────────────────────────────────────────────
do $$ begin perform pg_temp.told('bare', 'refund', 're_b', 'done', 2000); perform pg_temp.told('bare', 'refund', 're_f', 'failed', 2000); end $$;
select throws_ok($$select pg_temp.say(2, 're_b', 'fee', p_owes => null)$$, 'DKN01', null, 'the customer does not say what it was');
select throws_ok($$select pg_temp.say(3, 're_b', 'fee', p_owes => null)$$, 'DKN01', null, 'nor does the owner of another business');
select throws_ok($$select pg_temp.say(1, 're_b', 'fee', 'open', null)$$, 'DKW02', null, 'a record the provider changed meanwhile is not answered');
select throws_ok($$select pg_temp.say(1, 're_f', 'fee', 'failed', null)$$, 'DK409', null, 'a refund that failed asks for nothing');
select throws_ok($$select pg_temp.say(1, 're_b', 'credit_note', p_note => pg_temp.u(302))$$, 'DK409', null, 'the credit note of another customer is refused');
select throws_ok($$select pg_temp.say(1, 're_b', 'credit_note', p_note => pg_temp.u(300))$$, 'DK409', null, 'an invoice is no credit note');
select throws_ok($$select pg_temp.say(1, 're_b', 'refund', p_refund => pg_temp.u(402))$$, 'DK409', null, 'a refund that waits for its approval is none yet');
select throws_ok($$select pg_temp.say(1, 're_b', 'words', p_sentence => '  ')$$, 'DK409', null, 'a sentence is required where nothing else is named');
select throws_ok($$select pg_temp.say(1, 're_b', 'words', p_sentence => 'x', p_owes => null)$$, 'DK409', null, 'whether the customer owes the money again is never assumed');
select throws_ok($$select pg_temp.say(1, 're_b', 'fee', p_owes => 'yes')$$, 'DK409', null, 'a fee is not owed by the customer');
create function pg_temp.why(p_note uuid, p_refund uuid) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.say(1, 're_b', case when p_note is null then 'refund' else 'credit_note' end, p_note => p_note, p_refund => p_refund);
  return 'taken';
exception when others then
  get stacked diagnostics v = pg_exception_detail;
  return v;
end $$;
select is(pg_temp.why(pg_temp.u(302), null) || ' ' || pg_temp.why(null, pg_temp.u(499)), 'document_gone document_gone', 'a document that is not there is named as the reason');
select is(coalesce(pg_temp.answers('re_b'), 'none') || ' ' || pg_temp.waits(), 'none re_b', 'what was refused left nothing');

-- ── who reads what ───────────────────────────────────────────────────────
create function pg_temp.page(p int, p_order text) returns jsonb language plpgsql as $$
declare v jsonb; v_id uuid := pg_temp.pay(p_order);
begin
  perform pg_temp.act_as(p);
  set local role authenticated;
  v := public.payment_adjustments_v1(pg_temp.u(101), v_id);
  reset role;
  return v;
end $$;
select is((select concat_ws(' ', jsonb_array_length(v #> '{0,records}'), v #>> '{0,finances}', jsonb_path_query_array(v, '$[0].records[*].answers[*]'),
                            coalesce(v #>> '{0,choices}', 'none')) from pg_temp.page(2, 'parts') v), '4 false [] none',
  'the customer reads the records of the own payment, not who decided nor the sentence');
select is(jsonb_array_length(pg_temp.page(4, 'parts')) + jsonb_array_length(pg_temp.page(3, 'parts')), 0, 'another member and another business read nothing');
select is(coalesce(pg_temp.waits(2), 'nothing') || ' ' || coalesce(pg_temp.needs(2), 'nothing'), 'nothing nothing', 'nothing waits for the customer');
create function pg_temp.seen(p int) returns int language plpgsql as $$
declare v int;
begin
  perform pg_temp.act_as(p); set local role authenticated; select count(*) into v from public.payment_adjustment_answers; reset role; return v;
end $$;
select is(pg_temp.seen(2) || ' ' || pg_temp.seen(3) || ' ' || (pg_temp.seen(1) > 5), '0 0 true', 'the answers are read by the finances only');
select ok(not has_table_privilege('authenticated', 'public.payment_adjustment_answers', 'insert, update, delete')
      and not has_function_privilege('anon', 'public.payment_adjustment_say_v1(uuid, text, text, uuid, uuid, text, text)', 'execute')
      and not has_function_privilege('anon', 'public.payment_adjustments_v1(uuid, uuid, boolean)', 'execute')
      and exists (select 1 from pg_policies where tablename = 'payment_adjustment_answers' and policyname = 'mcp_delegated_deny' and permissive = 'RESTRICTIVE'),
  'only the function writes an answer, and an assistant reads none, as of the payment');

-- ── a business at rest, a customer who is erased ─────────────────────────
do $$ begin perform set_config('deskilo.at_rest', '', true); insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.u(101), 'moving_away'); end $$;
select throws_ok($$select pg_temp.say(1, 're_b', 'words', p_sentence => 'x')$$, null, null, 'a business at rest takes no answer');
do $$ begin delete from public.businesses_at_rest where workspace_id = pg_temp.u(101); perform set_config('deskilo.at_rest', '', true); perform pg_temp.act_as(2);
  perform public.erase_my_membership(pg_temp.u(101)); end $$;
select is(pg_temp.waits(), 're_b', 'the payment of an erased customer still waits for the business');
do $$ begin perform pg_temp.say(1, 're_b', 'credit_note', p_note => pg_temp.u(301)); end $$;
select is(coalesce(pg_temp.waits(), 'nothing'), 'nothing', 'and is said what it was');
select is((select count(*)::int from public.ledger_entries where workspace_id = pg_temp.u(101)), 6, 'nothing was booked but the six payments');

-- ── a test business on a chosen date ─────────────────────────────────────
insert into public.workspace_clocks (workspace_id, chosen_at, stands_at, set_by) values (pg_temp.u(101), '2031-01-31 16:30+01', '2031-01-31 16:30+01', pg_temp.u(1));
select set_config('deskilo.clock', '', true);
do $$ begin perform pg_temp.told('parts', 'refund', 're_9', 'done', 100); perform pg_temp.say(1, 're_9', 'words', p_sentence => 'on the chosen date', p_owes => 'no'); end $$;
select is((select to_char(max(said_at), 'YYYY-MM-DD') from public.payment_adjustment_answers)
  || ' ' || (select to_char(reversal_reviewed_at, 'YYYY-MM-DD') from public.payment_intents where id = pg_temp.pay('parts')), '2031-01-31 2031-01-31',
  'an answer and the mark of released apps carry the date the business chose');
select * from finish();
rollback;
