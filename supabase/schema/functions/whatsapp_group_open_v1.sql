-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_open_v1(p_workspace_id uuid, p_group_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_group public.workspace_whatsapp_groups;
begin
  select * into v_group from public.whatsapp_group_mine(p_workspace_id) g where g.id = p_group_id;
  if v_group.id is null then
    raise exception 'there is no such group for you' using errcode = 'DKX02', detail = 'whatsapp_group_unknown';
  end if;
  return jsonb_build_object('id', v_group.id, 'name', v_group.name, 'purpose', v_group.purpose, 'link', v_group.link, 'link_version', v_group.link_version);
end;
$function$
