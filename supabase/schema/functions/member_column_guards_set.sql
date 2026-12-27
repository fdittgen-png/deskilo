-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_column_guards_set()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d public.member_column_decisions;
begin
  for d in select * from public.member_column_decisions x where x.column_name not like '%>%' order by x.table_name, x.column_name loop
    execute format('drop trigger if exists %I on public.%I', 'member_not_joined_' || d.column_name, d.table_name);
    if d.new_row_when is not null then
      execute format('create trigger %I before insert or update of %I on public.%I for each row execute function public.member_not_joined(%L)',
                     'member_not_joined_' || d.column_name, d.column_name, d.table_name, d.column_name);
    end if;
  end loop;
end;
$function$
