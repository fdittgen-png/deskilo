-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_goods_move(p_workspace_id uuid, p_me uuid, p_request_id uuid, p_receipt_id uuid, p_plan jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- under a request id of their own, derived from the sale's: a movement is keyed by its request and line
  if jsonb_array_length((p_plan -> 'back')) > 0 then
    perform set_config('deskilo.counter_links', 'on', true);
    perform public.stock_apply_lines(p_workspace_id, p_me, md5(p_request_id::text || ':deposit_return')::uuid, (p_plan -> 'back'), 'return_in', public.business_now(p_workspace_id),
                                     jsonb_build_object('counter_receipt_id', p_receipt_id), 'generic');
    perform set_config('deskilo.counter_links', 'off', true);
  end if;
  if jsonb_array_length((p_plan -> 'goods')) > 0 then
    perform set_config('deskilo.counter_links', 'on', true);
    perform public.stock_apply_lines(p_workspace_id, p_me, p_request_id, (p_plan -> 'goods'), 'sale', public.business_now(p_workspace_id),
                                     jsonb_build_object('counter_receipt_id', p_receipt_id), 'generic');
    perform set_config('deskilo.counter_links', 'off', true);
  end if;
end;
$function$
