-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.format_locale_decimal_separator(p_locale text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  with r(n, locale, sep) as (values
    -- BEGIN FORMAT LOCALE DECIMAL SEPARATORS
    (1, 'de_DE', ','),
    (2, 'de_AT', ','),
    (3, 'de_CH', '.'),
    (4, 'en_GB', '.'),
    (5, 'en_US', '.'),
    (6, 'en_CA', '.'),
    (7, 'en_IE', '.'),
    (8, 'en_AU', '.'),
    (9, 'es_ES', ','),
    (10, 'es_MX', '.'),
    (11, 'fr_FR', ','),
    (12, 'fr_BE', ','),
    (13, 'fr_CA', ','),
    (14, 'fr_CH', ','),
    (15, 'it_IT', ','),
    (16, 'it_CH', '.'),
    (17, 'nl_NL', ','),
    (18, 'nl_BE', ','),
    (19, 'pt_PT', ','),
    (20, 'pl_PL', ','),
    (21, 'sv_SE', ','),
    (22, 'da_DK', ','),
    (23, 'nb_NO', ','),
    (24, 'fi_FI', ','),
    (25, 'cs_CZ', ','),
    (26, 'hu_HU', ','),
    (27, 'ro_RO', ','),
    (28, 'el_GR', ','),
    (29, 'ja_JP', '.')
    -- END FORMAT LOCALE DECIMAL SEPARATORS
  ), p as (
    select split_part(coalesce(p_locale, ''), '_', 1) as lang, upper(split_part(coalesce(p_locale, ''), '_', 2)) as region
  )
  select coalesce(
    (select r.sep from r, p where r.locale = p.lang || '_' || p.region),
    (select r.sep from r, p where r.locale = 'es_MX' and p.lang = 'es' and p.region in (
      -- BEGIN AMERICAS REGIONS
      'US', 'CA', 'MX', 'AR', 'CL', 'CO', 'PE', 'VE', 'EC', 'UY', 'PY', 'BO', 'CR', 'PA', 'DO', 'GT', 'HN', 'NI', 'SV', 'PR', 'CU'
      -- END AMERICAS REGIONS
    )),
    (select r.sep from r, p where p.lang <> '' and r.locale like p.lang || '\_%' order by r.n limit 1),
    '.')
$function$
