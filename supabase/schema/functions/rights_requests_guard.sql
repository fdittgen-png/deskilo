-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rights_requests_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.workspace_id is distinct from old.workspace_id
     or new.kind is distinct from old.kind
     or new.details is distinct from old.details
     or new.received_at is distinct from old.received_at
     or new.timezone is distinct from old.timezone
     or new.due_on is distinct from old.due_on then
    raise exception 'a rights request keeps its receipt and its first deadline';
  end if;
  if old.extended_due_on is not null
     and (new.extended_due_on is distinct from old.extended_due_on
          or new.extension_reason is distinct from old.extension_reason
          or new.extension_noticed_at is distinct from old.extension_noticed_at) then
    raise exception 'a rights request is extended once';
  end if;
  if old.status in ('completed', 'refused') then
    raise exception 'a closed rights request stays closed';
  end if;
  return new;
end $function$
