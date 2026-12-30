-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.finish_purchase_order_send(p_attempt_id uuid, p_outcome text, p_provider_id text, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_send public.purchase_order_sends;
begin
  if p_outcome not in ('accepted', 'refused', 'unconfirmed') then
    raise exception 'unknown outcome %', p_outcome using errcode = '22023';
  end if;
  perform public.interworkspace_hold(s.workspace_id, null, s.order_id) from public.purchase_order_sends s where s.id = p_attempt_id;
  select * into v_send from public.purchase_order_sends where id = p_attempt_id for update;
  if v_send.id is null then raise exception 'unknown send attempt' using errcode = '22023'; end if;
  -- An outcome is recorded once; a repeat of the same answer is a replay.
  if v_send.state <> 'pending' then
    if v_send.state = p_outcome then return public.purchase_order_send_json(v_send.id); end if;
    raise exception 'this attempt already has its outcome' using errcode = '55000';
  end if;
  update public.purchase_order_sends
     set state = p_outcome, provider_id = left(coalesce(p_provider_id, ''), 200),
         reason = left(coalesce(p_reason, ''), 300), finished_at = now() -- real time: the end of an attempt to send
   where id = v_send.id;
  if p_outcome = 'accepted' then
    update public.purchase_orders
       set state = 'sent', sent_at = public.business_now(v_send.workspace_id), sent_via = 'email', revision = revision + 1
     where id = v_send.order_id and state = 'draft';
  end if;
  return public.purchase_order_send_json(v_send.id);
end;
$function$
