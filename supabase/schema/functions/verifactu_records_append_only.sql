-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.verifactu_records_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then
    raise exception 'verifactu records are kept';
  end if;
  if (to_jsonb(new) - public.system_column_names() - 'submission_status' - 'submission_detail')
     is distinct from
     (to_jsonb(old) - public.system_column_names() - 'submission_status' - 'submission_detail') then
    raise exception 'verifactu records are immutable';
  end if;
  return new;
end;
$function$
