-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_idempotent(c mcp_call_context, p_request_id uuid, p_digest text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_prior public.mcp_idempotency;
begin
  perform pg_advisory_xact_lock(hashtextextended(
    public.installation_id()::text || auth.uid()::text || c.client_id || p_request_id::text, 1612));
  select * into v_prior from public.mcp_idempotency
   where installation_id = public.installation_id() and local_user_id = auth.uid()
     and client_id = c.client_id and request_id = p_request_id;
  if v_prior.id is null then
    return null;
  end if;
  if v_prior.workspace_id <> c.workspace_id or v_prior.operation <> c.operation
     or v_prior.args_digest <> p_digest then
    return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
      'conflict', null, 'request_id_reused'));
  end if;
  -- #1644 — the stored answer, through TODAY's allow-list.
  return v_prior.outcome || jsonb_strip_nulls(jsonb_build_object('data',
    -- #1645 — and through the CURRENT disclosure layers.
    public.mcp_project_data(c.operation, v_prior.outcome->'data',
      public.mcp_disclosed_fields(c.operation, c.workspace_id))));
end;
$function$
