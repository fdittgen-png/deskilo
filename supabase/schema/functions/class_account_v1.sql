-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_account_v1()
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() or not exists (select from auth.users u where u.id=auth.uid()
      and u.deleted_at is null and not coalesce(u.is_anonymous,false)) then
    raise exception 'registered account required' using errcode='DKN01';
  end if;
  return auth.uid();
end $function$
