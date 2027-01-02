-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.look_caller()
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_source text := (select i.caller_address_header from public.installation_identity i);
  v_headers jsonb := coalesce(nullif(current_setting('request.headers', true), '')::jsonb, '{}'::jsonb);
  v_address text := case v_source
    when 'cf-connecting-ip' then nullif(btrim(v_headers ->> 'cf-connecting-ip'), '')
    when 'x-forwarded-for' then nullif(btrim(regexp_replace(coalesce(v_headers ->> 'x-forwarded-for', ''), '^.*,', '')), '') end;
begin
  -- an IPv6 caller is its /64, the block one subscriber holds
  return coalesce(case when family(v_address::inet) = 6 then network(set_masklen(v_address::inet, 64))::text else host(v_address::inet) end, 'unknown');
exception when invalid_text_representation then
  return 'unknown';
end
$function$
