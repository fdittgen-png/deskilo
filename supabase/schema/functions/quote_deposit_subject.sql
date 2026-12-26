-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.quote_deposit_subject(p_reference text, p_percent numeric, p_lang text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce('{"fr": "devis ", "de": "Angebot ", "es": "presupuesto ", "it": "preventivo "}'::jsonb ->> l.lang, 'quote ')
         || p_reference
         || case when p_percent is null then ''
                 else ' (' || case when l.lang in ('fr', 'de', 'es', 'it') then replace(trim_scale(p_percent)::text, '.', ',')
                                   else trim_scale(p_percent)::text end || ' %)' end
    from (select lower(left(coalesce(btrim(p_lang), 'en'), 2)) as lang) l
$function$
