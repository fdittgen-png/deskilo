-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_till_receipt_offer_set_v1(p_workspace_id uuid, p_till_id uuid, p_offer text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_till public.counter_tills;
begin
  perform public.command_actor(p_workspace_id, 'manageSites', 'counterTillSessions',
    'only who manages the sites sets up a till', 'till sessions are off in this business');
  select * into v_till from public.counter_tills where id = p_till_id and workspace_id = p_workspace_id for update;
  if v_till.id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'no such till in this business');
  end if;
  if p_offer is not null and p_offer not in ('print', 'share', 'none') then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'receipt_offer', 'value', p_offer), 'a till offers the receipt printed, shared or not at all');
  end if;
  update public.counter_tills set receipt_offer = p_offer where id = p_till_id returning * into v_till;
  return jsonb_build_object('till_id', v_till.id, 'receipt_offer', v_till.receipt_offer);
end;
$function$
