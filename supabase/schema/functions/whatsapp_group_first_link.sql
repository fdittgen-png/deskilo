-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_first_link()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.whatsapp_link_ok(new.whatsapp_group) then
    raise exception 'this is not an invitation into a WhatsApp group' using errcode = 'DKX02', detail = 'whatsapp_link_malformed';
  end if;
  insert into public.workspace_whatsapp_groups (workspace_id, name, link, older_apps)
  values (new.id, coalesce(nullif(left(btrim(new.name), 80), ''), 'WhatsApp'), new.whatsapp_group, true);
  return null;
end;
$function$
