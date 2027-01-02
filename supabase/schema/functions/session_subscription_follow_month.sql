-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscription_follow_month()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s uuid := (select p.subscription_id from public.session_subscription_periods p where p.entitlement_id = new.id);
  v_today date;
begin
  if v_s is null then return null; end if;
  if public.session_subscription_undone(v_s) then
    v_today := public.workspace_today(new.workspace_id);
    update public.session_subscriptions s
       set state = 'cancelled', state_from = v_today, end_date = greatest(s.start_date, v_today), revision = s.revision + 1
     where s.id = v_s and s.state <> 'cancelled';
    if new.state = 'revoked' and exists (select 1 from public.session_withdrawal_notices n where n.entitlement_id = new.id) then
      perform public.session_subscription_later_months_back(
        v_s, (select p.period from public.session_subscription_periods p where p.entitlement_id = new.id));
    end if;
  elsif new.state <> 'revoked' then
    update public.session_subscriptions s set state = 'active', state_from = null, end_date = null, revision = s.revision + 1
     where s.id = v_s and s.state = 'cancelled'
       and not exists (select 1 from public.session_subscription_changes c where c.subscription_id = s.id);
  end if;
  return null;
end;
$function$
