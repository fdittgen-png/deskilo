-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_business_kind(p_workspace uuid, p_kind text, p_more_kinds text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_more text;
  v_stored_more text;
  v_changed boolean := false;
begin
  if auth.uid() is null or public.mcp_is_delegated() then raise exception 'not allowed'; end if;
  if p_workspace is null or p_kind is null then
    raise exception 'a business kind names its workspace and its kind' using errcode = '22023';
  end if;
  if not public.has_permission(p_workspace, 'manageConfiguration') then
    raise exception 'not allowed to change this setting';
  end if;
  v_more := array_to_string(array(
    select distinct on (btrim(c)) btrim(c)
      from unnest(string_to_array(coalesce(p_more_kinds, ''), ',')) with ordinality as t(c, n)
     where btrim(c) <> '' and btrim(c) <> p_kind
     order by btrim(c), n), ',');
  v_stored_more := public.setting_value(p_workspace, 'business.more_kinds') #>> '{}';
  if p_kind = any (string_to_array(coalesce(v_stored_more, ''), ',')) then
    v_changed := public.store_setting(p_workspace, 'business.more_kinds', '""'::jsonb, '', auth.uid()) or v_changed;
  end if;
  v_changed := public.store_setting(p_workspace, 'business.kind', to_jsonb(p_kind), '', auth.uid()) or v_changed;
  v_changed := public.store_setting(p_workspace, 'business.more_kinds', to_jsonb(v_more), '', auth.uid()) or v_changed;
  if v_changed then
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(), 'setting_set', 'member:' || auth.uid(),
            jsonb_build_object('key', 'business.kind', 'workspace_id', p_workspace,
                               'value', jsonb_build_object('kind', p_kind, 'more_kinds', v_more)));
  end if;
  return jsonb_build_object('status', case when v_changed then 'saved' else 'unchanged' end,
                            'kind', p_kind, 'more_kinds', v_more);
end;
$function$
