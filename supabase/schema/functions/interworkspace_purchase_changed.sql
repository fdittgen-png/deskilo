-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_purchase_changed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_order public.interworkspace_orders;
  v_theirs public.interworkspace_changes;
  v_me uuid := public.interworkspace_me(new.workspace_id);
  v_said public.interworkspace_changes;
  s record;
  b record;
begin
  select * into v_order from public.interworkspace_orders o where o.purchase_order_id = new.id and o.state = 'linked' for update;
  if v_order.id is null or not public.interworkspace_tells(v_order) then return null; end if;
  select * into s from public.interworkspace_firm(v_order, 'seller');
  select * into b from public.interworkspace_firm(v_order, 'buyer');
  select * into v_theirs from public.interworkspace_changes c where c.order_id = v_order.id and c.side = 'seller' and c.state = 'pending';
  update public.interworkspace_changes c set state = 'superseded', answered_at = public.business_now(new.workspace_id)
   where c.order_id = v_order.id and c.side = 'buyer' and c.state = 'pending';
  if new.state = 'cancelled' then
    update public.interworkspace_changes c set state = case c.kind when 'cancel' then 'applied' else 'refused' end,
      refusal = case c.kind when 'cancel' then '' else 'cancelled' end, answered_by = v_me, answered_at = public.business_now(new.workspace_id) where c.id = v_theirs.id;
    if s.state <> 'cancelled' then
      v_said := public.interworkspace_say(v_order, 'buyer', 'cancel', null, new.cancel_reason, v_me, null);
    end if;
  else
    if v_theirs.kind = 'revise' and public.interworkspace_agree(v_order, v_theirs.payload, b.terms) then
      update public.interworkspace_changes c set state = 'applied', answered_by = v_me, answered_at = public.business_now(new.workspace_id), agreed_by = v_me, agreed_at = public.business_now(new.workspace_id),
        terms_before = b.terms, terms_after = b.terms where c.id = v_theirs.id;
    end if;
    if s.state <> 'cancelled' and not public.interworkspace_agree(v_order, s.terms, b.terms) then
      v_said := public.interworkspace_say(v_order, 'buyer', 'revise', b.terms, new.close_reason, v_me, null);
    end if;
  end if;
  perform public.interworkspace_settle(v_order.id);
  perform public.interworkspace_take_over(v_order.id, v_said.id);
  return null;
end;
$function$
