-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one registry row's choices revised and, where the platform default was BGN, that value moved to EUR with its
-- history kept; no function, no table. An app of the last release offers the platform currency without BGN and,
-- where BGN was the stored default, reads EUR.)
--
-- 1222 (#5297, split from #5174) -- Bulgaria pays in euros since 1 January 2026, so the platform setting
-- locale.default_currency no longer offers BGN. Its row was seeded by 0633 (on conflict do nothing), which never
-- changes; the revision below is written by tool/build_settings_seed.dart from tool/settings/seed.dart's
-- settingRevisions. A platform default already stored as BGN is closed and EUR opens after it, through
-- store_setting as any platform change, so the earlier value stays in the setting's history. A workspace's own
-- currency is not touched: this setting has no workspace value.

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

-- BEGIN GENERATED REVISION (dart run tool/build_settings_seed.dart)
update public.setting_definitions
   set choices = '["EUR","CZK","DKK","HUF","PLN","RON","SEK","CHF","NOK","GBP","USD","CAD"]'::jsonb
 where key = 'locale.default_currency'
   and choices is distinct from '["EUR","CZK","DKK","HUF","PLN","RON","SEK","CHF","NOK","GBP","USD","CAD"]'::jsonb;
-- END GENERATED REVISION

select public.set_deskilo_schema_version(1222);
