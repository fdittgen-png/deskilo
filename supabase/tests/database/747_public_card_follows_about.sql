-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4809 (1147): the public profile card follows the About audience. It carries the profession and the bio only while
-- every signed-in person may read About; otherwise the name alone. Changing who reads About refreshes it. Rolled back.
begin;
select plan(6);

create or replace function pg_temp.card() returns text language sql stable as $f$
  select coalesce((select name || '|' || profession || '|' || bio from public.public_person_cards
                    where user_id = '00000000-0000-4000-8000-000000480901'), 'none')
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-000000480901', '00000000-0000-0000-0000-000000000000', 'authenticated',
        'authenticated', 'card4809@deskilo.test', '', now(), now(), now());
insert into public.profiles (id, display_name) values ('00000000-0000-4000-8000-000000480901', 'Ada Card')
on conflict (id) do update set display_name = excluded.display_name;
insert into public.account_about (user_id, profession, bio)
values ('00000000-0000-4000-8000-000000480901', 'Yoga teacher', 'Ten years on the mat.');
insert into public.account_public_profiles (user_id) values ('00000000-0000-4000-8000-000000480901');

select is(pg_temp.card(), 'Ada Card||',
          'About read by nobody (the default): the published card carries the name alone');

insert into public.account_field_audience (user_id, field, audience)
values ('00000000-0000-4000-8000-000000480901', 'about', 'signed_in');
select is(pg_temp.card(), 'Ada Card|Yoga teacher|Ten years on the mat.',
          'About read by every signed-in person: the card carries the profession and the bio');

update public.account_field_audience set audience = 'my_spaces'
 where user_id = '00000000-0000-4000-8000-000000480901' and field = 'about';
select is(pg_temp.card(), 'Ada Card||', 'narrowing About to my spaces takes them off the card');

update public.account_field_audience set audience = 'signed_in'
 where user_id = '00000000-0000-4000-8000-000000480901' and field = 'about';
update public.account_about set bio = 'Twelve years on the mat.'
 where user_id = '00000000-0000-4000-8000-000000480901';
select is(pg_temp.card(), 'Ada Card|Yoga teacher|Twelve years on the mat.', 'the card still follows the text');

delete from public.account_field_audience
 where user_id = '00000000-0000-4000-8000-000000480901' and field = 'about';
select is(pg_temp.card(), 'Ada Card||', 'back to the default audience, the card carries the name alone');

delete from public.account_public_profiles where user_id = '00000000-0000-4000-8000-000000480901';
select is(pg_temp.card(), 'none', 'withdrawn, there is no card');

select * from finish();
rollback;
