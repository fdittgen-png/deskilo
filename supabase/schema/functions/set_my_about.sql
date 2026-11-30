-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_my_about(p_profession text, p_bio text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if length(btrim(coalesce(p_profession, ''))) > 120
     or length(btrim(coalesce(p_bio, ''))) > 1000 then
    raise exception 'about text too long';
  end if;
  insert into public.account_about (user_id, profession, bio)
  values (auth.uid(), btrim(coalesce(p_profession, '')), btrim(coalesce(p_bio, '')))
  on conflict (user_id) do update
    set profession = excluded.profession, bio = excluded.bio;
end;
$function$
