-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The day the seller promises to ship an order (1258), on the order and on each line, as the real roles. It is set by
-- set_order_ship_dates_v1 at the order's own version, on a draft and on a confirmed order alike, without a new revision
-- and without touching what the confirmation froze. The order's day replaces the days of its lines; cleared, the
-- lines keep it. A day before the order's date, a line the order does not have and a cancelled order are refused; a
-- ship day later than the day wanted is kept and said. A coworker and a member of another business set and read
-- nothing. Rolled back.
begin;
select plan(26);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00058540' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'shipdates' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'Ship dates 5077', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas', '{}'),
       (pg_temp.u(102), 'Elsewhere 5077', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas', '{}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active', '2026-01-01');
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
-- a new order of lines A and B, taken [p_ago] days ago and wanted on day [p_wanted] (from today) when given; its id
create function pg_temp.order_of(p_ago int, p_wanted int default null) returns text language plpgsql as $f$
declare v_c text;
begin
  v_c := pg_temp.as_user(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101)));
  return pg_temp.as_user(1, format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, %L, %L, '', '', %L::jsonb) ->> 'order_id'$s$,
    pg_temp.u(101), v_c, pg_temp.today() - p_ago, pg_temp.today() + p_wanted,
    jsonb_build_array(pg_temp.line('A'), pg_temp.line('B'))::text));
end $f$;
-- the identity of line [p_desc] of the order's latest revision
create function pg_temp.lid(p_order text, p_desc text) returns text language sql as $$
  select e ->> 'line_id' from public.customer_order_revisions r, jsonb_array_elements(r.lines) e
   where r.order_id = p_order::uuid and e ->> 'description' = p_desc order by r.revision desc limit 1
$$;
create function pg_temp.version(p_order text) returns int language sql as $$
  select ship_dates_version from public.customer_orders where id = p_order::uuid
$$;
-- sets the ship days of [p_order] as user [n]: the order's [p_head] and the lines [p_lines] {description: day}, days
-- from today
create function pg_temp.ship(n int, p_order text, p_head int, p_lines jsonb default '{}', p_version int default null)
returns text language sql as $$
  select pg_temp.as_user(n, format($s$select public.set_order_ship_dates_v1(%L, %L, %s, %L, %L::jsonb)::text$s$,
    pg_temp.u(101), p_order, coalesce(p_version, pg_temp.version(p_order)), pg_temp.today() + p_head,
    coalesce((select jsonb_agg(jsonb_build_object('line_id', coalesce(pg_temp.lid(p_order, k), k),
                                                  'date', pg_temp.today() + (p_lines ->> k)::int)) from jsonb_object_keys(p_lines) k),
             '[]')::text))
$$;
-- the stored ship days of the order, by line description ('*' the order's own), in days from today
create function pg_temp.rows(p_order text) returns text language sql as $$
  select string_agg(x, ',' order by x collate "C") from (select coalesce((select e ->> 'description' from public.customer_order_revisions r, jsonb_array_elements(r.lines) e
                               where r.order_id = s.order_id and e ->> 'line_id' = s.line_id limit 1), '*')
                    || '=' || (s.ship_confirmed_on - pg_temp.today()) as x
    from public.customer_order_ship_dates s where s.order_id = p_order::uuid) q
$$;
-- what the order's JSON says of the lines' ship days in its working draft: description=day:source:late
create function pg_temp.said(p_order text) returns text language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.as_user(1, format($s$select public.customer_order_v1(%L, %L)::text$s$, pg_temp.u(101), p_order))::jsonb;
  return (select string_agg(e ->> 'description' || '='
                            || coalesce(((r -> 'line_dates' -> (e ->> 'line_id') ->> 'ship_confirmed_on')::date - pg_temp.today())::text, '-')
                            || ':' || (r -> 'line_dates' -> (e ->> 'line_id') ->> 'ship_source')
                            || ':' || (r -> 'line_dates' -> (e ->> 'line_id') ->> 'late_vs_requested'), ',' order by e ->> 'description')
            from jsonb_array_elements(v -> 'revisions') r, jsonb_array_elements(r -> 'lines') e
           where r ->> 'status' = 'draft');
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── D3: each line its own day; the order's day replaces them; cleared, the lines keep it and are set again ──
do $d3$ begin perform set_config('o.a', pg_temp.order_of(2), false); end $d3$;
select is(pg_temp.version(current_setting('o.a')), 0, 'a new order has ship days at version 0');
select unalike(pg_temp.ship(1, current_setting('o.a'), null, '{"A": 3, "B": 5}'), 'ERR%', 'each line of the draft is given a ship day');
select is(pg_temp.rows(current_setting('o.a')), 'A=3,B=5', 'each line keeps its own');
select is(pg_temp.said(current_setting('o.a')), 'A=3:line:false,B=5:line:false', 'and the JSON says each is the line''s own');
select unalike(pg_temp.ship(1, current_setting('o.a'), 7, '{"A": 1}'), 'ERR%', 'the order is given day 7, a line sent with day 1');
select is(pg_temp.rows(current_setting('o.a')), '*=7,A=7,B=7', 'every line takes the order''s day, what was sent for it replaced');
select is(pg_temp.said(current_setting('o.a')), 'A=7:order:false,B=7:order:false', 'and the JSON says it comes from the order');
select unalike(pg_temp.ship(1, current_setting('o.a'), null), 'ERR%', 'the order''s day is cleared');
select is(pg_temp.rows(current_setting('o.a')), 'A=7,B=7', 'the lines keep the day that replaced theirs');
select unalike(pg_temp.ship(1, current_setting('o.a'), null, '{"A": 4}'), 'ERR%', 'a line is given its own day again');
select is(pg_temp.said(current_setting('o.a')), 'A=4:line:false,B=7:line:false', 'the line is editable again');

-- ── D4: on a confirmed order, no new revision and nothing frozen changes; a stale version is refused ──
do $d4$ begin
  perform pg_temp.as_user(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), current_setting('o.a')));
  perform set_config('t.digest', (select content_digest from public.customer_order_revisions where order_id = current_setting('o.a')::uuid), false);
  perform set_config('t.version', pg_temp.version(current_setting('o.a'))::text, false);
end $d4$;
select unalike(pg_temp.ship(1, current_setting('o.a'), 9), 'ERR%', 'the confirmed order is given ship day 9');
select is((select count(*)::int from public.customer_order_revisions where order_id = current_setting('o.a')::uuid), 1,
  'no revision is made');
select is((select content_digest from public.customer_order_revisions where order_id = current_setting('o.a')::uuid),
  current_setting('t.digest'), 'the confirmed revision''s digest is unchanged');
select is(pg_temp.version(current_setting('o.a')), current_setting('t.version')::int + 1, 'the ship days'' version is one up');
select is(pg_temp.ship(1, current_setting('o.a'), 10, '{}', current_setting('t.version')::int), 'ERR DKQ02',
  'a change at the version before is refused');

-- ── D5: a day before the order's, a line the order does not have, a cancelled order ──
select is(pg_temp.ship(1, current_setting('o.a'), -3), 'ERR DKQ06 ship_confirmed_on', 'an order shipped before it was taken is refused');
select is(pg_temp.ship(1, current_setting('o.a'), null, '{"A": -3}'), 'ERR DKQ06 line_1_ship_confirmed_on',
  'a line shipped before the order was taken is refused');
select is(pg_temp.ship(1, current_setting('o.a'), null, jsonb_build_object(gen_random_uuid()::text, 3)), 'ERR DKQ06 line_1_line_id',
  'a line the order does not have is refused');
do $d5$ begin
  perform pg_temp.as_user(1, format($s$select public.cancel_customer_order_v1(%L, %L, 'gone')::text$s$, pg_temp.u(101), current_setting('o.a')));
end $d5$;
select is(pg_temp.ship(1, current_setting('o.a'), 9), 'ERR DKQ03', 'a cancelled order is refused');

-- ── D6: a ship day after the day wanted is kept and said ──
do $d6$ begin perform set_config('o.b', pg_temp.order_of(0, 5), false); end $d6$;
select unalike(pg_temp.ship(1, current_setting('o.b'), null, '{"A": 8, "B": 2}'), 'ERR%', 'line A ships after the day wanted');
select is(pg_temp.said(current_setting('o.b')), 'A=8:line:true,B=2:line:false', 'it is kept and said late against the day wanted');

-- ── a coworker and a member of another business set and read nothing ──
select is(pg_temp.ship(2, current_setting('o.b'), 4), 'ERR P0001', 'a coworker without the right to issue is refused');
select is(pg_temp.as_user(3, format($s$select public.set_order_ship_dates_v1(%L, %L, 1, %L, '[]')::text$s$,
  pg_temp.u(101), current_setting('o.b'), pg_temp.today())), 'ERR P0001', 'a member of another business is refused');
select is(pg_temp.as_user(3, 'select count(*)::text from public.customer_order_ship_dates'), '0',
  'and reads no ship day of this business');
select is(pg_temp.as_user(1, format($s$insert into public.customer_order_ship_dates (workspace_id, order_id, line_id, ship_confirmed_on)
  values (%L, %L, '', %L) returning 'written'$s$, pg_temp.u(101), current_setting('o.b'), pg_temp.today())), 'ERR 42501',
  'nobody writes the table but the command');

select * from finish();
rollback;
