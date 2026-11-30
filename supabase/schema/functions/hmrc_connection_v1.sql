-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.hmrc_connection_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.accounting_connections;
  v_vrn text;
  v_unconfirmed jsonb;
  v_markers jsonb;
begin
  perform public.hmrc_actor(p_workspace_id);
  select public.hmrc_vrn(w.vat_id) into v_vrn from public.workspaces w where w.id = p_workspace_id;
  select * into c from public.accounting_connections x
   where x.workspace_id = p_workspace_id and x.target_id = 'hmrc_mtd' and x.revoked_at is null
   order by x.created_datetime desc limit 1;
  select coalesce(jsonb_agg(s.declaration_id order by s.declaration_id), '[]'::jsonb),
         coalesce(jsonb_object_agg(s.declaration_id::text, encode(sha256(convert_to('hmrc-recovery-v1|' || s.declaration_id::text || '|' || s.holder || '|' || s.recovery_marker::text, 'UTF8')), 'hex')), '{}'::jsonb)
    into v_unconfirmed, v_markers
    from public.hmrc_submissions s
   where s.workspace_id = p_workspace_id
     and (s.state = 'unconfirmed' or (s.state = 'in_flight' and s.claim_until <= statement_timestamp()));
  return jsonb_build_object(
    'vrn', v_vrn, 'unconfirmed_declaration_ids', v_unconfirmed,
    'recovery_markers', v_markers,
    'connection', case when c.id is null then null else jsonb_build_object(
      'id', c.id, 'issuer_site_id', c.issuer_site_id, 'status', c.status,
      'status_detail', c.status_detail, 'remote_tenant_id', c.remote_tenant_id,
      'display_name', c.display_name, 'connected_at', c.connected_at,
      'token_expires_at', c.token_expires_at) end);
end;
$function$
