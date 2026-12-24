-- SPDX-License-Identifier: AGPL-3.0-or-later
-- utc-date-file: the assertions hold with the business's day one day ahead of and one day behind the database's (workspace_today forced to current_date +/- 1 on the dev project, #4384)
-- #4968 / 1152: the controls of purchasing. A supplier invoice reference is recorded once per supplier and business
-- (case and surrounding spaces aside, a cancelled bill keeping its own); a receipt line records what was accepted and
-- what was rejected with its reason, never more than what is left of the order line, and only the accepted goods count
-- towards the amount a bill is matched against; an approved bill whose amount differs from that beyond the tolerance
-- stands held, nothing is paid on it until a person who approves expenses releases it with a reason, and then it is.
begin;
select plan(40);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000049680'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@controls.test','',now(),now(),now()
  from unnest(array['a1','a2','a9']) suffix;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,role_permissions,feature_flags) values
 ('00000000-0000-4000-8000-0000049680b1','Controls','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000049680a1','prod',
  '{"member":["approveExpenses","viewFinances"]}',
  '{"moneyTab":true,"services":true,"purchases":true,"purchaseOrders":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000049680c1','00000000-0000-4000-8000-0000049680b1','00000000-0000-4000-8000-0000049680a1',true,true,'active'),
 ('00000000-0000-4000-8000-0000049680c2','00000000-0000-4000-8000-0000049680b1','00000000-0000-4000-8000-0000049680a2',false,false,'active');
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
 ('00000000-0000-4000-8000-0000049680f1','00000000-0000-4000-8000-0000049680b1','1','Alpha','active'),
 ('00000000-0000-4000-8000-0000049680f2','00000000-0000-4000-8000-0000049680b1','2','Beta','active');
-- a bill cancelled before: it keeps its reference
insert into public.purchase_documents (workspace_id, kind, state, supplier_id, original_reference, currency, submitter_member_id, payer_kind) values
 ('00000000-0000-4000-8000-0000049680b1','bill','cancelled','00000000-0000-4000-8000-0000049680f1','VOID-1','EUR','00000000-0000-4000-8000-0000049680c1','unpaid');

create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000049680' || p)::uuid;
$$;
-- the business's day, for a person who may not ask for it
create function pg_temp.today() returns date language sql security definer as $$
  select public.workspace_today(pg_temp.u('b1'));
$$;
create function pg_temp.as_user(p_user text, p_sql text) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated')::text, true);
  execute p_sql into v;
  return v;
end;
$$;
create function pg_temp.err(p_user text, p_sql text) returns text language plpgsql as $$
begin
  perform pg_temp.as_user(p_user, p_sql);
  return '';
exception when others then
  return sqlstate || ' ' || sqlerrm;
end;
$$;
-- a bill line of [p_net] at 20 %, or, [p_gross_only], a line captured with its gross alone (net_cents stays null)
create function pg_temp.bill_sql(p_supplier text, p_ref text, p_net int, p_gross_only boolean default false) returns text language sql as $$
  select format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)', pg_temp.u('b1'), gen_random_uuid(),
    jsonb_build_object('kind', 'bill', 'original_date', pg_temp.today(), 'supplier_id', pg_temp.u(p_supplier), 'original_reference', p_ref,
      'due_on', current_date + 30, 'payer_kind', 'unpaid',
      'lines', case when p_gross_only
                 then jsonb_build_array(jsonb_build_object('description', 'Goods', 'gross_cents', p_net))
                 else jsonb_build_array(jsonb_build_object('description', 'Goods', 'net_cents', p_net,
                        'tax_cents', p_net / 5, 'gross_cents', p_net + p_net / 5, 'tax_rate_percent', 20)) end));
$$;
create function pg_temp.order_sent(p_quantity int, p_price int) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  v := pg_temp.as_user('a1', format('select public.save_purchase_order_v1(%L, %L, 0, %L::jsonb)',
    pg_temp.u('b1'), gen_random_uuid(), jsonb_build_object('supplier_id', pg_temp.u('f1'),
      'lines', jsonb_build_array(jsonb_build_object('description', 'Cups', 'quantity', p_quantity, 'unit_price_cents', p_price)))));
  return pg_temp.as_user('a1', format('select public.mark_purchase_order_sent_v1(%L, %L, %s, %L)',
    pg_temp.u('b1'), v ->> 'id', v ->> 'revision', gen_random_uuid()));
end;
$$;
create function pg_temp.receive(p_order jsonb, p_lines jsonb) returns text language sql as $$
  select format('select public.record_purchase_order_receipt_v1(%L, %L, %s, %L, %L::jsonb, %L, %L)',
    pg_temp.u('b1'), p_order ->> 'id', p_order ->> 'revision', current_date - 1, p_lines, '', gen_random_uuid());
$$;
create function pg_temp.rev(p_purchase text) returns int language sql security definer as $$
  select revision from public.purchase_documents where id = p_purchase::uuid;
$$;
-- a bill of [p_net] charged against [p_order]: captured and sent for approval by the owner
create function pg_temp.pending_bill(p_order jsonb, p_ref text, p_net int, p_gross_only boolean default false) returns text language plpgsql as $$
declare v_id text;
begin
  v_id := pg_temp.as_user('a1', pg_temp.bill_sql('f1', p_ref, p_net, p_gross_only)) ->> 'purchase_id';
  perform pg_temp.as_user('a1', format('select public.link_purchase_to_order_v1(%L, %L, %L)', pg_temp.u('b1'), v_id, p_order ->> 'id'));
  perform pg_temp.as_user('a1', format('select public.submit_purchase_v1(%L, %L, %s, %L)', pg_temp.u('b1'), v_id, pg_temp.rev(v_id), gen_random_uuid()));
  return v_id;
end;
$$;
-- the pending bill [p_id] approved by the second person
create function pg_temp.approve(p_id text) returns text language plpgsql as $$
begin
  perform pg_temp.as_user('a2', format('select public.decide_purchase_v1(%L, %L, %s, true, %L, %L)', pg_temp.u('b1'), p_id, pg_temp.rev(p_id), '', gen_random_uuid()));
  return p_id;
end;
$$;
-- a bill of [p_net] charged against [p_order]: captured and sent by the owner, approved by the second person
create function pg_temp.approved_bill(p_order jsonb, p_ref text, p_net int, p_gross_only boolean default false) returns text language plpgsql as $$
begin
  return pg_temp.approve(pg_temp.pending_bill(p_order, p_ref, p_net, p_gross_only));
end;
$$;
create function pg_temp.payable(p_purchase text) returns jsonb language sql security definer as $$
  select public.purchase_obligation_json(o) from public.purchase_obligations o where o.purchase_id = p_purchase::uuid;
$$;
create function pg_temp.pay_sql(p_ob jsonb) returns text language sql as $$
  select format('select public.record_supplier_payment_v1(%L, %L, %s, %s, %L, %L, ''bank_transfer'', ''wire'')',
    pg_temp.u('b1'), p_ob ->> 'id', p_ob ->> 'remaining_cents', p_ob ->> 'revision', gen_random_uuid(), current_date - 1);
$$;
create function pg_temp.received_order(p_quantity int, p_price int) returns jsonb language plpgsql as $$
begin
  return pg_temp.as_user('a1', pg_temp.receive(pg_temp.order_sent(p_quantity, p_price),
    jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', p_quantity))));
end;
$$;
create function pg_temp.release_sql(p_ob jsonb, p_reason text) returns text language sql as $$
  select format('select public.release_purchase_hold_v1(%L, %L, %s, %L, %L)',
    pg_temp.u('b1'), p_ob ->> 'id', p_ob ->> 'revision', p_reason, gen_random_uuid());
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

set local role authenticated;

-- ── 1. one reference per supplier and business ──────────────────────────
select set_config('t.inv7', pg_temp.as_user('a1', pg_temp.bill_sql('f1', 'INV-7', 1000)) ->> 'purchase_id', true);
select ok(current_setting('t.inv7') <> '', 'a bill of Alpha records its reference INV-7');
select ok(pg_temp.err('a1', pg_temp.bill_sql('f1', '  inv-7 ', 500)) like 'DKX09%',
  'the same reference of the same supplier is refused, whatever its case and surrounding spaces');
select ok(pg_temp.err('a1', pg_temp.bill_sql('f1', 'void-1', 500)) like 'DKX09%',
  'a cancelled bill keeps its reference');
select is(pg_temp.err('a1', pg_temp.bill_sql('f2', 'INV-7', 500)), '', 'another supplier may use the same reference');
select is(pg_temp.err('a1', pg_temp.bill_sql('f1', 'INV-8', 500)), '', 'the next reference of the supplier is recorded');
select is(pg_temp.err('a1', format('select public.save_purchase_draft_v1(%L, %L, 1, %L::jsonb)', pg_temp.u('b1'), gen_random_uuid(),
    jsonb_build_object('purchase_id', current_setting('t.inv7'), 'kind', 'bill', 'original_date', pg_temp.today(), 'supplier_id', pg_temp.u('f1'),
      'original_reference', 'INV-7', 'payer_kind', 'unpaid',
      'lines', jsonb_build_array(jsonb_build_object('description', 'Goods', 'gross_cents', 1200))))), '',
  'the bill that holds the reference is edited with it');
select ok(pg_temp.err('a1', format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)', pg_temp.u('b1'), gen_random_uuid(),
    jsonb_build_object('kind', 'bill', 'original_date', pg_temp.today(), 'supplier_id', pg_temp.u('f1'), 'original_reference', '', 'payer_kind', 'unpaid',
      'lines', jsonb_build_array(jsonb_build_object('description', 'Goods', 'gross_cents', 100))))) = ''
  and pg_temp.err('a1', format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)', pg_temp.u('b1'), gen_random_uuid(),
    jsonb_build_object('kind', 'bill', 'original_date', pg_temp.today(), 'supplier_id', pg_temp.u('f1'), 'original_reference', '', 'payer_kind', 'unpaid',
      'lines', jsonb_build_array(jsonb_build_object('description', 'Goods', 'gross_cents', 100))))) = '',
  'a blank reference is not compared');

-- ── 3. rejected quantities on receipt ───────────────────────────────────
select set_config('t.o', pg_temp.order_sent(10, 100)::text, true);
select ok(pg_temp.err('a1', pg_temp.receive(current_setting('t.o')::jsonb, '[{"line_no":1,"quantity":6,"rejected_quantity":2}]')) like 'DKX12%reject%',
  'a rejection without its reason is refused');
select set_config('t.o', pg_temp.as_user('a1', pg_temp.receive(current_setting('t.o')::jsonb,
  '[{"line_no":1,"quantity":6,"rejected_quantity":2,"rejection_reason":"broken in transit"}]'))::text, true);
select is(current_setting('t.o')::jsonb -> 'lines' -> 0 ->> 'received_quantity', '6', 'the accepted goods are received');
select is(current_setting('t.o')::jsonb -> 'lines' -> 0 ->> 'rejected_quantity', '2', 'the rejected goods are kept apart');
select is((current_setting('t.o')::jsonb ->> 'accepted_cents')::int, 600, 'the order counts only the accepted goods: 6 x 1.00');
select is(pg_temp.as_user('a1', $q$select to_jsonb(array_agg(array[quantity, rejected_quantity]::text || rejection_reason))
    from public.purchase_order_receipt_lines$q$) ->> 0, '{6,2}broken in transit', 'the receipt line holds both quantities and the reason');
select ok(pg_temp.err('a1', pg_temp.receive(current_setting('t.o')::jsonb, '[{"line_no":1,"quantity":3}]')) like 'DKX12%more than was ordered%',
  'accepted plus rejected beyond what was ordered is refused');
select ok(pg_temp.err('a1', pg_temp.receive(current_setting('t.o')::jsonb, '[{"line_no":1,"quantity":1,"rejected_quantity":2,"rejection_reason":"wet"}]')) like 'DKX12%more than was ordered%',
  'a rejection counts towards what is left of the line');
select ok(pg_temp.err('a1', pg_temp.receive(current_setting('t.o')::jsonb, '[{"line_no":1,"quantity":0}]')) like 'DKX12%above zero%',
  'a line brings something');
select set_config('t.o', pg_temp.as_user('a1', pg_temp.receive(current_setting('t.o')::jsonb, '[{"line_no":1,"quantity":2}]'))::text, true);
select is(current_setting('t.o')::jsonb ->> 'state', 'received', 'accepted and rejected together complete the order');
select is((current_setting('t.o')::jsonb ->> 'accepted_cents')::int, 800, 'eight accepted cups come to 8.00');

-- ── 2. the variance hold and its release ────────────────────────────────
select set_config('t.held', pg_temp.approved_bill(current_setting('t.o')::jsonb, 'CUPS-1', 1000), true);
select is(pg_temp.payable(current_setting('t.held')) ->> 'state', 'held', 'a bill of 10.00 against 8.00 accepted stands held');
select is(pg_temp.payable(current_setting('t.held')) ->> 'hold_reason', 'variance', 'held for its variance');
select is((pg_temp.payable(current_setting('t.held')) ->> 'hold_expected_cents')::int, 800, 'with the amount the accepted goods come to');
select ok(pg_temp.err('a1', pg_temp.pay_sql(pg_temp.payable(current_setting('t.held')))) like 'DKX10%',
  'no payment is recorded on a held payable');
select ok(pg_temp.err('a9', pg_temp.release_sql(pg_temp.payable(current_setting('t.held')), 'checked with Alpha')) like 'DKN01%',
  'a person who may not approve expenses releases nothing');
select ok(pg_temp.err('a2', pg_temp.release_sql(pg_temp.payable(current_setting('t.held')), '   ')) like 'DKX11%',
  'a release states its reason');
select ok(pg_temp.err('a2', format('select public.release_purchase_hold_v1(%L, %L, 99, %L, %L)', pg_temp.u('b1'),
    pg_temp.payable(current_setting('t.held')) ->> 'id', 'checked', gen_random_uuid())) like 'DK409%',
  'a release at a stale revision is refused');
select is(pg_temp.as_user('a2', pg_temp.release_sql(pg_temp.payable(current_setting('t.held')), 'price increase agreed by phone'))
    #>> '{obligation,state}', 'open', 'the approver releases it with a reason');
select is(pg_temp.payable(current_setting('t.held')) ->> 'release_reason', 'price increase agreed by phone', 'the reason is kept');
select ok(pg_temp.err('a2', pg_temp.release_sql(pg_temp.payable(current_setting('t.held')), 'again')) like 'DKD01%',
  'a payable that is not held is not released');
select is(pg_temp.as_user('a1', pg_temp.pay_sql(pg_temp.payable(current_setting('t.held')))) #>> '{obligation,remaining_cents}', '0',
  'once released, it is paid');

-- within the tolerance, and as the setting says
select set_config('t.o2', pg_temp.order_sent(5, 200)::text, true);
select set_config('t.o2', pg_temp.as_user('a1', pg_temp.receive(current_setting('t.o2')::jsonb, '[{"line_no":1,"quantity":5}]'))::text, true);
select is(pg_temp.payable(pg_temp.approved_bill(current_setting('t.o2')::jsonb, 'CUPS-2', 1010)) ->> 'state', 'open',
  'a bill 1 % above the accepted goods is within the default tolerance');
reset role;
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', '00000000-0000-4000-8000-0000049680b1', 'purchase.variance_tolerance_percent', '0');
set local role authenticated;
select set_config('t.o3', pg_temp.order_sent(5, 200)::text, true);
select set_config('t.o3', pg_temp.as_user('a1', pg_temp.receive(current_setting('t.o3')::jsonb, '[{"line_no":1,"quantity":5}]'))::text, true);
select is(pg_temp.payable(pg_temp.approved_bill(current_setting('t.o3')::jsonb, 'CUPS-3', 1010)) ->> 'state', 'held',
  'with a tolerance of 0 %, every difference is held');
select is(pg_temp.payable(pg_temp.approved_bill(current_setting('t.o2')::jsonb, 'CUPS-4', 50)) ->> 'state', 'held',
  'a second bill of an order is matched against what the earlier approved bill left to charge');

-- a line captured with its gross alone counts its gross less its tax, in the bill and in the earlier bills
select set_config('t.o4', pg_temp.received_order(5, 200)::text, true);
select set_config('t.g1', pg_temp.approved_bill(current_setting('t.o4')::jsonb, 'GROSS-1', 1000, true), true);
select is(pg_temp.payable(pg_temp.approved_bill(current_setting('t.o4')::jsonb, 'GROSS-2', 1000)) ->> 'state', 'held',
  'an earlier approved bill captured gross-only lowers what is left: a second full bill is held');
select set_config('t.o5', pg_temp.received_order(5, 200)::text, true);
select set_config('t.g3', pg_temp.approved_bill(current_setting('t.o5')::jsonb, 'GROSS-3', 1500, true), true);
select is(pg_temp.payable(current_setting('t.g3')) ->> 'state', 'held', 'a bill captured gross-only above the tolerance is held');
select is((pg_temp.payable(current_setting('t.g3')) ->> 'hold_expected_cents')::int, 1000,
  'matched against the 10.00 the accepted goods come to');

-- four eyes: the person who captured and sent the bill does not release it, unless it is below the single-approval amount
select set_config('t.h1', pg_temp.approved_bill(pg_temp.received_order(5, 200), 'EYES-1', 2000), true);
select ok(pg_temp.err('a1', pg_temp.release_sql(pg_temp.payable(current_setting('t.h1')), 'mine')) like 'DKX11%another person%',
  'the submitter does not release the held bill above the single-approval amount');
select is(pg_temp.as_user('a2', pg_temp.release_sql(pg_temp.payable(current_setting('t.h1')), 'checked'))
    #>> '{obligation,state}', 'open', 'another approver releases it');
reset role;
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', '00000000-0000-4000-8000-0000049680b1', 'purchase.single_approval_below_units', '100');
set local role authenticated;
select set_config('t.h2', pg_temp.approved_bill(pg_temp.received_order(5, 200), 'EYES-2', 2000), true);
select is(pg_temp.as_user('a1', pg_temp.release_sql(pg_temp.payable(current_setting('t.h2')), 'small, mine'))
    #>> '{obligation,state}', 'open', 'below the single-approval amount the submitter releases it');

-- two pending bills of the same six received cups, approved one after the other: the approval locks the order, so the
-- second is matched against what the first left to charge, never against the same goods again
select set_config('t.o6', pg_temp.received_order(6, 100)::text, true);
select set_config('t.tw1', pg_temp.pending_bill(current_setting('t.o6')::jsonb, 'TWIN-1', 600), true);
select set_config('t.tw2', pg_temp.pending_bill(current_setting('t.o6')::jsonb, 'TWIN-2', 600), true);
select is(pg_temp.payable(pg_temp.approve(current_setting('t.tw1'))) ->> 'state', 'open',
  'the first bill of the six received cups matches them');
select is(pg_temp.payable(pg_temp.approve(current_setting('t.tw2'))) ->> 'state', 'held',
  'the second bill of the same cups stands held');
select is(pg_temp.payable(current_setting('t.tw2')) ->> 'hold_reason', 'variance', 'held for its variance');
reset role;

select * from finish();
rollback;
