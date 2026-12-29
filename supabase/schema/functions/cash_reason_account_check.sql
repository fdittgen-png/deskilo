-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cash_reason_account_check(p_workspace_id uuid, p_role text, p_type text, p_from date)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if split_part(p_role, ':', 1) <> 'cash_reason' then return; end if;
  if not exists (select 1 from public.counter_cash_reasons r where r.workspace_id = p_workspace_id and 'cash_reason:' || r.code = p_role) then
    perform public.refuse('DKL13', '{"reason": "reason_unknown"}'::jsonb, 'no such reason in this business');
  end if;
  if p_type = 'income' then
    perform public.refuse('DKL13', '{"reason": "reason_account_income"}'::jsonb,
      'money put into or taken out of the drawer is no sale: a cash reason takes no revenue account');
  end if;
  if exists (select 1 from public.book_periods bp where bp.workspace_id = p_workspace_id and bp.reopened_at is null and bp.period_to >= p_from) then
    perform public.refuse('DKL13', '{"reason": "reason_account_closed"}'::jsonb,
      'the account of a cash reason holds from a day after the closed periods: what was filed does not change');
  end if;
end;
$function$
