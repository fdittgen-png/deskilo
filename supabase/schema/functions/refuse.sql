-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refuse(p_code text, p_detail jsonb DEFAULT NULL::jsonb, p_message text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  if p_code is null or p_code !~ '^DK[A-Z][A-Z0-9]{2}$' then
    raise exception 'refuse: % is not a DK code', p_code using errcode = 'XX000';
  end if;
  if p_detail is null then
    raise exception '%', coalesce(p_message, p_code) using errcode = p_code;
  end if;
  raise exception '%', coalesce(p_message, p_code) using errcode = p_code, detail = p_detail::text;
end;
$function$
