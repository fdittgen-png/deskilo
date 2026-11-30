-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_set_mcp_loopback_clients(p_enabled boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_before boolean;
begin
  perform public.instance_operator_require(true);
  if p_enabled is null then raise exception 'say on or off'; end if;
  select allow_loopback_clients into v_before from public.mcp_installation_settings for update;
  if v_before is distinct from p_enabled then
    update public.mcp_installation_settings set allow_loopback_clients = p_enabled where singleton;
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(),
            case when p_enabled then 'loopback_clients_allowed' else 'loopback_clients_disallowed' end,
            'instance:' || auth.uid(), '{}'::jsonb);
  end if;
  return jsonb_build_object('allow_loopback_clients', p_enabled,
                            'unchanged', v_before is not distinct from p_enabled);
end;
$function$
