-- SPDX-License-Identifier: AGPL-3.0-or-later
-- utc-date-file: the deliveries are dated the database's yesterday, which no business day of the test's timezone puts in the future
-- #4973: a quantity of purchasing holds at most six decimals and a delivery names a line once. A delivery naming a line
-- twice, or with an accepted or rejected quantity of more than six decimals, is refused (DKX12, 'duplicate' / 'scale',
-- naming the line) before anything is written, while 0.1 then 0.2 of 0.3 completes the order; an order line saved with
-- more than six decimals is refused the same way, whoever writes it. The one-off data check rounds a received total
-- stored from a binary float to six decimals, completes the order it left partly received, writes an audit line for
-- each, and leaves a line within six decimals as it was; no client may run it.
begin;
select plan(24);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000049730'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@scale.test','',now(),now(),now()
  from unnest(array['a1']) suffix;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,role_permissions,feature_flags) values
 ('00000000-0000-4000-8000-0000049730b1','Scale','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000049730a1','dev',
  '{}', '{"moneyTab":true,"services":true,"purchases":true,"purchaseOrders":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000049730c1','00000000-0000-4000-8000-0000049730b1','00000000-0000-4000-8000-0000049730a1',true,true,'active');
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
 ('00000000-0000-4000-8000-0000049730f1','00000000-0000-4000-8000-0000049730b1','1','Alpha','active');

create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000049730' || p)::uuid;
$$;
create function pg_temp.as_user(p_user text, p_sql text) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated')::text, true);
  execute p_sql into v;
  return v;
end;
$$;
-- '' when [p_sql] runs; else its state, the refusal's problem and its line
create function pg_temp.refusal(p_user text, p_sql text) returns text language plpgsql as $$
declare v_detail text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated')::text, true);
  execute p_sql;
  return '';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  return btrim(sqlstate || ' ' || coalesce(nullif(v_detail, '')::jsonb ->> 'problem', '') || ' '
    || coalesce(nullif(v_detail, '')::jsonb ->> 'line_no', ''));
end;
$$;
create function pg_temp.save_sql(p_lines jsonb) returns text language sql as $$
  select format('select public.save_purchase_order_v1(%L, %L, 0, %L::jsonb)', pg_temp.u('b1'), gen_random_uuid(),
    jsonb_build_object('supplier_id', pg_temp.u('f1'), 'lines', p_lines));
$$;
-- an order of [p_quantity] cups at 1.00, sent
create function pg_temp.order_sent(p_quantity numeric) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  v := pg_temp.as_user('a1', pg_temp.save_sql(
    jsonb_build_array(jsonb_build_object('description', 'Cups', 'quantity', p_quantity, 'unit_price_cents', 100))));
  return pg_temp.as_user('a1', format('select public.mark_purchase_order_sent_v1(%L, %L, %s, %L)',
    pg_temp.u('b1'), v ->> 'id', v ->> 'revision', gen_random_uuid()));
end;
$$;
create function pg_temp.receive(p_order text, p_lines text) returns text language sql security definer as $$
  select format('select public.record_purchase_order_receipt_v1(%L, %L, %s, %L, %L::jsonb, %L, %L)',
    pg_temp.u('b1'), o.id, o.revision, current_date - 1, p_lines, '', gen_random_uuid())
    from public.purchase_orders o where o.id = p_order::uuid;
$$;
create function pg_temp.order_row(p_order text) returns public.purchase_orders language sql security definer as $$
  select * from public.purchase_orders where id = p_order::uuid;
$$;
create function pg_temp.received(p_order text) returns text language sql security definer as $$
  select received_quantity::text from public.purchase_order_lines where order_id = p_order::uuid and line_no = 1;
$$;
create function pg_temp.receipts(p_order text) returns bigint language sql security definer as $$
  select count(*) from public.purchase_order_receipts where order_id = p_order::uuid;
$$;
create function pg_temp.audits(p_action text, p_order text) returns bigint language sql security definer as $$
  select count(*) from public.database_authority_audit where action = p_action and detail ->> 'order_id' = p_order;
$$;

-- ── the one-off data check, on a received total stored from a binary float ──
do $$
declare v_float text; v_exact text;
begin
  v_float := pg_temp.order_sent(0.3) ->> 'id';
  v_exact := pg_temp.order_sent(0.3) ->> 'id';
  perform set_config('t.float', v_float, true);
  perform set_config('t.exact', v_exact, true);
  -- what the app stored before its quantities were exact: the trigger would refuse it now, so it is set around it
  alter table public.purchase_order_lines disable trigger purchase_order_lines_scale;
  update public.purchase_order_lines set received_quantity = 0.29999999999999998 where order_id = v_float::uuid;
  update public.purchase_order_lines set received_quantity = 0.1 where order_id = v_exact::uuid;
  alter table public.purchase_order_lines enable trigger purchase_order_lines_scale;
  update public.purchase_orders set state = 'partly_received' where id in (v_float::uuid, v_exact::uuid);
  perform set_config('t.float_rev', (pg_temp.order_row(v_float)).revision::text, true);
  perform set_config('t.rounded', public.purchase_quantity_scale_repair()::text, true);
end
$$;
select is(current_setting('t.rounded'), '1', 'the data check rounds the one line with more than six decimals');
select is(pg_temp.received(current_setting('t.float')), '0.300000', 'its received total is rounded to six decimals');
select is((pg_temp.order_row(current_setting('t.float'))).state, 'received',
  'the order it left partly received is received');
select is((pg_temp.order_row(current_setting('t.float'))).revision, current_setting('t.float_rev')::int + 1,
  'and its revision moves on');
select is(pg_temp.audits('purchase_quantity_rounded', current_setting('t.float')), 1::bigint,
  'the rounding has its audit line');
select is((select detail ->> 'received_before' from public.database_authority_audit
            where action = 'purchase_quantity_rounded' and detail ->> 'order_id' = current_setting('t.float')),
  '0.29999999999999998', 'with the value it had');
select is(pg_temp.audits('purchase_order_completed', current_setting('t.float')), 1::bigint,
  'the completed order has its audit line');
select is(pg_temp.received(current_setting('t.exact')), '0.1', 'a line within six decimals is left as it was');
select is((pg_temp.order_row(current_setting('t.exact'))).state, 'partly_received',
  'an order still waiting for goods stays partly received');
select is(pg_temp.audits('purchase_quantity_rounded', current_setting('t.exact')), 0::bigint, 'and has no audit line');
select is(public.purchase_quantity_scale_repair(), 0, 'run again, the data check finds nothing more');
select is(pg_temp.refusal('a1', format('update public.purchase_order_lines set received_quantity = 0.1234567 where order_id = %L',
  current_setting('t.exact'))), 'DKX12 scale 1', 'whoever writes an order line, seven decimals are refused');

-- ── a delivery ────────────────────────────────────────────────────────────────
do $$ begin perform set_config('t.o', pg_temp.order_sent(0.3) ->> 'id', true); end $$;
grant execute on all functions in schema pg_temp to authenticated, anon;
set local role authenticated;

select is(pg_temp.refusal('a1', pg_temp.receive(current_setting('t.o'), '[{"line_no":1,"quantity":0.1},{"line_no":1,"quantity":0.1}]')),
  'DKX12 duplicate 1', 'a line named twice in one delivery is refused, naming the line');
select is(pg_temp.receipts(current_setting('t.o')), 0::bigint, 'and nothing of it is recorded');
select is(pg_temp.refusal('a1', pg_temp.receive(current_setting('t.o'), '[{"line_no":1,"quantity":0.19999999999999998}]')),
  'DKX12 scale 1', 'an accepted quantity with more than six decimals is refused');
select is(pg_temp.refusal('a1', pg_temp.receive(current_setting('t.o'),
  '[{"line_no":1,"quantity":0.1,"rejected_quantity":0.0000001,"rejection_reason":"wet"}]')),
  'DKX12 scale 1', 'a rejected quantity with more than six decimals is refused');
select is(pg_temp.receipts(current_setting('t.o')), 0::bigint, 'nothing of either is recorded');
select is(pg_temp.refusal('a1', pg_temp.receive(current_setting('t.o'), '[{"line_no":1,"quantity":0.1}]')), '',
  '0.1 of the 0.3 ordered is received');
select is(pg_temp.refusal('a1', pg_temp.receive(current_setting('t.o'), '[{"line_no":1,"quantity":0.2}]')), '',
  'then the 0.2 left');
select is((pg_temp.order_row(current_setting('t.o'))).state, 'received', 'and the order is received');

-- ── an order line ───────────────────────────────────────────────────────────────
select is(pg_temp.refusal('a1', pg_temp.save_sql('[{"description":"Cups","quantity":0.1234567,"unit_price_cents":100}]')),
  'DKX12 scale 1', 'an order line with more than six decimals is refused');
select is(pg_temp.refusal('a1', pg_temp.save_sql(
  '[{"description":"Cups","quantity":1,"unit_price_cents":100},{"description":"Lids","quantity":1.0000001,"unit_price_cents":5}]')),
  'DKX12 scale 2', 'naming the line');
select is(pg_temp.refusal('a1', pg_temp.save_sql('[{"description":"Cups","quantity":0.123456,"unit_price_cents":100}]')), '',
  'six decimals are saved');

select is(pg_temp.refusal('a1', 'select public.purchase_quantity_scale_repair()'), '42501', 'no client runs the data check');

select * from finish();
rollback;
