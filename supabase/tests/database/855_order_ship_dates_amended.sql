-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The ship days of an order through an amendment (1258), as the real roles. While the amendment is open, a line of
-- the revision in force and a line of the draft may both be given a day. Once the amendment that removed a line is
-- confirmed, that line's ship day is gone; the order's own day and the other lines' stay, and the order's JSON says
-- the order's day. Rolled back.
begin;
select plan(8);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00058550' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'shipamend' || n || '@example.test', '', now(), now(), now() from generate_series(1, 1) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'Ship amend 5077', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas', '{}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01')
on conflict do nothing;

create function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
end $f$;
create function pg_temp.line(p_desc text) returns jsonb language sql as $$
  select jsonb_build_object('description', p_desc, 'quantity', '1', 'unit_price', '10', 'basis', 'net',
    'supply', 'general', 'base_quantity', '1', 'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
$$;
create function pg_temp.draft(p_order text) returns public.customer_order_revisions language sql as $$
  select * from public.customer_order_revisions where order_id = p_order::uuid and status = 'draft'
$$;
-- the identity of line [p_desc] in any revision of the order
create function pg_temp.lid(p_order text, p_desc text) returns text language sql as $$
  select e ->> 'line_id' from public.customer_order_revisions r, jsonb_array_elements(r.lines) e
   where r.order_id = p_order::uuid and e ->> 'description' = p_desc order by r.revision desc limit 1
$$;
create function pg_temp.ship(p_order text, p_head int, p_lines jsonb) returns text language sql as $$
  select pg_temp.as_user(1, format($s$select public.set_order_ship_dates_v1(%L, %L, %s, %L, %L::jsonb)::text$s$,
    pg_temp.u(101), p_order, (select ship_dates_version from public.customer_orders where id = p_order::uuid),
    pg_temp.today() + p_head,
    coalesce((select jsonb_agg(jsonb_build_object('line_id', pg_temp.lid(p_order, k), 'date', pg_temp.today() + (p_lines ->> k)::int))
                from jsonb_object_keys(p_lines) k), '[]')::text))
$$;
create function pg_temp.rows(p_order text) returns text language sql as $$
  select string_agg(x, ',' order by x collate "C") from (select case when s.line_id = '' then '*'
                         else coalesce((select e ->> 'description' from public.customer_order_revisions r, jsonb_array_elements(r.lines) e
                                         where r.order_id = s.order_id and e ->> 'line_id' = s.line_id limit 1), '?') end
                    || '=' || (s.ship_confirmed_on - pg_temp.today()) as x
    from public.customer_order_ship_dates s where s.order_id = p_order::uuid) q
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
declare v_c text; v_o text;
begin
  v_c := pg_temp.as_user(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101)));
  v_o := pg_temp.as_user(1, format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, %L, null, '', '', %L::jsonb) ->> 'order_id'$s$,
    pg_temp.u(101), v_c, pg_temp.today(), jsonb_build_array(pg_temp.line('A'), pg_temp.line('B'))::text));
  perform set_config('o.a', v_o, false);
  perform pg_temp.as_user(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o));
  perform pg_temp.as_user(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), v_o));
  -- the amendment removes B and adds C
  perform pg_temp.as_user(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %s, %L, %L, null, '', '', %L::jsonb)::text$s$,
    pg_temp.u(101), v_o, (pg_temp.draft(v_o)).draft_version,
    (select subject_member_id from public.customer_orders where id = v_o::uuid), pg_temp.today(),
    ((select jsonb_agg(e) from jsonb_array_elements((pg_temp.draft(v_o)).lines) e where e ->> 'description' = 'A')
      || jsonb_build_array(pg_temp.line('C')))::text));
end $setup$;

select unalike(pg_temp.ship(current_setting('o.a'), null, '{"A": 3, "B": 4, "C": 5}'), 'ERR%',
  'while the amendment is open, lines of the revision in force and of the draft are given ship days');
select is(pg_temp.rows(current_setting('o.a')), 'A=3,B=4,C=5', 'each keeps its own');
select unalike(pg_temp.ship(current_setting('o.a'), 6, '{}'), 'ERR%', 'the order is given its own day');
select is(pg_temp.rows(current_setting('o.a')), '*=6,A=6,B=6,C=6', 'which every line takes');
do $confirm$ begin
  perform pg_temp.as_user(1, format('select public.confirm_customer_order_v1(%L, %L, 2, %s)::text', pg_temp.u(101),
    current_setting('o.a'), (pg_temp.draft(current_setting('o.a'))).draft_version));
end $confirm$;
select is((select status from public.customer_order_revisions where order_id = current_setting('o.a')::uuid and revision = 2),
  'confirmed', 'the amendment is confirmed');
select is(pg_temp.rows(current_setting('o.a')), '*=6,A=6,C=6', 'the ship day of the removed line is gone, the others stay');
select is((pg_temp.as_user(1, format($s$select public.customer_order_v1(%L, %L)::text$s$, pg_temp.u(101),
  current_setting('o.a')))::jsonb ->> 'ship_confirmed_on')::date - pg_temp.today(), 6, 'the order''s JSON says the order''s ship day');
select is(pg_temp.ship(current_setting('o.a'), null, '{"B": 2}'), 'ERR DKQ06 line_1_line_id',
  'the removed line can no longer be given one');

select * from finish();
rollback;
