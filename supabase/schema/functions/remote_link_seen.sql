-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_seen(h remote_link_handshakes)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select encode(extensions.digest(convert_to(jsonb_build_array(h.generation, h.peer_origin, h.peer_card)::text, 'UTF8'), 'sha256'), 'hex')
$function$
