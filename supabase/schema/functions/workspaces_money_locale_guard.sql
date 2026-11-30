-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_money_locale_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if (new.currency_code is distinct from old.currency_code
      or new.country_code is distinct from old.country_code)
     and (exists (select 1 from public.invoices i where i.workspace_id = new.id)
          or exists (select 1 from public.ledger_entries l where l.workspace_id = new.id)) then
    raise exception 'money_locale_locked: the currency and the country are fixed once this space has issued a document or recorded money'
      using errcode = 'DK423';
  end if;
  return new;
end;
$function$
