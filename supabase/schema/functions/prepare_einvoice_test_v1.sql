-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.prepare_einvoice_test_v1(p_workspace_id uuid, p_provider text, p_actor uuid, p_by_name text, p_format text, p_hash text, p_file_name text, p_mime_type text, p_bytes bytea, p_declared jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid := gen_random_uuid();
  v_key text := concat_ws('|', p_workspace_id, 'test', v_id);
  v_pending public.invoice_transmissions;
begin
  if not exists (select 1 from public.workspaces where id = p_workspace_id) then
    raise exception 'unknown workspace' using errcode = '22023';
  end if;
  if coalesce(p_hash, '') = '' or p_bytes is null or octet_length(p_bytes) = 0 then
    raise exception 'a test document needs its bytes' using errcode = '22023';
  end if;
  -- one at a time: a workspace's tests queue on the workspace
  perform pg_advisory_xact_lock(hashtextextended(p_workspace_id::text, 3883));
  select * into v_pending from public.invoice_transmissions
   where workspace_id = p_workspace_id and kind = 'test'
     and public.einvoice_test_pending(phase, verdict)
   order by sent_at desc limit 1;
  if found then
    return jsonb_build_object('outcome', 'test_pending', 'id', v_pending.id,
      'phase', v_pending.phase);
  end if;
  insert into public.invoice_transmissions (id, workspace_id, invoice_id, kind,
    provider, status, phase, document_hash, by_name, environment,
    destination, format, business_key, binding_hash, requested_by)
  values (v_id, p_workspace_id, null, 'test', p_provider, 'failed', 'prepared',
    p_hash, coalesce(p_by_name, ''), 'uat', 'government', p_format, v_key,
    encode(sha256(convert_to(concat_ws('|', p_hash, p_format), 'utf8')), 'hex'),
    p_actor);
  insert into public.invoice_transmission_artifacts (transmission_id,
    workspace_id, bytes, sha256, file_name, mime_type, receiver_scheme,
    receiver_id)
  values (v_id, p_workspace_id, p_bytes, p_hash, coalesce(p_file_name, ''),
    coalesce(p_mime_type, 'application/xml'), '', '');
  perform public.record_provenance(p_workspace_id, 'transmission', v_id,
    jsonb_build_object('actor_user_id', p_actor, 'provider', p_provider,
                       'destination', 'government', 'environment', 'uat',
                       'business_key', v_key, 'kind', 'test'),
    p_declared,
    jsonb_build_object('sha256', p_hash, 'format', p_format,
                       'bytes', octet_length(p_bytes)));
  return jsonb_build_object('outcome', 'prepared', 'id', v_id, 'phase', 'prepared');
end;
$function$
