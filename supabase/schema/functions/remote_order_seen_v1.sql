-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_seen_v1(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r public.remote_orders;
  v_me uuid;
begin
  select * into r from public.remote_orders o where o.id = p_id for update;
  if r.id is null or not public.is_member_of(r.workspace_id) then
    raise exception 'unknown order with a business on another server' using errcode = 'DKU04';
  end if;
  v_me := case r.side when 'buyer' then public.purchase_order_actor(r.workspace_id) else (public.customer_order_actor(r.workspace_id)).id end;
  update public.remote_orders set seen_at = public.business_now(r.workspace_id), seen_by = v_me where id = r.id and state = 'check' and seen_at is null;
  select * into r from public.remote_orders o where o.id = p_id;
  return public.remote_order_json(r);
end;
$function$
