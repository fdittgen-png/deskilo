-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.buy_package_once(p_workspace_id uuid, p_package_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
begin
  -- who may, before the request is looked up
  if not exists (select 1 from public.members m
                  where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active') then
    raise exception 'not an active member' using errcode = 'DKN01';
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'buy_package',
    md5(jsonb_build_array(auth.uid(), p_package_id)::text));
  if v_done is not null then return v_done; end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('id', public.buy_package(p_workspace_id, p_package_id)));
end;
$function$
