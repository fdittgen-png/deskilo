-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.preview_standalone_invoice_v1(p_workspace_id uuid, p_draft_id uuid, p_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_draft public.standalone_invoice_drafts;
  v_id uuid;
  v_detail text;
  v_inv public.invoices;
begin
  v_actor := public.issuing_member(p_workspace_id);

  if not public.feature_effective(p_workspace_id, 'standaloneInvoicing') then
    raise exception 'invoice_essentials_missing'
      using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;
  select * into v_draft from public.standalone_invoice_drafts d
   where d.id = p_draft_id and d.workspace_id = p_workspace_id;
  if v_draft.id is null then
    return jsonb_build_object('missing', jsonb_build_array('draft_unknown'), 'preview', null);
  end if;
  if v_draft.revision is distinct from p_revision then
    return jsonb_build_object('missing', jsonb_build_array('draft_stale'), 'preview', null);
  end if;
  begin
    v_id := public.standalone_invoice_issue_core(p_workspace_id, v_actor, v_draft);
    perform public.standalone_invoice_goods_post(p_workspace_id, v_actor.id, v_id);
    select * into v_inv from public.invoices where id = v_id;
    raise exception using message = 'dry run', errcode = 'DKI02', detail = jsonb_build_object(
      'lines', v_inv.lines, 'vat_totals', v_inv.vat_totals, 'parties', v_inv.parties,
      'total_cents', v_inv.total_cents, 'currency', v_inv.currency,
      'service_date', v_inv.service_date, 'due_on', v_inv.due_on)::text;
  exception
    when sqlstate 'DKI01' then
      get stacked diagnostics v_detail = pg_exception_detail;
      return jsonb_build_object('missing', to_jsonb(string_to_array(v_detail, ',')), 'preview', null);
    when sqlstate 'DKI02' then
      get stacked diagnostics v_detail = pg_exception_detail;
      return jsonb_build_object('missing', '[]'::jsonb, 'preview', v_detail::jsonb);
  end;
end $function$
