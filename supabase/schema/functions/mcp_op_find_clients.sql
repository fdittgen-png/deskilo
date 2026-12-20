-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_find_clients(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.mcp_session_may_find_clients(c) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  -- a name the workspace does not disclose to the assistant is not searched on either: the search finds nobody
  if nullif(btrim(p_args ->> 'name'), '') is not null
     and not 'name' = any (public.mcp_disclosed_fields(c.operation, c.workspace_id)) then
    return public.mcp_outcome('completed', jsonb_build_object('items', '[]'::jsonb));
  end if;
  return public.mcp_outcome('completed', jsonb_build_object('items',
    public.session_clients_core(c.workspace_id, p_args ->> 'name')));
end;
$function$
