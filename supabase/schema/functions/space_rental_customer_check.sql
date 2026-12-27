-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.space_rental_customer_check(p_workspace_id uuid, p_customer_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.session_room_hire_customer_ok(p_workspace_id, p_customer_id) is not true then
    raise exception 'the customer is archived or not on record here' using errcode = 'DKK39',
      detail = 'space_rental_customer_unknown';
  end if;
  if not public.feature_effective(p_workspace_id, 'billingCustomers')
     and exists (select 1 from public.members m where m.id = p_customer_id and m.status in ('customer', 'exited')) then
    raise exception 'customers for invoices are not switched on' using errcode = 'DKK40';
  end if;
end $function$
