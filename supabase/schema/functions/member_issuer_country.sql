-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_issuer_country(p_workspace_id uuid, p_member_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- #5113: the member's document site when it is not the default one and names a country, else the business
  select case when s.id is not null and not s.is_default and coalesce(s.country_code, '') <> ''
              then s.country_code else coalesce(w.country_code, '') end
    from public.workspaces w
    left join lateral public.document_site_for_member(p_member_id) s on true
   where w.id = p_workspace_id;
$function$
