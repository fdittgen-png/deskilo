-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_vies_verified(p_member_id uuid, p_vat_id text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.members m
     where m.id = p_member_id
       and m.vies_status = 'valid'
       and m.vies_checked_at > now()
               - make_interval(days => (public.setting_value(m.workspace_id, 'vat.vies_evidence_days') #>> '{}')::int)
       and public.vies_vat_parts(m.vies_vat_id, '') = public.vies_vat_parts(p_vat_id, ''));
$function$
