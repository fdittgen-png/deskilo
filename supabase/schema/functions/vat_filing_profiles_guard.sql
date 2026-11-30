-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_filing_profiles_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then
    if pg_trigger_depth() > 1 and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      return old;
    end if;
    raise exception 'a filing profile is retired, never deleted' using errcode = 'DKV03', detail = 'profile_fixed';
  end if;
  if (new.workspace_id, new.country_code, new.valid_from, new.tax_office, new.tax_office_code, new.tax_number, new.period, new.facts)
     is distinct from
     (old.workspace_id, old.country_code, old.valid_from, old.tax_office, old.tax_office_code, old.tax_number, old.period, old.facts) then
    raise exception 'a filing profile never changes: a change is a new row with its own date' using errcode = 'DKV03', detail = 'profile_fixed';
  end if;
  return new;
end;
$function$
