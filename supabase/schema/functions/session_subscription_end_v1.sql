-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscription_end_v1(p_workspace_id uuid, p_request_id uuid, p_subscription_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_account uuid := public.class_account_v1();
  v_s public.session_subscriptions;
  v_c public.session_subscription_changes;
  v_end date;
  v_replayed boolean := false;
begin
  select s.* into v_s from public.session_subscriptions s join public.members m on m.workspace_id = s.workspace_id and m.id = s.member_id
   where s.workspace_id = p_workspace_id and s.id = p_subscription_id
     and (m.user_id = v_account or m.id = public.class_guest_of(p_workspace_id, v_account))
     for update of s;
  if v_s.id is null then
    perform public.refuse('DKN01', null, 'a subscription is ended here by the person it belongs to');
  end if;
  if p_request_id is null then
    perform public.refuse('DKO07', '{"reason": "change_shape"}'::jsonb, 'an end names its request');
  end if;
  select * into v_c from public.session_subscription_changes c where c.workspace_id = p_workspace_id and c.request_id = p_request_id;
  if v_c.id is not null and (v_c.subscription_id <> v_s.id or v_c.action <> 'cancel') then
    perform public.refuse('DKO10', null, 'this request id already holds another change');
  end if;
  v_end := public.session_subscription_month_end(v_s);
  if v_c.id is not null or (v_s.state = 'cancelled' and v_s.end_date <= v_end) then
    v_replayed := true;
  else
    v_s := public.session_subscription_end(v_s, v_end, p_request_id, v_s.member_id);
  end if;
  return jsonb_build_object('state', v_s.state, 'from', v_s.end_date + 1, 'end_date', v_s.end_date, 'revision', v_s.revision,
                            'replayed', v_replayed);
end;
$function$
