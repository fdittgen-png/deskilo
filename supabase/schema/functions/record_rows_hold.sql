-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_rows_hold(p_stays uuid, p_goes uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d public.member_column_decisions;
begin
  for d in select * from public.member_column_decisions x where x.moves_when is not null order by x.table_name collate "C" loop
    execute format('select 1 from public.%I t where t.%I = $1 and $2 is not null and (%s) order by t.id for update nowait', d.table_name, d.column_name, d.moves_when)
      using p_goes, p_stays;
  end loop;
exception when lock_not_available then
  perform public.refuse('DKU23', null, 'one of the records is being changed by somebody else');
end;
$function$
