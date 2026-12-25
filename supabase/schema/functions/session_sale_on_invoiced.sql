-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_on_invoiced()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_table_name = 'session_bookings' then
    perform public.session_sale_places(new.workspace_id,
      case when (select s.origin from public.sessions s where s.id = new.session_id) = 'appointment' then 'appointment' else 'place' end,
      new.paid_ref, array[new.id], 'sale');
  elsif tg_table_name = 'session_enrolments' then
    perform public.session_sale_places(new.workspace_id, 'course', new.paid_ref, public.session_enrolment_places(new.id), 'sale');
  else
    perform public.session_sale_places(new.workspace_id, 'appointment', i.id, array[new.booking_id], 'sale')
       from unnest(array[new.invoice_id, new.remainder_invoice_id]) i(id) where i.id is not null;
  end if;
  return null;
exception when raise_exception or integrity_constraint_violation or data_exception then
  raise warning 'the worth of a place was not written: %', sqlerrm;
  return null;
end
$function$
