-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_linked_servers_set_v1(p_origins text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_origin text;
  v_value jsonb;
begin
  perform public.instance_operator_require(true);
  foreach v_origin in array coalesce(p_origins, '{}') loop
    if not public.server_origin_valid(v_origin) then
      perform public.refuse('DKS02', jsonb_build_object('reason', 'server_address', 'value', left(v_origin, 100)),
                            'instance.linked_servers: an address is https:// and a name, nothing else');
    elsif v_origin = public.instance_own_origin() then
      perform public.refuse('DKS02', jsonb_build_object('reason', 'own_server'), 'instance.linked_servers: that is this server');
    end if;
  end loop;
  select to_jsonb(coalesce(string_agg(distinct x, ' '), '')) into v_value from unnest(p_origins) x;
  if public.setting_value_problem('text', v_value, null,
       (select d.max_value from public.setting_definitions d where d.key = 'instance.linked_servers'), null, null) is not null then
    perform public.refuse('DKS02', jsonb_build_object('reason', 'too_many'), 'instance.linked_servers: too many servers');
  end if;
  if public.store_setting(null, 'instance.linked_servers', v_value, '', auth.uid()) then
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(), 'setting_set', 'instance_operator:' || auth.uid(),
            jsonb_build_object('key', 'instance.linked_servers', 'workspace_id', null, 'value', v_value));
  end if;
  return public.instance_linked_servers_v1();
end;
$function$
