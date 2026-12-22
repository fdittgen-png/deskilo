-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.national_channel_kept_open(p_workspace_id uuid, p_country text, p_issuer text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not exists (select 1 from public.national_channel_authorisations r
                      where r.workspace_id = p_workspace_id and r.country_code = p_country and r.issuer = p_issuer)
     and exists (select 1 from public.national_channel_acceptances a
                  where a.workspace_id = p_workspace_id and a.country_code = p_country
                    and p_issuer = any (a.kept_open_issuers)
                    and (a.kept_open_binding = '*'
                         or a.kept_open_binding = public.national_channel_binding(p_workspace_id, a.channel)))
$function$
