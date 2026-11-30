-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_issuing_site(p_workspace_id uuid, p_parties jsonb)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select s.id from public.sites s
      where s.workspace_id = p_workspace_id
        and s.id::text = p_parties #>> '{seller,site_id}'),
    (select s.id from public.sites s
      where s.workspace_id = p_workspace_id
        and coalesce((p_parties #>> '{seller,site_default}')::boolean, true) = false
        and s.name = p_parties #>> '{seller,site}'
      order by s.sort_order, s.created_at
      limit 1),
    (public.default_site(p_workspace_id)).id);
$function$
