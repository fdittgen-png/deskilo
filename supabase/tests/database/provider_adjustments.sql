-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Each refund and each dispute a payment provider reports is one record of its payment, known by the provider's own
-- number: reported in any order and as often as the provider likes, it stays one. The payment stays reversed while one
-- of them took or holds money, and stands again when none does. A record may come before its payment. Nothing is
-- booked. Rolled back.
begin;
select plan(58);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00005743' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(p uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
$$;
-- the payment with the order [p_order]
create function pg_temp.pay(p_order text) returns uuid language sql security definer as $$
  select id from public.payment_intents where order_id = p_order;
$$;
-- every record of the payment [p_order], as "kind number state amount currency", in the order of the numbers
create function pg_temp.kept(p_order text) returns text language sql security definer as $$
  select string_agg(concat_ws(' ', kind, coalesce(provider_number, '-'), state, coalesce(amount_cents::text, '?'), currency), ', '
                    order by kind collate "C", provider_number collate "C" nulls first)
    from public.payment_adjustments where intent_id = pg_temp.pay(p_order);
$$;
create function pg_temp.state(p_order text) returns text language sql as $$
  select status || ' ' || coalesce(reversal_reason, '-') from public.payment_intents where order_id = p_order;
$$;
-- one report of the provider
create function pg_temp.said(p_order text, p_kind text, p_number text, p_state text, p_cents bigint, p_currency text default 'EUR')
returns text language sql as $$
  select public.payment_adjustment_put_v1(pg_temp.pay(p_order), p_kind, p_number, p_state, p_cents, p_currency,
                                          '2026-12-01T10:00:00Z'::timestamptz, 'requested_by_customer');
$$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'adjust' || n || '@example.test', '', now(), now(), now() from unnest(array[1, 2, 3, 4]) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
values (pg_temp.u(101), 'Adjusted', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1)),
       (pg_temp.u(102), 'Another', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3));
-- 1 the owner, 2 the payer, 4 another plain member; 3 owns the other business
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
       (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active'),
       (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active');
insert into public.payment_intents (workspace_id, member_id, provider, order_id, period, amount_cents, currency, status)
select pg_temp.u(101), pg_temp.u(202), 'stripe', o, '2026-12', 10000, 'EUR', 'created'
  from unnest(array['parts', 'early', 'won', 'lost', 'two', 'old', 'olddispute', 'bare', 'anew', 'alone', 'whole', 'both', 'again', 'back']) o
union all select pg_temp.u(101), pg_temp.u(202), 'paypal', 'ended', '2026-12', 10000, 'EUR', 'created'
union all select pg_temp.u(102), pg_temp.u(203), 'mollie', 'other', '2026-12', 10000, 'EUR', 'created'
union all select pg_temp.u(102), pg_temp.u(203), 'stripe', 'twin', '2026-12', 10000, 'EUR', 'created';
do $$ begin
  perform public.settle_online_payment(i.provider, i.order_id, 'cap-' || i.order_id, 10000)
     from public.payment_intents i where i.workspace_id in (pg_temp.u(101), pg_temp.u(102)) and i.order_id <> 'early';
end $$;

-- ── 20 and 30 of 100 ─────────────────────────────────────────────────────
do $$ begin
  perform pg_temp.said('parts', 'refund', 're_2', 'done', 3000);
  perform pg_temp.said('parts', 'refund', 're_1', 'done', 2000);
  perform pg_temp.said('parts', 'refund', 're_2', 'open', 3000);
  perform pg_temp.said('parts', 'refund', 're_1', 'done', 2000);
end $$;
select is(pg_temp.kept('parts'), 'refund re_1 done 2000 EUR, refund re_2 done 3000 EUR',
  '20 and 30, reported in the wrong order and each twice: two records, 50');
select is((select sum(amount_cents)::int from public.payment_adjustments where intent_id = pg_temp.pay('parts')), 5000,
  'together they are 50');
select is(pg_temp.state('parts'), 'reversed refund 30.00 EUR', 'the payment is reversed as released apps read it, with the first reason');
do $$ begin perform pg_temp.said('parts', 'refund', 're_1', 'failed', 2000); end $$;
select is(pg_temp.kept('parts') || ' / ' || split_part(pg_temp.state('parts'), ' ', 1),
  'refund re_1 failed 2000 EUR, refund re_2 done 3000 EUR / reversed', 'one refund fails: the other one still holds money');
do $$ begin perform pg_temp.said('parts', 'refund', 're_2', 'failed', 3000); end $$;
select is(pg_temp.state('parts'), 'captured refund 30.00 EUR', 'every refund failed: the payment stands again and the first reason stays readable');
do $$ begin perform pg_temp.said('parts', 'refund', 're_3', 'done', 700, 'USD'); end $$;
select is((select string_agg(currency || ' ' || amount_cents, ', ' order by currency) from
            (select currency, sum(amount_cents) as amount_cents from public.payment_adjustments
              where intent_id = pg_temp.pay('parts') and state = 'done' group by currency) s), 'USD 700',
  'an amount in another currency is kept with its currency');

-- ── before its payment ───────────────────────────────────────────────────
select is(pg_temp.said('early', 'refund', 're_early', 'done', 2000), 'created', 'a refund before its payment is kept at once');
select is(pg_temp.kept('early') || ' / ' || pg_temp.state('early'), 'refund re_early done 2000 EUR / created -',
  'the record is there and the payment still waits');
do $$ begin
  perform public.settle_online_payment('stripe', 'early', 'cap-early', 10000);
  perform public.settle_online_payment('stripe', 'early', 'cap-early', 10000);
end $$;
select is(pg_temp.state('early'), 'reversed refund 20.00 EUR', 'the payment arrives and joins its refund');
select is((select count(*)::int || ' ' || max(l.amount_cents) from public.ledger_entries l
             join public.payment_intents i on i.ledger_entry_id = l.id where i.order_id = 'early'), '1 10000',
  'the payment is in the ledger once and whole: the refund did not swallow it');

-- ── disputes ─────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.said('won', 'dispute', 'dp_won', 'open', 10000); end $$;
select is(pg_temp.state('won'), 'reversed chargeback 100.00 EUR', 'an open dispute holds the money');
select pg_temp.act_as(pg_temp.u(1));
do $$ begin perform public.review_payment_reversal_v1(pg_temp.pay('won')); end $$;
do $$ begin
  perform pg_temp.said('won', 'fee', 'txn_1', 'done', 1500);
  perform pg_temp.said('won', 'dispute', 'dp_won', 'won', 10000);
  perform pg_temp.said('won', 'dispute', 'dp_won', 'open', 10000);
end $$;
select is(pg_temp.kept('won') || ' / ' || split_part(pg_temp.state('won'), ' ', 1),
  'dispute dp_won won 10000 EUR, fee txn_1 done 1500 EUR / captured',
  'a dispute that is won ends as won and the payment stands again; its fee is a record of its own and holds nothing');
select ok((select reversal_reviewed_at is not null from public.payment_intents where order_id = 'won'),
  'what a person had marked as looked at stays marked');
do $$ begin
  perform pg_temp.said('lost', 'dispute', 'dp_lost', 'lost', 10000);
  perform pg_temp.said('lost', 'dispute', 'dp_lost', 'open', 10000);
end $$;
select is(pg_temp.kept('lost') || ' / ' || split_part(pg_temp.state('lost'), ' ', 1),
  'dispute dp_lost lost 10000 EUR / reversed', 'a dispute that is lost stays lost, whatever older report still comes');
do $$ begin
  perform pg_temp.said('two', 'dispute', 'dp_a', 'open', 4000);
  perform pg_temp.said('two', 'dispute', 'dp_b', 'open', 6000);
  perform pg_temp.said('two', 'dispute', 'dp_a', 'won', 4000);
end $$;
select is(pg_temp.kept('two') || ' / ' || split_part(pg_temp.state('two'), ' ', 1),
  'dispute dp_a won 4000 EUR, dispute dp_b open 6000 EUR / reversed', 'two disputes on one payment: one is won, the other still holds money');
do $$ begin perform pg_temp.said('ended', 'dispute', 'PP-D-1', 'ended', 10000); end $$;
select is(split_part(pg_temp.state('ended'), ' ', 1), 'reversed', 'a dispute that ended without a reported outcome is never taken as won');
do $$ begin perform pg_temp.said('ended', 'dispute', 'PP-D-1', 'lost', 10000); end $$;
select is(pg_temp.kept('ended'), 'dispute PP-D-1 lost 10000 EUR', 'between two final states the one read last wins');

-- ── the functions delivered before ───────────────────────────────────────
select is(public.mark_payment_reversed('stripe', 'old', 'charge.refunded 20.00 EUR'), 'reversed', 'a report without a number answers as before');
do $$ begin perform public.mark_payment_reversed('stripe', 'old', 'charge.refunded 50.00 EUR'); end $$;
select is(pg_temp.kept('old') || ' / ' || pg_temp.state('old'), 'refund - done ? / reversed charge.refunded 20.00 EUR',
  'it is one record, its amount not reported');
do $$ begin
  perform pg_temp.said('old', 'refund', 're_9', 'done', 2000);
  perform pg_temp.said('old', 'refund', 're_10', 'done', 3000);
end $$;
select is(pg_temp.kept('old'), 'refund re_10 done 3000 EUR, refund re_9 done 2000 EUR',
  'the first number of its kind takes that record over, the next one is a record of its own');
do $$ begin
  perform public.mark_payment_reversed('stripe', 'old', 'charge.refunded 50.00 EUR');
  perform public.mark_payment_reversed('stripe', 'olddispute', 'charge.dispute.created 100.00 EUR');
end $$;
select is(pg_temp.kept('old'), 'refund re_10 done 3000 EUR, refund re_9 done 2000 EUR', 'a report without a number adds nothing beside the numbers');
select is(pg_temp.kept('olddispute'), 'dispute - open ?', 'a dispute without a number is open');
select is(public.mark_payment_reversed('stripe', 'nobody', 'charge.refunded'), null, 'an unknown payment answers nothing');

-- ── a payment that is reversed anew ─────────────────────────────────────
do $$ begin
  perform pg_temp.said('anew', 'dispute', 'dp_n1', 'open', 2000);
  perform public.review_payment_reversal_v1(pg_temp.pay('anew'));
end $$;
select set_config('t.waits', (public.workspace_waiting_v1(pg_temp.u(101)) #>> '{figures,reversals,count}'), true);
do $$ begin perform pg_temp.said('anew', 'dispute', 'dp_n1', 'won', 2000); end $$;
select ok((select reversal_reviewed_at is not null and status = 'captured' from public.payment_intents where order_id = 'anew'),
  'the mark stays while the payment stands again');
do $$ begin
  update public.payment_intents set reversed_at = now() - make_interval(days => 9) where order_id = 'anew';
  perform pg_temp.said('anew', 'dispute', 'dp_n2', 'open', 3000);
end $$;
select is((select concat_ws(' ', status, reversal_reason, coalesce(reversal_reviewed_at::text, 'waits'), reversed_at = now())
             from public.payment_intents where order_id = 'anew'), 'reversed chargeback 30.00 EUR waits t',
  'a second dispute after a won one reverses the payment anew: its own reason and day, and nobody looked at it yet');
select is((public.workspace_waiting_v1(pg_temp.u(101)) #>> '{figures,reversals,count}')::int, current_setting('t.waits')::int + 1,
  'it is counted among what waits for a person');
do $$ begin
  perform public.review_payment_reversal_v1(pg_temp.pay('anew'));
  perform pg_temp.said('anew', 'refund', 're_n3', 'done', 500);
end $$;
select ok((select reversal_reviewed_at is null and reversal_reason = 'chargeback 30.00 EUR' from public.payment_intents where order_id = 'anew'),
  'while it stays reversed the reason stays; the further refund waits for a person, so the mark goes');

-- ── a record without a number is not let go by a number that holds nothing ──
do $$ begin
  perform public.mark_payment_reversed('stripe', o, 'charge.refunded 20.00 EUR') from unnest(array['alone', 'whole', 'both']) o;
  perform pg_temp.said('alone', 'refund', 're_a1', 'failed', 700);
end $$;
select is(pg_temp.kept('alone') || ' / ' || split_part(pg_temp.state('alone'), ' ', 1), 'refund - done ?, refund re_a1 failed 700 EUR / reversed',
  'a failed refund reported alone stands beside it: the payment stays reversed');
do $$ begin perform pg_temp.said('alone', 'refund', 're_a2', 'open', 2000); end $$;
select is(pg_temp.kept('alone'), 'refund re_a1 failed 700 EUR, refund re_a2 open 2000 EUR', 'a refund that holds money takes it over');
do $$ begin
  perform public.payment_adjustment_put_v1(pg_temp.pay('whole'), 'refund', 're_w1', 'failed', 2000, 'EUR', p_whole_list_no_other_holds => true);
end $$;
select is(pg_temp.kept('whole') || ' / ' || split_part(pg_temp.state('whole'), ' ', 1), 'refund re_w1 failed 2000 EUR / captured',
  'the same failed refund as the only one of the provider''s complete list settles it: the payment stands again');
do $$ begin
  perform public.payment_adjustment_put_v1(pg_temp.pay('both'), 'refund', n, 'failed', 1000, 'EUR', p_whole_list_no_other_holds => true)
     from unnest(array['re_b1', 're_b2']) n;
end $$;
select is(pg_temp.kept('both') || ' / ' || split_part(pg_temp.state('both'), ' ', 1),
  'refund re_b1 failed 1000 EUR, refund re_b2 failed 1000 EUR / captured',
  'two failed refunds in a complete list settle it too: nothing in the list holds money');

-- ── a report without a number is never lost ─────────────────────────────
do $$ begin perform pg_temp.said('again', 'dispute', 'dp_g1', 'won', 2000); end $$;
select is(public.mark_payment_reversed('stripe', 'again', 'charge.dispute.created 20.00 EUR'), 'reversed',
  'a dispute without a number after a won one reverses the payment again');
select is(pg_temp.kept('again'), 'dispute - open ?, dispute dp_g1 won 2000 EUR', 'it is one record more, its amount not reported');
do $$ begin perform pg_temp.said('again', 'dispute', 'dp_g1', 'open', 2000); end $$;
select is(pg_temp.kept('again') || ' / ' || split_part(pg_temp.state('again'), ' ', 1), 'dispute - open ?, dispute dp_g1 won 2000 EUR / reversed',
  'an older word about the won one does not take it over');
do $$ begin
  perform pg_temp.said('back', 'dispute', 'dp_b1', 'won', 2000);
  perform public.mark_payment_reversed('stripe', 'back', 'charge.dispute.created 20.00 EUR');
  perform pg_temp.said('back', 'dispute', 'dp_b1', 'lost', 2000);
end $$;
select is(pg_temp.kept('back') || ' / ' || split_part(pg_temp.state('back'), ' ', 1), 'dispute dp_b1 lost 2000 EUR / reversed',
  'the known number that holds money again is that report: one record, not two');

-- ── what the recovery asks ───────────────────────────────────────────────
update public.payment_adjustments set first_reported_at = now() - make_interval(days => 200)
 where intent_id in (pg_temp.pay('anew'), pg_temp.pay('alone'), pg_temp.pay('again'));
create function pg_temp.due() returns text language sql as $$
  select string_agg(i.order_id, ' ' order by i.order_id collate "C") from public.payment_reconciliation_due(pg_temp.u(101), true) d
    join public.payment_intents i on i.id = d.intent_id;
$$;
create function pg_temp.asked_at() returns text language sql as $$
  select coalesce(max(s.last_attempt_at)::text, 'never') || coalesce(max(c.last_checked_at)::text, '') || count(distinct s.workspace_id)
    from public.payment_reconciliation_state s left join public.payment_reconciliation_checks c using (workspace_id)
   where s.workspace_id = pg_temp.u(101);
$$;
-- what a payment-reconcile delivered before is handed: every order and the names it is told of it
create function pg_temp.old_claim() returns text language sql as $$
  select coalesce(string_agg(e ->> 'order_id' || case when e ?| array['ask', 'capture_id'] then ' more' else '' end, ' '), 'nothing')
    from public.payment_reconciliation_claim_v1(p_lease_seconds => 1, p_run_started => clock_timestamp() + make_interval(secs => 5), p_limit => 50) c
    cross join lateral jsonb_array_elements(c.intents) e;
$$;
update public.payment_intents set status = 'captured' where order_id = 'two';
select is(pg_temp.old_claim() || ' ' || pg_temp.asked_at(), 'nothing never0',
  'a recovery delivered before is handed no payment with an open dispute, captured or reversed, and no trace is left of its call');
update public.payment_intents set status = 'reversed' where order_id = 'two';
select is(pg_temp.due(), 'olddispute two', 'the recovery asks again for what is still open, and for nothing else');
do $$
declare v record;
begin
  select * into v from public.payment_reconciliation_claim_v1(60, clock_timestamp() + make_interval(secs => 5), 50, p_with_adjustments => true);
  perform set_config('t.claim', (select string_agg(concat_ws(' ', e ->> 'order_id', e ->> 'ask', e ->> 'capture_id'), ', ' order by e ->> 'order_id')
                                   from jsonb_array_elements(v.intents) e), true);
  perform public.payment_reconciliation_finish_v1(v.workspace_id, v.lease_token,
    jsonb_build_object('read_items', (select jsonb_agg(jsonb_build_object('intent', e ->> 'id')) from jsonb_array_elements(v.intents) e)));
end $$;
select is(current_setting('t.claim'), 'olddispute adjustments cap-olddispute, two adjustments cap-two', 'the claim says what it asks and the payment''s number');
select is(pg_temp.due(), null, 'what was just asked waits its turn');
update public.payment_adjustments set first_reported_at = now() - make_interval(days => 200) where intent_id = pg_temp.pay('two');
delete from public.payment_reconciliation_checks where workspace_id = pg_temp.u(101);
select is(pg_temp.due(), 'olddispute', 'an open dispute is not asked for without end');
select set_config('t.asked', pg_temp.asked_at(), true);
select is(pg_temp.old_claim() || ' ' || pg_temp.asked_at(), 'nothing ' || current_setting('t.asked'),
  'the time of the last question stays as it was, so the next recovery asks at its turn');
insert into public.payment_intents (workspace_id, member_id, provider, order_id, period, amount_cents, currency, status, created_at)
values (pg_temp.u(101), pg_temp.u(202), 'stripe', 'waiting', '2026-12', 10000, 'EUR', 'created', now() - make_interval(days => 3));
select is(pg_temp.old_claim(), 'waiting', 'an attempt that is still open is handed to it as before, with the names it knew');

-- ── what is refused ──────────────────────────────────────────────────────
select throws_ok(format('select public.payment_adjustment_put_v1(%L, ''refund'', ''re_9'', ''done'')', pg_temp.pay('two')), 'DK409', null,
  'a number of one payment is never written on another');
select throws_ok(format('select public.payment_adjustment_put_v1(%L, ''refund'', '' '', ''done'')', pg_temp.pay('two')), 'DK409', null,
  'a report without the provider''s number is refused');
select throws_ok('select public.payment_adjustment_put_v1(gen_random_uuid(), ''refund'', ''re_x'', ''done'')', 'DK409', null,
  'a payment nobody knows is refused');
select throws_ok(format('select public.payment_adjustment_put_v1(%L, ''refund'', ''re_x'', ''won'')', pg_temp.pay('two')), '23514', null,
  'a refund has no state of a dispute');
update public.payment_intents set provider_transaction_id = 'txn_pay' where order_id = 'bare';
do $$ begin perform pg_temp.said('bare', 'fee', 'txn_pay', 'done', 50); end $$;
select is(pg_temp.kept('bare') || pg_temp.state('bare'), null, 'the fee that stands on the payment is not written a second time');
do $$ begin perform public.payment_adjustment_put_v1(pg_temp.pay('bare'), 'refund', 're_words', 'open', 5, 'eur', null, 'a sentence with a name'); end $$;
select is((select currency || coalesce(reason, ' no reason') from public.payment_adjustments where provider_number = 're_words'), 'EUR no reason',
  'only a word is kept as the reason, never a sentence');

-- ── the same number in two businesses ────────────────────────────────────
select lives_ok($$select pg_temp.said('twin', 'refund', 're_9', 'done', 900)$$, 'a number another business has a record of is no obstacle');
select is(pg_temp.kept('twin') || ' / ' || pg_temp.kept('old'),
  'refund re_9 done 900 EUR / refund re_10 done 3000 EUR, refund re_9 done 2000 EUR', 'each business has its own record, at its own payment');

-- ── at rest ──────────────────────────────────────────────────────────────
do $$ begin perform set_config('deskilo.at_rest', '', true); insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.u(102), 'moving_away'); end $$;
select throws_ok($$select pg_temp.said('other', 'refund', 're_rest', 'done', 2000)$$, null, null,
  'a business at rest takes no record: the provider reports again');
do $$ begin delete from public.businesses_at_rest where workspace_id = pg_temp.u(102); perform set_config('deskilo.at_rest', '', true); end $$;
select is(pg_temp.said('other', 'refund', 're_rest', 'done', 2000), 'reversed', 'and it is kept once the business goes on');

-- ── who reads and who writes ─────────────────────────────────────────────
-- how many records the person [p] sees, and of how many businesses
create function pg_temp.sees(p uuid, p_more text default '{}') returns text language plpgsql as $$
declare v text;
begin
  perform set_config('request.jwt.claims', (json_build_object('sub', p, 'role', 'authenticated')::jsonb || p_more::jsonb)::text, true);
  set local role authenticated;
  select count(distinct intent_id) || ' of ' || count(distinct workspace_id) into v from public.payment_adjustments;
  reset role;
  return v;
end $$;
select is(pg_temp.sees(pg_temp.u(1)), '15 of 1', 'who sees the finances reads every record of the business, and none of another');
select is(pg_temp.sees(pg_temp.u(2)) || ', ' || pg_temp.sees(pg_temp.u(4)) || ', ' || pg_temp.sees(pg_temp.u(3)), '15 of 1, 0 of 0, 2 of 1',
  'the payer reads their own, another member none, the other business its own');
select ok(not has_table_privilege('authenticated', 'public.payment_adjustments', 'insert, update, delete')
      and not has_table_privilege('anon', 'public.payment_adjustments', 'select')
      and not has_function_privilege('authenticated', 'public.payment_adjustment_put_v1(uuid, text, text, text, bigint, text, timestamptz, text, boolean)', 'execute')
      and not has_function_privilege('anon', 'public.payment_adjustment_put_v1(uuid, text, text, text, bigint, text, timestamptz, text, boolean)', 'execute'),
  'only the server writes a record');
select ok(exists (select 1 from pg_policies where tablename = 'payment_adjustments' and policyname = 'mcp_delegated_deny' and permissive = 'RESTRICTIVE'),
  'an assistant reads none of it');
select is((select count(*)::int from pg_trigger t where t.tgrelid = 'public.payment_intents'::regclass
              and t.tgname in ('session_deposits_on_capture', 'session_place_purchases_on_capture')
              and pg_get_triggerdef(t.oid) ~ 'old.status IS DISTINCT FROM ''reversed'''), 2,
  'a payment that stands again is no money that came late to a deposit or a place');
select is((select count(*)::int from public.ledger_entries where workspace_id = pg_temp.u(101)), 15,
  'nothing was booked: one credit per payment, no more');

select * from finish();
rollback;
