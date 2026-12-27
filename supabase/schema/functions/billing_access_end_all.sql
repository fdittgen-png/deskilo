-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_access_end_all(p_member uuid, p_reason text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.billing_access_grants
     set revoked_at = now(), revoked_by_user_id = auth.uid(), revoke_reason = p_reason
   where financial_subject_id = p_member and revoked_at is null
$function$
