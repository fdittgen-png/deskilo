-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_bridge_expense(p_event events)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_native uuid := nullif(current_setting('deskilo.purchase_bridge', true), '')::uuid;
  v_doc public.purchase_documents;
  v_ws public.workspaces;
  v_gross bigint := coalesce((p_event.payload ->> 'amount_cents')::bigint, 0);
  v_percent numeric := (p_event.payload #>> '{vat,percent}')::numeric;
  v_share numeric := coalesce((p_event.payload #>> '{vat,deductible_pct}')::numeric, 100);
  v_net bigint;
  v_tax bigint;
  v_rec bigint;
begin
  select s.purchase_id into v_id from public.purchase_sources s
   where s.workspace_id = p_event.workspace_id
     and s.source_kind = 'expense_event' and s.source_id = p_event.id;
  if v_id is null then
    if v_native is not null then
      select * into v_doc from public.purchase_documents
       where id = v_native and workspace_id = p_event.workspace_id
         and kind = 'member_receipt' and state = 'draft';
      if v_doc.id is null then raise exception 'unknown purchase draft'; end if;
      v_id := v_doc.id;
    else
      select * into v_ws from public.workspaces where id = p_event.workspace_id;
      insert into public.purchase_documents
        (workspace_id, kind, state, currency, category, received_on,
         submitter_member_id, payer_kind, payer_member_id,
         classification_status, legacy_qualification)
      values
        (p_event.workspace_id, 'member_receipt', 'draft', v_ws.currency_code,
         left(coalesce(p_event.payload ->> 'category', ''), 80),
         (p_event.created_at at time zone coalesce(nullif(v_ws.timezone, ''), 'UTC'))::date,
         p_event.actor_member_id, 'member', p_event.subject_member_id,
         'legacy', 'legacy_unverified')
      returning id into v_id;
      if v_percent is not null and v_percent > 0 then
        v_net := public.vat_split_net(v_gross, v_percent);
        v_tax := v_gross - v_net;
        v_rec := round(v_tax::numeric * greatest(0, least(100, v_share)) / 100)::bigint;
      end if;
      insert into public.purchase_lines
        (workspace_id, purchase_id, line_no, description, gross_cents, net_cents, tax_cents,
         tax_rate_percent, recoverable_tax_cents, nonrecoverable_tax_cents, supply,
         recognition_kind)
      values
        (p_event.workspace_id, v_id, 1,
         left(coalesce(nullif(p_event.payload ->> 'note', ''), p_event.payload ->> 'category', ''), 500),
         v_gross, v_net, v_tax, trim_scale(v_percent), v_rec, v_tax - v_rec,
         p_event.payload -> 'supply',
         case when coalesce((p_event.payload #>> '{vat,asset}')::boolean, false)
              then 'asset' else 'unresolved' end);
    end if;
    insert into public.purchase_sources
      (workspace_id, purchase_id, source_kind, source_id, role, linked_by)
    values (p_event.workspace_id, v_id, 'expense_event', p_event.id, 'origin',
            p_event.actor_member_id);
  end if;
  -- The supplier invoice this expense was matched to is evidence of the
  -- same purchase, never a second one.
  insert into public.purchase_sources
    (workspace_id, purchase_id, source_kind, source_id, role, original_hash,
     original_reference, linked_by)
  select i.workspace_id, v_id, 'inbox', i.id, 'evidence', coalesce(i.document_hash, ''),
         left(i.invoice_number, 200), p_event.actor_member_id
    from public.einvoice_inbox i
   where i.workspace_id = p_event.workspace_id and i.matched_event_id = p_event.id
  on conflict (workspace_id, source_kind, source_id) do nothing;
  perform public.purchase_apply_event_state(p_event);
  return v_id;
end;
$function$
