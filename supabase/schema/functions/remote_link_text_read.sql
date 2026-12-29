-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_text_read(p_workspace_id uuid, p_link_text text)
 RETURNS TABLE(origin text, link_id uuid, ticket text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v text[] := regexp_match(btrim(p_link_text), '^deskilo://connect\?server=([a-z0-9.-]+)&link=([0-9a-f-]{36})#([0-9a-f]{64})$');
begin
  if v is null or not pg_input_is_valid(v[2], 'uuid') or not public.server_origin_valid('https://' || v[1]) then
    perform public.refuse('DKR07', '{"reason": "unreadable"}', 'this is no invitation to a business on another server');
  end if;
  if 'https://' || v[1] = public.instance_own_origin() then
    perform public.refuse('DKR10', jsonb_build_object('reason', case when exists (select 1 from public.remote_link_invitations i
      where i.link_id = v[2]::uuid and i.workspace_id = p_workspace_id) then 'same_business' else 'same_server' end), 'the invitation is from this server');
  elsif 'https://' || v[1] <> all (public.instance_linked_servers()) then
    perform public.refuse('DKR06', jsonb_build_object('server', v[1]), 'this server may not connect with that one');
  elsif public.instance_own_origin() is null then
    perform public.refuse('DKR13', null, 'this server does not know its own address');
  end if;
  return query select 'https://' || v[1], v[2]::uuid, v[3];
end;
$function$
