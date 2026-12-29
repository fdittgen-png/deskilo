-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_keys_go(p_links uuid[])
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.remote_link_invitations set ticket_secret_id = null where link_id = any (p_links) and ticket_secret_id is not null;
  delete from public.remote_link_handshakes where link_id = any (p_links);
  update public.remote_business_links set out_secret_id = null, in_secret_id = null
   where link_id = any (p_links) and coalesce(out_secret_id, in_secret_id) is not null;
$function$
