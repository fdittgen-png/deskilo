-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_vies_verified(p_member_id uuid, p_vat_id text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select c ->> 'status' = 'valid' and (c ->> 'checked_at')::timestamptz > public.business_now(m.workspace_id)
                     - make_interval(days => (public.setting_value(m.workspace_id, 'vat.vies_evidence_days') #>> '{}')::int)
                     from public.members m cross join public.customer_vat_check(p_member_id, p_vat_id) c where m.id = p_member_id), false);
$function$
