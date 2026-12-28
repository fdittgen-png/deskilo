-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_sale_postal(p_workspace_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select nullif(s.postal_code, '')
    from public.invoice_sale_place(p_workspace_id) p
    cross join lateral public.stock_place_stands(p.place_id) t
    join public.sites s on s.workspace_id = p_workspace_id and s.id = case t.kind
      when 'site' then t.id
      when 'level' then (select x.site_id from public.levels x where x.id = t.id)
      when 'office' then (select x.site_id from public.offices x where x.id = t.id)
      when 'desk' then (select x.site_id from public.desks x where x.id = t.id)
      when 'seat' then (select x.site_id from public.seats x where x.id = t.id) end
   limit 1), (select w.postal_code from public.workspaces w where w.id = p_workspace_id), '');
$function$
