-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_line_code(p_workspace_id uuid, p_customer uuid, p_line jsonb)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(p_line ->> 'article_code', (select p_line ->> 'buyer_code' where p_line -> 'several_codes' is null
     and exists (select 1 from public.customer_item_codes c where c.workspace_id = p_workspace_id and c.customer_id = p_customer and c.active and c.code = btrim(p_line ->> 'buyer_code'))
     and not exists (select 1 from public.item_codes c where c.workspace_id = p_workspace_id and c.code = btrim(p_line ->> 'buyer_code'))))
$function$
