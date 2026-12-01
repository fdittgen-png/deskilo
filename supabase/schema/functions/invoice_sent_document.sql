-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_sent_document(p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_artifact public.invoice_transmission_artifacts;
begin
  select i.workspace_id into v_ws from public.invoices i where i.id = p_invoice_id;
  -- The right to issue first, before any artifact is looked up: a caller
  -- without it, an unknown invoice and an invoice never sent get one answer.
  if v_ws is null or auth.uid() is null
     or not public.has_permission(v_ws, 'issueInvoices') then
    raise exception 'no sent document for this invoice' using errcode = 'DKN01';
  end if;
  select a.* into v_artifact
    from public.invoice_transmission_artifacts a
    join public.invoice_transmissions t on t.id = a.transmission_id and t.workspace_id = a.workspace_id
   where t.invoice_id = p_invoice_id and t.workspace_id = v_ws
   order by coalesce(t.sent_at, t.created_datetime) desc, t.id desc
   limit 1;
  if v_artifact.transmission_id is null then
    raise exception 'no sent document for this invoice' using errcode = 'DKN01';
  end if;
  -- Only the bytes that left: a stored file whose hash no longer matches is
  -- said not intact, never handed out.
  if encode(extensions.digest(v_artifact.bytes, 'sha256'), 'hex') <> v_artifact.sha256 then
    raise exception 'the stored sent document is not intact' using errcode = 'DKI09';
  end if;
  return jsonb_build_object(
    'transmission_id', v_artifact.transmission_id,
    'file_name', v_artifact.file_name,
    'mime_type', v_artifact.mime_type,
    'sha256', v_artifact.sha256,
    'bytes', encode(v_artifact.bytes, 'base64'));
end;
$function$
