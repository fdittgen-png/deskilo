-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_secrets_purge()
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.remote_link_invitations set ticket_secret_id = null where ticket_secret_id is not null and expires_at < now();
  delete from public.remote_link_handshakes h using public.remote_business_links l
   where l.link_id = h.link_id and l.ended_at < now() - make_interval(days => 30);
  update public.remote_business_links set out_secret_id = null, in_secret_id = null
   where ended_at < now() - make_interval(days => 30) and coalesce(out_secret_id, in_secret_id) is not null;
$function$
