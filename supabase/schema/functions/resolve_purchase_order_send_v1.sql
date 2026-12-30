-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.resolve_purchase_order_send_v1(p_workspace_id uuid, p_attempt_id uuid, p_delivered boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- A technical bound, not a business value: far beyond any live attempt.
  c_stuck constant interval := interval '10 minutes';
  v_me uuid;
  v_send public.purchase_order_sends;
begin
  v_me := public.purchase_order_actor(p_workspace_id);
  perform public.interworkspace_hold(s.workspace_id, null, s.order_id) from public.purchase_order_sends s where s.id = p_attempt_id and s.workspace_id = p_workspace_id;
  select * into v_send from public.purchase_order_sends
   where id = p_attempt_id and workspace_id = p_workspace_id for update;
  if v_send.id is null then raise exception 'unknown send attempt' using errcode = '22023'; end if;
  -- An attempt left pending past the bound (the edge function gives the
  -- provider 20 seconds; a crash leaves no finish) is decided the same way.
  if not (v_send.state = 'unconfirmed'
          or (v_send.state = 'pending' and v_send.created_datetime < now() - c_stuck)) then
    raise exception 'only an unconfirmed send is decided by hand' using errcode = '22023';
  end if;
  update public.purchase_order_sends
     set state = case when p_delivered then 'delivered' else 'not_delivered' end,
         resolved_by_member_id = v_me
   where id = v_send.id;
  if p_delivered then
    update public.purchase_orders
       set state = 'sent', sent_at = case when public.workspace_was_dated(p_workspace_id) then public.business_now(p_workspace_id)
                                               else coalesce(v_send.finished_at, now()) end, sent_via = 'email',
           revision = revision + 1
     where id = v_send.order_id and state = 'draft';
  end if;
  return public.purchase_order_send_json(v_send.id);
end;
$function$
