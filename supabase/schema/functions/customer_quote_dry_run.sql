-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_quote_dry_run(p_workspace uuid, p_actor members, p_subject uuid, p_lines jsonb, p_on date, p_abroad jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_draft public.standalone_invoice_drafts;
  v_id uuid;
  v_inv public.invoices;
  v_detail text;
  v_abroad jsonb := coalesce(p_abroad, public.document_goods_abroad(p_workspace, p_subject, null, p_lines, null, null));
begin
  v_draft := jsonb_populate_record(null::public.standalone_invoice_drafts, jsonb_build_object(
    'id', gen_random_uuid(), 'workspace_id', p_workspace, 'subject_member_id', p_subject,
    'revision', 1, 'status', 'draft', 'service_date', p_on,
    'due_on', greatest(p_on, public.workspace_today(p_workspace)) + 30, 'buyer_reference', '', 'purchase_order', '',
    'lines', p_lines));
  begin
    perform set_config('deskilo.goods_abroad_apart', coalesce((v_abroad - 'said' - 'term')::text, '1'), true);
    v_id := public.standalone_invoice_issue_core(p_workspace, p_actor, v_draft);
    select * into v_inv from public.invoices where id = v_id;
    raise exception using message = 'dry run', errcode = 'DKI02', detail = jsonb_build_object(
      'lines', v_inv.lines, 'vat_totals', v_inv.vat_totals, 'total_cents', v_inv.total_cents,
      'currency', v_inv.currency)::text;
  exception
    when sqlstate 'DKI01' then
      get stacked diagnostics v_detail = pg_exception_detail;
      return public.goods_abroad_joined(jsonb_build_object('missing', to_jsonb(string_to_array(v_detail, ',')), 'result', null), v_abroad);
    when sqlstate 'DKI02' then
      get stacked diagnostics v_detail = pg_exception_detail;
      return public.goods_abroad_joined(jsonb_build_object('missing', '[]'::jsonb, 'result', v_detail::jsonb), v_abroad);
  end;
end
$function$
