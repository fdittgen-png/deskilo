-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_let_in(p_members uuid[], p_who uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.business_move_owner_codes c where c.member_id = any (p_members) and c.used_by = p_who and c.used_at is not null and c.ended_at is null)
     and not exists (select 1 from public.members m where m.id = any (p_members) and m.user_id is distinct from p_who)
$function$
