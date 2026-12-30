-- SPDX-License-Identifier: AGPL-3.0-or-later
-- utc-date-file: the dates of global tax reference rows: no business day is involved, and the bodies compared here read the database's own date
-- A check of one feature reads the row of the feature and the rows of its parents, never the whole registry. The bodies
-- that built the whole document stand here word for word under names of their own, but for the error of a circle of
-- parents, which has the code of an internal fault since; they answer beside the new ones: every
-- feature chosen, refused and not chosen, under every parent; flags that are missing, empty or hold something else than
-- true and false; unknown features; parents that are missing, too many or in a circle; rows that hold nulls; country
-- lists; and the sessions of a person, an assistant, an identity token, the server and a visitor. A time zone is accepted
-- by the spelling the server gives back, answers as the server's own list does, and leaves the session's zone alone.
-- Rolled back.
begin;
select plan(48);

-- ── the bodies as they stood: only the names of the copies differ ──
create function pg_temp.old_feature_raw(p_flags jsonb, p_key text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case
    when jsonb_typeof(coalesce(p_flags, '{}'::jsonb) -> p_key) = 'boolean'
      then (p_flags -> p_key)::boolean
    else coalesce((public.feature_registry() -> p_key ->> 'default')::boolean
                  and (public.feature_registry() -> p_key ->> 'core')::boolean, false)
  end;
$function$;

create function pg_temp.old_feature_effective_in(p_flags jsonb, p_key text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_registry jsonb := public.feature_registry();
  v_key text := p_key;
  v_depth int := 0;
begin
  -- An unknown key is off: a gate must never open on a typo.
  if not v_registry ? p_key then
    return false;
  end if;
  while v_key is not null loop
    if not pg_temp.old_feature_raw(p_flags, v_key) then
      return false;
    end if;
    v_key := v_registry -> v_key ->> 'parent';
    v_depth := v_depth + 1;
    if v_depth > 32 then
      raise exception 'feature registry cycle at %', p_key using errcode = 'XX000';
    end if;
  end loop;
  return true;
end;
$function$;

create function pg_temp.old_feature_available_in(p_country text, p_key text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_countries jsonb := public.feature_registry() -> p_key -> 'countries';
  v_code text := upper(btrim(coalesce(p_country, '')));
begin
  -- No list, or no known country: nothing is restricted.
  if v_countries is null or v_code = '' then return true; end if;
  if v_countries ? v_code then return true; end if;
  if v_countries ? '@eu' then
    return exists (select 1 from public.tax_reference t
                    where t.domain = 'eu_member' and t.country = v_code
                      and coalesce(t.value ->> 'alias_of', '') = ''
                      and t.valid_from <= current_date
                      and (t.valid_to is null or t.valid_to > current_date));
  end if;
  return false;
end;
$function$;

create function pg_temp.old_resolved_feature_flags(p_flags jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(k, pg_temp.old_feature_raw(p_flags, k)), '{}'::jsonb)
         || coalesce((select jsonb_object_agg(e.key, e.value)
                        from jsonb_each(coalesce(p_flags, '{}'::jsonb)) e
                       where not public.feature_registry() ? e.key
                         and jsonb_typeof(e.value) = 'boolean'), '{}'::jsonb)
    from jsonb_object_keys(public.feature_registry()) k;
$function$;

-- ── the rows no migration would write: nulls, a missing parent, a chain at the limit and one over it, two circles ──
alter table public.feature_registry_entries alter column default_on drop not null, alter column core drop not null;
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
  ('probeNoDefault', null, null, true, null),
  ('probeNoCore', null, true, null, null),
  ('probeOffNoCore', null, false, null, null),
  ('probeNothing', null, null, null, null),
  ('probeUnderNothing', 'probeNothing', true, true, null),
  ('probeOrphan', 'probeGone', true, true, null),
  ('probeOneCountry', null, true, true, array['DE']),
  ('probeUnion', null, true, true, array['@eu']),
  ('probeUnionAndOne', null, true, true, array['CH', '@eu']),
  ('probeLoopA', null, true, true, null),
  ('probeLoopB', 'probeLoopA', true, true, null),
  ('probeIntoLoop', 'probeLoopA', true, true, null);
update public.feature_registry_entries set parent = 'probeLoopB' where feature_key = 'probeLoopA';
insert into public.feature_registry_entries (feature_key, parent, default_on, core)
select 'probeChain' || n, case when n > 1 then 'probeChain' || (n - 1) end, true, true from generate_series(1, 33) n;

-- a state that left the Union today and one that joins tomorrow
insert into public.tax_reference (domain, country, key, valid_from, valid_to, value, source, confirmed) values
  ('eu_member', 'GB', 'member', '1973-01-01', current_date, '{}'::jsonb, 'this test', true),
  ('eu_member', 'IS', 'member', current_date + 1, null, '{}'::jsonb, 'this test', true);

-- ── the cases: one table, so that every session answers the same questions ──
create temp table feature_cases (sort text not null, flags jsonb, key text);
with recursive up as (
  select e.feature_key, e.parent as above, 1 as depth from public.feature_registry_entries e where e.parent is not null
  union all
  select u.feature_key, e.parent, u.depth + 1
    from up u join public.feature_registry_entries e on e.feature_key = u.above
   where e.parent is not null and u.depth < 32
), above_all as (
  -- what a feature needs beside its parents is on in every case: the old rule knew the parents only
  select e.feature_key, n.key as above from public.feature_registry_entries e
    cross join lateral unnest(array_append(e.also_needs, e.parent)) n(key) where n.key is not null and e.feature_key !~ 'Loop|Chain'
  union
  select a.feature_key, n.key from above_all a join public.feature_registry_entries e on e.feature_key = a.above
    cross join lateral unnest(array_append(e.also_needs, e.parent)) n(key) where n.key is not null
), feature as (
  select e.feature_key as key,
         coalesce((select jsonb_object_agg(a.above, true) from above_all a where a.feature_key = e.feature_key), '{}'::jsonb) as parents_on
    from public.feature_registry_entries e where e.feature_key !~ 'Loop|Chain'
)
insert into feature_cases
select 'on', f.parents_on || jsonb_build_object(f.key, true), f.key from feature f
union all select 'off', f.parents_on || jsonb_build_object(f.key, false), f.key from feature f
union all select 'not chosen', f.parents_on, f.key from feature f
union all select 'null flags', null, f.key from feature f
union all select 'empty flags', '{}'::jsonb, f.key from feature f
union all select 'a parent off', f.parents_on || jsonb_build_object(f.key, true, u.above, false), f.key
  from feature f join up u on u.feature_key = f.key
union all select 'a parent not chosen', (f.parents_on || jsonb_build_object(f.key, true)) - u.above, f.key
  from feature f join up u on u.feature_key = f.key;
-- a stored value that is not true or false, on the feature and on its parent; flags that are no object at all
insert into feature_cases
select 'odd value', jsonb_build_object('moneyTab', true, 'invoicing', true) || jsonb_build_object(holder.key, odd.value), asked.key
  from unnest(array['moneyTab', 'invoicing', 'adminInvoicing', 'customRoles']) as holder(key)
 cross join unnest(array['moneyTab', 'invoicing', 'adminInvoicing', 'customRoles']) as asked(key)
 cross join unnest(array['null', '"true"', '"yes"', '""', '1', '0', '{}', '[true]']::jsonb[]) as odd(value)
union all
select 'odd flags', odd.value, asked.key
  from unnest(array['moneyTab', 'invoicing', 'customRoles', 'noSuchFeature']) as asked(key)
 cross join unnest(array['null', '[]', '["moneyTab"]', '"moneyTab"', 'true', '1']::jsonb[]) as odd(value);
-- a key without a row, also when somebody stored it as chosen, and no key
insert into feature_cases
select 'unknown', flags.value, asked.key
  from unnest(array['noSuchFeature', '', 'moneytab', ' moneyTab', null]) as asked(key)
 cross join unnest(array[null, '{}', '{"noSuchFeature": true, "": true, "moneytab": true, " moneyTab": true}']::jsonb[]) as flags(value);
insert into feature_cases values
  ('chain at the limit', '{}', 'probeChain32'), ('chain at the limit', '{"probeChain1": false}', 'probeChain32');

create temp table country_cases as
select c.code, e.feature_key as key
  from public.feature_registry_entries e
 cross join unnest(array['FR', 'GB', '']) as c(code)
union
select c.code, e.feature_key
  from public.feature_registry_entries e
 cross join unnest(array['DE', 'de', ' fr ', 'GR', 'EL', 'IS', 'CH', 'US', 'XX', '@eu', '  ', null]) as c(code)
 where e.countries is not null
union
select c.code, k.key from unnest(array['FR', '', null]) as c(code) cross join unnest(array['noSuchFeature', '', null]) as k(key);
grant select on feature_cases, country_cases to authenticated, service_role;

-- What the old and the new body say differently in the cases of p_sorts (all of them when null): 'none' is the wish.
create function pg_temp.raw_differences(p_sorts text[] default null) returns text language sql as $f$
  select coalesce(string_agg(format('%s: %s in %s', c.sort, c.key, c.flags), '; '), 'none') from feature_cases c
   where (p_sorts is null or c.sort = any(p_sorts))
     and public.feature_raw(c.flags, c.key) is distinct from pg_temp.old_feature_raw(c.flags, c.key)
$f$;
-- A check without a key answered on; it answers off now and is asserted on its own below.
create function pg_temp.effective_differences(p_sorts text[] default null) returns text language sql as $f$
  select coalesce(string_agg(format('%s: %s in %s', c.sort, c.key, c.flags), '; '), 'none') from feature_cases c
   where (p_sorts is null or c.sort = any(p_sorts))
     and c.key is not null
     and public.feature_effective_in(c.flags, c.key) is distinct from pg_temp.old_feature_effective_in(c.flags, c.key)
$f$;
create function pg_temp.country_differences(p_keys text default null) returns text language sql as $f$
  select coalesce(string_agg(format('%s in %s', c.key, coalesce(c.code, 'null')), '; '), 'none') from country_cases c
   where (p_keys is null or c.key ~ p_keys)
     and public.feature_available_in(c.code, c.key) is distinct from pg_temp.old_feature_available_in(c.code, c.key)
$f$;

-- What [p_sql] answers for the session [p_who]: its value, or the code and the words of its refusal.
create function pg_temp.answer(p_who text, p_sql text) returns text language plpgsql as $f$
declare
  v text;
  v_hint text;
  v_person jsonb := '{"sub": "00000000-0000-4000-8000-000000542501", "role": "authenticated", "aal": "aal2"}';
begin
  perform set_config('request.jwt.claims', (case p_who
    when 'person' then v_person
    when 'assistant' then v_person || '{"client_id": "assistant"}'
    when 'identity token' then v_person || '{"role": "deskilo_identity"}'
    when 'server' then '{"role": "service_role"}'
    when 'visitor' then '{"role": "anon"}'
    else '{}' end)::text, true);
  begin
    if p_who in ('person', 'assistant', 'identity token') then set local role authenticated;
    elsif p_who = 'server' then set local role service_role;
    elsif p_who = 'visitor' then set local role anon;
    end if;
    execute p_sql into v;
  exception when others then
    get stacked diagnostics v_hint = pg_exception_hint;
    v := 'ERR ' || sqlstate || ' ' || sqlerrm || case when v_hint <> '' then ' (' || v_hint || ')' else '' end;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
grant execute on all functions in schema pg_temp to authenticated, service_role;

-- ── the bodies ──
select is((select string_agg(p.proname, ',' order by p.proname) from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.proname in ('feature_raw', 'feature_effective_in', 'feature_available_in_on')
              and p.prosrc !~ 'feature_registry\s*\(' and p.prosrc ~ '\mfeature_registry_entries\M'),
  'feature_available_in_on,feature_effective_in,feature_raw', 'a check of one feature reads rows and never builds the whole document');
select is((select string_agg(p.proname || ':' || (select count(*) from regexp_matches(p.prosrc, 'feature_registry\s*\(', 'g'))
                             || ':' || (p.prosrc ~ 'feature_raw\s*\('), ',' order by p.proname) from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.proname in ('resolved_feature_flags', 'imported_feature_flags')),
  'imported_feature_flags:1:false,resolved_feature_flags:1:false', 'the two that answer for every feature build the document once');
select is((select string_agg(p.proname, ',' order by p.proname) from pg_proc p
            where p.pronamespace = 'public'::regnamespace and not p.prosecdef and p.provolatile = 's' and p.proconfig = array['search_path=public']
              and p.proname in ('feature_raw', 'feature_effective_in', 'feature_available_in', 'resolved_feature_flags', 'imported_feature_flags')),
  'feature_available_in,feature_effective_in,feature_raw,imported_feature_flags,resolved_feature_flags',
  'all five are stable, run with the rights of the caller and keep their search path');

-- ── old and new, side by side ──
select ok((select count(distinct key) from feature_cases where sort = 'on')
          = (select count(*) from public.feature_registry_entries where feature_key !~ 'Loop|Chain'), 'the cases name every feature');
select ok((select count(*) filter (where public.feature_effective_in(flags, key)) > 0
              and count(*) filter (where not public.feature_effective_in(flags, key)) > 0 from feature_cases),
  'and hold features that are on and features that are off');
-- the parents play no part in this one, so their cases are left out
select is(pg_temp.raw_differences(array['on', 'off', 'not chosen', 'null flags', 'empty flags', 'odd value', 'odd flags', 'unknown']), 'none',
  'the choice or the default of a feature: the same answer in every case');
select is(pg_temp.effective_differences(), 'none', 'a feature under its parents: the same answer in every case');
select is(pg_temp.country_differences(), 'none', 'a feature in a country: the same answer in every case');
select is(public.feature_effective_in('{"noSuchFeature": true}'::jsonb, 'noSuchFeature'), false, 'an unknown feature is off, also when it is stored as chosen');
select is(public.feature_effective_in('{"moneyTab": "false"}'::jsonb, 'moneyTab'), true, 'a value that is not true or false counts as not chosen');
select is(public.feature_effective_in('{"probeGone": true}'::jsonb, 'probeOrphan'), true, 'a parent without a row follows what is stored for it');
select is(public.feature_effective_in('{}'::jsonb, 'probeOrphan'), false, 'and is off when nothing is');
select is(public.feature_effective_in('{}'::jsonb, null), false, 'no key names no feature: off');

-- ── a circle and a chain that is too long ──
select is(pg_temp.answer('owner', $$select public.feature_effective_in('{}', 'probeLoopA')$$),
  'ERR XX000 feature registry cycle at probeLoopA', 'a circle of parents is an error');
select is(pg_temp.answer('owner', $$select public.feature_effective_in('{}', 'probeLoopA')$$),
  pg_temp.answer('owner', $$select pg_temp.old_feature_effective_in('{}', 'probeLoopA')$$), 'the same error as before');
select is(pg_temp.answer('owner', $$select public.feature_effective_in('{}', 'probeIntoLoop')$$),
  pg_temp.answer('owner', $$select pg_temp.old_feature_effective_in('{}', 'probeIntoLoop')$$), 'also for a feature that leads into the circle');
select is(pg_temp.answer('owner', $$select public.feature_effective_in('{"probeLoopB": false}', 'probeLoopA')$$), 'false',
  'a circle that is switched off answers off');
select is(public.feature_effective_in('{}'::jsonb, 'probeChain32'), true, 'thirty-two features in a row are read to the end');
select is(pg_temp.answer('owner', $$select public.feature_effective_in('{}', 'probeChain33')$$),
  'ERR XX000 feature registry cycle at probeChain33', 'the thirty-third is the error');
select is(pg_temp.answer('owner', $$select public.feature_effective_in('{}', 'probeChain33')$$),
  pg_temp.answer('owner', $$select pg_temp.old_feature_effective_in('{}', 'probeChain33')$$), 'at the same length as before');

-- ── the country list ──
select is((select string_agg(coalesce(c, 'null') || ':' || public.feature_available_in(c, 'probeUnion'), ',' order by n)
             from unnest(array['FR', 'gr', 'GB', 'IS', 'EL', 'US', '', null]) with ordinality as x(c, n)),
  'FR:true,gr:true,GB:false,IS:false,EL:false,US:false,:true,null:true',
  'the Union is its members of today: not a former one, a future one, or a second name of one');
select is((select string_agg(c || ':' || public.feature_available_in(c, 'probeOneCountry') || ':' || public.feature_available_in(c, 'probeUnionAndOne'), ',' order by n)
             from unnest(array['DE', 'CH', 'US']) with ordinality as x(c, n)),
  'DE:true:true,CH:false:true,US:false:false', 'a listed country has the feature, alone or beside the Union');

-- ── every feature of a business at once ──
select is((select string_agg(coalesce(f::text, 'null'), '; ')
             from unnest(array[null, '{}', '{"moneyTab": false, "customRoles": true, "invoicing": "yes", "noSuchFeature": true, "another": 1}']::jsonb[]) f
            where public.resolved_feature_flags(f) is distinct from pg_temp.old_resolved_feature_flags(f)), null,
  'the whole list of a business is the same');
select is((select string_agg(k, ',' order by k) from jsonb_each(public.resolved_feature_flags('{"noSuchFeature": true, "another": 1}')) as x(k, v)
            where k in ('noSuchFeature', 'another')), 'noSuchFeature', 'an unknown key is kept when it holds true or false');
select is((select string_agg(pg_temp.answer('owner', format('select public.resolved_feature_flags(%L)', f)), '; ' order by f)
             from unnest(array['[]', '"x"', 'null']) f),
          (select string_agg(pg_temp.answer('owner', format('select pg_temp.old_resolved_feature_flags(%L)', f)), '; ' order by f)
             from unnest(array['[]', '"x"', 'null']) f), 'flags that are no object get the same refusal');

-- ── who asks: the functions keep the rights of the caller ──
-- A session is asked about a few features one by one, and about every feature in the list of a business: the old bodies
-- read the whole registry through its policies each time, too slow to repeat all cases in every session.
insert into feature_cases
select 'session', flags.value, asked.key
  from unnest(array['moneyTab', 'invoicing', 'adminInvoicing', 'customRoles', 'noSuchFeature']) as asked(key)
 cross join unnest(array[null, '{}', '{"moneyTab": true, "invoicing": true, "adminInvoicing": true, "customRoles": true, "noSuchFeature": true}',
                         '{"moneyTab": false, "invoicing": true, "customRoles": "yes"}']::jsonb[]) as flags(value);
-- The old bodies call feature_registry() as a plpgsql expression. Within one transaction that expression keeps the query it
-- prepared for whoever asked first, here the database's owner, whom no policy stops; an assistant asking later would get
-- the owner's rows. A real request is a transaction of its own, so the old bodies are made anew before each session.
create function pg_temp.old_bodies_anew() returns void language plpgsql as $f$
begin
  execute pg_get_functiondef('pg_temp.old_feature_effective_in(jsonb, text)'::regprocedure);
  execute pg_get_functiondef('pg_temp.old_feature_available_in(text, text)'::regprocedure);
end $f$;
create function pg_temp.session_differences(p_who text) returns text language sql as $f$
  select pg_temp.old_bodies_anew();
  select concat_ws(' | ',
    pg_temp.answer(p_who, $$select pg_temp.raw_differences(array['session'])$$),
    pg_temp.answer(p_who, $$select pg_temp.effective_differences(array['session'])$$),
    pg_temp.answer(p_who, $$select pg_temp.country_differences('^(probe(OneCountry|Union|UnionAndOne)|moneyTab|noSuchFeature)$')$$),
    pg_temp.answer(p_who, $$select public.resolved_feature_flags('{"moneyTab": true, "other": true}') = pg_temp.old_resolved_feature_flags('{"moneyTab": true, "other": true}')$$))
$f$;
select is(pg_temp.session_differences('person'), 'none | none | none | true', 'a signed-in person: the same answers');
select is(pg_temp.session_differences('assistant'), 'none | none | none | true', 'an assistant: the same answers');
select is(pg_temp.session_differences('identity token'), 'none | none | none | true', 'an identity token: the same answers');
select is(pg_temp.session_differences('server'), 'none | none | none | true', 'the server: the same answers');
select is(pg_temp.answer('person', $$select public.feature_effective_in('{"moneyTab": true}', 'moneyTab')$$), 'true', 'a person who asks reads the rows');
select is(pg_temp.answer('assistant', $$select public.feature_effective_in('{"moneyTab": true}', 'moneyTab')$$), 'false',
  'an assistant reads none, so every feature is off for it');
select is(pg_temp.answer('assistant', $$select public.feature_raw('{"moneyTab": true}', 'moneyTab') || ',' || public.feature_raw('{}', 'moneyTab')$$), 'true,false',
  'it is told a choice it brings along, and no default');
select is((select string_agg(pg_temp.answer('visitor', 'select public.' || call), '; ' order by n)
             from unnest(array[$$feature_raw('{"moneyTab": true}', 'moneyTab')$$, $$feature_effective_in('{}', 'moneyTab')$$,
                               $$feature_available_in('FR', 'moneyTab')$$, $$resolved_feature_flags('{}')$$, $$imported_feature_flags('{}')$$]) with ordinality as x(call, n)),
  'ERR 42501 permission denied for function feature_raw; ERR 42501 permission denied for function feature_effective_in; '
  || 'ERR 42501 permission denied for function feature_available_in; ERR 42501 permission denied for function resolved_feature_flags; '
  || 'ERR 42501 permission denied for function imported_feature_flags', 'a visitor may ask none of them, as before');

-- ── the time zone of a business ──
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-000000542501', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
        'owner@one-row.test', '', now(), now(), now());
do $$ begin
  perform set_config('t.ws', pg_temp.answer('person', $q$select public.create_workspace('One row', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)$q$), true);
end $$;
select is(public.feature_effective(current_setting('t.ws')::uuid, null), false, 'a check of a business without a key is off as well');
create function pg_temp.set_zone(p_who text, p_zone text) returns text language sql as $f$
  select pg_temp.answer(p_who, format('update public.workspaces set timezone = %L where id = %L returning timezone', p_zone, current_setting('t.ws')))
$f$;
-- The session's zone as a caller sees it right after the helper, still inside the caller's own function.
create function pg_temp.zone_after(p_name text) returns text language plpgsql as $f$
begin
  perform public.time_zone_name_exact(p_name);
  return current_setting('TimeZone');
end $f$;
set local timezone to 'Asia/Tokyo';

select is((select string_agg(pg_temp.set_zone('person', z), ',' order by n)
             from unnest(array['Europe/Paris', 'UTC', 'America/Port-au-Prince', 'Etc/GMT+1']) with ordinality as x(z, n)),
  'Europe/Paris,UTC,America/Port-au-Prince,Etc/GMT+1', 'an owner sets a zone the server knows');
select is(pg_temp.set_zone('server', 'Europe/Berlin'), 'Europe/Berlin', 'so does the server');
select is(current_setting('TimeZone'), 'Asia/Tokyo', 'the zone of the session stays');
select is(pg_temp.set_zone('person', z), format('ERR P0001 unknown time zone: %s (use an IANA name such as Europe/Paris)', z), format('refused: "%s"', z))
  from unnest(array['europe/paris', 'CEST', 'Mars/Base', 'ABC+3', '']) z;
select is(current_setting('TimeZone'), 'Asia/Tokyo', 'the zone of the session stays after a refusal');
select is(pg_temp.zone_after('Europe/Paris') || ',' || pg_temp.zone_after('Mars/Base'), 'Asia/Tokyo,Asia/Tokyo',
  'and is back before the caller of the helper goes on, for a known and an unknown name');

-- The short way and the list agree on every name the short way is asked about: the list itself, each name in small
-- letters, and words that mean something else to a time zone setting.
create temp table zone_names as select name from pg_timezone_names;
select is((select string_agg(n.name, ',') from (
             select name from zone_names where name ~ '^[A-Za-z_/]+$'
             union select lower(name) from zone_names where name ~ '^[A-Za-z_/]+$'
             union select unnest(array['GMT', 'Factory', 'localtime', 'posixrules', 'LOCAL', 'DEFAULT', 'interval', 'NaN', 'Infinity',
                                       'PST', 'Z', 'Europe', 'Europe/', '/Europe/Paris', 'Europe//Paris', '_', '/'])) n
            where public.time_zone_name_exact(n.name) is distinct from exists (select 1 from zone_names z where z.name = n.name)), null,
  'the helper accepts exactly the names of the list');
select ok((select count(*) > 100 from zone_names where name ~ '^[A-Za-z_/]+$'), 'over more than a hundred names');
select is((select string_agg(r || ':' || has_function_privilege(r, 'public.time_zone_name_exact(text)', 'execute'), ',' order by r)
             from unnest(array['anon', 'authenticated', 'service_role']) r),
  'anon:false,authenticated:true,service_role:true', 'the helper is open to those who may write a business, and to nobody else');
select ok(not exists (select 1 from pg_proc p, aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                       where p.oid = 'public.time_zone_name_exact(text)'::regprocedure and a.grantee = 0), 'and not to everyone by default');

select * from finish();
rollback;
