-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_month_held_back(p_workspace_id uuid, p_entitlement uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.session_subscription_periods;
  v_s public.session_subscriptions;
begin
  if not public.session_month_renewed(p_entitlement) then return false; end if;
  select * into v_me from public.session_subscription_periods p where p.entitlement_id = p_entitlement;
  select * into v_s from public.session_subscriptions s where s.id = v_me.subscription_id;
  if to_date(v_me.period || '-01', 'YYYY-MM-DD') > v_s.end_date or public.session_subscription_waits(v_s.id)
     or public.session_subscription_undone(v_s.id)
     -- ended by nobody's change, so with its sale: money that comes afterwards opens nothing
     or (v_s.state = 'cancelled' and not exists (select 1 from public.session_subscription_changes c where c.subscription_id = v_s.id)) then
    return true;
  end if;
  return exists (
    select 1 from public.session_subscription_periods p
      join public.session_entitlements e on e.id = p.entitlement_id
      join public.invoices i on i.id = p.invoice_id
     where p.subscription_id = v_s.id and p.period <= v_me.period and e.state <> 'revoked'
       and i.due_on < public.workspace_today(p_workspace_id)
       and (e.credit_by_member_id is null or public.session_month_renewed(e.id))
       and not exists (select 1 from public.invoice_paid_answer(i.id) a where a.whole or a.given_up));
end;
$function$
