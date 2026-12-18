-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_begin(p_workspace_id uuid, p_request_id uuid, p_operation text, p_digest text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done public.purchase_requests;
begin
  if p_workspace_id is null or p_request_id is null or coalesce(p_operation, '') = '' or coalesce(p_digest, '') = '' then
    raise exception 'a command names its business, its request id, its operation and its digest' using errcode = 'DKG07';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  -- the sender first (request_stored): another person learns nothing of the request, not even whether it differs
  v_done := public.request_stored(p_workspace_id, p_request_id);
  if v_done.id is null then
    return null;
  end if;
  if v_done.operation <> p_operation or v_done.digest <> p_digest then
    raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
  end if;
  return v_done.result;
end;
$function$
