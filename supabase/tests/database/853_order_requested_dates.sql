-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The day the customer wants an order by (1258), on the order and on each line, as the real roles. The order's day
-- replaces the days of its lines whenever it is set; with none, each line keeps its own, and a line an app sends
-- without the key keeps the stored one. A day before the order's date, or no calendar day, is refused. A quote takes
-- the same day in its header and on its lines, and the order made from it carries both. Rolled back.
begin;
select plan(33);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00058530' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the business: workspace_today is not the caller's to execute (0766), so the fixture reads it as its owner
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'orderdates' || n || '@example.test', '', now(), now(), now() from generate_series(1, 1) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'Order dates 5077', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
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

-- the answer of [p_sql] as user n, or `ERR <code> <detail>`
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

-- a line of [p_desc], wanted on [p_day] when one is given
create function pg_temp.line(p_desc text, p_day date default null) returns jsonb language sql as $$
  select jsonb_build_object('description', p_desc, 'quantity', '1', 'unit_price', '10', 'basis', 'net',
    'supply', 'general', 'base_quantity', '1', 'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
    || case when p_day is null then '{}'::jsonb else jsonb_build_object('requested_on', p_day) end
$$;
create function pg_temp.customer() returns text language sql as $$
  select pg_temp.as_user(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101)))
$$;
-- the order's working draft
create function pg_temp.draft(p_order text) returns public.customer_order_revisions language sql as $$
  select * from public.customer_order_revisions where order_id = p_order::uuid and status = 'draft'
$$;
-- saves [p_lines] on order [p_order] (null: a new order) wanted by [p_day]; the answer or the refusal
create function pg_temp.save(p_order text, p_day date, p_lines jsonb) returns text language plpgsql as $f$
begin
  return pg_temp.as_user(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %s, %L, pg_temp.today(), %L, '', '', %L::jsonb)::text$s$,
    pg_temp.u(101), p_order, coalesce((pg_temp.draft(p_order)).draft_version::text, 'null'),
    coalesce((select subject_member_id::text from public.customer_orders where id = p_order::uuid), current_setting('c.id')),
    p_day, p_lines::text));
end $f$;
-- each draft line's day, by description
create function pg_temp.days(p_order text) returns text language sql as $$
  select string_agg(e ->> 'description' || '=' || coalesce((e ->> 'requested_on')::date - pg_temp.today(), -1)::text, ','
                    order by e ->> 'description')
    from jsonb_array_elements((pg_temp.draft(p_order)).lines) e
$$;
-- the draft's lines as they are stored, each moved to [p_days] (by description) when it names one
create function pg_temp.stored(p_order text, p_days jsonb default '{}') returns jsonb language sql as $$
  select jsonb_agg(case when p_days ? (e ->> 'description')
                        then e || jsonb_build_object('requested_on', pg_temp.today() + (p_days ->> (e ->> 'description'))::int)
                        else e end order by e ->> 'description')
    from jsonb_array_elements((pg_temp.draft(p_order)).lines) e
$$;
-- the source of each draft line's day as the order's JSON says it, by description
create function pg_temp.sources(p_order text) returns text language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.as_user(1, format($s$select public.customer_order_v1(%L, %L)::text$s$, pg_temp.u(101), p_order))::jsonb;
  return (select string_agg(e ->> 'description' || '=' || (r -> 'line_dates' -> (e ->> 'line_id') ->> 'requested_source'), ','
                            order by e ->> 'description')
            from jsonb_array_elements(v -> 'revisions') r, jsonb_array_elements(r -> 'lines') e
           where r ->> 'status' = 'draft');
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$ begin
  perform set_config('c.id', pg_temp.customer(), false);
end $setup$;

-- ── D1: the order's day replaces the days sent for its lines ──
do $d1$ begin
  perform set_config('o.a', pg_temp.save(null, pg_temp.today() + 10,
    jsonb_build_array(pg_temp.line('A', pg_temp.today() + 3), pg_temp.line('B', pg_temp.today() + 5)))::jsonb ->> 'order_id', false);
end $d1$;
select ok(current_setting('o.a') ~ '^[0-9a-f-]{36}$', 'an order wanted on day 10 is saved with lines sent for days 3 and 5');
select is(pg_temp.days(current_setting('o.a')), 'A=10,B=10', 'every line is stored with the order''s day');
select is(pg_temp.sources(current_setting('o.a')), 'A=order,B=order', 'and the JSON says the day comes from the order');

-- ── D2: no order day, each line keeps its own; the order's day replaces them; cleared, the lines keep it ──
do $d2$ begin
  perform set_config('o.b', pg_temp.save(null, null,
    jsonb_build_array(pg_temp.line('A', pg_temp.today() + 3), pg_temp.line('B', pg_temp.today() + 5)))::jsonb ->> 'order_id', false);
end $d2$;
select is(pg_temp.days(current_setting('o.b')), 'A=3,B=5', 'without an order day each line keeps the day sent');
select is(pg_temp.sources(current_setting('o.b')), 'A=line,B=line', 'and the JSON says each day is the line''s own');
select unalike(pg_temp.save(current_setting('o.b'), pg_temp.today() + 7, pg_temp.stored(current_setting('o.b'))), 'ERR%',
  'the order is then wanted on day 7');
select is(pg_temp.days(current_setting('o.b')), 'A=7,B=7', 'both lines are replaced by the order''s day');
select unalike(pg_temp.save(current_setting('o.b'), null, pg_temp.stored(current_setting('o.b'))), 'ERR%',
  'the order''s day is cleared, the lines sent as they stand');
select is(pg_temp.days(current_setting('o.b')), 'A=7,B=7', 'the lines keep the day that replaced theirs');
select is(pg_temp.sources(current_setting('o.b')), 'A=line,B=line', 'and it is now each line''s own');
select unalike(pg_temp.save(current_setting('o.b'), null, pg_temp.stored(current_setting('o.b'), '{"A": 9}')), 'ERR%',
  'a line is given a day of its own again');
select is(pg_temp.days(current_setting('o.b')), 'A=9,B=7', 'the line is editable again');
select unalike(pg_temp.save(current_setting('o.b'), null,
  (select jsonb_agg(e - 'requested_on' order by e ->> 'description') from jsonb_array_elements((pg_temp.draft(current_setting('o.b'))).lines) e)),
  'ERR%', 'an app that does not know the key saves the lines without it');
select is(pg_temp.days(current_setting('o.b')), 'A=9,B=7', 'each line keeps its stored day');
select unalike(pg_temp.save(current_setting('o.b'), null,
  (select jsonb_agg(case when e ->> 'description' = 'B' then e || '{"requested_on": null}' else e end order by e ->> 'description')
     from jsonb_array_elements((pg_temp.draft(current_setting('o.b'))).lines) e)), 'ERR%',
  'a line sent with no day');
select is(pg_temp.days(current_setting('o.b')), 'A=9,B=-1', 'has none');

-- ── D5: a day before the order's date, or no day, is refused ──
select is(pg_temp.save(current_setting('o.b'), null, pg_temp.stored(current_setting('o.b'), '{"A": -1}')),
  'ERR DKQ06 line_1_requested_on', 'a line wanted before the order''s date is refused');
select is(pg_temp.save(current_setting('o.b'), null,
  jsonb_build_array(pg_temp.line('A') || '{"requested_on": "2026-02-30"}')),
  'ERR DKQ06 line_1_requested_on', 'a line wanted on a day that does not exist is refused');

-- ── D8: the quote's day, in its header and on its lines, is carried to its order ──
do $d8$
declare v_q text;
begin
  v_q := pg_temp.as_user(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', '', '', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('c.id'),
    jsonb_build_array(pg_temp.line('A', pg_temp.today() + 3), pg_temp.line('B'))::text,
    jsonb_build_object('requested_on', pg_temp.today() + 20)::text))::jsonb ->> 'quote_id';
  perform set_config('q.a', v_q, false);
  perform pg_temp.as_user(1, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(101), v_q));
  perform pg_temp.as_user(1, format(
    $s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q));
  perform set_config('o.q', pg_temp.as_user(1, format($s$select public.create_order_from_quote_v1(%L, %L) ->> 'order_id'$s$,
    pg_temp.u(101), v_q)), false);
end $d8$;
select is((select (header ->> 'requested_on')::date - pg_temp.today() from public.customer_quote_revisions
            where quote_id = current_setting('q.a')::uuid and revision = 1), 20, 'the quote holds its day in its header');
select is((select string_agg(e ->> 'description' || '=' || ((e ->> 'requested_on')::date - pg_temp.today()), ',' order by e ->> 'description')
             from public.customer_quote_revisions r, jsonb_array_elements(r.lines) e
            where r.quote_id = current_setting('q.a')::uuid and r.revision = 1), 'A=20,B=20',
  'and its lines take it, as an order''s do');
select is((select (r.frozen -> 'header' ->> 'requested_on')::date - pg_temp.today() from public.customer_quote_revisions r
            where r.quote_id = current_setting('q.a')::uuid and r.revision = 1), 20, 'the sent quote froze its header');
select is(((pg_temp.draft(current_setting('o.q'))).requested_on - pg_temp.today()), 20, 'the order made from it is wanted on its day');
select is(pg_temp.days(current_setting('o.q')), 'A=20,B=20', 'and so are its lines');

do $d8b$
declare v_q text;
begin
  v_q := pg_temp.as_user(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', '', '', %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('c.id'),
    jsonb_build_array(pg_temp.line('A', pg_temp.today() + 3), pg_temp.line('B', pg_temp.today() + 6))::text))::jsonb ->> 'quote_id';
  perform pg_temp.as_user(1, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(101), v_q));
  perform pg_temp.as_user(1, format(
    $s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q));
  perform set_config('o.r', pg_temp.as_user(1, format($s$select public.create_order_from_quote_v1(%L, %L) ->> 'order_id'$s$,
    pg_temp.u(101), v_q)), false);
end $d8b$;
select is(pg_temp.days(current_setting('o.r')) || ' ' || coalesce((pg_temp.draft(current_setting('o.r'))).requested_on::text, 'none'),
  'A=3,B=6 none', 'a quote saved as an app of the last release saves it, with line days only, gives its order those days');

-- ── the quote has the order's limit: 366 days after its own date ──
-- saves a new quote dated [p_from] days from today, wanted on day [p_day] (null: none) with [p_lines]
create function pg_temp.quote(p_from int, p_day int, p_lines jsonb) returns text language sql as $$
  select pg_temp.as_user(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, %L, %L, '', '', '', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('c.id'), pg_temp.today() + p_from, pg_temp.today() + 10, p_lines::text,
    case when p_day is null then '{}'::jsonb else jsonb_build_object('requested_on', pg_temp.today() + p_day) end::text))
$$;
-- the order made from quote [p_quote], sent and accepted today
create function pg_temp.ordered(p_quote text) returns text language plpgsql as $f$
begin
  perform pg_temp.as_user(1, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(101), p_quote));
  perform pg_temp.as_user(1, format(
    $s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(101), p_quote));
  return pg_temp.as_user(1, format($s$select public.create_order_from_quote_v1(%L, %L) ->> 'order_id'$s$, pg_temp.u(101), p_quote));
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select is(pg_temp.quote(0, 367, jsonb_build_array(pg_temp.line('A'))), 'ERR DKQ06 requested_on',
  'a quote wanted 367 days ahead is refused, its day named');
select is(pg_temp.quote(0, null, jsonb_build_array(pg_temp.line('A', pg_temp.today() + 366), pg_temp.line('B', pg_temp.today() + 367))),
  'ERR DKQ06 line_2_requested_on', 'and so is one with a line wanted 367 days ahead, the line named');
do $limit$ begin
  -- dated 30 days ago, so wanted 366 days after its date
  perform set_config('q.l', pg_temp.quote(-30, 336, jsonb_build_array(pg_temp.line('A'), pg_temp.line('B'))), false);
  perform set_config('o.l', pg_temp.ordered(current_setting('q.l')::jsonb ->> 'quote_id'), false);
  -- a quote saved before the limit was held: its draft names a day beyond it, in the header and on its lines
  perform set_config('q.m', pg_temp.quote(0, 20, jsonb_build_array(pg_temp.line('A'), pg_temp.line('B')))::jsonb ->> 'quote_id', false);
  update public.customer_quote_revisions r
     set header = r.header || jsonb_build_object('requested_on', pg_temp.today() + 400),
         lines = (select jsonb_agg(e || jsonb_build_object('requested_on', pg_temp.today() + 400)) from jsonb_array_elements(r.lines) e)
   where r.quote_id = current_setting('q.m')::uuid;
  perform set_config('o.m', pg_temp.ordered(current_setting('q.m')), false);
end $limit$;
select ok(current_setting('q.l') like '{%', 'a quote wanted 366 days after its own date is saved: ' || current_setting('q.l'));
select is((pg_temp.draft(current_setting('o.l'))).requested_on - pg_temp.today(), 336, 'converted a month later, its order is wanted on that day');
select is(pg_temp.days(current_setting('o.l')), 'A=336,B=336', 'and so are its lines');
select unalike(pg_temp.save(current_setting('o.l'), pg_temp.today() + 336, pg_temp.stored(current_setting('o.l'))), 'ERR%',
  'and the order saves again unchanged');
select is(coalesce((pg_temp.draft(current_setting('o.m'))).requested_on::text, 'none'), 'none',
  'a day beyond the limit from the order''s date is dropped, as a past one is');
select is(pg_temp.days(current_setting('o.m')), 'A=-1,B=-1', 'on the lines too');
select unalike(pg_temp.save(current_setting('o.m'), null, pg_temp.stored(current_setting('o.m'))), 'ERR%',
  'and that order saves again unchanged');

select * from finish();
rollback;
