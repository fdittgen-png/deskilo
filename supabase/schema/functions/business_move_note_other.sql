-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_note_other(p_code text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.moved_people p set other_at = now()
   where p.code_print = public.business_move_print(lower(regexp_replace(coalesce(p_code, ''), '[\s-]', '', 'g'))) and p.confirmed_at is null
     and exists (select 1 from public.business_move_owner_codes c where c.member_id = any (public.business_move_records(p.member_id)) and c.used_at is not null and c.ended_at is null)
$function$
