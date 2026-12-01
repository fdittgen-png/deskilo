-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retire_invite_code()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if coalesce(old.invite_code, '') <> ''
     and old.invite_code is distinct from new.invite_code then
    insert into public.retired_invite_codes (code, workspace_id)
    values (old.invite_code, old.id)
    on conflict (code) do update
      set workspace_id = excluded.workspace_id, retired_at = now();
  end if;
  -- A code that is live again is no longer withdrawn.
  delete from public.retired_invite_codes where code = new.invite_code;
  return new;
end;
$function$
