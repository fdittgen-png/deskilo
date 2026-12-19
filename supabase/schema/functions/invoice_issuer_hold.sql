-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_issuer_hold()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
begin
  select w.country_code into v_country from public.workspaces w where w.id = new.workspace_id for share;
  if coalesce((new.parties #>> '{seller,site_default}')::boolean, false)
     and upper(coalesce(new.parties #>> '{seller,country}', '')) <> upper(coalesce(v_country, '')) then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'seller_site_changed';
  end if;
  return new;
end;
$function$
