-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.export_workspace_records(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_left_out text[] := public.system_column_names() || array['workspace_id', 'source_xml', 'source_bytes'];
  v_table text;
  v_permission text;
  v_columns text[];
  v_rows jsonb;
  v_out jsonb := '[]'::jsonb;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'only someone who may export this workspace''s data reads its records'
      using errcode = 'DKN01';
  end if;
  for v_table, v_permission in select t.table_name, t.required_permission from public.export_tables t order by t.ord loop
    -- a table some right guards (the till's cash, the track IDs, the filing profiles, the privacy records) is left out
    -- of an export for whoever lacks that right
    if v_permission is not null and not public.has_permission(p_workspace_id, v_permission) then
      continue;
    end if;
    select array_agg(c.column_name::text order by c.ordinal_position) into v_columns
      from information_schema.columns c
     where c.table_schema = 'public' and c.table_name = v_table
       and c.column_name <> all (v_left_out);
    execute format(
      'select coalesce(jsonb_agg(jsonb_build_array(%s) order by created_datetime), ''[]''::jsonb)
         from public.%I where workspace_id = $1',
      (select string_agg(format('%I', c), ', ') from unnest(v_columns) c), v_table)
      into v_rows using p_workspace_id;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'table', v_table, 'columns', to_jsonb(v_columns), 'rows', v_rows));
  end loop;
  -- #4168: the links other businesses asked of this one that this business decided (confirmed or refused, then perhaps
  -- revoked): the asking business's name, the state and the dates -- never the other business's member ids. Only for an
  -- admin of this business, the one who reads them (billing_party_links_asked_v1); a request still open is not exported.
  if public.is_admin_of(p_workspace_id) and not public.mcp_is_delegated()
     and exists (select 1 from public.billing_party_links l where l.target_workspace_id = p_workspace_id and l.decided_at is not null) then
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'table', 'billing_party_links_as_target',
      'columns', '["seller", "state", "requested_at", "decided_at", "revoked_at"]'::jsonb,
      'rows', (select coalesce(jsonb_agg(jsonb_build_array(w.name, l.state, l.requested_at, l.decided_at, l.revoked_at)
                                         order by l.requested_at, l.id), '[]'::jsonb)
                 from public.billing_party_links l join public.workspaces w on w.id = l.workspace_id
                where l.target_workspace_id = p_workspace_id and l.decided_at is not null)));
  end if;
  return v_out;
end;
$function$
