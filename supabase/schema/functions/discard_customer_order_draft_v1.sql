-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.discard_customer_order_draft_v1(p_workspace_id uuid, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
begin
  perform public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  select * into v_rev from public.customer_order_revisions r
   where r.order_id = v_o.id and r.status = 'draft' order by r.revision desc limit 1;
  if v_rev.id is null then raise exception 'there is no draft to discard' using errcode = 'DKQ03'; end if;
  delete from public.customer_order_revisions where id = v_rev.id;
  if v_o.status = 'draft' then
    delete from public.customer_orders where id = v_o.id;
    -- the customer the order made for one sale has nothing left to be the customer of. The order's own right is
    -- enough to let it go, without the right to manage customers: a one-time customer is made only by an order's
    -- save (which needs that right), no other order may name it, and the release removes it only while it is still
    -- one-time, in this business and named by nothing else, so what goes is what this draft made
    perform public.one_time_customer_release(p_workspace_id, v_o.subject_member_id);
  end if;
  return jsonb_build_object('order_id', v_o.id, 'discarded', true);
end
$function$
