-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_period_vat_close()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.status = 'filed' and old.status is distinct from 'filed'
     and public.feature_effective(new.workspace_id, 'accountingPeriods')
     and not exists (select 1 from public.book_periods p
                      where p.workspace_id = new.workspace_id and p.reopened_at is null
                        and daterange(p.period_from, p.period_to, '[]') && daterange(new.period_start, new.period_end, '[]')) then
    insert into public.book_periods (workspace_id, period_from, period_to, reason)
    values (new.workspace_id, new.period_start, new.period_end, 'vat_filed');
  end if;
  return new;
end;
$function$
