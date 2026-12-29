-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_orders_link_ended()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r public.remote_orders;
begin
  for r in select * from public.remote_orders o where o.link_id = new.link_id and o.state in ('sending', 'received', 'withdrawing', 'open') order by o.id for update loop
    perform public.remote_order_check(r.id, 'link_ended');
    if exists (select 1 from public.business_outbox b where b.event_id = r.place_event_id and b.attempts = 0) then
      perform public.remote_order_reopen(r.id);
    end if;
  end loop;
  return null;
end;
$function$
