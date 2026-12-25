-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioners_first_account()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- the link is made just now, so for what stands already it counts only when somebody else made it
  if not public.session_practitioner_account_counts(new.id, '-infinity') then return null; end if;
  update public.session_fee_lines l set member_id = new.member_id, owner_known = true
    from public.session_fee_statements t
   where l.workspace_id = new.workspace_id and l.practitioner_id = new.id and not l.owner_known
     and t.id = l.statement_id and t.state = 'confirmed';
  return null;
end;
$function$
