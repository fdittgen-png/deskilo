-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_contract_for_update(p_workspace_id uuid, p_schedule_id uuid)
 RETURNS expense_schedules
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s public.expense_schedules;
begin
  -- the lock match_purchase_commitments_v1 takes: no bill is matched to a period while it goes
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into s from public.expense_schedules
   where id = p_schedule_id and workspace_id = p_workspace_id and origin = 'workspace_contract' for update;
  if s.id is null then
    raise exception 'unknown contract of the business' using errcode = 'DKX13', detail = 'schedule';
  end if;
  if not public.is_business_contract(s.id) then
    raise exception 'this cost belongs to a lease or a rented room, and changes there' using errcode = 'DKX13', detail = 'lease';
  end if;
  return s;
end;
$function$
