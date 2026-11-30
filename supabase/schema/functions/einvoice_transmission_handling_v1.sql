-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_transmission_handling_v1(p_workspace_id uuid, p_invoice_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed to read how transmissions were handled' using errcode = '42501';
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active'
     and (m.is_owner or m.is_admin or public.member_has_permission(m.id, 'issueInvoices'));
  if v_me is null then
    raise exception 'not allowed to read how transmissions were handled' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', t.id, 'invoice_id', t.invoice_id, 'phase', t.phase, 'business_key', t.business_key,
             'owner_id', t.owner_id, 'generation', t.generation, 'deadline', t.deadline,
             'query_error', t.query_error, 'requested_by', t.requested_by, 'resolved_by', t.resolved_by,
             'resolved_reason', t.resolved_reason, 'resolved_evidence', t.resolved_evidence,
             'resolved_at', t.resolved_at) order by t.sent_at desc, t.id)
      from public.invoice_transmissions t
     where t.workspace_id = p_workspace_id and (p_invoice_id is null or t.invoice_id = p_invoice_id)
  ), '[]'::jsonb);
end;
$function$
