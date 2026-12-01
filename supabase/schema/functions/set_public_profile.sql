-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_public_profile(p_publish boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if p_publish is null then raise exception 'invalid choice'; end if;
  if p_publish then
    insert into public.account_public_profiles (user_id) values (auth.uid())
    on conflict do nothing;
  else
    delete from public.account_public_profiles where user_id = auth.uid();
  end if;
end;
$function$
