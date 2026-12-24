-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioners_first_account()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from public.members m where m.id = new.member_id and m.user_id = auth.uid()) then return null; end if;
  update public.session_fee_lines l set member_id = new.member_id, owner_known = true
    from public.session_fee_statements t
   where l.workspace_id = new.workspace_id and l.practitioner_id = new.id and not l.owner_known
     and t.id = l.statement_id and t.state = 'confirmed';
  return null;
end;
$function$
