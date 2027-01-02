-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.draft_line_rate_id(p_workspace_id uuid, p_line jsonb)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when public.workspace_charges_vat(p_workspace_id) then
    coalesce(nullif(p_line ->> 'vat_rate_id', '')::uuid,
           case when p_line ->> 'supply' = 'goods' then (
             select coalesce(s.vat_rate_id, public.item_rate_in_force(p_workspace_id, s.id, 'vat_rate_id')) from public.services s
              where s.workspace_id = p_workspace_id and s.id::text = p_line ->> 'item_id') end,
           public.workspace_default_vat_rate_id(p_workspace_id)) end
$function$
