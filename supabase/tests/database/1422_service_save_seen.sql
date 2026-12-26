-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Two people who change the same item do not undo each other: a save names what its form showed, a value that is another one by now
-- is not overwritten and is named with what it is, when it was changed and by whom; changes of different values both go through. The
-- same request has one effect. Without the right, from another business and as an assistant nothing is saved. Rolled back.
begin;
select plan(48);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- runs one statement as an account and answers its value, or the refusal with its detail
create or replace function pg_temp.run_as(p_user int, p_sql text, p_delegated boolean default false) returns text language plpgsql as $f$
declare
  v text;
  v_detail text;
begin
  perform set_config('request.jwt.claims', case when p_user = 0 then '' else
    (jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text end, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    v := btrim('ERR ' || sqlstate || ' ' || coalesce(v_detail, ''));
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
-- saves p_changes of the item 501 against p_seen
create or replace function pg_temp.save(p_user int, p_req int, p_seen text, p_changes text, p_ws int default 101, p_delegated boolean default false,
                                        p_item int default 501) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.save_service_v1(%L, %L, %L, %L::jsonb, %L::jsonb)::text',
    pg_temp.u(p_ws), pg_temp.u(p_item), pg_temp.u(p_req), p_seen, p_changes), p_delegated)
$f$;
-- one key of an answer, or the refusal as it is
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
-- the values that moved, as "field=now by name"
create or replace function pg_temp.moved(p text) returns text language sql immutable as $f$
  select case when p like 'ERR DK409 {%' then
    (select string_agg((x ->> 'field') || '=' || coalesce(x ->> 'now', 'nothing') || coalesce(' (' || (x ->> 'label') || ')', '')
                       || ' by ' || coalesce(x ->> 'changed_by', 'nobody named')
                       || case when x ? 'changed_at' then '' else ' at no time' end, ', ')
       from jsonb_array_elements(substr(p, 11)::jsonb -> 'fields') x) else p end
$f$;
create or replace function pg_temp.item(k text, p_item int default 501) returns text language sql as $f$
  select to_jsonb(s) ->> k from public.services s where s.id = pg_temp.u(p_item)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'seen-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 5) n;
update public.profiles set display_name = case id when pg_temp.u(1) then 'Bob' when pg_temp.u(2) then 'Ada' when pg_temp.u(5) then 'Cleo' else display_name end;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Seen A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true}', '{"admin": ["manageServices"]}'),
  (pg_temp.u(102), 'Seen B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4), '{"services": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, true, 'active'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key, active) values
  (pg_temp.u(801), pg_temp.u(101), 'Own 20', 20, 'S', false, 'standard', true),
  (pg_temp.u(802), pg_temp.u(102), 'Other 20', 20, 'S', false, 'standard', true),
  (pg_temp.u(803), pg_temp.u(101), 'Own 10', 10, 'S', false, 'reduced', true);
insert into public.services (id, workspace_id, name, price_cents, description) values
  (pg_temp.u(501), pg_temp.u(101), 'Coffee', 450, null), (pg_temp.u(502), pg_temp.u(102), 'Theirs', 100, null);

-- ── a price changed in between ──
select is(pg_temp.run_as(2, format('update public.services set price_cents = 480 where id = %L returning price_cents::text', pg_temp.u(501))), '480',
  'an app of the last release writes the row directly, as before');
select is(pg_temp.moved(pg_temp.save(1, 701, '{"price_cents": 450}', '{"price_cents": 500}')), 'price_cents=480 by Ada',
  'a price changed in between is not overwritten: the refusal says what it is now, when it was changed and by whom');
select is(pg_temp.item('price_cents'), '480', 'and the price stays');
select is(pg_temp.f(pg_temp.save(1, 702, '{"description": null}', '{"description": "Fair trade"}'), 'description'), 'Fair trade',
  'and a change of another field goes through');
select is(pg_temp.item('price_cents'), '480', 'without touching the price');
select is(pg_temp.moved(pg_temp.save(1, 703, '{"price_cents": 450}', '{"price_cents": 500}')), 'price_cents=480 by Ada',
  'the price is still said to be changed by the person who changed it, not by the last one who saved the item');
select is(pg_temp.f(pg_temp.save(1, 704, '{"price_cents": 480}', '{"price_cents": 500}'), 'price_cents'), '500',
  'saved again with the new price as the seen one, the own price is kept');

-- ── the same value typed by both, nothing and an empty text ──
select is(pg_temp.f(pg_temp.save(2, 705, '{"price_cents": 480}', '{"price_cents": 500}'), 'price_cents'), '500', 'a change to what is stored already is no conflict');
select is(pg_temp.f(pg_temp.save(2, 706, '{"level": ""}', '{"level": null}'), 'level'), null, 'nothing and an empty text are the same');
select is(pg_temp.f(pg_temp.save(2, 707, '{"vat_rate_id": ""}', format('{"vat_rate_id": "%s"}', pg_temp.u(801))), 'vat_rate_id'), pg_temp.u(801)::text,
  'the usual rate is no rate: a rate seen as empty is taken');

-- ── two values of which one differs ──
select is(pg_temp.moved(pg_temp.save(1, 708, '{"name": "Coffee", "price_cents": 450}', '{"name": "Espresso", "price_cents": 520}')), 'price_cents=500 by Bob',
  'of two changes one meets another value: only that one is named');
select is(pg_temp.item('name'), 'Coffee', 'and neither is written');
select is(pg_temp.moved(pg_temp.save(1, 709, '{"vat_rate_id": null}', format('{"vat_rate_id": "%s"}', pg_temp.u(803)))),
  'vat_rate_id=' || pg_temp.u(801) || ' (Own 20) by Ada', 'a rate is named beside its id');
select is(pg_temp.moved(pg_temp.save(2, 710, '{"price_cents": 1, "description": "Old"}', '{"price_cents": 2, "description": "New"}')),
  'price_cents=500 by Bob, description=Fair trade by Bob', 'several values that moved are all named, in the order of the form');

-- ── the same request twice ──
select is(pg_temp.f(pg_temp.save(1, 711, '{"price_cents": 500}', '{"price_cents": 550}'), 'price_cents'), '550', 'a save');
do $$ begin perform pg_temp.save(2, 712, '{"price_cents": 550}', '{"price_cents": 560}'); end $$;
select is(pg_temp.f(pg_temp.save(1, 711, '{"price_cents": 500}', '{"price_cents": 550}'), 'price_cents'), '550', 'sent again it answers what it saved');
select is(pg_temp.item('price_cents'), '560', 'and does not undo what came after it');
select is(pg_temp.save(1, 711, '{"price_cents": 500}', '{"price_cents": 570}'), 'ERR DKG30 {"reason": "request_changed"}', 'the same id with other content is refused');
select is(pg_temp.save(2, 711, '{"price_cents": 500}', '{"price_cents": 550}'), 'ERR DKG31 {"reason": "request_owner"}', 'and so is the id of somebody else');

-- ── who may ──
select is(pg_temp.save(3, 720, '{"price_cents": 560}', '{"price_cents": 1}'), 'ERR DKN01', 'a member without the right to the services is refused');
select is(pg_temp.save(0, 721, '{"price_cents": 560}', '{"price_cents": 1}'), 'ERR DKN01', 'a caller without a session is refused');
select is(pg_temp.save(1, 722, '{"price_cents": 560}', '{"price_cents": 1}', 101, true), 'ERR DKN01', 'an assistant is refused');
select is(pg_temp.save(4, 723, '{"price_cents": 560}', '{"price_cents": 1}'), 'ERR DKN01', 'the owner of another business is refused');
select is(pg_temp.save(4, 724, '{"price_cents": 560}', '{"price_cents": 1}', 102), 'ERR DKG04', 'and does not reach the item under the own business');
select is(pg_temp.save(1, 725, '{"price_cents": 100}', '{"price_cents": 1}', 101, false, 502), 'ERR DKG04', 'nor does this owner reach an item of the other one');
select is(pg_temp.item('price_cents'), '560', 'nothing of all this is written');

-- ── who is named ──
do $$ begin perform pg_temp.save(5, 726, '{"description": "Fair trade"}', '{"description": "Organic"}'); end $$;
select is(pg_temp.moved(pg_temp.save(1, 729, '{"description": "Fair trade"}', '{"description": "New"}')), 'description=Organic by Cleo', 'somebody of the business is named');
update public.members set status = 'exited' where id = pg_temp.u(205);
select is(pg_temp.moved(pg_temp.save(1, 729, '{"description": "Fair trade"}', '{"description": "New"}')), 'description=Organic by nobody named',
  'somebody who left it is not');

-- ── the function switched off ──
update public.workspaces set feature_flags = '{"services": false}' where id = pg_temp.u(101);
select is(pg_temp.f(pg_temp.save(1, 727, '{"active": true, "price_cents": 560}', '{"active": false, "price_cents": 600}'), 'active'), 'false',
  'with the services switched off an item that is there is still corrected and archived, as by the direct write');
select is(pg_temp.moved(pg_temp.save(2, 728, '{"active": true}', '{"active": false}')), pg_temp.save(2, 728, '{"active": true}', '{"active": false}'),
  'archived by both: done');
select is(pg_temp.item('active'), 'false', 'and it is archived');
update public.workspaces set feature_flags = '{"services": true}' where id = pg_temp.u(101);

-- ── rates ──
select is(pg_temp.save(1, 730, format('{"vat_rate_id": "%s"}', pg_temp.u(801)), format('{"vat_rate_id": "%s"}', pg_temp.u(802))),
  'ERR DKG11 {"field": "vat_rate_id", "reason": "vat_rate_unknown"}', 'a rate of another business is refused');
update public.vat_rates set active = false where id in (pg_temp.u(801), pg_temp.u(803));
select is(pg_temp.save(1, 731, format('{"vat_rate_id": "%s"}', pg_temp.u(801)), format('{"vat_rate_id": "%s"}', pg_temp.u(803))),
  'ERR DKG11 {"field": "vat_rate_id", "reason": "vat_rate_unknown"}', 'a rate that is no longer active is refused');
select is(pg_temp.f(pg_temp.save(1, 732, format('{"name": "Coffee", "vat_rate_id": "%s"}', pg_temp.u(803)), format('{"name": "Filter coffee", "vat_rate_id": "%s"}', pg_temp.u(801))), 'name'),
  'Filter coffee', 'the rate the item has already stays, whatever became of it');

-- ── what is no save ──
select is(pg_temp.save(1, 740, '{"stock": 1}', '{"stock": 2}'), 'ERR DKG11 {"field": "stock", "reason": "unknown"}', 'a value that is not saved here is refused');
select is(pg_temp.save(1, 741, '{}', '{"name": "Tea"}'), 'ERR DKG11 {"field": "name", "reason": "seen_missing"}', 'a change without what was seen is refused');
select is(pg_temp.save(1, 742, '{"name": "Filter coffee", "level": null}', '{"name": "Tea"}'), 'ERR DKG11 {"field": "level", "reason": "not_changed"}',
  'and so is something seen that is not changed');
select is(pg_temp.save(1, 743, '{}', '{}'), 'ERR DKG11 {"field": "changes", "reason": "malformed"}', 'a save without a change is refused');
select is(pg_temp.save(1, 744, '{"name": "Filter coffee"}', '{"name": "  "}'), 'ERR DKG11 {"field": "name", "reason": "required"}', 'an item keeps a name');
select is(pg_temp.save(1, 745, '{"price_cents": 600}', '{"price_cents": null}'), 'ERR DKG11 {"field": "price_cents", "reason": "required"}', 'and a price');
select is(pg_temp.save(1, 746, '{"price_cents": 600}', '{"price_cents": -1}'), 'ERR DKG11 {"field": "price_cents", "reason": "price_invalid"}', 'of nothing or more');
select is(pg_temp.save(1, 747, '{"promo_from": null}', '{"promo_from": "soon"}'), 'ERR DKG11 {"field": "promo_from", "reason": "malformed"}', 'a day is a day');

-- ── the answer and the note ──
select is((select count(*)::int from unnest(array['id', 'workspace_id', 'name', 'price_cents', 'active', 'vat_rate_id', 'stock', 'supply_class', 'description',
             'duration_minutes', 'category', 'category_id', 'is_public', 'sort_order', 'offered_as', 'promo_until', 'purchasable', 'modified_datetime']) k
            where not pg_temp.save(1, 750, '{"name": "Filter coffee"}', '{"name": "Tea"}')::jsonb ? k), 0, 'the answer has what a new service answers, and the values of a save');
select is(pg_temp.f(pg_temp.save(1, 750, '{"name": "Filter coffee"}', '{"name": "Tea"}'), 'value_changes'), null, 'and not the note of who changed what');
select is((select count(*)::int from unnest(public.service_saved_columns()) c
            where not exists (select 1 from information_schema.columns i where i.table_schema = 'public' and i.table_name = 'services' and i.column_name = c)), 0,
  'every value a save knows is a column of the item');
do $$ begin perform pg_temp.run_as(2, format('update public.services set value_changes = ''{"name": {"by": "%s"}}'' where id = %L', pg_temp.u(3), pg_temp.u(501))); end $$;
select is((select value_changes -> 'name' ->> 'by' from public.services where id = pg_temp.u(501)), pg_temp.u(1)::text, 'nobody writes the note by hand');
select is(has_function_privilege('anon', 'public.save_service_v1(uuid, uuid, uuid, jsonb, jsonb)', 'execute'), false, 'without an account nothing is called');
select is((select count(*)::int from public.services where id = pg_temp.u(502) and price_cents = 100 and value_changes = '{}'), 1, 'the item of the other business is as it was');

select * from finish();
rollback;
