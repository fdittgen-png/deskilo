-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_joined_frozen()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.joined_into is distinct from old.joined_into
     and coalesce(current_setting('deskilo.records_joining', true), '') <> 'on' then
    raise exception 'records are joined and separated by their own commands' using errcode = 'DKU22';
  end if;
  if old.joined_into is not null and new.joined_into is not null
     and ((new.user_id is not null and old.user_id is null) or (new.status <> old.status and new.status <> 'exited')
          or (new.plan_id is not null and new.plan_id is distinct from old.plan_id)
          or (new.is_admin and not old.is_admin) or (new.is_owner and not old.is_owner)) then
    raise exception 'this record was joined with another' using errcode = 'DKU22', detail = '{"reasons": ["joined"]}';
  end if;
  return new;
end;
$function$
