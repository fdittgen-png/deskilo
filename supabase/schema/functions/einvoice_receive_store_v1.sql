-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_receive_store_v1(p_workspace_id uuid, p_lease_token uuid, p_flow_id text, p_file_name text, p_file_type text, p_content text, p_source_xml text, p_reason text, p_flow_updated_at timestamp with time zone)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_bytes bytea := decode(p_content, 'base64');
begin
  if p_reason is not null
     and p_reason not in ('too_large', 'empty', 'not_available', 'not_delivered', 'unknown_type', 'no_data',
                          'not_processed') then
    raise exception 'unknown reason' using errcode = 'DK409';
  end if;
  if not public.einvoice_receive_leased(p_workspace_id, p_lease_token) then return 'lease_lost'; end if;
  update public.einvoice_receive_states set undelivered = undelivered - p_flow_id
   where workspace_id = p_workspace_id and undelivered ? p_flow_id;
  insert into public.einvoice_deliveries
    (workspace_id, provider, account_hash, flow_id, document_hash, file_name, file_type, source_bytes, source_xml,
     flow_updated_at, state, reason)
  -- the account of the lease, whatever the connection says by now
  select p_workspace_id, 'fr_pa', s.account_hash, p_flow_id, encode(sha256(v_bytes), 'hex'), coalesce(p_file_name, ''),
         p_file_type, v_bytes, p_source_xml, p_flow_updated_at, case when p_reason is null then 'waiting' else 'unreadable' end, p_reason
    from public.einvoice_receive_states s where s.workspace_id = p_workspace_id
  on conflict (workspace_id, provider, account_hash, flow_id) do nothing;
  return case when found then 'stored' else 'known' end;
end;
$function$
