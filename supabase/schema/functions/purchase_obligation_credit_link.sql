-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_obligation_credit_link()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_purchase uuid;
begin
  select s.purchase_id into v_purchase from public.purchase_sources s
   where s.workspace_id = new.workspace_id
     and s.source_kind = 'expense_event' and s.source_id = new.event_id;
  if v_purchase is not null then
    perform public.purchase_obligation_sync(v_purchase);
  end if;
  return null;
end;
$function$
