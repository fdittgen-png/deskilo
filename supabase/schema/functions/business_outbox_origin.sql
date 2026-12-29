-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_outbox_origin(o business_outbox)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select h.peer_origin from public.remote_link_handshakes h where h.link_id = o.link_id and o.kind = 'link.claim'),
                  (select l.peer_origin from public.remote_business_links l where l.link_id = o.link_id))
$function$
