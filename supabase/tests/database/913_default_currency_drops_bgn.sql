-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5297 / 1222: the platform setting locale.default_currency no longer offers BGN (Bulgaria pays in euros since
-- 1 January 2026), and a platform default stored as BGN reads EUR, its BGN version kept in the history. The move
-- below is 1222's own statement, replayed over a stored BGN; its revision update is a no-op once applied.
-- Runs as postgres. Rolled back.
begin;
select plan(7);

select is((select choices ? 'BGN' from public.setting_definitions where key = 'locale.default_currency'), false,
          'the platform currency no longer offers BGN');
select is((select choices ? 'EUR' from public.setting_definitions where key = 'locale.default_currency'), true,
          'and still offers the euro, its default');
select isnt((select public.setting_value_problem(d.type, '"BGN"'::jsonb, d.min_value, d.max_value, d.floor_value, d.choices)
               from public.setting_definitions d where key = 'locale.default_currency'), null,
            'a platform default of BGN is refused as a value');

-- a platform default stored as BGN before 1222, as an older installation may hold it
do $setup$
begin
  perform public.store_setting(null, 'locale.default_currency', '"BGN"'::jsonb, 'before 1222', null);
end
$setup$;
select is(public.setting_value(null, 'locale.default_currency'), '"BGN"'::jsonb, 'the fixture stores BGN');

-- 1222's move, as the migration states it
do $move$
begin
  if exists (select 1 from public.setting_values
              where scope = 'platform' and key = 'locale.default_currency' and valid_to is null
                and value = '"BGN"'::jsonb) then
    perform public.store_setting(null, 'locale.default_currency', '"EUR"'::jsonb,
                                 'BGN withdrawn: Bulgaria uses the euro (#5297)', null);
  end if;
end
$move$;

select is(public.setting_value(null, 'locale.default_currency'), '"EUR"'::jsonb,
          'a stored BGN platform default reads EUR');
select is((select count(*)::int from public.setting_values
            where scope = 'platform' and key = 'locale.default_currency' and value = '"BGN"'::jsonb
              and valid_to is not null), 1,
          'its BGN version is closed and kept in the history');
select is((select count(*)::int from public.setting_values
            where scope = 'platform' and key = 'locale.default_currency' and valid_to is null), 1,
          'one platform version is in force');

select * from finish();
rollback;
