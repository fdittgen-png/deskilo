-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_again_closed(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with document as materialized (select d.kind, d.id from public.goods_again_documents(p_workspace_id, p_source_kind, p_source_id) d)
  select case
    when exists (select 1 from public.customer_orders o join document d on d.kind = 'order' and d.id = o.id where o.closed_at is not null) then 'closed'
    when exists (select 1 from public.customer_orders o join document d on d.kind = 'order' and d.id = o.id where o.status = 'cancelled')
      or (select count(*) > 0 and bool_and(i.voided_at is not null) from public.invoices i join document d on d.kind = 'invoice' and d.id = i.id) then 'cancelled' end;
$function$
