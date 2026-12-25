-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table of reference data with its rows; no function, setting or row that exists changes)
--
-- Which kinds of activity there are is a registry of rows: what each offers first, which words it uses for the person who
-- gives a session, for the session and for a client, and the categories it starts with.
--
--   * The words themselves are the app's, in its languages; a row names them by key. An empty word leaves the word the
--     product uses.
--   * Studio, practice and salon stand here with the offer and the words the app has always given them, under the code
--     they have in business_kinds. Every other row works like the one of the three it names as its family.
--   * Everybody signed in reads the rows. No client writes them, and an assistant does not read them.
--
-- The app carries the rows as they stand between the two SESSION VARIANTS lines of the newest migration that has them. An
-- app of the last release does not know the table and works as before.

create table public.session_variants (
  code text primary key check (code ~ '^[a-z][a-z_]{1,31}$'),
  family text not null references public.business_kinds (code)
    check (family in ('studio', 'practice', 'salon')),
  usual_offer text not null check (usual_offer in ('class', 'appointment')),
  person_word text check (person_word ~ '^[a-z][a-z_]{1,31}$'),
  session_word text check (session_word ~ '^[a-z][a-z_]{1,31}$'),
  client_word text check (client_word ~ '^[a-z][a-z_]{1,31}$'),
  starter_categories text[] not null default '{}'
    check (cardinality(starter_categories) <= 4
           and array_position(starter_categories, null) is null
           and array_to_string(starter_categories, ',') ~ '^([a-z][a-z_]{1,31}(,[a-z][a-z_]{1,31})*)?$'),
  sort_order integer not null unique,
  active boolean not null default true
);
select public.ensure_system_columns('session_variants');
select public.ensure_table_guards('public.session_variants', null, null);
create index session_variants_family on public.session_variants (family);
grant select on public.session_variants to authenticated;
create policy session_variants_select on public.session_variants for select to authenticated using (true);

comment on table public.session_variants is
  'The kinds of activity a business that gives sessions can have: the kind of business each works like, what it offers first, its words by key and the categories it starts with. Written by migrations only.';
comment on column public.session_variants.family is 'The kind of business this kind of activity works like: studio, practice or salon';
comment on column public.session_variants.usual_offer is 'What it proposes first: a class or an appointment';
comment on column public.session_variants.person_word is 'The key of the word for the person who gives a session; empty: the word of the product';
comment on column public.session_variants.session_word is 'The key of the word for a session; empty: the word of the product';
comment on column public.session_variants.client_word is 'The key of the word for a client; empty: the word of the product';
comment on column public.session_variants.starter_categories is 'The keys of the categories of services it starts with, at most four';

-- One row per line: code, family, offer, person, session, client, starter categories, place in the order, active.
insert into public.session_variants
  (code, family, usual_offer, person_word, session_word, client_word, starter_categories, sort_order, active)
values
-- BEGIN SESSION VARIANTS (read by dart run tool/build_business_kinds.dart)
  ('studio', 'studio', 'class', 'teacher', null, null, '{}', 10, true),
  ('languages', 'studio', 'class', 'teacher', 'lesson', 'student', '{beginners,intermediate,conversation,exam_preparation}', 20, true),
  ('tutoring', 'studio', 'appointment', 'tutor', 'lesson', 'student', '{homework_help,catching_up,exam_preparation}', 30, true),
  ('music', 'studio', 'appointment', 'teacher', 'lesson', 'student', '{piano,guitar,singing}', 40, true),
  ('dance', 'studio', 'class', 'teacher', null, 'student', '{ballet,modern,ballroom,children}', 50, true),
  ('fitness', 'studio', 'class', 'trainer', null, null, '{strength,endurance,mobility}', 60, true),
  ('martial_arts', 'studio', 'class', 'trainer', null, 'student', '{beginners,advanced,children,self_defence}', 70, true),
  ('art_craft', 'studio', 'class', 'teacher', 'workshop', null, '{drawing,painting,pottery,sewing}', 80, true),
  ('cooking', 'studio', 'class', 'teacher', null, null, '{basics,baking,world_cuisine}', 90, true),
  ('driving_theory', 'studio', 'class', 'instructor', 'lesson', 'student', '{basics,road_signs,exam_preparation}', 100, true),
  ('practice', 'practice', 'appointment', 'therapist', 'appointment', 'client', '{}', 110, true),
  ('therapy', 'practice', 'appointment', 'therapist', 'appointment', 'client', '{first_consultation,individual,couples,groups}', 120, true),
  ('physiotherapy', 'practice', 'appointment', 'physiotherapist', 'appointment', 'patient', '{first_assessment,manual_therapy,exercise_therapy}', 130, true),
  ('osteopathy', 'practice', 'appointment', 'osteopath', 'appointment', 'patient', '{first_consultation,adults,children}', 140, true),
  ('coaching', 'practice', 'appointment', 'coach', 'appointment', 'client', '{first_consultation,career,personal,teams}', 150, true),
  ('nutrition', 'practice', 'appointment', 'nutritionist', 'appointment', 'client', '{first_consultation,weight,sports,follow_up}', 160, true),
  ('speech_therapy', 'practice', 'appointment', 'speech_therapist', 'appointment', 'patient', '{first_assessment,children,adults}', 170, true),
  ('salon', 'salon', 'appointment', 'stylist', 'appointment', 'client', '{}', 180, true),
  ('hair', 'salon', 'appointment', 'stylist', 'appointment', 'client', '{haircut,colour,styling,hair_care}', 190, true),
  ('beauty', 'salon', 'appointment', 'beautician', 'appointment', 'client', '{face_care,hair_removal,make_up}', 200, true),
  ('nails', 'salon', 'appointment', 'nail_technician', 'appointment', 'client', '{manicure,pedicure,nail_art}', 210, true),
  ('barber', 'salon', 'appointment', 'barber', 'appointment', 'client', '{haircut,beard,shave}', 220, true),
  ('massage', 'salon', 'appointment', null, 'appointment', 'client', '{classic,relaxation,sports}', 230, true)
-- END SESSION VARIANTS
;

select public.set_deskilo_schema_version(1389);
