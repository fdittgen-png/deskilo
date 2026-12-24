-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_events(o customer_orders)
 RETURNS TABLE(kind text, at timestamp with time zone, rank integer, id uuid, member_id uuid, revision integer, reason text, delivery_id uuid, invoice_id uuid, invoice_number text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  -- the creation and an amendment are stamped with the account that wrote the row: its member here
  select 'created', o.created_datetime, 0, o.id,
         (select m.id from public.members m
           where m.workspace_id = o.workspace_id and m.user_id = o.created_by_user limit 1),
         1, null::text, null::uuid, null::uuid, null::text
  union all
  select 'amended', r.created_datetime, 2 * r.revision - 1, r.id,
         (select m.id from public.members m
           where m.workspace_id = o.workspace_id and m.user_id = r.created_by_user limit 1),
         r.revision, null, null, null, null
    from public.customer_order_revisions r where r.order_id = o.id and r.revision > 1
     -- the revision a closed rest wrote is told as the closing
     and r.revision is distinct from o.closed_revision
  union all
  select 'confirmed', r.confirmed_at, 2 * r.revision, r.id, r.confirmed_by_member_id, r.revision, null, null, null, null
    from public.customer_order_revisions r where r.order_id = o.id and r.status = 'confirmed'
     and r.revision is distinct from o.closed_revision
  union all
  select 'delivered', d.delivered_at, 1000000, d.id, d.delivered_by_member_id, null, null, d.id, null, null
    from public.goods_deliveries d
   where d.workspace_id = o.workspace_id and d.source_kind = 'order' and d.source_id = o.id
  union all
  -- the newest word on who carries a delivery and its code
  select 'tracked', d.tracked_at, 1000001, d.id, d.tracked_by_member_id, null, null, d.id, null, null
    from public.goods_deliveries d
   where d.workspace_id = o.workspace_id and d.source_kind = 'order' and d.source_id = o.id and d.tracked_at is not null
  union all
  select 'invoiced', i.invoiced_at, 2000000, i.invoice_id, i.invoiced_by_member_id, null, null, null, i.invoice_id, v.number
    from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id
   where i.order_id = o.id
  union all
  select 'closed', o.closed_at, 1500000, o.id, o.closed_by_member_id, o.closed_revision, o.close_reason, null, null, null
   where o.closed_at is not null
  union all
  select 'cancelled', o.cancelled_at, 3000000, o.id, o.cancelled_by_member_id, null, o.cancel_reason, null, null, null
   where o.cancelled_at is not null;
$function$
