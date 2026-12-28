-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deposit_rate_label(p_role text, p_day date, p_percent numeric, p_lang text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select replace(replace(coalesce(w.words -> lower(left(coalesce(btrim(p_lang), 'en'), 2)), w.words -> 'en') ->> p_role,
           '{day}', to_char(p_day, case when lower(left(coalesce(btrim(p_lang), 'en'), 2)) = 'de' then 'DD.MM.YYYY' else 'DD/MM/YYYY' end)),
           '{percent}', case when lower(left(coalesce(btrim(p_lang), 'en'), 2)) <> 'en' and w.words ? lower(left(coalesce(btrim(p_lang), 'en'), 2))
                             then replace(trim_scale(p_percent)::text, '.', ',') else trim_scale(p_percent)::text end)
    from (select '{"en": {"rate_off": "Part paid in advance on {day}, at today''s rate", "rate_paid": "Part paid in advance on {day}, at {percent}% VAT"},
                   "de": {"rate_off": "Am {day} vorausbezahlter Teil, zum heutigen Steuersatz", "rate_paid": "Am {day} vorausbezahlter Teil, mit {percent} % USt."},
                   "es": {"rate_off": "Parte pagada por anticipado el {day}, al tipo de hoy", "rate_paid": "Parte pagada por anticipado el {day}, con el {percent} % de IVA"},
                   "fr": {"rate_off": "Part payée d''avance le {day}, au taux du jour", "rate_paid": "Part payée d''avance le {day}, à {percent} % de TVA"},
                   "it": {"rate_off": "Parte pagata in anticipo il {day}, all''aliquota di oggi", "rate_paid": "Parte pagata in anticipo il {day}, con IVA al {percent} %"}}'::jsonb as words) w
$function$
