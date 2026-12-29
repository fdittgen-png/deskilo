-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_outbox_recall(p_link_id uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.business_outbox set state = 'pending', lease_token = null, lease_until = null, next_attempt_at = now()
   where link_id = p_link_id and state in ('pending', 'sending') and kind <> 'link.claim'
$function$
