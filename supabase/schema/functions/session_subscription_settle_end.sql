-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscription_settle_end(p_s session_subscriptions)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_s.end_date is null then return; end if;
  perform public.session_subscription_later_months_back(
    p_s.id, to_char(greatest(p_s.end_date, public.workspace_today(p_s.workspace_id) - 1), 'YYYY-MM'));
exception when others then
  if public.billing_run_collided(sqlstate) then raise; end if;
  raise warning 'the months after the end of subscription % are not credited yet (%)', p_s.id, sqlstate;
end;
$function$
