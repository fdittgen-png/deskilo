-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (further fields in one read; an app of the last release does not look at them)
--
-- A bill and its credit notes lead to each other, and a person who records a note knows before saving who applies it.
--   * original_document: the bill a credit note names, with its number and date.
--   * credit_notes: on a bill, the notes that name it, with their lines, so that the next note starts at what is left.
--   * credit_note_rule: on an approved bill, for whoever may record a note: whether they may apply their own, at any
--     amount or below a limit, and who else can. The command that applies a note still decides by itself.

-- restates 1334: 31 of 101 lines change
CREATE OR REPLACE FUNCTION public.purchase_detail_v1(p_workspace_id uuid, p_purchase_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d public.purchase_documents;
  v_wide boolean;
  v_readable boolean;
  v_me uuid;
  v_rule jsonb;
begin
  select * into d from public.purchase_documents
   where id = p_purchase_id and workspace_id = p_workspace_id;
  if d.id is not null then
    v_wide := public.has_permission(p_workspace_id, 'viewFinances')
      or public.has_permission(p_workspace_id, 'managePurchases');
    select m.id into v_me from public.members m
     where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
    v_readable := v_wide or v_me = d.submitter_member_id;
  end if;
  if d.id is null or not coalesce(v_readable, false) then
    perform public.refuse('DKG11', '{"field": "purchase", "reason": "unknown"}'::jsonb, 'unknown purchase');
  end if;
  if d.kind = 'bill' and d.state = 'approved' and not public.mcp_is_delegated()
     and public.has_permission(p_workspace_id, 'managePurchases') then
    -- the same questions apply_supplier_credit_note_v1 asks about one's own note, answered before the amount is known
    v_rule := jsonb_build_object(
        'decides', public.has_permission(p_workspace_id, 'approveExpenses'),
        'any_amount', public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, null, d.currency) is not null,
        'below_cents', case when d.currency = (select w.currency_code from public.workspaces w where w.id = p_workspace_id)
                            then public.purchase_own_limit_units(p_workspace_id) * power(10, public.currency_minor_digits(d.currency))::bigint
                            else 0 end)
      || public.decision_waits_for(p_workspace_id, 'approveExpenses', v_me);
  end if;
  return jsonb_build_object(
    'id', d.id, 'kind', d.kind, 'state', d.state, 'revision', d.revision,
    'category', d.category, 'category_id', d.category_id, 'currency', d.currency,
    'original_reference', d.original_reference, 'original_date', d.original_date,
    'original_document_id', d.original_document_id,
    -- the bill a credit note names, and the notes that name this bill, for whoever reads every purchase
    'original_document', (select jsonb_build_object('id', b.id, 'reference', b.original_reference, 'date', b.original_date)
        from public.purchase_documents b
       where v_wide and b.workspace_id = d.workspace_id and b.id = d.original_document_id),
    'credit_notes', coalesce((select jsonb_agg(jsonb_build_object(
        'id', n.id, 'reference', n.original_reference, 'date', n.original_date, 'state', n.state,
        'gross_cents', (select coalesce(sum(l.gross_cents), 0)::bigint from public.purchase_lines l where l.purchase_id = n.id),
        'lines', coalesce((select jsonb_agg(jsonb_build_object('description', l.description, 'quantity', l.quantity,
                                                               'unit', l.unit, 'gross_cents', l.gross_cents) order by l.line_no)
                             from public.purchase_lines l where l.purchase_id = n.id), '[]'::jsonb))
        order by n.original_date nulls last, n.created_datetime, n.id)
        from public.purchase_documents n
       where v_wide and n.workspace_id = d.workspace_id and n.original_document_id = d.id and n.kind = 'credit_note'), '[]'::jsonb),
    'credit_note_rule', v_rule,
    'received_on', d.received_on, 'service_from', d.service_from, 'service_to', d.service_to,
    'due_on', d.due_on, 'payer_kind', d.payer_kind, 'payer_member_id', d.payer_member_id,
    'submitter_member_id', d.submitter_member_id, 'approved_event_id', d.approved_event_id,
    'classification_status', d.classification_status,
    'legacy_qualification', d.legacy_qualification,
    'supplier', (select jsonb_build_object('id', s.id, 'supplier_number', s.supplier_number,
                                           'name', s.name)
                   from public.suppliers s where s.id = d.supplier_id),
    'supplier_snapshot', d.supplier_snapshot, 'recipient_snapshot', d.recipient_snapshot,
    'lines', coalesce((select jsonb_agg(jsonb_build_object(
        'line_no', l.line_no, 'description', l.description, 'quantity', l.quantity,
        'unit', l.unit, 'service_id', l.service_id, 'gross_cents', l.gross_cents, 'net_cents', l.net_cents,
        'tax_cents', l.tax_cents, 'tax_rate_percent', l.tax_rate_percent,
        'recoverable_tax_cents', l.recoverable_tax_cents,
        'nonrecoverable_tax_cents', l.nonrecoverable_tax_cents,
        'recognition_kind', l.recognition_kind,
        'cost_site_id', l.cost_site_id, 'resource_kind', l.resource_kind,
        'resource_id', l.resource_id, 'place_name', public.purchase_place_name(l), 'is_service', l.is_service)
        order by l.line_no)
        from public.purchase_lines l where l.purchase_id = d.id), '[]'::jsonb),
    'sources', coalesce((select jsonb_agg(jsonb_build_object(
        'source_kind', s.source_kind, 'source_id', s.source_id, 'role', s.role,
        'original_hash', s.original_hash, 'original_reference', s.original_reference)
        order by s.created_datetime)
        from public.purchase_sources s where s.purchase_id = d.id), '[]'::jsonb),
    -- A member reads only their own claim; a manager all of them.
    'obligations', coalesce((select jsonb_agg(public.purchase_obligation_json(o)
                                              order by o.created_datetime, o.id)
        from public.purchase_obligations o
       where o.purchase_id = d.id
         and (v_wide or o.creditor_member_id = v_me)), '[]'::jsonb),
    'booked_on', public.purchase_day(d, (select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w where w.id = d.workspace_id)),
    'service_tax_waits', d.kind in ('bill', 'credit_note') and exists (
        select 1 from public.workspaces w
          left join public.suppliers s on s.workspace_id = w.id and s.id = d.supplier_id
         cross join lateral public.vat_tax_point_policy(public.purchase_tax_country(d.supplier_snapshot, s.country_code, w.country_code)) p
         where w.id = d.workspace_id and p.standard = 'receipt'),
    'credit_applied', d.kind = 'credit_note' and exists (
        select 1 from public.purchase_settlement_allocations a where a.workspace_id = d.workspace_id and a.credit_document_id = d.id
        union all
        select 1 from public.purchase_supplier_credits c where c.workspace_id = d.workspace_id and c.credit_document_id = d.id),
    'credit', case when v_wide then public.purchase_credit_note_json(d.id) end,
    'settlements', coalesce((select jsonb_agg(jsonb_build_object('day', x.day, 'amount_cents', x.amount_cents) order by x.recorded, x.allocation_id)
        from public.purchase_settlements(d.workspace_id, d.id) x where v_wide), '[]'::jsonb));
end;
$function$;
revoke execute on function public.purchase_detail_v1(uuid, uuid) from public, anon;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1345);
