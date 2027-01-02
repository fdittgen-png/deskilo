-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscription_change_v1(p_workspace_id uuid, p_request_id uuid, p_subscription_id uuid, p_expected_revision integer, p_action text, p_from date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_c public.session_subscription_changes;
  v_s public.session_subscriptions;
  v_me uuid;
begin
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    perform public.refuse('DKN01', null, 'a subscription is changed by whoever issues invoices');
  end if;
  select * into v_c from public.session_subscription_changes c where c.workspace_id = p_workspace_id and c.request_id = p_request_id;
  if v_c.id is not null then
    select * into v_s from public.session_subscriptions s where s.id = v_c.subscription_id;
    return jsonb_build_object('state', v_s.state, 'from', v_c.effective_from, 'revision', v_s.revision, 'replayed', true);
  end if;
  if p_request_id is null or coalesce(p_action, '') not in ('pause', 'resume', 'cancel') or p_from is null then
    perform public.refuse('DKO07', '{"reason": "change_shape"}'::jsonb, 'a change names its request, its action and its date');
  end if;
  if p_from < public.workspace_today(p_workspace_id) then
    perform public.refuse('DKO07', '{"reason": "in_the_past"}'::jsonb, 'a change takes effect today or later');
  end if;
  select * into v_s from public.session_subscriptions s where s.workspace_id = p_workspace_id and s.id = p_subscription_id for update;
  if v_s.id is null then
    perform public.refuse('DKO07', '{"reason": "subscription_unknown"}'::jsonb, 'no such subscription');
  end if;
  if v_s.revision is distinct from p_expected_revision then
    perform public.refuse('DKO11', jsonb_build_object('reason', 'revision', 'revision', v_s.revision), 'the subscription moved');
  end if;
  if v_s.state = 'cancelled' or (p_action = 'resume' and v_s.state = 'active') or (p_action = 'pause' and v_s.state = 'paused') then
    perform public.refuse('DKO07', jsonb_build_object('reason', 'not_now', 'state', v_s.state), 'the subscription is not in a state for this');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  update public.session_subscriptions
     set state = case p_action when 'pause' then 'paused' when 'cancel' then 'cancelled' else 'active' end,
         state_from = case when p_action = 'resume' then null else least(state_from, p_from) end,
         end_date = case when p_action = 'cancel' then greatest(p_from - 1, start_date) else end_date end,
         revision = revision + 1
   where id = v_s.id
  returning * into v_s;
  insert into public.session_subscription_changes (workspace_id, subscription_id, request_id, action, effective_from, changed_by_member_id)
  values (p_workspace_id, v_s.id, p_request_id, p_action, p_from, v_me);
  if p_action = 'cancel' then perform public.session_subscription_settle_end(v_s); end if;
  return jsonb_build_object('state', v_s.state, 'from', p_from, 'revision', v_s.revision, 'replayed', false);
end;
$function$
