-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_shown_to(p_owner uuid, p_viewer uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.community_field_shown(p_owner, 'contact_channels', p_viewer)
      or (exists (select 1 from public.account_whatsapp_shares s where s.owner_id = p_owner and s.shared_with = p_viewer
                                                                      and s.ended_at is null)
          and not public.account_blocked_between(p_owner, p_viewer));
$function$
