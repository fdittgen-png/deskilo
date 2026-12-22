-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.national_channel_issuing_open(p_workspace_id uuid, p_country text, p_vat_id text, p_legal_id text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.national_channel_authorisations r
                  where r.workspace_id = p_workspace_id
                    and r.country_code = upper(btrim(coalesce(p_country, '')))
                    and r.issuer = public.national_channel_issuer(p_vat_id, p_legal_id)
                    and r.connection = public.national_channel_connection(p_workspace_id, r.channel))
      or public.national_channel_kept_open(p_workspace_id, upper(btrim(coalesce(p_country, ''))),
                                           public.national_channel_issuer(p_vat_id, p_legal_id))
$function$
