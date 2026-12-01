-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_uuid_arg(p_args jsonb, p_key text, p_required boolean DEFAULT true)
 RETURNS uuid
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  if p_args ? p_key and jsonb_typeof(p_args->p_key) = 'string' then
    return (p_args->>p_key)::uuid;
  end if;
  if p_required then raise exception using errcode = '22023', message = p_key; end if;
  return null;
end;
$function$
