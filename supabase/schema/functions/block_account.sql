-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.block_account(p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if p_user is null or p_user = auth.uid()
     or not exists (select 1 from auth.users u where u.id = p_user) then
    raise exception 'invalid account';
  end if;
  insert into public.account_blocks (blocker, blocked) values (auth.uid(), p_user)
  on conflict do nothing;
end;
$function$
