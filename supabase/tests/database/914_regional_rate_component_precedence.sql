-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5117 (1226) -- the split of a combined rate has one answer on a day. Synthetic rows, fixed days, rolled back.
-- Two subdivisions of one country: a second Canadian 12 % split naming a province (CA-BC) while the seeded one
-- (CA-PST) is in force is refused with DKL02 {reason: rate_component_conflict, key: 12}, and nothing is written. The
-- same abbreviation in another country (US-CA, California) is not a competitor. The same split under another key is
-- not a conflict; a new version of the same key is not either. An effective-date change (one value ending, the other
-- starting on that day) is accepted and each day reads its own split; a start inside the old one's validity is
-- refused, and so is reopening the old value over the new one. A country with no override reads what it read before.
begin;
select plan(16);

create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_build_object(
    'sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
end;
$$;
create function pg_temp.refusal_detail(p_key text, p_value jsonb, p_from date) returns text language plpgsql as $$
declare
  v_detail text;
begin
  perform public.set_tax_reference('rate_component', 'CA', p_key, p_value, 'test 5117', true, p_from);
  return 'written';
exception when sqlstate 'DKL02' then
  get stacked diagnostics v_detail = pg_exception_detail;
  return v_detail;
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at) values
 ('00000000-0000-4000-8000-0000005117a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
  'owner-5117@deskilo.test', '', now(), now(), now());
delete from public.platform_admins;
insert into public.platform_admins (user_id) values ('00000000-0000-4000-8000-0000005117a1');

-- the rows the effective-date case starts from: 16 % ends on 2030-01-01
insert into public.tax_reference (domain, country, key, valid_from, valid_to, value, source, confirmed) values
 ('rate_component', 'CA', '16-old', '2000-01-01', '2030-01-01',
  '{"percent":16,"components":[{"scheme":"HST","authority":"CA","percent":16}]}', 'test 5117', true);

-- ── 1. two subdivisions of one country: the second split is refused ─────
select pg_temp.act_as('00000000-0000-4000-8000-0000005117a1');
select is(pg_temp.refusal_detail('BC-12',
  '{"percent":12,"components":[{"scheme":"GST","authority":"CA","percent":5},{"scheme":"PST","authority":"CA-BC","percent":7}]}',
  '2031-01-01')::jsonb,
  '{"reason":"rate_component_conflict","key":"12"}'::jsonb, 'another split of 12 % while CA-PST is in force: DKL02 names the key');
select throws_ok($$select public.set_tax_reference('rate_component', 'CA', 'MB-12',
  '{"percent":12,"components":[{"scheme":"GST","authority":"CA","percent":5},{"scheme":"RST","authority":"CA-MB","percent":7}]}',
  'test 5117', true, '2031-01-01')$$,
  'DKL02', 'another split of the same rate is in force', 'the refusal is coded and worded');
reset role;
select is((select count(*)::int from public.tax_reference where key in ('BC-12', 'MB-12')), 0, 'nothing was written');
select is(public.vat_percent_components_on('CA', 12, '2031-06-01'),
          '[{"scheme":"GST","authority":"CA","percent":5},{"scheme":"PST","authority":"CA-PST","percent":7}]'::jsonb,
          'the seeded split still answers');

-- ── 2. what is not a competitor ─────────────────────────────────────────
select pg_temp.act_as('00000000-0000-4000-8000-0000005117a1');
select lives_ok($$select public.set_tax_reference('rate_component', 'US', '12',
  '{"percent":12,"components":[{"scheme":"ST","authority":"US-CA","percent":12}]}', 'test 5117', true, '2031-01-01')$$,
  'the same abbreviation in another country (US-CA) is not a competitor');
select lives_ok($$select public.set_tax_reference('rate_component', 'CA', '12-copy',
  '{"percent":12,"components":[{"scheme":"GST","authority":"CA","percent":5},{"scheme":"PST","authority":"CA-PST","percent":7}]}',
  'test 5117', true, '2031-01-01')$$, 'the same split under another key is not a conflict');
select lives_ok($$select public.set_tax_reference('rate_component', 'CA', '13',
  '{"percent":13,"components":[{"scheme":"GST","authority":"CA","percent":5},{"scheme":"PST","authority":"CA","percent":8}]}',
  'test 5117', true, '2031-01-01')$$, 'a new version of the same key is not a conflict');
reset role;
select is(public.vat_percent_components_on('CA', 13, '2030-12-31') -> 0 ->> 'scheme', 'HST', 'the day before reads the old version');
select is(public.vat_percent_components_on('CA', 13, '2031-01-01') -> 1 ->> 'scheme', 'PST', 'the day it starts reads the new one');

-- ── 3. an effective-date change ──────────────────────────────────────────
select pg_temp.act_as('00000000-0000-4000-8000-0000005117a1');
select is(pg_temp.refusal_detail('16-new',
  '{"percent":16,"components":[{"scheme":"GST","authority":"CA","percent":5},{"scheme":"PST","authority":"CA-PST","percent":11}]}',
  '2029-06-01')::jsonb ->> 'key', '16-old', 'a start inside the old value''s validity is refused');
select lives_ok($$select public.set_tax_reference('rate_component', 'CA', '16-new',
  '{"percent":16,"components":[{"scheme":"GST","authority":"CA","percent":5},{"scheme":"PST","authority":"CA-PST","percent":11}]}',
  'test 5117', true, '2030-01-01')$$, 'the new split starting the day the old one ends is accepted');
reset role;
select is(public.vat_percent_components_on('CA', 16, '2029-12-31') -> 0 ->> 'scheme', 'HST', 'the last day of the old split');
select is(public.vat_percent_components_on('CA', 16, '2030-01-01') -> 1 ->> 'percent', '11', 'the first day of the new one');

-- ── 4. an update that reopens a value is held to the same rule; one that only ends it is not ──
select throws_ok($$update public.tax_reference set valid_to = null where domain = 'rate_component' and key = '16-old'$$,
  'DKL02', 'another split of the same rate is in force', 'reopening the old split over the new one is refused');
select lives_ok($$update public.tax_reference set valid_to = '2029-01-01' where domain = 'rate_component' and key = '16-old'$$,
  'ending it earlier is not');

-- ── 5. a country with no override is unchanged ──────────────────────────
select ok(public.vat_percent_components_on('DE', 12, '2031-01-01') is null, 'a country with no rows is not split');

select * from finish();
rollback;
