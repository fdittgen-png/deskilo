-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The registry of the kinds of activity: every row belongs to a known kind of business and proposes a known offer; studio,
-- practice and salon keep the offers and the words the app has always given them; codes are unique and in order. Everybody
-- signed in reads it, an assistant and somebody not signed in read nothing, and nobody writes it, the owner of a business
-- included. Rolled back.
begin;
select plan(17);

-- Signs in as [p_user]; [p_client] names the assistant that works for the person, null for the person alone.
create function pg_temp.act_as(p_user uuid, p_client text default null) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object(
    'sub', p_user, 'role', 'authenticated', 'aal', 'aal2', 'client_id', p_client))::text, true);
  execute 'set local role authenticated';
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at) values
 ('00000000-0000-4000-8000-0000004733a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'owner-variants@deskilo.test', '', now(), now(), now()),
 ('00000000-0000-4000-8000-0000004733a2', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'nobody-variants@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
 ('00000000-0000-4000-8000-0000004733b1', 'Variants A', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-0000004733a1');
insert into public.members (workspace_id, user_id, is_owner, is_admin, joined_at) values
 ('00000000-0000-4000-8000-0000004733b1', '00000000-0000-4000-8000-0000004733a1', true, true, '2026-01-01');

-- the rows
select is((select array_agg(code order by sort_order) from public.session_variants),
          array['studio','languages','tutoring','music','dance','fitness','martial_arts','art_craft','cooking','driving_theory',
                'practice','therapy','physiotherapy','osteopathy','coaching','nutrition','speech_therapy',
                'salon','hair','beauty','nails','barber','massage'],
          'every kind of activity is there, in its order');
select is((select count(distinct code)::int from public.session_variants), 23, 'a code is there once');
select is((select count(distinct sort_order)::int from public.session_variants), 23, 'no two rows share a place in the order');
select is((select count(*)::int from public.session_variants v
            where not exists (select 1 from public.business_kinds k where k.code = v.family and k.active)
               or v.family not in ('studio', 'practice', 'salon')),
          0, 'every row belongs to a kind of business that gives sessions');
select is((select count(*)::int from public.session_variants where usual_offer is null or usual_offer not in ('class', 'appointment')),
          0, 'every row proposes a class or an appointment first');
select results_eq(
  $$select code, family, usual_offer, person_word, session_word, client_word, starter_categories, active
      from public.session_variants where code in ('studio', 'practice', 'salon') order by sort_order$$,
  $$values ('studio', 'studio', 'class', 'teacher', null::text, null::text, '{}'::text[], true),
           ('practice', 'practice', 'appointment', 'therapist', 'appointment', 'client', '{}'::text[], true),
           ('salon', 'salon', 'appointment', 'stylist', 'appointment', 'client', '{}'::text[], true)$$,
  'studio, practice and salon keep their offers and their words');
select is((select count(*)::int from public.session_variants
            where code <> family and cardinality(starter_categories) not between 2 and 4),
          0, 'every further kind of activity starts with two to four categories');

-- what the table refuses
select throws_ok($$insert into public.session_variants (code, family, usual_offer, sort_order) values ('chess', 'shop', 'class', 900)$$,
  '23514', null, 'a kind of business that gives no sessions is refused');
select throws_ok($$insert into public.session_variants (code, family, usual_offer, sort_order) values ('chess', 'studio', 'course', 900)$$,
  '23514', null, 'an unknown offer is refused');
select throws_ok($$insert into public.session_variants (code, family, usual_offer, sort_order, starter_categories)
                   values ('chess', 'studio', 'class', 900, '{first,second,third,fourth,fifth}')$$,
  '23514', null, 'a fifth starter category is refused');

-- who reads and who writes
select pg_temp.act_as('00000000-0000-4000-8000-0000004733a2');
select is((select count(*)::int from public.session_variants), 23, 'somebody signed in without a business reads all of them');
select pg_temp.act_as('00000000-0000-4000-8000-0000004733a1', 'assistant');
select is((select count(*)::int from public.session_variants), 0, 'an assistant reads none');
select pg_temp.act_as('00000000-0000-4000-8000-0000004733a1');
select is((select count(*)::int from public.session_variants), 23, 'the owner of a business reads all of them');
select throws_ok($$insert into public.session_variants (code, family, usual_offer, sort_order) values ('chess', 'studio', 'class', 900)$$,
  '42501', null, 'the owner of a business adds none');
select throws_ok($$update public.session_variants set person_word = 'coach' where code = 'studio'$$,
  '42501', null, 'the owner of a business changes none');
select throws_ok($$delete from public.session_variants where code = 'studio'$$,
  '42501', null, 'the owner of a business removes none');
reset role;
do $$ begin perform set_config('request.jwt.claims', '{"role": "anon"}', true); end $$;
set local role anon;
select throws_ok($$select count(*) from public.session_variants$$,
  '42501', null, 'somebody not signed in reads none');

reset role;
select * from finish();
rollback;
