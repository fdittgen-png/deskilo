-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_vat_regime_confirmation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'INSERT' then
    new.vat_regime_confirmed_at := null;
  elsif new.vat_regime_confirmed_at is distinct from old.vat_regime_confirmed_at
        and new.vat_regime_confirmed_at is not null then
    -- the editor's confirmation: the server's time, never the device's
    new.vat_regime_confirmed_at := now();
  elsif new.vat_regime is distinct from old.vat_regime then
    new.vat_regime_confirmed_at := null;
  end if;
  return new;
end;
$function$
