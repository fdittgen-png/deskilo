-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_month_held_back(p_workspace_id uuid, p_entitlement uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.session_month_renewed(p_entitlement) then return false; end if;
  return exists (
    select 1 from public.session_subscription_periods me
      join public.session_subscription_periods p on p.subscription_id = me.subscription_id and p.period <= me.period
      join public.session_entitlements e on e.id = p.entitlement_id
      join public.invoices i on i.id = p.invoice_id
     where me.entitlement_id = p_entitlement and e.state <> 'revoked'
       and case when e.state = 'pending' then true
                when i.due_on >= public.workspace_today(p_workspace_id) then false
                when e.credit_by_member_id is not null and not public.session_month_renewed(e.id) then false
                else not exists (select 1 from public.invoice_paid_answer(i.id) a where a.whole or a.given_up) end);
end;
$function$
