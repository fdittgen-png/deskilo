-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_linked()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'UPDATE' and new.member_id is not distinct from old.member_id then return null; end if;
  delete from public.session_practitioner_accounts a where a.practitioner_id = new.id;
  if new.member_id is not null then
    insert into public.session_practitioner_accounts (practitioner_id, workspace_id, member_id, linked_by, linked_at)
    values (new.id, new.workspace_id, new.member_id, auth.uid(), now());
  end if;
  return null;
end;
$function$
