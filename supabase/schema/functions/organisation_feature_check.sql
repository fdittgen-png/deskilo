-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.organisation_feature_check(p_head uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not coalesce(public.feature_effective(p_head, 'organisation'), false) then
    raise exception 'the organisation is off in this business' using errcode = '55000';
  end if;
end;
$function$
