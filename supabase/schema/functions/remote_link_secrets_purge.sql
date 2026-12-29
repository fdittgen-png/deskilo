-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_secrets_purge()
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.business_moved_keys_go();
  update public.remote_link_invitations set ticket_secret_id = null where not public.business_at_rest(workspace_id) and ticket_secret_id is not null and expires_at < now();
  delete from public.remote_link_handshakes h using public.remote_business_links l
   where not public.business_at_rest(h.workspace_id) and l.link_id = h.link_id and l.ended_at < now() - make_interval(days => 30);
  update public.remote_business_links set out_secret_id = null, in_secret_id = null
   where not public.business_at_rest(workspace_id) and ended_at < now() - make_interval(days => 30) and coalesce(out_secret_id, in_secret_id) is not null;
$function$
