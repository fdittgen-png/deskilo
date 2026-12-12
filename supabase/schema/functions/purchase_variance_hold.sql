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
  v_billed bigint;
  v_tolerance numeric;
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
  -- what the accepted goods leave to charge once the order's earlier approved bills are counted
  v_expected := greatest(public.purchase_order_expected_cents(v_order.id)
    - coalesce((select sum(coalesce(l.net_cents, l.gross_cents - coalesce(l.tax_cents, 0))) from public.purchase_documents b
                  join public.purchase_lines l on l.purchase_id = b.id
                 where b.workspace_id = d.workspace_id and b.purchase_order_id = v_order.id
                   and b.kind = 'bill' and b.state = 'approved' and b.id <> d.id), 0), 0);
  -- a line captured gross-only (net_cents null, 0461) counts its gross less its tax: it is never left out of either sum
  select coalesce(sum(coalesce(l.net_cents, l.gross_cents - coalesce(l.tax_cents, 0))), 0) into v_billed
    from public.purchase_lines l where l.purchase_id = d.id;
  v_tolerance := coalesce((public.setting_value(o.workspace_id, 'purchase.variance_tolerance_percent') #>> '{}')::numeric, 0);
  if v_order.currency = d.currency and abs(v_billed - v_expected) * 100 <= v_tolerance * v_expected then
    return;
  end if;
  update public.purchase_obligations
     set state = 'held', hold_reason = 'variance', hold_expected_cents = v_expected
   where id = o.id;
end;
$function$
