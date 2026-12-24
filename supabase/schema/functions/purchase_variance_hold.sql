-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_variance_hold(p_obligation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  o public.purchase_obligations;
  d public.purchase_documents;
  v_order public.purchase_orders;
  v_expected bigint;
  v_agrees boolean;
begin
  select * into o from public.purchase_obligations where id = p_obligation_id for update;
  if o.id is null or o.creditor_kind <> 'supplier' or o.state <> 'open' then return; end if;
  select * into d from public.purchase_documents where id = o.purchase_id;
  if d.id is null or d.kind <> 'bill' or d.purchase_order_id is null then return; end if;
  select * into v_order from public.purchase_orders
   where id = d.purchase_order_id and workspace_id = d.workspace_id;
  if v_order.id is null then return; end if;
  -- one approval of the order at a time: two bills approved together against the same received goods are matched
  -- one after the other, so the second counts the first as an earlier approved bill
  perform 1 from public.purchase_orders where id = d.purchase_order_id and workspace_id = d.workspace_id for update;
  select x.agrees, x.expected_cents into v_agrees, v_expected from public.purchase_variance(d.id) x;
  if v_agrees then return; end if;
  update public.purchase_obligations
     set state = 'held', hold_reason = 'variance', hold_expected_cents = v_expected
   where id = o.id;
end;
$function$
