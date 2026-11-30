-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.inquiry_messages_refs_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.body is not null
     and cardinality(public.message_body_workspaces(new.body)) > 0 then
    raise exception 'references are not shared in an inquiry';
  end if;
  return new;
end;
$function$
