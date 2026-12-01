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
    (29, 'ja_JP', '.'),
    (30, 'es_US', '.'),
    (31, 'es_CA', '.'),
    (32, 'es_AR', '.'),
    (33, 'es_CL', '.'),
    (34, 'es_CO', '.'),
    (35, 'es_PE', '.'),
    (36, 'es_VE', '.'),
    (37, 'es_EC', '.'),
    (38, 'es_UY', '.'),
    (39, 'es_PY', '.'),
    (40, 'es_BO', '.'),
    (41, 'es_CR', '.'),
    (42, 'es_PA', '.'),
    (43, 'es_DO', '.'),
    (44, 'es_GT', '.'),
    (45, 'es_HN', '.'),
    (46, 'es_NI', '.'),
    (47, 'es_SV', '.'),
    (48, 'es_PR', '.'),
    (49, 'es_CU', '.')
    -- END FORMAT LOCALE DECIMAL SEPARATORS
  ), p as (
    select split_part(coalesce(p_locale, ''), '_', 1) as lang, upper(split_part(coalesce(p_locale, ''), '_', 2)) as region
  )
  select coalesce(
    (select r.sep from r, p where r.locale = p.lang || '_' || p.region),
    (select r.sep from r, p where p.lang <> '' and r.locale like p.lang || '\_%' order by r.n limit 1),
    '.')
$function$
