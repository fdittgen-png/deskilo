-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_setup_arguments(p_args jsonb, p_allowed text[])
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from jsonb_object_keys(coalesce(p_args, '{}'::jsonb)) k
              where k ~* '(secret|password|passphrase|api_?key|access_?key|private_?key|token|credential|signing)') then
    raise exception 'credentials are entered in the DesKilo app by the person, never by an assistant'
      using errcode = 'DKS01';
  end if;
  if exists (select 1 from jsonb_object_keys(coalesce(p_args, '{}'::jsonb)) k where not (k = any (p_allowed))) then
    raise exception 'unknown argument' using errcode = '22023';
  end if;
end;
$function$
