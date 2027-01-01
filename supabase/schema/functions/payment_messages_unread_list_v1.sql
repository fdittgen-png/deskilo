-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_messages_unread_list_v1()
 RETURNS TABLE(workspace_id uuid, provider text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_mark record;
begin
  for v_mark in
    select split_part(f ->> 'item', '_messages:', 1) as provider, split_part(f ->> 'item', '_messages:', 2)::uuid as business
      from (select r.failures from public.maintenance_runs r where r.job = 'payment-messages' order by r.finished_at desc limit 1) l
      cross join lateral jsonb_array_elements(l.failures) f
  loop
    if exists (select 1 from public.workspaces w where w.id = v_mark.business) then
      workspace_id := v_mark.business;
      provider := v_mark.provider;
      return next;
    else
      perform public.payment_messages_unread_v1(v_mark.business, v_mark.provider, false);
    end if;
  end loop;
end;
$function$
