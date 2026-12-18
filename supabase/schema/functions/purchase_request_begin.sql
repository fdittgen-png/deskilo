-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_request_begin(p_workspace_id uuid, p_request_id uuid, p_operation text, p_digest text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.purchase_requests;
begin
  perform pg_advisory_xact_lock(
    hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  -- the sender first (request_stored): another person learns nothing of the request, not even whether it differs
  v := public.request_stored(p_workspace_id, p_request_id);
  if v.id is null then return null; end if;
  if v.operation <> p_operation or v.digest <> p_digest then
    perform public.refuse('DKG30', '{"reason": "request_changed"}'::jsonb, 'this request id was already used for a different request');
  end if;
  return v.result;
end;
$function$
