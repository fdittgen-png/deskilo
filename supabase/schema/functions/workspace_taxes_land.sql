-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_taxes_land(p_workspace_id uuid, p_on date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when s.cc = 'CH' then
      coalesce(s.l ->> 'letting_kind', '') <> 'bare'
      or (coalesce(s.l ->> 'option_to_tax', '') = 'true'
          and (coalesce(s.l ->> 'option_to_tax_date', '') !~ '^\d{4}-\d{2}-\d{2}$'
               or (s.l ->> 'option_to_tax_date')::date <= p_on))
    else
      coalesce(s.l ->> 'facilities_package', '') = 'true'
      or (coalesce(s.l ->> 'option_to_tax', '') = 'true'
          and (coalesce(s.l ->> 'option_to_tax_date', '') !~ '^\d{4}-\d{2}-\d{2}$'
               or (s.l ->> 'option_to_tax_date')::date <= p_on))
    end
    from (select coalesce(w.invoice_legal, '{}'::jsonb) as l,
                 upper(btrim(coalesce(w.country_code, ''))) as cc
            from public.workspaces w where w.id = p_workspace_id) s;
$function$
