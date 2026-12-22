-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.national_channel_issuers(p_workspace_id uuid)
 RETURNS TABLE(country_code text, name text, vat_id text, legal_id text, issuer text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select distinct on (x.cc, x.issuer) x.cc, x.name, x.vat_id, x.legal_id, x.issuer
    from (select public.eu_country_code(p.country) as cc, p.name, p.vat_id, p.legal_id, p.rank,
                 public.national_channel_issuer(p.vat_id, p.legal_id) as issuer
            from (select w.country_code as country, w.name, coalesce(w.vat_id, '') as vat_id,
                         coalesce(w.legal_id, '') as legal_id, 0 as rank
                    from public.workspaces w where w.id = p_workspace_id
                  union all
                  select case when s.country_code <> '' then s.country_code else w.country_code end,
                         w.name || ' - ' || s.name,
                         case when s.vat_id <> '' then s.vat_id else coalesce(w.vat_id, '') end,
                         case when s.legal_id <> '' then s.legal_id else coalesce(w.legal_id, '') end, 1
                    from public.sites s join public.workspaces w on w.id = s.workspace_id
                   where s.workspace_id = p_workspace_id and not s.is_default) p) x
   order by x.cc, x.issuer, x.rank, x.name
$function$
