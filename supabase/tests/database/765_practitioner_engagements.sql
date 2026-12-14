-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4352 / #4733 (1184): a practitioner's engagements, dated and several at once. The upgrade gives every practitioner kept
-- from before one engagement "not stated" with no start and no end, and leaves the practitioner and an engagement already
-- there as they were. As `authenticated`: an employee linked to the business's own member is taken, to another business's
-- member refused in words; a contractor linked to the business's own supplier is taken, a supplier of another business
-- refused in words; two engagements of one kind never overlap, while one ended on a day and the next begun that day do,
-- and two kinds run at once; whoever reads the practitioners without the pay right reads the word and neither the member
-- nor the employment record, nor without the purchases right the supplier, while the owner reads them; a direct read of
-- the tables a reader without those rights shows no member link and no supplier link; linking a supplier needs the
-- purchases right; an assistant reads the word only and writes nothing; a save over an older revision is refused and
-- changes nothing; an engagement is ended, never deleted, and keeps its kind; an older app's save changes no engagement;
-- the person linked as an employee finds their links in their own export, and a person linked to none finds none.
-- The block between the UPGRADE markers is 1184's own text. Rolled back.
begin;
select plan(47);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004352' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as user [n] (with [p_claims] added to the token), in its own subtransaction: its answer, 'ok' for none, or
-- 'ERR <state>: <message>'
create function pg_temp.as_user(n int, p_sql text, p_claims jsonb default '{}'::jsonb) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims',
    (json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::jsonb || p_claims)::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return 'ERR ' || sqlstate || ': ' || sqlerrm;
end $f$;
-- the save of practitioner [p] over [p_revision] (null: an older app's, without engagements) with [p_engagements]
create function pg_temp.save_sql(p int, p_revision int, p_engagements jsonb) returns text language sql as $f$
  select case when p_engagements is null then format(
    $s$select left(public.session_practitioner_save_v1(%L, %L, %L, '', '{}'::uuid[], '[]'::jsonb, %s)::text, 0)$s$,
    pg_temp.u(101), pg_temp.u(p), (select display_name from public.session_practitioners where id = pg_temp.u(p)),
    coalesce(p_revision::text, 'null'))
  else format(
    $s$select left(public.session_practitioner_save_v1(%L, %L, %L, '', '{}'::uuid[], '[]'::jsonb, %s, %L::jsonb)::text, 0)$s$,
    pg_temp.u(101), pg_temp.u(p), (select display_name from public.session_practitioners where id = pg_temp.u(p)),
    coalesce(p_revision::text, 'null'), p_engagements::text) end
$f$;
create function pg_temp.rev(p int) returns int language sql as $f$
  select revision from public.session_practitioners where id = pg_temp.u(p)
$f$;
create function pg_temp.read_sql(p int, p_expr text) returns text language sql as $f$
  select format($s$select (%s)::text from jsonb_array_elements(public.session_practitioner_engagements_v1(%L, %L)) x$s$,
                p_expr, pg_temp.u(101), pg_temp.u(p))
$f$;
create function pg_temp.engagements(p int, p_kind text) returns int language sql as $f$
  select count(*)::int from public.session_practitioner_engagements where practitioner_id = pg_temp.u(p) and kind = p_kind
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'engagement4352-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 4) n;
-- 1 the owner, 2 an admin (who manages the services, not the purchases, not the pay), 3 a member who teaches here,
-- 4 the owner of another business
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio 4352', 'GB', 'GBP', 'Europe/London', pg_temp.u(1),
   '{"services": true, "sessions": true, "moneyTab": true, "purchases": true}'),
  (pg_temp.u(102), 'Elsewhere 4352', 'GB', 'GBP', 'Europe/London', pg_temp.u(4),
   '{"services": true, "sessions": true, "moneyTab": true, "purchases": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active');
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(301), pg_temp.u(101), '1', 'Emil Brandt Pilates'),
  (pg_temp.u(302), pg_temp.u(102), '1', 'Elsewhere Supplies');
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(401), pg_temp.u(101), 'Dalia'),
  (pg_temp.u(402), pg_temp.u(101), 'Emil'),
  (pg_temp.u(403), pg_temp.u(101), 'Kept from before'),
  (pg_temp.u(404), pg_temp.u(101), 'Owner already');

-- ── the upgrade over practitioners as they were before 1184 ──
-- one practitioner already has an engagement (an owner since January), the others none
insert into public.session_practitioner_engagements (workspace_id, practitioner_id, kind, valid_from)
values (pg_temp.u(101), pg_temp.u(404), 'owner', '2026-01-01');
delete from public.session_practitioner_engagements where practitioner_id in (pg_temp.u(401), pg_temp.u(402), pg_temp.u(403));

-- BEGIN UPGRADE 1184_practitioner_engagements.sql
insert into public.session_practitioner_engagements (workspace_id, practitioner_id, kind)
select p.workspace_id, p.id, 'unstated'
  from public.session_practitioners p
 where not exists (select 1 from public.session_practitioner_engagements e where e.practitioner_id = p.id);
-- END UPGRADE

select is((select count(*)::int from public.session_practitioner_engagements where practitioner_id = pg_temp.u(403)), 1,
          'a practitioner kept from before is given one engagement');
select is((select kind || ' ' || coalesce(valid_from::text, '-') || ' ' || coalesce(valid_until::text, '-')
             from public.session_practitioner_engagements where practitioner_id = pg_temp.u(403)), 'unstated - -',
          'not stated, with no start and no end: nothing is invented');
select is((select display_name || ' ' || revision from public.session_practitioners where id = pg_temp.u(403)),
          'Kept from before 1', 'the practitioner keeps its id, name and revision');
select is((select string_agg(kind, ',') from public.session_practitioner_engagements where practitioner_id = pg_temp.u(404)),
          'owner', 'a practitioner with an engagement keeps it and gets no "not stated"');
select is((select count(*)::int from public.session_practitioners where workspace_id = pg_temp.u(101)), 4,
          'no practitioner is lost');

-- ── links: the business's own member and supplier, never another business's ──
select is(pg_temp.as_user(1, pg_temp.save_sql(401, pg_temp.rev(401), jsonb_build_array(jsonb_build_object(
            'kind', 'employee', 'valid_from', '2026-01-01', 'member_id', pg_temp.u(203))))), 'ok',
          'the owner makes Dalia an employee linked to the business''s own member');
select is(pg_temp.engagements(401, 'employee'), 1, 'and the engagement is kept');
select is(pg_temp.as_user(1, pg_temp.save_sql(403, pg_temp.rev(403), jsonb_build_array(jsonb_build_object(
            'kind', 'employee', 'valid_from', '2027-01-01', 'member_id', pg_temp.u(204))))),
          'ERR DKO01: This person is not an employee of this business',
          'a member of another business is refused in words');
select is(pg_temp.as_user(1, pg_temp.save_sql(403, pg_temp.rev(403), jsonb_build_array(jsonb_build_object(
            'kind', 'employee', 'valid_from', '2027-01-01')))),
          'ERR DKO01: an employee is linked to a member, a contractor or a supplied practitioner to a supplier',
          'an employee without a member is refused');
select is(pg_temp.engagements(403, 'employee'), 0, 'and neither is kept');
select is(pg_temp.as_user(1, pg_temp.save_sql(402, pg_temp.rev(402), jsonb_build_array(jsonb_build_object(
            'kind', 'contractor', 'valid_from', '2026-02-01', 'supplier_id', pg_temp.u(301))))), 'ok',
          'the owner makes Emil a contractor linked to the business''s own supplier');
select is(pg_temp.as_user(1, pg_temp.save_sql(402, pg_temp.rev(402), jsonb_build_array(jsonb_build_object(
            'kind', 'supplied', 'valid_from', '2026-02-01', 'supplier_id', pg_temp.u(302))))),
          'ERR DKO01: This supplier belongs to another business',
          'a supplier of another business is refused in words');
select is(pg_temp.as_user(2, pg_temp.save_sql(402, pg_temp.rev(402), jsonb_build_array(jsonb_build_object(
            'kind', 'supplied', 'valid_from', '2026-03-01', 'supplier_id', pg_temp.u(301)))))
          like 'ERR DKN01%', true, 'whoever does not manage the purchases links no supplier');

-- ── dated history: one kind never overlaps, two kinds run at once ──
select is(pg_temp.as_user(1, pg_temp.save_sql(401, pg_temp.rev(401), jsonb_build_array(jsonb_build_object(
            'kind', 'employee', 'valid_from', '2026-06-01', 'member_id', pg_temp.u(203))))),
          'ERR DKO01: the engagement overlaps another of the same kind',
          'a second employee engagement over the first is refused');
select is(pg_temp.engagements(401, 'employee'), 1, 'and nothing of it is kept');
select is(pg_temp.as_user(1, pg_temp.save_sql(401, pg_temp.rev(401), jsonb_build_array(
            jsonb_build_object('id', (select id from public.session_practitioner_engagements
                                       where practitioner_id = pg_temp.u(401) and kind = 'employee'),
                               'valid_until', '2026-06-01'),
            jsonb_build_object('kind', 'employee', 'valid_from', '2026-06-01', 'member_id', pg_temp.u(203))))), 'ok',
          'one ended on a day and the next begun that day are taken in one save');
select is((select string_agg(valid_from || '..' || coalesce(valid_until::text, ''), ',' order by valid_from)
             from public.session_practitioner_engagements where practitioner_id = pg_temp.u(401) and kind = 'employee'),
          '2026-01-01..2026-06-01,2026-06-01..', 'and the history reads from-to, one after the other');
select is(pg_temp.as_user(1, pg_temp.save_sql(401, pg_temp.rev(401), jsonb_build_array(jsonb_build_object(
            'kind', 'owner', 'valid_from', '2026-03-01')))), 'ok', 'Dalia is also an owner from March');
select is((select count(*)::int from public.session_practitioner_engagements
            where practitioner_id = pg_temp.u(401) and kind <> 'unstated'
              and daterange(valid_from, valid_until, '[)') @> date '2026-07-01'), 2,
          'two kinds run at once in July');
select is(pg_temp.as_user(1, pg_temp.save_sql(401, pg_temp.rev(401), jsonb_build_array(jsonb_build_object(
            'kind', 'owner', 'valid_from', '2026-05-01', 'valid_until', '2026-04-01')))),
          'ERR DKO01: an engagement ends after it starts', 'an engagement ends after it starts');

-- ── who reads what ──
select is(pg_temp.as_user(2, pg_temp.read_sql(401, $e$string_agg(x ->> 'kind', ',' order by x ->> 'valid_from' nulls first)$e$)),
          'unstated,employee,owner,employee', 'whoever reads the practitioners reads the word');
select is(pg_temp.as_user(2, pg_temp.read_sql(401, $e$bool_or(x ? 'employment')$e$)), 'false',
          'but without the pay right no employment record');
select is(pg_temp.as_user(1, pg_temp.read_sql(401, $e$bool_or(x ? 'employment')$e$)), 'true',
          'the owner reads the employment record');
select is(pg_temp.as_user(2, pg_temp.read_sql(401, $e$bool_or(x ? 'member_id')$e$)), 'false',
          'nor the member it names');
select is(pg_temp.as_user(1, pg_temp.read_sql(401, $e$bool_or(x ? 'member_id')$e$)), 'true',
          'the owner reads the member');
select is(pg_temp.as_user(2, pg_temp.read_sql(402, $e$bool_or(x ? 'supplier_id')$e$)), 'false',
          'without the purchases right no supplier');
select is(pg_temp.as_user(1, pg_temp.read_sql(402, $e$string_agg(x ->> 'supplier_id', ',')$e$)), pg_temp.u(301)::text,
          'the owner reads the supplier');
select is(pg_temp.as_user(2, $s$select (count(kind) > 0)::text from public.session_practitioner_engagements$s$), 'true',
          'a direct read of the table gets the word');
select is(pg_temp.as_user(2, $s$select count(supplier_id)::text from public.session_practitioner_engagement_suppliers$s$),
          '0', 'but no supplier link without the purchases right');
select is(pg_temp.as_user(1, $s$select count(supplier_id)::text from public.session_practitioner_engagement_suppliers$s$),
          '1', 'while the owner reads it');
select is(pg_temp.as_user(2, $s$select count(member_id)::text from public.session_practitioner_engagement_members$s$),
          '0', 'nor a member link without the pay right');
select is(pg_temp.as_user(1, $s$select count(member_id)::text from public.session_practitioner_engagement_members$s$),
          '2', 'while the owner reads both of Dalia''s');
select is(pg_temp.as_user(2, pg_temp.read_sql(402, $e$bool_or(x ? 'supplier_name')$e$)), 'false',
          'without the purchases right no supplier''s name');
select is(pg_temp.as_user(1, pg_temp.read_sql(402, $e$string_agg(x ->> 'supplier_name', ',')$e$)), 'Emil Brandt Pilates',
          'the owner reads the supplier''s name');
select is(pg_temp.as_user(3, pg_temp.read_sql(401, $e$count(*)$e$)) like 'ERR DKN01%', true,
          'a member who does not manage the services reads no engagement');
select is(pg_temp.as_user(3, $s$select count(*)::text from public.session_practitioner_engagements$s$), '0',
          'nor the table');

-- ── an assistant reads the word and writes nothing ──
select is(pg_temp.as_user(1, pg_temp.read_sql(401, $e$count(*) > 0 and not bool_or(x ? 'member_id')$e$),
                          '{"client_id": "assistant"}'::jsonb), 'true', 'an assistant reads the word, not the link');
select is(pg_temp.as_user(1, pg_temp.save_sql(403, pg_temp.rev(403), jsonb_build_array(jsonb_build_object(
            'kind', 'owner', 'valid_from', '2026-01-01'))), '{"client_id": "assistant"}'::jsonb) like 'ERR DKN01%', true,
          'an assistant''s save is refused');
-- refused by the assistants' deny policy (42501) or, before it, by the sessions' rule (DKN01): any other answer is shown
select is(regexp_replace(pg_temp.as_user(1, format($s$insert into public.session_practitioner_engagements (workspace_id,
            practitioner_id, kind, valid_from) values (%L, %L, 'owner', '2026-01-01')$s$, pg_temp.u(101), pg_temp.u(403)),
            '{"client_id": "assistant"}'::jsonb), '^ERR (42501|DKN01):.*$', 'refused'), 'refused',
          'and so is its write to the table');
select is(pg_temp.engagements(403, 'owner'), 0, 'nothing an assistant sent is kept');

-- ── a stale save ──
select is(pg_temp.as_user(1, pg_temp.save_sql(402, pg_temp.rev(402) - 1, jsonb_build_array(jsonb_build_object(
            'kind', 'owner', 'valid_from', '2026-01-01')))),
          'ERR DKO05: the practitioner changed since it was read', 'a save over an older revision is refused');
select is(pg_temp.engagements(402, 'owner'), 0, 'and changes no engagement');

-- ── ended, never deleted; its kind kept; an older app's save ──
select is(pg_temp.as_user(1, format($s$delete from public.session_practitioner_engagements where practitioner_id = %L$s$,
            pg_temp.u(402))), 'ERR DKO01: an engagement is ended, never deleted', 'an engagement is not deleted');
select is(pg_temp.as_user(1, format($s$update public.session_practitioner_engagements set kind = 'supplied'
            where practitioner_id = %L and kind = 'contractor'$s$, pg_temp.u(402))),
          'ERR DKO01: an engagement keeps its kind and start: it is ended and another begins',
          'an engagement keeps its kind');
select is(pg_temp.as_user(1, pg_temp.save_sql(402, pg_temp.rev(402), null))
          || ' ' || (select count(*) from public.session_practitioner_engagements where practitioner_id = pg_temp.u(402)),
          'ok 2', 'an older app''s save is taken and changes no engagement');

-- ── a person's own export: the links that name them ──
select is(pg_temp.as_user(3, format($s$select jsonb_array_length(public.export_my_data(%L)
            -> 'session_practitioner_engagement_members')::text$s$, pg_temp.u(101))), '2',
          'the member linked as an employee finds both links in their own export');
select is(pg_temp.as_user(2, format($s$select jsonb_array_length(public.export_my_data(%L)
            -> 'session_practitioner_engagement_members')::text$s$, pg_temp.u(101))), '0',
          'a person linked to none finds none');

select * from finish();
rollback;
