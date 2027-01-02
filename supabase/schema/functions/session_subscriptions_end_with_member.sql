-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscriptions_end_with_member()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.session_subscriptions;
begin
  for v_s in select * from public.session_subscriptions s where s.workspace_id = new.workspace_id and s.member_id = new.id
              order by s.id for update loop
    continue when v_s.state = 'cancelled' and v_s.end_date <= public.session_subscription_month_end(v_s);
    perform public.session_subscription_end(v_s, public.session_subscription_month_end(v_s), gen_random_uuid(), null);
  end loop;
  return null;
end;
$function$
