-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refuse_einvoice_v1(p_inbox_id uuid, p_reason text, p_supplier_reads boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_entry public.einvoice_inbox;
  v_told boolean;
begin
  select i.* into v_entry from public.einvoice_inbox i where i.id = p_inbox_id for update;
  if v_entry.id is null or public.mcp_is_delegated() or not public.has_permission(v_entry.workspace_id, 'approveExpenses') then
    raise exception 'unknown inbox document' using errcode = 'DKN01';
  end if;
  -- held to the end: switching off and ending the link come before this refusal or after it
  perform 1 from public.party_links l where l.id = v_entry.link_id for share;
  perform 1 from public.billing_party_links b join public.invoice_link_deliveries d on d.link_id = b.id
    where d.invoice_id = v_entry.source_invoice_id and d.target_workspace_id = v_entry.workspace_id for share of b;
  v_told := public.einvoice_entry_told_since(v_entry) is not null;
  if p_supplier_reads is distinct from v_told and v_entry.status = 'received' then
    raise exception 'whether the supplier reads the reason has changed' using errcode = 'DK409', detail = 'supplier_reads';
  end if;
  perform public.reject_einvoice(p_inbox_id, p_reason);
  if v_told then
    update public.invoice_link_deliveries d
       set refused_reason = btrim(p_reason),
           refused_on = (select (public.business_now(d.workspace_id) at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date from public.workspaces w where w.id = d.workspace_id)
     where d.invoice_id = v_entry.source_invoice_id and d.target_workspace_id = v_entry.workspace_id and d.refused_on is null;
  end if;
  return jsonb_build_object('supplier_reads', v_told);
end;
$function$
