-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_proof_member_name(p_member_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select coalesce(nullif(public.profile_full_name(p), ''), p.display_name)
                     from public.members m join public.profiles p on p.id = m.user_id where m.id = p_member_id), '');
$function$
