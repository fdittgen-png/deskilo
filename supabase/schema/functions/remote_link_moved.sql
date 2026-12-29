-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_moved(p_link_id uuid, p_address text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.remote_business_links set moved_to = p_address, moved_said_at = now()
   where link_id = p_link_id and active_at is not null and ended_at is null
     and public.server_origin_valid(p_address) and p_address <> peer_origin and p_address is distinct from moved_to
$function$
