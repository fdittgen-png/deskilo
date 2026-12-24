-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.employment_history_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' and (pg_trigger_depth() > 1
      or (tg_table_name = 'employee_bank_revisions'
          and coalesce(current_setting('deskilo.employee_bank_erase', true), '') = old.member_id::text)) then
    return old;
  end if;
  raise exception 'an employment keeps its history' using errcode = 'DKO01', detail = 'history_kept';
end;
$function$
