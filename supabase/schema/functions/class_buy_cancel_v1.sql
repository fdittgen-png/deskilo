-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_buy_cancel_v1(p_workspace uuid, p_purchase uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  actor uuid := public.class_account_v1();
  v_who uuid := (public.class_buyer_of(p_workspace, actor)).id;
  v_pp public.session_place_purchases;
begin
  select pp.* into v_pp from public.session_place_purchases pp join public.session_bookings b on b.id = pp.booking_id
   where pp.workspace_id = p_workspace and pp.id = p_purchase and b.member_id = v_who;
  if v_pp.id is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'no purchase of yours to release');
  end if;
  perform public.session_place_purchase_lapse(v_pp.id, true);
  select * into v_pp from public.session_place_purchases pp where pp.id = p_purchase;
  return public.session_place_purchase_answer(v_pp);
end;
$function$
