-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_export_profiles_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then
    if pg_trigger_depth() > 1 and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      return old;
    end if;
    raise exception 'an export profile is retired, never deleted' using errcode = 'DKX05', detail = 'profile_fixed';
  end if;
  if new.workspace_id <> old.workspace_id or new.issuer_site_id is distinct from old.issuer_site_id
     or new.target <> old.target or new.format_id <> old.format_id then
    raise exception 'the issuer, target and format of an export profile never change' using errcode = 'DKX05', detail = 'profile_fixed';
  end if;
  return new;
end;
$function$
