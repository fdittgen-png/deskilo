-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_return_as_new(p_member uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists (select 1 from public.members m where m.id = p_member and m.status = 'exited') then return; end if;
  perform public.member_return_asked(p_member);
  perform public.member_return_terms(p_member, false);
end;
$function$
