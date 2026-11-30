-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_mcp_invalidate()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then
    if old.user_id is not null then
      perform public.mcp_invalidate_consent(old.user_id, null, old.workspace_id, 'membership_ended', 'system');
    end if;
    return old;
  end if;
  if old.user_id is null then
    return new;
  end if;
  if new.user_id is distinct from old.user_id then
    perform public.mcp_invalidate_consent(old.user_id, null, old.workspace_id, 'membership_reassigned', 'system');
  elsif new.status = 'exited' and old.status <> 'exited' then
    perform public.mcp_invalidate_consent(old.user_id, null, old.workspace_id, 'membership_ended', 'system');
  end if;
  return new;
end;
$function$
