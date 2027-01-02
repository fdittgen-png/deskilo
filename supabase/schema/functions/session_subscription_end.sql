-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscription_end(p_s session_subscriptions, p_end date, p_request_id uuid, p_by uuid)
 RETURNS session_subscriptions
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.session_subscriptions;
begin
  update public.session_subscriptions s
     set state = 'cancelled', state_from = least(s.state_from, p_end + 1), end_date = greatest(p_end, s.start_date), revision = s.revision + 1
   where s.id = p_s.id
  returning * into v_s;
  insert into public.session_subscription_changes (workspace_id, subscription_id, request_id, action, effective_from, changed_by_member_id)
  values (v_s.workspace_id, v_s.id, p_request_id, 'cancel', p_end + 1, p_by);
  perform public.session_subscription_settle_end(v_s);
  return v_s;
end;
$function$
