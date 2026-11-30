-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reset_workspace_public_page(p_workspace uuid, p_fields text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_inherited constant text[] := array['host_type','address']; k text;
begin
 perform public.mcp_require_native();
 if auth.uid() is null or not public.is_owner_of(p_workspace) then raise exception 'owner required'; end if;
 if p_fields is not null then
  if cardinality(p_fields)=0 then raise exception 'not an inherited public field'; end if;
  foreach k in array p_fields loop
   if k is null or not k = any(v_inherited) then raise exception 'not an inherited public field'; end if;
  end loop;
 end if;
 update public.workspace_public_pages set document=document - coalesce(p_fields,v_inherited)
  where workspace_id=p_workspace;
 return public.my_workspace_public_page(p_workspace);
end;
$function$
