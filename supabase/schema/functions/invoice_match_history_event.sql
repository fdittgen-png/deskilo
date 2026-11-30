-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_match_history_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice uuid;
begin
  select coalesce(
           (select m.invoice_id from public.invoice_matches m where m.event_id = new.id limit 1),
           (select p.invoice_id from public.invoice_match_payments p where p.event_id = new.id limit 1))
    into v_invoice;
  if v_invoice is not null then
    perform public.invoice_match_history_write(new.workspace_id, 'event', new.id, v_invoice,
      'status', jsonb_build_object('status', new.status));
  end if;
  return null;
end;
$function$
