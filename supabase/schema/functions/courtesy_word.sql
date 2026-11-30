-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.courtesy_word(p_code text, p_lang text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case lower(coalesce(btrim(p_code), ''))
    when 'mr' then case lower(left(coalesce(btrim(p_lang), 'en'), 2))
      when 'fr' then 'Monsieur' when 'de' then 'Herr'
      when 'es' then 'Sr.' when 'it' then 'Sig.' else 'Mr' end
    when 'mrs' then case lower(left(coalesce(btrim(p_lang), 'en'), 2))
      when 'fr' then 'Madame' when 'de' then 'Frau'
      when 'es' then 'Sra.' when 'it' then 'Sig.ra' else 'Ms' end
    else '' end;
$function$
