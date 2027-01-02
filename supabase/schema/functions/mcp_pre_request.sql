-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_pre_request()
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_path text := coalesce(current_setting('request.path', true), '');
  v_clock text;
  v_look text := nullif(current_setting('request.headers', true), '')::json ->> 'x-deskilo-look';
  v_method text := upper(coalesce(current_setting('request.method', true), ''));
begin
  -- a visitor of a shown business: from here on the call can only read, or it is refused
  if v_look is not null then
    perform public.look_begin(v_look, v_method, v_path);
    return;
  end if;
  -- An app that shows a chosen date says which one. A read goes through, and so does the call that asks for the date itself.
  v_clock := nullif(current_setting('request.headers', true), '')::json ->> 'x-deskilo-clock';
  if v_clock is not null and v_method not in ('GET', 'HEAD') and v_path <> '/rpc/workspace_clock_v1' and auth.uid() is not null then
    perform public.clock_header_check(v_clock);
  end if;
  if not public.mcp_is_delegated() then
    return;
  end if;
  if public.mcp_runtime_epoch_mismatch() then
    raise sqlstate 'PGRST' using
      message = json_build_object('code', 'MCP409',
        'message', 'this endpoint was deployed for another installation epoch')::text,
      detail = json_build_object('status', 409, 'headers', json_build_object())::text;
  end if;
  if v_method = 'POST' and v_path in ('/rpc/mcp_execute_v1', '/rpc/mcp_my_operations',
                                      '/rpc/my_database_capabilities') then
    return;
  end if;
  raise sqlstate 'PGRST' using
    message = json_build_object('code', 'MCP403',
      'message', 'a delegated token may only call the MCP facade')::text,
    detail = json_build_object('status', 403, 'headers', json_build_object())::text;
end;
$function$
