-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.outside_with_chosen_date_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_table_name = 'counter_tse_connections' and to_jsonb(new) ->> 'environment' is distinct from 'live' then return new; end if;
  -- A return whose handover was let through before is still written down as filed.
  if tg_table_name = 'vat_declarations' then
    if exists (select 1 from public.hmrc_submissions s where s.declaration_id = new.id) then return new; end if;
  end if;
  perform public.refuse_outside_with_chosen_date(new.workspace_id, tg_argv[0]);
  return new;
end
$function$
