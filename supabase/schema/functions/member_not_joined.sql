-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_not_joined()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid := (to_jsonb(new) ->> tg_argv[0])::uuid;
  v_into uuid;
  v_when text;
  v_fine boolean;
begin
  if v_member is null then return new; end if;
  if tg_op = 'UPDATE' then
    if v_member is not distinct from (to_jsonb(old) ->> tg_argv[0])::uuid then return new; end if;
  end if;
  -- joining and separating hand rows over themselves
  if coalesce(current_setting('deskilo.records_joining', true), '') = 'on' then return new; end if;
  select m.joined_into into v_into from public.members m where m.id = v_member for key share;
  if v_into is null then return new; end if;
  select d.new_row_when into v_when from public.member_column_decisions d where d.table_name = tg_table_name and d.column_name = tg_argv[0];
  execute format('select (%s) from (select ($1).*) t', coalesce(v_when, 'true')) into v_fine using new;
  if v_fine is not true then
    raise exception 'this record was joined with another' using errcode = 'DKU22', detail = '{"reasons": ["joined"]}';
  end if;
  return new;
end;
$function$
