-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.site_needs_house(p_site sites)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- #5113: another country whose currency is not the business's; a country without a currency of its own counts as one
  select coalesce(p_site.id is not null and not p_site.is_default
                  and coalesce(p_site.country_code, '') <> ''
                  and upper(p_site.country_code) <> upper(w.country_code)
                  and (select c.value ->> 'currency' from public.tax_reference c
                        where c.domain = 'country' and c.key = 'catalogue' and c.country = upper(p_site.country_code)
                          and c.valid_from <= public.workspace_today(w.id)
                          and (c.valid_to is null or c.valid_to > public.workspace_today(w.id))
                        order by c.valid_from desc limit 1) is distinct from w.currency_code, false)
    from public.workspaces w where w.id = p_site.workspace_id;
$function$
