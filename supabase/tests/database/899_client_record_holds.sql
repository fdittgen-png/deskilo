-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The holds on the client records and the policy a record is kept under, by whoever administers the records.
-- The list of holds says what is kept, for whom, by whom, since when and why, and shows no purpose and no note; the list
-- of policies says which may be named now. An administrator without the right to write names a policy on an active
-- record, and changes nothing else of it. Each of it, and the placing and releasing of a hold, is asked here by every
-- right, from another business, by an assistant and with the feature off. Rolled back.
begin;
select plan(129);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00041832' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the number a made-up id was made from, so that a list of records reads as numbers
create function pg_temp.n(p uuid) returns int language sql immutable as $$ select right(p::text, 4)::int $$;
-- as person n, by an assistant when [p_assistant]: the statement's text, or the refusal's state, sentence and detail
create function pg_temp.run_as(n int, p_sql text, p_assistant boolean default false) returns text language plpgsql as $f$
declare v text; v_detail text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')
    || case when p_assistant then jsonb_build_object('client_id', 'an-assistant') else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    v := btrim('ERR ' || sqlstate || ' ' || sqlerrm || ' ' || coalesce(v_detail, ''));
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- an answer read as an object; a refusal or a missing function reads as an empty one
create function pg_temp.j(p text) returns jsonb language plpgsql immutable as $f$
begin return p::jsonb; exception when others then return '{}'::jsonb; end $f$;
create function pg_temp.closed() returns text language sql immutable as $$ select 'ERR DKN01 this page is closed to you' $$;
create function pg_temp.empty_list() returns text language sql immutable as $$ select '{"next": null, "items": []}' $$;
create function pg_temp.holds_sql(p_after jsonb default null, p_ws int default 101) returns text language sql immutable as $f$
  select case when p_after is null then format('select public.client_record_holds_v1(%L)::text', pg_temp.u(p_ws))
              else format('select public.client_record_holds_v1(%L, %L)::text', pg_temp.u(p_ws), p_after) end
$f$;
create function pg_temp.policies_sql(p_ws int default 101) returns text language sql immutable as $f$
  select format('select public.client_record_policies_v1(%L)::text', pg_temp.u(p_ws))
$f$;
create function pg_temp.place_sql(p_req int, p_record int, p_reason text, p_ws int default 101) returns text language sql immutable as $f$
  select format('select public.client_record_hold_place_v1(%L, %L, %L, %L)::text', pg_temp.u(p_ws), pg_temp.u(p_req), pg_temp.u(p_record), p_reason)
$f$;
create function pg_temp.release_sql(p_req int, p_hold uuid, p_reason text, p_ws int default 101) returns text language sql immutable as $f$
  select format('select public.client_record_hold_release_v1(%L, %L, %L, %L)::text', pg_temp.u(p_ws), pg_temp.u(p_req), p_hold, p_reason)
$f$;
create function pg_temp.change_sql(p_req int, p_record int, p_revision int, p_changes jsonb, p_ws int default 101) returns text language sql immutable as $f$
  select format('select public.client_record_update_v1(%L, %L, %L, %s, %L)::text', pg_temp.u(p_ws), pg_temp.u(p_req), pg_temp.u(p_record), p_revision, p_changes)
$f$;
-- the change that names the policy [p] and nothing else
create function pg_temp.policy(p int) returns jsonb language sql immutable as $$ select jsonb_build_object('retention_policy_id', pg_temp.u(p)) $$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Ada, who administers the records and may not write them; 3 Will, who may write and nothing else; 4 Pia, a
-- practitioner Carla is assigned to, who reads and writes; 5 Carla and 6 Dan, clients; 7 Ben, who administers and writes;
-- 8 Zoe, who administers and is paused; 9 Sam, an administrator of the business with no right on the records; 10 a person
-- outside; 11 the owner of another business, 12 its client; 13 Eva, who administers the records and leaves
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cr4183h-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 13) n;
update public.profiles set display_name = case id when pg_temp.u(2) then 'Ada Example' when pg_temp.u(5) then 'Carla Example'
                                                  when pg_temp.u(6) then 'Dan Example' when pg_temp.u(7) then 'Ben Example'
                                                  when pg_temp.u(12) then 'Far Example' when pg_temp.u(13) then 'Eva Example' end
 where id in (pg_temp.u(2), pg_temp.u(5), pg_temp.u(6), pg_temp.u(7), pg_temp.u(12), pg_temp.u(13));
-- the other business lives where its day is not the day of UTC at this very hour
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Practice Holds', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"customRoles": true, "clientRecords": true}'),
  (pg_temp.u(102), 'Far Practice', 'FR', 'EUR',
   case when extract(hour from now() at time zone 'UTC') >= 10 then 'Pacific/Kiritimati' else 'Pacific/Pago_Pago' end,
   pg_temp.u(11), '{"clientRecords": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 9, case when n = 8 then 'paused' else 'active' end, '2020-01-01'
  from generate_series(1, 13) n where n not in (10, 11, 12);
insert into public.members (id, workspace_id, user_id, is_owner, status, joined_at) values
  (pg_temp.u(211), pg_temp.u(102), pg_temp.u(11), true, 'active', '2020-01-01'),
  (pg_temp.u(212), pg_temp.u(102), pg_temp.u(12), false, 'active', '2020-01-01'),
  (pg_temp.u(214), pg_temp.u(102), null, false, 'active', '2020-01-01');
-- a client without an account, known by the name on their invoices
insert into public.billing_parties (member_id, workspace_id, first_name, last_name) values (pg_temp.u(214), pg_temp.u(102), 'Paper', 'Client');
insert into public.workspace_roles (id, workspace_id, key, permissions, names, active, builtin) values
  (pg_temp.u(301), pg_temp.u(101), 'records', '{administerClientRecords}', '{"en": "Records"}', true, false),
  (pg_temp.u(302), pg_temp.u(101), 'writing', '{writeClientRecords}', '{"en": "Writing"}', true, false),
  (pg_temp.u(303), pg_temp.u(101), 'practice', '{readClientRecords,writeClientRecords}', '{"en": "Practice"}', true, false),
  (pg_temp.u(304), pg_temp.u(101), 'both', '{administerClientRecords,writeClientRecords}', '{"en": "Both"}', true, false);
insert into public.workspace_role_members (workspace_id, role_id, member_id)
select pg_temp.u(101), pg_temp.u(r), pg_temp.u(m) from (values (301, 202), (301, 208), (301, 213), (302, 203), (303, 204), (304, 207)) x(r, m);

-- who is refused everything that is the administrator's; each case is asked of all of them
create temp table shut (n int, who text, assistant boolean);
insert into shut values (3, 'who may only write', false), (4, 'a practitioner who reads and writes', false), (5, 'a client', false),
  (8, 'a record administrator who is paused', false), (9, 'an administrator of the business without the right', false),
  (10, 'a person outside', false), (11, 'the owner of another business', false), (2, 'the assistant of the record administrator', true);
grant select on shut to authenticated;

select is(pg_temp.run_as(2, pg_temp.holds_sql()), pg_temp.empty_list(), 'a business without a hold has an empty list');
select is(pg_temp.run_as(2, pg_temp.policies_sql()), '{"items": []}', 'and without a policy an empty list of those');

-- the day of the business
create function pg_temp.today(p_ws int default 101) returns date language sql stable as $$ select public.workspace_today(pg_temp.u(p_ws)) $$;
insert into public.retention_policies (id, workspace_id, name, period_months, basis, category, clock_start, end_action, effective_from, retired_at) values
  (pg_temp.u(501), pg_temp.u(101), 'One year', 12, 'Basismark', 'operational', 'record_date', 'anonymise', null, null),
  (pg_temp.u(502), pg_temp.u(101), 'delicate', 24, 'Basismark', 'sensitive', 'last_contact', 'archive', null, null),
  (pg_temp.u(503), pg_temp.u(101), 'Retired', 12, 'Basismark', 'operational', 'record_date', 'erase', null, now()),
  (pg_temp.u(504), pg_temp.u(101), 'From tomorrow', 12, 'Basismark', 'operational', 'record_date', 'erase', pg_temp.today() + 1, null),
  (pg_temp.u(505), pg_temp.u(101), 'No period', null, 'Basismark', 'operational', 'record_date', 'erase', null, null),
  (pg_temp.u(506), pg_temp.u(101), 'From today', 6, 'Basismark', 'operational', 'record_date', 'erase', pg_temp.today(), null),
  (pg_temp.u(511), pg_temp.u(102), 'Far today', 12, 'Basismark', 'operational', 'record_date', 'erase', pg_temp.today(102), null),
  (pg_temp.u(512), pg_temp.u(102), 'Far tomorrow', 12, 'Basismark', 'operational', 'record_date', 'erase', pg_temp.today(102) + 1, null);
-- the first policy is of its second version
update public.retention_policies set period_months = 18 where id = pg_temp.u(501);
-- a record of client [p_member] under [p_policy], or under none
create function pg_temp.record(p_id int, p_member int, p_policy int, p_state text default 'active', p_category text default 'operational', p_ws int default 101)
returns void language sql as $f$
  insert into public.client_records (id, workspace_id, member_id, purpose, category, retention_policy_id, retention_policy_version,
                                     author_member_id, state)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.u(p_member), 'Purposemark ' || p_id, p_category, pg_temp.u(p_policy),
          (select version from public.retention_policies where id = pg_temp.u(p_policy)),
          pg_temp.u(case p_ws when 101 then 201 else 211 end), p_state)
$f$;
do $d$ begin
  perform pg_temp.record(401, 205, null), pg_temp.record(402, 205, 506), pg_temp.record(403, 205, 502, 'active', 'sensitive'),
          pg_temp.record(404, 206, null, 'archived'), pg_temp.record(405, 206, null), pg_temp.record(406, 213, null),
          pg_temp.record(411, 212, null, 'active', 'operational', 102), pg_temp.record(412, 214, null, 'active', 'operational', 102);
end $d$;
insert into public.client_record_note_revisions (workspace_id, record_id, member_id, note_id, revision, category, body, author_member_id, written_by_member_id)
values (pg_temp.u(101), pg_temp.u(401), pg_temp.u(205), pg_temp.u(451), 1, 'operational', 'Notemark', pg_temp.u(201), pg_temp.u(201));
insert into public.client_record_assignments (workspace_id, member_id, assignee_member_id, assigned_by_member_id)
values (pg_temp.u(101), pg_temp.u(205), pg_temp.u(204), pg_temp.u(201));

-- ── the policies that may be named ──────────────────────────────────────────────────────────────────────────────────
create temp table named as select jsonb_build_object('items', jsonb_build_array(
    jsonb_build_object('id', pg_temp.u(502), 'name', 'delicate', 'category', 'sensitive', 'period_months', 24, 'action', 'archive'),
    jsonb_build_object('id', pg_temp.u(506), 'name', 'From today', 'category', 'operational', 'period_months', 6, 'action', 'erase'),
    jsonb_build_object('id', pg_temp.u(501), 'name', 'One year', 'category', 'operational', 'period_months', 18, 'action', 'anonymise'))) as answer;
select is(pg_temp.j(pg_temp.run_as(n, pg_temp.policies_sql())), (select answer from named),
          who || ' sees by name the policies in force that have a period: id, name, kind, months and action')
  from (values (2, 'who may only administer'), (3, 'who may only write'), (4, 'a practitioner who writes'), (7, 'who may do both'), (1, 'the owner')) x(n, who);
select is(pg_temp.run_as(n, pg_temp.policies_sql(), assistant), pg_temp.closed(), 'the policies are closed to ' || who)
  from shut where n not in (3, 4);
select is((select string_agg(x ->> 'name', ',') from jsonb_array_elements(pg_temp.j(pg_temp.run_as(11, pg_temp.policies_sql(102))) -> 'items') x), 'Far today',
          'a policy is in force by the day of its own business, and another business has its own');

-- ── a policy named on an active record ──────────────────────────────────────────────────────────────────────────────
create function pg_temp.stands(p_record int) returns text language sql stable as $f$
  select concat_ws(',', r.state, r.purpose, r.revision, coalesce(pg_temp.n(r.retention_policy_id)::text, 'none'), r.retention_policy_version)
    from public.client_records r where r.id = pg_temp.u(p_record)
$f$;
select is(pg_temp.run_as(2, pg_temp.change_sql(600 + i, 401, 1, c)), pg_temp.closed(), 'who may only administer does not change ' || what)
  from (values (1, '{"purpose": "x"}'::jsonb, 'the purpose'), (2, '{"state": "archived"}', 'the state'), (3, '{}', 'nothing at all'),
               (4, '{"retention_policy_id": null}', 'the policy to none'), (5, '["x"]', 'by a list'),
               (6, pg_temp.policy(501) || '{"purpose": "x"}', 'the purpose beside the policy'),
               (7, pg_temp.policy(501) || '{"state": "archived"}', 'the state beside the policy'),
               (8, pg_temp.policy(501) || '{"category": "sensitive"}', 'a word no change knows beside the policy')) x(i, c, what);
select is(pg_temp.run_as(n, pg_temp.change_sql(620 + n, 401, 1, pg_temp.policy(501)), assistant), pg_temp.closed(), 'no policy is named by ' || who)
  from shut where n <> 4;
select is(pg_temp.run_as(2, pg_temp.change_sql(640, 411, 1, pg_temp.policy(501))), pg_temp.closed(), 'a record of another business is closed');
select is(pg_temp.run_as(2, pg_temp.change_sql(641, 499, 1, pg_temp.policy(501))), pg_temp.closed(), 'like one that does not exist');
select is(pg_temp.run_as(2, pg_temp.change_sql(642, 411, 1, pg_temp.policy(511), 102)), pg_temp.closed(), 'and the right ends at its business');
select is(pg_temp.run_as(2, pg_temp.change_sql(650 + i, 401, 1, pg_temp.policy(p))), 'ERR DKX06 the policy does not keep records of this kind policy', what || ' is refused')
  from (values (1, 502, 'a policy for records of another kind'), (2, 503, 'a retired policy'), (3, 511, 'a policy of another business'),
               (4, 599, 'a policy that does not exist')) x(i, p, what);
select is(pg_temp.run_as(2, pg_temp.change_sql(660, 401, 2, pg_temp.policy(501))), 'ERR DKO05 the record changed since it was read record_changed',
          'a policy named over another revision is refused');
select is(pg_temp.stands(401), 'active,Purposemark 401,1,none', 'none of it changed the record');
select is(pg_temp.j(pg_temp.run_as(2, pg_temp.change_sql(661, 401, 1, pg_temp.policy(501)))) - 'replayed', jsonb_build_object('id', pg_temp.u(401), 'revision', 2),
          'who may only administer names a policy on an active record');
select is(pg_temp.stands(401), 'active,Purposemark 401,2,501,2', 'the record names it in its version of now, one revision on, and is otherwise as it was');
select is(pg_temp.j(pg_temp.run_as(2, pg_temp.change_sql(661, 401, 1, pg_temp.policy(501)))),
          jsonb_build_object('id', pg_temp.u(401), 'revision', 2, 'replayed', true), 'the same request again answers the first');
select matches(pg_temp.run_as(2, pg_temp.change_sql(661, 401, 2, pg_temp.policy(506))), '^ERR DKG07', 'and takes nothing else');
select is(pg_temp.stands(401), 'active,Purposemark 401,2,501,2', 'the record changed once');
select is(pg_temp.j(pg_temp.run_as(4, pg_temp.change_sql(662, 401, 2, pg_temp.policy(506) || '{"purpose": "Purposemark by Pia"}'))) ->> 'revision', '3',
          'who writes changes the purpose and the policy together, as before');
select is(pg_temp.j(pg_temp.run_as(7, pg_temp.change_sql(663, 401, 3, '{"retention_policy_id": null}'))) ->> 'revision', '4', 'who may do both takes a policy away');
select is(pg_temp.j(pg_temp.run_as(7, pg_temp.change_sql(664, 401, 4, pg_temp.policy(501)))) ->> 'revision', '5', 'and names one');
select is(pg_temp.stands(401), 'active,Purposemark by Pia,5,501,2', 'each a revision of its own');
select is(pg_temp.j(pg_temp.run_as(2, pg_temp.change_sql(665, 403, 1, pg_temp.policy(502)))) ->> 'revision', '2', 'a sensitive record takes a policy of its kind');
select is(pg_temp.j(pg_temp.run_as(2, pg_temp.change_sql(666, 404, 1, pg_temp.policy(501)))) ->> 'revision', '2', 'an archived record takes one as before');

-- ── a hold placed ───────────────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.no_hold() returns text language sql immutable as $$ select 'ERR DKN01 not allowed to hold the client records' $$;
create function pg_temp.hold_of(p_record int) returns uuid language sql stable as $f$
  select id from public.client_record_holds
   where workspace_id = pg_temp.u(101) and record_id is not distinct from pg_temp.u(p_record) order by released_at is null desc limit 1
$f$;
select is(pg_temp.run_as(n, pg_temp.place_sql(700 + n, r, 'A claim'), assistant), pg_temp.no_hold(),
          'no hold on ' || case when r is null then 'the business' else 'a record' end || ' by ' || who)
  from shut cross join (values (401), (null)) x(r);
select is(pg_temp.run_as(2, pg_temp.place_sql(720, r, 'A claim')), 'ERR DKX07 not a client record of the business hold_record', what || ' takes no hold')
  from (values (411, 'a record of another business'), (499, 'a record that does not exist')) x(r, what);
select is(pg_temp.run_as(2, pg_temp.place_sql(721, null, 'A claim', 102)), pg_temp.no_hold(), 'the right to hold ends at its business');
select is(pg_temp.run_as(2, pg_temp.place_sql(722, 401, r)), 'ERR DKX07 a hold names its reason hold_reason', 'a hold with ' || what || ' is refused')
  from (values (null, 'no reason'), ('   ', 'a blank reason'), (repeat('x', 501), 'a reason too long')) x(r, what);
select is((select count(*)::int from public.client_record_holds where workspace_id in (pg_temp.u(101), pg_temp.u(102))), 0, 'and none of it left a hold');
create temp table first_hold as select pg_temp.j(pg_temp.run_as(2, pg_temp.place_sql(730, 401, '  A claim  '))) as a;
select is((select a ->> 'id' from first_hold), pg_temp.hold_of(401)::text, 'who may only administer holds a record');
select is(pg_temp.j(pg_temp.run_as(2, pg_temp.place_sql(730, 401, '  A claim  '))), (select a || '{"replayed": true}' from first_hold),
          'the same request again answers the first');
select is(pg_temp.run_as(7, pg_temp.place_sql(731, 401, 'Another')), 'ERR DKX07 this hold is already in place hold_in_place', 'a second hold on the record is refused');

-- ── the list of holds ───────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(n, pg_temp.holds_sql(), assistant), pg_temp.closed(), 'the holds are closed to ' || who) from shut;
select is(pg_temp.run_as(2, pg_temp.holds_sql(null, 102)), pg_temp.closed(), 'and to the administrator of another business');
do $d$ begin
  perform pg_temp.run_as(7, pg_temp.place_sql(732, null, 'An inquiry'));
  perform pg_temp.run_as(13, pg_temp.place_sql(733, 405, 'A dispute'));
  perform pg_temp.run_as(2, pg_temp.place_sql(734, 406, 'Her own'));
  perform pg_temp.run_as(11, pg_temp.place_sql(735 + n, 411 + n, 'Far claim', 102)) from generate_series(0, 1) n;
end $d$;
-- the holds one after the other in time, the one on the business last; no hold changes but by its release
alter table public.client_record_holds disable trigger user;
update public.client_record_holds set placed_at = timestamptz '2026-11-01 10:00:00.123456+00'
  + case pg_temp.n(record_id) when 401 then interval '0' when 405 then interval '1 day' when 406 then interval '2 days' else interval '9 days' end
 where workspace_id = pg_temp.u(101);
alter table public.client_record_holds enable trigger user;
create function pg_temp.items(p_who int default 2, p_ws int default 101) returns table (i bigint, e jsonb) language sql as $f$
  select t.i, t.e from jsonb_array_elements(pg_temp.j(pg_temp.run_as(p_who, pg_temp.holds_sql(null, p_ws))) -> 'items') with ordinality t(e, i)
$f$;
select is((select string_agg(coalesce(pg_temp.n((e -> 'record' ->> 'record_id')::uuid)::text, e ->> 'scope'), ',' order by i) from pg_temp.items()), 'business,401,405,406',
          'the hold on the business comes first though it is the last, then the others by the time they were placed');
select is((select e from pg_temp.items() where i = 2),
          jsonb_build_object('id', pg_temp.hold_of(401), 'scope', 'record', 'placed_by_name', 'Ada Example', 'placed_at', timestamptz '2026-11-01 10:00:00.123456+00',
            'reason', 'A claim', 'record', (select jsonb_build_object('record_id', r.id, 'member_id', r.member_id, 'member_name', 'Carla Example',
              'category', 'operational', 'created_at', r.created_at, 'state', 'active') from public.client_records r where r.id = pg_temp.u(401))),
          'a hold on a record says who placed it, when and why, and of the record its client, kind, day and state');
select is((select e - 'id' - 'placed_at' from pg_temp.items() where i = 1),
          jsonb_build_object('scope', 'business', 'placed_by_name', 'Ben Example', 'reason', 'An inquiry', 'record', null),
          'a hold on the business names no record');
select unalike(pg_temp.run_as(1, pg_temp.holds_sql()), '%mark%', 'no purpose, no note and no basis stands in the list');
select is((select string_agg(pg_temp.n((e -> 'record' ->> 'record_id')::uuid) || ' ' || (e -> 'record' ->> 'member_name'), ',' order by e -> 'record' ->> 'record_id') from pg_temp.items(11, 102)),
          '411 Far Example,412 Paper Client', 'another business sees its own holds alone, with the client who has no account by the name on their invoices');
-- Eva, who placed the hold on 405 and is the client of 406, erases her membership and with it her account's name
select is(pg_temp.run_as(13, format('select public.erase_my_membership(%L)::text', pg_temp.u(101))), '', 'Eva erases her membership');
select is((select jsonb_agg(jsonb_build_array(e -> 'placed_by_name', e -> 'record' -> 'member_name', e -> 'reason') order by i) from pg_temp.items() where i > 2),
          '[[null, "Dan Example", "A dispute"], ["Ada Example", null, "Her own"]]'::jsonb, 'her hold stays, without her name, and so does the one on her record');
select is(pg_temp.run_as(2, pg_temp.change_sql(670, 406, 2, pg_temp.policy(501))), 'ERR DKO01 an archived record is no longer changed record_archived',
          'the held record of an erased membership takes no policy, as before');
select is((select count(*)::int from public.client_record_reads where workspace_id = pg_temp.u(101)), 0, 'and reading the list is no read of a record');

-- ── a hold released ─────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(n, pg_temp.release_sql(740 + n, pg_temp.hold_of(401), 'Settled'), assistant), pg_temp.no_hold(), 'no hold is released by ' || who) from shut;
select is(pg_temp.run_as(2, pg_temp.release_sql(760, pg_temp.hold_of(401), r)), 'ERR DKX07 a hold is released with its reason hold_reason', 'a release with ' || what || ' is refused')
  from (values (null, 'no reason'), ('   ', 'a blank reason'), (repeat('x', 501), 'a reason too long')) x(r, what);
select is(pg_temp.run_as(2, pg_temp.release_sql(761, h, 'Settled')), 'ERR DKX07 no such hold in place hold_unknown', what || ' is not released')
  from (select id as h, 'a hold of another business' as what from public.client_record_holds where record_id = pg_temp.u(411)
        union all select pg_temp.u(499), 'a hold that does not exist') x;
select is((select count(*)::int from public.client_record_holds where released_at is not null and workspace_id in (pg_temp.u(101), pg_temp.u(102))), 0, 'and every hold is still in place');
select is(pg_temp.j(pg_temp.run_as(2, pg_temp.release_sql(762, pg_temp.hold_of(401), 'Settled'))) ->> 'id', pg_temp.hold_of(401)::text, 'who may only administer releases a hold');
select is(pg_temp.j(pg_temp.run_as(2, pg_temp.release_sql(762, pg_temp.hold_of(401), 'Settled'))) ->> 'replayed', 'true', 'the same request again answers the first');
select is(pg_temp.run_as(2, pg_temp.release_sql(763, pg_temp.hold_of(401), 'Settled')), 'ERR DKX07 no such hold in place hold_unknown', 'a hold already released is not released again');
select is((select string_agg(coalesce(pg_temp.n((e -> 'record' ->> 'record_id')::uuid)::text, e ->> 'scope'), ',' order by i) from pg_temp.items()), 'business,405,406',
          'a released hold is no longer in the list');
select unalike(pg_temp.run_as(2, pg_temp.place_sql(764, 401, 'A new claim')), 'ERR%', 'and the record can be held again');

-- ── the pages ───────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(2, pg_temp.holds_sql(k)), 'ERR DKO01 the next page is asked by the key the last one gave page_key', 'a key that is ' || what || ' is refused')
  from (values ('a word', '"later"'::jsonb), ('half a key', jsonb_build_object('id', pg_temp.u(1))),
               ('no time', jsonb_build_object('id', pg_temp.u(1), 'placed_at', 'soon')),
               ('no id', '{"id": "one", "placed_at": "2026-12-01T10:00:00Z"}'::jsonb), ('empty', '{"id": null, "placed_at": null}'::jsonb)) x(what, k);
select is(pg_temp.run_as(4, pg_temp.holds_sql('"later"')), pg_temp.closed(), 'and who may not see the page is not told so');
-- 120 more records of Dan's, each held since one and the same time, after the holds that are there, whatever the day
do $d$ begin perform pg_temp.record(1000 + n, 206, null) from generate_series(1, 121) n; end $d$;
insert into public.client_record_holds (workspace_id, record_id, reason, placed_by_member_id, placed_at)
select pg_temp.u(101), pg_temp.u(1000 + n), 'Many', pg_temp.u(202), date_trunc('day', now()) + interval '16 days 10:00:00.123456' from generate_series(1, 120) n;
-- every page in the order they came: the page, the place in it and the hold; [p_between] is run after the first
create function pg_temp.pages(p_between text default null) returns table (page int, id uuid) language plpgsql as $f$
declare
  v jsonb;
  v_after jsonb;
begin
  for i in 1..20 loop
    v := pg_temp.j(pg_temp.run_as(2, pg_temp.holds_sql(v_after)));
    return query select i, (e ->> 'id')::uuid from jsonb_array_elements(v -> 'items') with ordinality t(e, n) order by n;
    if i = 1 and p_between is not null then execute p_between; end if;
    v_after := nullif(v -> 'next', 'null'::jsonb);
    exit when v_after is null;
  end loop;
end $f$;
create temp table turned as select row_number() over () as n, p.* from pg_temp.pages() p;
select is((select string_agg(c::text, ',' order by page) from (select page, count(*) c from turned group by page) x), '50,50,24', 'the 124 holds come in pages of fifty');
select is((select array_agg(id order by n) from turned),
          (select array_agg(id order by record_id is not null, placed_at, id) from public.client_record_holds where workspace_id = pg_temp.u(101) and released_at is null),
          'none lost and none repeated among 120 of one time, the business first and then by time');
create temp table while_turned as select row_number() over () as n, p.* from pg_temp.pages(format(
  'insert into public.client_record_holds (workspace_id, record_id, reason, placed_by_member_id, placed_at) values (%L, %L, %L, %L, %L)',
  pg_temp.u(101), pg_temp.u(1121), 'Later', pg_temp.u(202), date_trunc('day', now()) + interval '17 days 10 hours')) p;
select is((select array_agg(id order by n) from while_turned), (select array_agg(id order by n) from turned) || pg_temp.hold_of(1121),
          'a hold placed while the pages are turned moves none and comes last');
create temp table while_released as select row_number() over () as n, p.* from pg_temp.pages(format(
  'update public.client_record_holds set released_at = now(), released_by_member_id = %L, release_reason = %L where id = %L',
  pg_temp.u(202), 'Settled', (select id from turned where n = 50))) p;
select is((select array_agg(id order by n) from while_released), (select array_agg(id order by n) from while_turned),
          'nor does the release of the very hold the next page is asked by');
do $d$ begin
  perform pg_temp.record(2000 + n, 212, null, 'active', 'operational', 102) from generate_series(1, 48) n;
end $d$;
insert into public.client_record_holds (workspace_id, record_id, reason, placed_by_member_id)
select pg_temp.u(102), pg_temp.u(2000 + n), 'Many', pg_temp.u(211) from generate_series(1, 48) n;
select is((select jsonb_array_length(a -> 'items') || ',' || (a ->> 'next' is null)::text from pg_temp.j(pg_temp.run_as(11, pg_temp.holds_sql(null, 102))) a), '50,true',
          'a list of exactly fifty has no next page');

-- ── the feature off, and who may call at all ────────────────────────────────────────────────────────────────────────
update public.workspaces set feature_flags = feature_flags || '{"clientRecords": false}' where id = pg_temp.u(101);
select is(pg_temp.run_as(1, q), said, 'with the feature off the owner too is refused ' || what)
  from (values (pg_temp.holds_sql(), pg_temp.closed(), 'the holds'), (pg_temp.policies_sql(), pg_temp.closed(), 'the policies'),
               (pg_temp.change_sql(680, 405, 1, pg_temp.policy(501)), pg_temp.closed(), 'to name a policy'),
               (pg_temp.place_sql(780, 402, 'A claim'), 'ERR DKN01 the client records are off', 'to place a hold'),
               (pg_temp.release_sql(781, pg_temp.hold_of(405), 'Settled'), 'ERR DKN01 the client records are off', 'to release one')) x(q, said, what);
select is((select string_agg(p.proname || ' ' || r.r, ',' order by p.proname, r.r) from pg_proc p cross join (values ('anon'), ('authenticated')) r(r)
            where p.pronamespace = 'public'::regnamespace and p.proname in ('client_record_holds_v1', 'client_record_policies_v1')
              and has_function_privilege(r.r, p.oid, 'execute')),
          'client_record_holds_v1 authenticated,client_record_policies_v1 authenticated', 'both lists are for people signed in only');

select * from finish();
rollback;
