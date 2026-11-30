-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.register_public_directory(p_origin text, p_key text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_payload jsonb;
begin
 perform public.mcp_require_native();
 perform public.public_network_require('directory.sources.register');
 if auth.uid() is null then raise exception 'not authenticated'; end if;
 if p_key like 'sb_publishable_%' then null;
 elsif p_key ~ '^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$' then
  begin
   v_payload:=convert_from(decode(translate(split_part(p_key,'.',2),'-_','+/') || repeat('=',(4-length(split_part(p_key,'.',2))%4)%4),'base64'),'UTF8')::jsonb;
  exception when others then raise exception 'publishable key required'; end;
  if v_payload->>'role' is distinct from 'anon' or v_payload ? 'sub' then raise exception 'publishable key required'; end if;
 else raise exception 'publishable key required'; end if;
 if (select count(*) from public.public_directory_sources where registered_by=auth.uid())>=20
  and not exists(select 1 from public.public_directory_sources where origin=p_origin and registered_by=auth.uid())
  then raise exception 'directory limit reached'; end if;
 insert into public.public_directory_sources(origin,publishable_key,registered_by) values(p_origin,p_key,auth.uid())
 on conflict(origin) do update set publishable_key=excluded.publishable_key
 where public.public_directory_sources.registered_by=auth.uid();
end;
$function$
