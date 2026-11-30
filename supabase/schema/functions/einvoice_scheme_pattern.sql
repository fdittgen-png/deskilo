-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_scheme_pattern(p_scheme text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select s.pattern from (values
    ('0002', '[0-9]{9}'),
    ('0007', '[0-9]{10}'),
    ('0009', '[0-9]{14}'),
    ('0060', '[0-9]{9}'),
    ('0088', '[0-9]{13}'),
    ('0106', '[0-9]{8}'),
    ('0151', '[0-9]{11}'),
    ('0183', 'CHE[0-9]{9}'),
    ('0190', '[0-9]{20}'),
    ('0192', '[0-9]{9}'),
    ('0201', '[A-Z0-9]{6}'),
    ('0204', '[0-9]{2,12}(-[A-Z0-9]{1,30})?-[0-9]{2}'),
    ('0208', '[01][0-9]{9}'),
    ('0210', '[A-Z0-9]{11}|[A-Z0-9]{16}'),
    ('0211', '[0-9]{11}'),
    ('0225', '[0-9]{9}(_[A-Za-z0-9_.+-]{1,100})?'),
    ('9915', 'ATU[0-9]{8}'),
    ('9920', 'ES[A-Z0-9][0-9]{7}[A-Z0-9]'),
    ('9925', 'BE[01][0-9]{9}'),
    ('9930', 'DE[0-9]{9}'),
    ('9944', 'NL[0-9]{9}B[0-9]{2}'),
    ('9957', 'FR[A-Z0-9]{2}[0-9]{9}'),
    ('EM', '[^@\s]+@[^@\s]+\.[^@\s]+')
  ) as s(code, pattern)
   where s.code = upper(btrim(coalesce(p_scheme, '')))
$function$
