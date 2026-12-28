-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_groups_guard(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.whatsapp_groups_managed(p_workspace_id) then
    raise exception 'not allowed to manage the WhatsApp groups' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'whatsappIntegration') then
    raise exception 'the WhatsApp groups are off' using errcode = 'DKN01';
  end if;
end;
$function$
