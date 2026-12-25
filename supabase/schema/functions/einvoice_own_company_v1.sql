-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_own_company_v1(p_workspace_id uuid, p_vat_id text, p_legal_id text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with k as materialized (
    select public.einvoice_company_keys(array[p_vat_id], array[p_legal_id]) as said,
           (select public.einvoice_company_keys(array_agg(o.vat_id), array_agg(o.legal_id))
              from (select w.vat_id, w.legal_id from public.workspaces w where w.id = p_workspace_id
                    union all
                    select s.vat_id, s.legal_id from public.sites s where s.workspace_id = p_workspace_id) o) as own)
  select case when k.said && k.own then true
              when exists (select 1 from unnest(k.said) a join unnest(k.own) b on split_part(a, ':', 1) = split_part(b, ':', 1)) then false
         end
    from k;
$function$
