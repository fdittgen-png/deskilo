-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.managed_identity_clean(p jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select coalesce((
    select jsonb_object_agg(key,
             case when key = 'subdivision' then public.subdivision_code(value)
                  else left(btrim(value), 254) end)
      from jsonb_each_text(coalesce(p, '{}'::jsonb))
     where key in ('courtesy','first_name','last_name','company','street',
                   'postal_code','city','country_code','subdivision','phone','email',
                   'vat_id','legal_id')
       and btrim(value) <> ''
       and (key <> 'subdivision' or public.subdivision_code(value) <> '')), '{}'::jsonb);
$function$
