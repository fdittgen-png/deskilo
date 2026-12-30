-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_say(p_order interworkspace_orders, p_side text, p_kind text, p_payload jsonb, p_reason text, p_by uuid, p_request_id uuid)
 RETURNS interworkspace_changes
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_change public.interworkspace_changes;
  v_payload jsonb := coalesce(p_payload, '{}');
begin
  update public.interworkspace_changes c set state = 'superseded', answered_at = public.business_now(case p_side when 'seller' then p_order.workspace_id else p_order.buyer_workspace_id end)
   where c.order_id = p_order.id and c.side = p_side and c.state = 'pending';
  insert into public.interworkspace_changes (workspace_id, order_id, side, number, kind, payload, digest, reason, made_by, request_id)
  values (case p_side when 'seller' then p_order.workspace_id else p_order.buyer_workspace_id end, p_order.id, p_side,
    (select coalesce(max(c.number), 0) + 1 from public.interworkspace_changes c where c.order_id = p_order.id and c.side = p_side),
    p_kind, v_payload, encode(sha256(convert_to(v_payload::text, 'UTF8')), 'hex'), btrim(coalesce(p_reason, '')), p_by, p_request_id)
  returning * into v_change;
  return v_change;
end;
$function$
