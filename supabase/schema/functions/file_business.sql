-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.file_business(p_bucket text, p_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
begin
  if p_bucket not in ('floor-plans', 'bank-statements', 'invoice-originals') then return null; end if;
  return ((storage.foldername(p_name))[1])::uuid;
exception when invalid_text_representation then
  return null;
end
$function$
