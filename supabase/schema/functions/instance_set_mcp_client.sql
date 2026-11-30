-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_set_mcp_client(p_client_id text, p_active boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_name text;
  v_result jsonb;
begin
  perform public.instance_operator_require(true);
  select coalesce(nullif(c.client_name, ''), c.id::text) into v_name
    from auth.oauth_clients c where c.id::text = p_client_id and c.deleted_at is null;
  if v_name is null then raise exception 'unknown assistant client'; end if;
  v_result := public.operator_approve_mcp_client(p_client_id, v_name, p_active);
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), case when p_active then 'client_approved' else 'client_blocked' end,
          'instance:' || auth.uid(), jsonb_build_object('client_id', p_client_id, 'name', v_name));
  return v_result;
end;
$function$
