-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_workspace_public_page(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_doc jsonb;
begin
 perform public.mcp_require_native();
 if auth.uid() is null or not public.is_owner_of(p_workspace) then raise exception 'owner required'; end if;
 v_doc:=coalesce((select document from public.workspace_public_pages where workspace_id=p_workspace),'{}'::jsonb);
 return jsonb_build_object(
  'published',coalesce((select published from public.workspace_public_pages where workspace_id=p_workspace),false),
  'document',public.public_workspace_document(p_workspace),
  'following',jsonb_build_object('host_type',not v_doc ? 'host_type','address',not v_doc ? 'address'));
end;
$function$
