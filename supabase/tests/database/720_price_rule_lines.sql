-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4720 R1 (1118): a place's rental rate card on the shared price rule.
-- The case rows between the markers are read by test/features/money/domain/price_units_test.dart, which runs the app's
-- mirror on each: one list, so the server and the app cannot disagree silently. Times are local (Europe/Paris), the
-- half-day boundary 13:00 and the half-day length 4 hours. Rolled back.
begin;
select plan(5);

create temp table unit_cases (unit text, gran text, from_local text, to_local text, n int);
insert into unit_cases values
-- units-cases:begin
  ('hour', 'half_day', '2026-03-02 09:00', '2026-03-02 10:00', 1),
  ('hour', 'half_day', '2026-03-02 09:00', '2026-03-02 10:30', 2),
  ('hour', 'half_day', '2026-03-29 01:00', '2026-03-29 04:00', 2),
  ('half_day', 'half_day', '2026-03-02 09:00', '2026-03-02 12:00', 1),
  ('half_day', 'half_day', '2026-03-02 09:00', '2026-03-02 14:00', 2),
  ('half_day', 'half_day', '2026-03-02 14:00', '2026-03-03 00:00', 1),
  ('half_day', 'half_day', '2026-03-02 09:00', '2026-03-03 10:00', 3),
  ('half_day', 'hours', '2026-03-02 09:00', '2026-03-02 12:00', 1),
  ('half_day', 'hours', '2026-03-02 09:00', '2026-03-02 17:30', 2),
  ('half_day', 'hours', '2026-03-02 09:00', '2026-03-03 10:00', 4),
  ('day', 'half_day', '2026-03-02 09:00', '2026-03-02 18:00', 1),
  ('day', 'half_day', '2026-03-02 09:00', '2026-03-03 09:00', 2),
  ('day', 'half_day', '2026-03-02 00:00', '2026-03-03 00:00', 1),
  ('day', 'half_day', '2026-03-28 00:00', '2026-03-30 00:00', 2),
  ('week', 'half_day', '2026-03-02 00:00', '2026-03-09 00:00', 1),
  ('week', 'half_day', '2026-03-02 09:00', '2026-03-09 09:00', 2),
  ('week', 'half_day', '2026-03-02 00:00', '2026-03-16 00:00', 2),
  ('month', 'half_day', '2026-01-05 09:00', '2026-02-04 09:00', 1),
  ('month', 'half_day', '2026-01-05 09:00', '2026-02-05 09:00', 1),
  ('month', 'half_day', '2026-01-05 09:00', '2026-02-06 09:00', 2),
  ('month', 'half_day', '2026-01-31 09:00', '2026-02-28 09:00', 1),
  ('month', 'half_day', '2026-01-31 09:00', '2026-03-01 09:00', 2),
  ('month', 'half_day', '2026-03-02 09:00', '2026-03-02 10:00', 1),
  ('year', 'half_day', '2026-01-05 09:00', '2027-01-05 09:00', 1),
  ('year', 'half_day', '2026-01-05 09:00', '2027-01-06 09:00', 2),
  ('flat', 'half_day', '2026-03-02 09:00', '2026-05-02 09:00', 1),
  ('session', 'half_day', '2026-03-02 09:00', '2026-03-02 10:00', 1),
  ('day', 'half_day', '2026-03-02 09:00', '2026-03-02 09:00', 0),
-- units-cases:end
  (null, null, null, null, null);
delete from unit_cases where unit is null;

create temp table span_cases (unit text, gran text, from_local text, n int, to_local text);
insert into span_cases values
-- span-cases:begin
  ('hour', 'half_day', '2026-03-02 09:00', 3, '2026-03-02 12:00'),
  ('half_day', 'half_day', '2026-03-02 09:00', 1, '2026-03-02 13:00'),
  ('half_day', 'half_day', '2026-03-02 09:00', 2, '2026-03-03 00:00'),
  ('half_day', 'half_day', '2026-03-02 09:00', 3, '2026-03-03 13:00'),
  ('half_day', 'half_day', '2026-03-02 14:00', 1, '2026-03-03 00:00'),
  ('half_day', 'hours', '2026-03-02 09:00', 1, '2026-03-02 13:00'),
  ('half_day', 'hours', '2026-03-02 09:00', 2, '2026-03-02 17:00'),
  ('half_day', 'hours', '2026-03-02 09:00', 3, '2026-03-03 04:00'),
  ('day', 'half_day', '2026-03-02 09:00', 1, '2026-03-03 00:00'),
  ('day', 'half_day', '2026-03-28 09:00', 2, '2026-03-30 00:00'),
  ('week', 'half_day', '2026-03-02 09:00', 1, '2026-03-09 00:00'),
  ('month', 'half_day', '2026-01-31 09:00', 1, '2026-02-28 09:00'),
  ('month', 'half_day', '2026-01-31 09:00', 2, '2026-03-31 09:00'),
  ('year', 'half_day', '2026-02-28 09:00', 1, '2027-02-28 09:00'),
-- span-cases:end
  (null, null, null, null, null);
delete from span_cases where unit is null;

create function pg_temp.rules(p_gran text) returns jsonb language sql as $$
  select jsonb_build_object('granularity', p_gran, 'half_boundary_minutes', 780, 'half_day_hours', 4)
$$;
create function pg_temp.at(p_local text) returns timestamptz language sql as $$
  select p_local::timestamp at time zone 'Europe/Paris'
$$;

-- ── how many units a span holds ──
select is((select string_agg(format('%s %s %s→%s: %s', c.unit, c.gran, c.from_local, c.to_local,
                                    public.price_units_in(c.unit, pg_temp.at(c.from_local), pg_temp.at(c.to_local),
                                                          'Europe/Paris', pg_temp.rules(c.gran))), '; ')
             from unit_cases c
            where public.price_units_in(c.unit, pg_temp.at(c.from_local), pg_temp.at(c.to_local), 'Europe/Paris',
                                        pg_temp.rules(c.gran)) is distinct from c.n),
          null, 'every span holds the units of its case row');
select is(public.price_units_in('fortnight', now(), now() + interval '1 day', 'Europe/Paris', '{}'), null,
          'a unit nobody knows has no count');

-- ── where a length ends ──
select is((select string_agg(format('%s %s %s +%s: %s', c.unit, c.gran, c.from_local, c.n,
                                    public.price_unit_span_end(c.unit, pg_temp.at(c.from_local), c.n, 'Europe/Paris',
                                                               pg_temp.rules(c.gran))), '; ')
             from span_cases c
            where public.price_unit_span_end(c.unit, pg_temp.at(c.from_local), c.n, 'Europe/Paris', pg_temp.rules(c.gran))
                  is distinct from pg_temp.at(c.to_local)),
          null, 'every length ends where its case row says');
select is((select string_agg(format('%s %s +%s', u.unit, g.gran, n), '; ')
             from (values ('hour'), ('half_day'), ('day'), ('week'), ('month'), ('year')) u(unit)
             cross join (values ('half_day'), ('hours')) g(gran)
             cross join generate_series(1, 5) n
             cross join (values ('2026-01-31 09:00'), ('2026-03-02 14:00'), ('2026-03-28 23:30')) s(from_local)
            where public.price_units_in(u.unit, pg_temp.at(s.from_local),
                                        public.price_unit_span_end(u.unit, pg_temp.at(s.from_local), n, 'Europe/Paris',
                                                                   pg_temp.rules(g.gran)),
                                        'Europe/Paris', pg_temp.rules(g.gran)) <> n),
          null, 'a length of n units holds n units, for every unit');
select is(public.price_unit_span_end('flat', now(), 1, 'Europe/Paris', '{}'), null, 'a flat price has no length');

select * from finish();
rollback;
