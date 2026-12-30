-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A name is found whether it is typed with or without its accents: in Discover, among the clients of a teacher, in the message
-- directory, among the people to invite to a meeting and among the accounts. A percent sign, an underscore and a backslash are
-- letters. Whoever was not found by the exact name is still not found, and what may be asked by whom stays as it was. Rolled back.
begin;
select plan(48);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005784' || lpad(n::text, 4, '0'))::uuid $$;
-- what person n is answered: the names, in the order of the answer
create function pg_temp.names(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute format('select string_agg(coalesce(x.e ->> ''name'', x.e -> ''view'' -> ''identity'' ->> ''name'',
    x.e ->> ''title'', x.e ->> ''permitted_name''), '','' order by x.o) from jsonb_array_elements(%s) with ordinality x(e, o)', p_sql) into v;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, '');
end $f$;
create function pg_temp.clients(n int, p_query text) returns text language sql as $f$
  select pg_temp.names(n, format('public.session_clients_v1(%L, %L)', pg_temp.u(101), p_query)) $f$;
create function pg_temp.invitable(n int, p_query text) returns text language sql as $f$
  select pg_temp.names(n, format('public.me_meeting_invitable_v1(%L)', p_query)) $f$;
create function pg_temp.accounts(n int, p_query text) returns text language sql as $f$
  select pg_temp.names(n, format('public.search_available_accounts(%L)', p_query)) $f$;
create function pg_temp.people(n int, p_query text) returns text language sql as $f$
  select pg_temp.names(n, format('public.my_personal_message_directory_v1(''people'', %L, null, %L) -> ''items''',
    (select network_id from public.workspaces where id = pg_temp.u(101)), p_query)) $f$;
create function pg_temp.others(n int, p_section text, p_query text) returns text language sql as $f$
  select pg_temp.names(n, format('public.my_personal_message_directory_v1(%L, null, null, %L) -> ''items''', p_section, p_query)) $f$;
-- the published businesses a visitor finds with the pattern an app sends
create function pg_temp.cards(p_pattern text) returns text language plpgsql as $f$
declare v text;
begin
  execute 'set local role anon';
  select string_agg(l.name, ',' order by l.name collate "C") into v
    from public.public_workspace_listing() l where l.search_text ilike p_pattern and l.name like '%5784';
  execute 'reset role';
  return coalesce(v, '');
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the fold ──────────────────────────────────────────────────────────
-- test/core/text/collation_test.dart reads these words too: the app and the server fold alike. A word that holds a letter with a
-- separate accent mark is written with the number of the mark.
create temp table folded_words (word text, folded text);
insert into folded_words values
-- BEGIN FOLDED WORDS
  ('Pézenas', 'pezenas'),
  ('MÜLLER', 'muller'),
  ('Straße', 'strasse'),
  ('àáâãäåāăą ÀÁÂÃÄÅĀĂĄ', 'aaaaaaaaa aaaaaaaaa'),
  ('çćĉċč ÇĆĈĊČ', 'ccccc ccccc'),
  ('ðďđ ÐĎĐ', 'ddd ddd'),
  ('èéêëēĕėęě ÈÉÊËĒĔĖĘĚ', 'eeeeeeeee eeeeeeeee'),
  ('ĝğġģ ĜĞĠĢ', 'gggg gggg'),
  ('ĥ Ĥ', 'h h'),
  ('ìíîïĩīĭįı ÌÍÎÏĨĪĬĮİ', 'iiiiiiiii iiiiiiiii'),
  ('ĵ Ĵ', 'j j'),
  ('ķ Ķ', 'k k'),
  ('ĺļľł ĹĻĽŁ', 'llll llll'),
  ('ñńņňŉŋ ÑŃŅŇŊ', 'nnnnnn nnnnn'),
  ('òóôõöøōŏő ÒÓÔÕÖØŌŎŐ', 'ooooooooo ooooooooo'),
  ('ŕŗř ŔŖŘ', 'rrr rrr'),
  ('śŝşš ŚŜŞŠ', 'ssss ssss'),
  ('ţť ŢŤ', 'tt tt'),
  ('ùúûüũūŭůűų ÙÚÛÜŨŪŬŮŰŲ', 'uuuuuuuuuu uuuuuuuuuu'),
  ('ŵ Ŵ', 'w w'),
  ('ýÿŷ ÝŸŶ', 'yyy yyy'),
  ('źżž ŹŻŽ', 'zzz zzz'),
  ('ß æ œ þ ẞ Æ Œ Þ', 'ss ae oe th ss ae oe th'),
  ('ħ ĳ ĸ ŀ ŧ ſ Ħ Ĳ Ŀ Ŧ', 'ħ ĳ ĸ ŀ ŧ ſ ħ ĳ ŀ ŧ'),
  (U&'Pe\0301zenas Mu\0308ller I\0307zmir', 'pezenas muller izmir'),
  (U&'\0301\0308', U&'\0301\0308'),
  ('Zurich', 'zurich'),
  ('O''Neill & Co', 'o''neill & co'),
  ('FA-2026/0012_a% \ 100', 'fa-2026/0012_a% \ 100'),
  ('лев 東京 × ÷ ¿', 'лев 東京 × ÷ ¿'),
  ('', '')
-- END FOLDED WORDS
;
select is((select string_agg(format('%s: %s', w.word, public.fold_for_search(w.word)), '; ' order by w.word collate "C")
             from folded_words w where public.fold_for_search(w.word) is distinct from w.folded), null,
  'the server folds each shared word as the app does');
select is((select count(*)::int from folded_words w where public.fold_for_search(w.folded) is distinct from w.folded), 0,
  'a folded word stays as it is when it is folded again');
select is(public.fold_for_search(null), null, 'no text folds to no text');
select is((select string_agg(r, ',' order by r collate "C") from unnest(array['anon', 'authenticated']) r
            where has_function_privilege(r, 'public.fold_for_search(text)', 'EXECUTE')), null,
  'the fold is called by the searches, by nobody from outside');
select is((select provolatile::text from pg_proc where oid = 'public.fold_for_search(text)'::regprocedure), 'i', 'it is immutable');

-- ── who may ask stays as it was ───────────────────────────────────────
select is((select string_agg(format('%s:%s%s%s', p.proname, has_function_privilege('anon', p.oid, 'EXECUTE')::int,
                                    has_function_privilege('authenticated', p.oid, 'EXECUTE')::int, p.prosecdef::int), ' '
                             order by p.proname::text collate "C")
             from pg_proc p where p.pronamespace = 'public'::regnamespace
              and p.proname in ('session_clients_core', 'my_personal_message_directory_v1', 'me_meeting_invitable_v1',
                                'search_available_accounts', 'refresh_public_workspace_card', 'public_workspace_listing')),
  'me_meeting_invitable_v1:011 my_personal_message_directory_v1:011 public_workspace_listing:111 '
  || 'refresh_public_workspace_card:001 search_available_accounts:011 session_clients_core:001',
  'the same roles call each function as before');

-- ── the people ────────────────────────────────────────────────────────
-- 1 the owner and 2 to 6 are of one business: 4 lets nobody reach them, 7 left it; 8 shares no business with anybody here.
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'fold-' || n || '@deskilo.test',
       '', now(), now(), now() from generate_series(1, 8) n;
update public.profiles p set display_name = v.name, first_name = '', last_name = ''
  from (values (1, 'Olga Owner'), (2, 'Jürgen Müller'), (3, 'Zoé 50%_a\b'), (4, 'Hilde Müller'), (5, 'Élodie Muller'),
               (6, 'Emma Straße'), (7, 'Gone Müller'), (8, 'Sam Müller')) v(n, name)
 where p.id = pg_temp.u(v.n);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags) values
  (pg_temp.u(101), 'Café 5784', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev',
   '{"services": true, "sessions": true, "sessionAppointments": true, "membersDirectory": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, case when n = 7 then 'exited' else 'active' end, '2026-01-01'
  from generate_series(1, 7) n;
insert into public.account_field_audience (user_id, field, audience) values (pg_temp.u(4), 'reachability', 'nobody');
insert into public.account_groups (id, title, announce_only, created_by) values
  (pg_temp.u(301), 'Équipe 50%', false, pg_temp.u(2)), (pg_temp.u(302), 'Équipe fermée', false, pg_temp.u(2));
insert into public.account_group_members (group_id, user_id, is_admin, left_at) values
  (pg_temp.u(301), pg_temp.u(1), false, null), (pg_temp.u(302), pg_temp.u(1), false, now());

-- ── the clients of a teacher ──────────────────────────────────────────
select is(pg_temp.clients(1, 'muller'), 'Élodie Muller,Hilde Müller,Jürgen Müller',
  'muller finds Müller, and the names stand in the order of the app');
select is(pg_temp.clients(1, 'Jürgen Müller'), 'Jürgen Müller', 'the exact name finds them too');
select is(pg_temp.clients(1, 'STRASSE'), 'Emma Straße', 'a letter that becomes two is found');
select is(pg_temp.clients(1, '50%'), 'Zoé 50%_a\b', 'a percent sign is a letter');
select is(pg_temp.clients(1, '%m'), '', 'and stands for nothing else');
select is(pg_temp.clients(1, '%_a'), 'Zoé 50%_a\b', 'an underscore is a letter');
select is(pg_temp.clients(1, 'm_ller'), '', 'and stands for nothing else');
select is(pg_temp.clients(1, 'a\b'), 'Zoé 50%_a\b', 'a backslash is a letter');
select is(pg_temp.clients(1, 'ß'), '', 'one letter typed is still too short');
select is(pg_temp.clients(1, 'Gone Müller'), '', 'somebody who left is not found by the exact name');
select is(pg_temp.clients(1, 'gone muller'), '', 'nor without the accent');

-- ── the people to invite to a meeting ─────────────────────────────────
select is(pg_temp.invitable(1, 'muller'), 'Élodie Muller,Jürgen Müller', 'muller finds whoever may be invited');
select is(pg_temp.invitable(1, 'Jürgen Müller'), 'Jürgen Müller', 'the exact name finds them too');
select is(pg_temp.invitable(1, '%_A\B'), 'Zoé 50%_a\b', 'percent sign, underscore and backslash are letters');
select is(pg_temp.invitable(1, 'm_ller'), '', 'and stand for nothing else');
select is(pg_temp.invitable(1, ''), 'Élodie Muller,Emma Straße,Jürgen Müller,Zoé 50%_a\b',
  'without a word everybody who may be invited, Élodie under E');
select is(pg_temp.invitable(1, 'Hilde Müller') || pg_temp.invitable(1, 'hilde muller'), '',
  'who lets nobody reach them is offered in neither spelling');
select is(pg_temp.invitable(1, 'Sam Müller') || pg_temp.invitable(1, 'sam muller'), '', 'nor somebody of no shared business');

-- ── the accounts ──────────────────────────────────────────────────────
select is(pg_temp.accounts(1, 'muller'), 'Jürgen Müller,Élodie Muller', 'muller finds the accounts, in the order of before');
select is(pg_temp.accounts(1, 'Jürgen Müller'), 'Jürgen Müller', 'the exact name finds them too');
select is(pg_temp.accounts(1, '%_A\B'), 'Zoé 50%_a\b', 'percent sign, underscore and backslash are letters');
select is(pg_temp.accounts(1, 'm_ller'), '', 'and stand for nothing else');
select is(pg_temp.accounts(1, 'ß'), '', 'one letter typed is still too short');
select is(pg_temp.accounts(1, 'Hilde Müller') || pg_temp.accounts(1, 'hilde muller'), '',
  'who lets nobody reach them is found in neither spelling');
select is(pg_temp.accounts(1, 'Sam Müller') || pg_temp.accounts(1, 'sam muller'), '', 'nor somebody of no shared business');
select is(pg_temp.accounts(8, 'Jürgen Müller') || pg_temp.accounts(8, 'jurgen muller'), '', 'who shares nothing finds nobody');
select is(pg_temp.accounts(1, U&'\0301\0301'), '', 'accent marks alone find nobody');

-- ── the message directory ─────────────────────────────────────────────
select is(pg_temp.people(1, 'muller'), 'Jürgen Müller,Élodie Muller', 'muller finds the people, in the order of before');
select is(pg_temp.people(1, 'Jürgen Müller'), 'Jürgen Müller', 'the exact name finds them too');
select is(pg_temp.people(1, '%_A\B'), 'Zoé 50%_a\b', 'percent sign, underscore and backslash are letters');
select is(pg_temp.people(1, 'm_ller'), '', 'and stand for nothing else');
select is(pg_temp.people(1, 'Hilde Müller') || pg_temp.people(1, 'hilde muller'), '',
  'who lets nobody reach them is found in neither spelling');
select is(pg_temp.others(1, 'workspaces', 'cafe'), 'Café 5784', 'a business is found without its accent');
select is(pg_temp.others(1, 'groups', 'equipe'), 'Équipe 50%', 'a group too, and never one that was left');
select is(pg_temp.others(1, 'groups', '0%') || pg_temp.others(1, 'groups', '%p'), 'Équipe 50%', 'its percent sign is a letter');

-- ── Discover ──────────────────────────────────────────────────────────
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment) values
  (pg_temp.u(102), 'Pézenas 5784', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'prod'),
  (pg_temp.u(103), 'Privé 5784', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'prod');
do $setup$
begin
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status)
  select w.id, pg_temp.u(1), true, true, 'active' from public.workspaces w where w.id in (pg_temp.u(102), pg_temp.u(103))
     and not exists (select 1 from public.members m where m.workspace_id = w.id and m.user_id = pg_temp.u(1));
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  perform public.save_workspace_public_page(pg_temp.u(102), '{"host_type": "company"}', true);
  perform public.save_workspace_public_page(pg_temp.u(103), '{"host_type": "company"}', false);
  perform set_config('request.jwt.claims', '', true);
end $setup$;
-- the card as it was written before
update public.public_workspace_cards set search_text = 'Pézenas 5784 1 allée des Érables', updated_at = '2026-02-03 04:05:06+00'
 where workspace_id = pg_temp.u(102);
-- a card of before is given its fold by the migration's own text
-- BEGIN UPGRADE 1551_search_without_accents.sql
update public.public_workspace_cards set search_text = public.public_card_search_text(search_text);
-- END UPGRADE
select is(pg_temp.cards('%pezenas%') || '|' || pg_temp.cards('%allee des erables%'), 'Pézenas 5784|Pézenas 5784',
  'a card of before is found by the folded words');
select is(pg_temp.cards('%Pézenas%') || '|' || pg_temp.cards('%Érables%'), 'Pézenas 5784|Pézenas 5784',
  'and by the words as typed, which an app of before sends');
select is((select updated_at from public.public_workspace_cards where workspace_id = pg_temp.u(102)), '2026-02-03 04:05:06+00'::timestamptz,
  'it keeps its date of change');
update public.workspaces set name = 'Crèche 5784' where id = pg_temp.u(102);
select is(pg_temp.cards('%creche%') || '|' || pg_temp.cards('%Crèche%') || '|' || pg_temp.cards('%pezenas%'), 'Crèche 5784|Crèche 5784|',
  'a card written from now on is found both ways, by its words of today');
select is(pg_temp.cards('%5784 creche%'), '', 'the end of the words and the start of their fold are no search together');
select is(pg_temp.cards('%prive%') || pg_temp.cards('%Privé%'), '', 'a business that is not published is found in neither spelling');
select ok(public.public_network_descriptor() -> 'capabilities' ? 'folded_search', 'the server says that it finds folded words');

select * from finish();
rollback;
