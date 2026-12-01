-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.expense_event_schedule_vat()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_vat jsonb;
begin
  if new.type = 'expense' and new.payload ? 'schedule_id'
     and not new.payload ? 'vat' then
    select s.vat into v_vat from public.expense_schedules s
     where s.id = nullif(new.payload ->> 'schedule_id', '')::uuid
       and s.workspace_id = new.workspace_id;
    if v_vat is not null and public.feature_effective(new.workspace_id, 'inputVat') then
      new.payload := new.payload || jsonb_build_object('vat', v_vat);
    end if;
  end if;
  return new;
end;
$function$
