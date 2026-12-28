-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.prepare_einvoice_v1(p_workspace_id uuid, p_invoice_id uuid, p_provider text, p_destination text, p_environment text, p_actor uuid, p_by_name text, p_format text, p_hash text, p_file_name text, p_mime_type text, p_receiver_scheme text, p_receiver_id text, p_bytes bytea, p_declared jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_key text := concat_ws('|', p_workspace_id, p_invoice_id, p_provider,
    p_destination, p_environment);
  v_binding text := encode(sha256(convert_to(concat_ws('|', p_hash,
    p_format, coalesce(p_receiver_scheme, ''), coalesce(p_receiver_id, '')),
    'utf8')), 'hex');
  v_id uuid;
  v_row public.invoice_transmissions;
begin
  if not exists (select 1 from public.invoices
      where id = p_invoice_id and workspace_id = p_workspace_id) then
    return jsonb_build_object('outcome', 'unknown_invoice');
  end if;

  -- a submission written before this change that the platform took
  -- (same invoice, target, destination, environment) is the original
  select * into v_row from public.invoice_transmissions
    where invoice_id = p_invoice_id and workspace_id = p_workspace_id
      and business_key is null and provider = p_provider
      and destination = p_destination and environment = p_environment
      and status = 'accepted'
    order by sent_at desc limit 1;
  if found then
    return jsonb_build_object('outcome', 'existing', 'id', v_row.id,
      'phase', v_row.phase, 'external_id', v_row.external_id,
      'detail', v_row.detail);
  end if;

  -- A file the network refused is not sent again, but a changed one is: the refused attempt keeps its row, its file and its
  -- answer, and leaves the place to a transmission of its own. A person may say "refused" of a file that is still on its way:
  -- that attempt leaves its place only when its claim has ended, or two files could leave.
  update public.invoice_transmissions
     set business_key = concat_ws('|', v_key, 'refused', id)
   where business_key = v_key and binding_hash is distinct from v_binding
     and (phase = 'rejected'
          or phase = 'accepted' and 'rejected' in (verdict ->> 'status', verdict ->> 'document'))
     and (resolved_by is null or deadline is null or deadline <= now());

  insert into public.invoice_transmissions (workspace_id, invoice_id,
    provider, status, phase, document_hash, by_name, environment,
    destination, format, business_key, binding_hash, requested_by)
  values (p_workspace_id, p_invoice_id, p_provider, 'failed', 'prepared',
    p_hash, coalesce(p_by_name, ''), p_environment, p_destination,
    p_format, v_key, v_binding, p_actor)
  on conflict (business_key) where business_key is not null do nothing
  returning id into v_id;

  if v_id is not null then
    insert into public.invoice_transmission_artifacts (transmission_id,
      workspace_id, bytes, sha256, file_name, mime_type, receiver_scheme,
      receiver_id)
    values (v_id, p_workspace_id, p_bytes, p_hash, coalesce(p_file_name, ''),
      coalesce(p_mime_type, 'application/pdf'),
      coalesce(p_receiver_scheme, ''), coalesce(p_receiver_id, ''));
    -- #3336 -- how this transmission was prepared, written once with the
    -- record: what the server established, and what the client declared about
    -- its renderer apart from it. Replays and conflicts never reach this line.
    perform public.record_provenance(p_workspace_id, 'transmission', v_id,
      jsonb_build_object('actor_user_id', p_actor, 'provider', p_provider,
                         'destination', p_destination, 'environment', p_environment,
                         'business_key', v_key),
      p_declared,
      jsonb_build_object('sha256', p_hash, 'format', p_format,
                         'bytes', octet_length(p_bytes),
                         'receiver_scheme', coalesce(p_receiver_scheme, ''),
                         'receiver_given', coalesce(p_receiver_id, '') <> ''));
    return jsonb_build_object('outcome', 'prepared', 'id', v_id,
      'phase', 'prepared');
  end if;

  select * into v_row from public.invoice_transmissions
    where business_key = v_key for update;
  if v_row.binding_hash is distinct from v_binding then
    -- Nothing left the system from a `prepared` or a `failed` row: the document or the receiver
    -- that changed since replaces what was stored, under the row's lock, and the row is prepared
    -- again.
    if v_row.phase in ('prepared', 'failed') then
      update public.invoice_transmission_artifacts
         set bytes = p_bytes, sha256 = p_hash, file_name = coalesce(p_file_name, ''),
             mime_type = coalesce(p_mime_type, 'application/pdf'),
             receiver_scheme = coalesce(p_receiver_scheme, ''), receiver_id = coalesce(p_receiver_id, '')
       where transmission_id = v_row.id;
      update public.invoice_transmissions
         set phase = 'prepared', document_hash = p_hash, format = p_format, binding_hash = v_binding,
             by_name = coalesce(p_by_name, ''), requested_by = p_actor, external_id = '', detail = '',
             receipt = '{}'::jsonb, receipt_at = null, verdict = '{}'::jsonb, query_error = '',
             owner_id = null, deadline = null
       where id = v_row.id;
      -- the first attempt's envelope stays as it was written; this attempt has its own
      perform public.record_provenance(p_workspace_id, 'transmission', gen_random_uuid(),
        jsonb_build_object('actor_user_id', p_actor, 'provider', p_provider,
                           'destination', p_destination, 'environment', p_environment,
                           'business_key', v_key, 'transmission_id', v_row.id,
                           'attempt', 1 + (select count(*) from public.provenance_envelopes e
                                            where e.workspace_id = p_workspace_id
                                              and e.issuer ->> 'transmission_id' = v_row.id::text)),
        p_declared,
        jsonb_build_object('sha256', p_hash, 'format', p_format,
                           'bytes', octet_length(p_bytes),
                           'receiver_scheme', coalesce(p_receiver_scheme, ''),
                           'receiver_given', coalesce(p_receiver_id, '') <> ''));
      return jsonb_build_object('outcome', 'prepared', 'id', v_row.id, 'phase', 'prepared');
    end if;
    -- The file left, or may have. Written anew on a later day it can differ, but the invoice has the one that left: that one
    -- answers, and nothing is sent. Only in another syntax or for another receiver it is a conflict.
    if v_row.format is distinct from p_format
       or not exists (select 1 from public.invoice_transmission_artifacts a
                       where a.transmission_id = v_row.id
                         and a.receiver_scheme = coalesce(p_receiver_scheme, '')
                         and a.receiver_id = coalesce(p_receiver_id, '')) then
      return jsonb_build_object('outcome', 'conflict', 'id', v_row.id,
        'phase', v_row.phase, 'detail', 'binding_changed');
    end if;
  end if;
  return jsonb_build_object('outcome', 'existing', 'id', v_row.id,
    'phase', v_row.phase, 'external_id', v_row.external_id,
    'detail', v_row.detail);
end;
$function$
