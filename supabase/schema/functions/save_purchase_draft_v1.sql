-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_purchase_draft_v1(p_workspace_id uuid, p_request_id uuid, p_expected_revision integer, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_id uuid := nullif(p_payload ->> 'purchase_id', '')::uuid;
  v_kind text;
  v_doc public.purchase_documents;
  v_ws public.workspaces;
  v_supplier uuid := nullif(p_payload ->> 'supplier_id', '')::uuid;
  v_payer text;
  v_payer_member uuid;
  v_manager boolean;
  v_currency text;
  v_original uuid := nullif(p_payload ->> 'original_document_id', '')::uuid;
  v_result jsonb;
  v_cat_given text := nullif(btrim(coalesce(p_payload ->> 'category', '')), '');
  v_cat_id uuid;
  v_cat_text text;
  -- #5201: the bank debit a new bill is recorded from.
  v_source_line uuid := nullif(p_payload ->> 'source_bank_line_id', '')::uuid;
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = 'DKN01'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  if not public.feature_effective(p_workspace_id, 'purchases') then
    raise exception 'purchases are switched off in this space' using errcode = '0A000';
  end if;
  v_digest := md5(auth.uid()::text || coalesce(p_expected_revision, 0)::text || p_payload::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'save', v_digest);
  if v_done is not null then return v_done; end if;

  select * into v_ws from public.workspaces where id = p_workspace_id;
  v_manager := public.has_permission(p_workspace_id, 'managePurchases');
  v_kind := coalesce(nullif(p_payload ->> 'kind', ''), 'member_receipt');
  if v_kind not in ('bill', 'credit_note', 'member_receipt') then
    perform public.refuse('DKG11', '{"field": "kind", "reason": "unknown"}'::jsonb, 'unknown purchase kind');
  end if;
  if v_kind <> 'member_receipt' and not v_manager then
    raise exception 'not allowed to capture supplier bills' using errcode = 'DKN01';
  end if;
  v_currency := upper(coalesce(nullif(p_payload ->> 'currency', ''), v_ws.currency_code));
  if v_currency !~ '^[A-Z]{3}$' then perform public.refuse('DKG11', '{"field": "currency", "reason": "malformed"}'::jsonb, 'a currency is three capital letters'); end if;
  if v_currency <> v_ws.currency_code
     and (v_kind = 'member_receipt'
          or not public.feature_effective(p_workspace_id, 'foreignCurrencyPurchases')) then
    perform public.refuse('DKG11', '{"field": "currency", "reason": "not_of_the_space"}'::jsonb, 'a purchase is in the currency of the space');
  end if;
  if v_supplier is not null and not exists (
       select 1 from public.suppliers s
        where s.id = v_supplier and s.workspace_id = p_workspace_id and s.status = 'active') then
    perform public.refuse('DKG11', '{"field": "supplier_id", "reason": "unknown"}'::jsonb, 'unknown supplier');
  end if;
  if v_original is not null and (v_kind <> 'credit_note' or not exists (
       select 1 from public.purchase_documents o
        where o.id = v_original and o.workspace_id = p_workspace_id and o.kind = 'bill')) then
    perform public.refuse('DKG11', '{"field": "original_document_id", "reason": "unknown"}'::jsonb, 'a credit note reverses a bill of this space');
  end if;
  if v_original is not null and not exists (
       select 1 from public.purchase_documents o where o.id = v_original and o.currency = v_currency) then
    perform public.refuse('DKG11', '{"field": "currency", "reason": "not_of_the_bill"}'::jsonb, 'a credit note is in the currency of its bill');
  end if;
  if v_kind = 'member_receipt' then
    v_payer := 'member';
    v_payer_member := v_me;
  else
    v_payer := coalesce(nullif(p_payload ->> 'payer_kind', ''), 'unpaid');
    if v_payer not in ('workspace', 'member', 'unpaid') then perform public.refuse('DKG11', '{"field": "payer_kind", "reason": "unknown"}'::jsonb, 'unknown payer'); end if;
    v_payer_member := case when v_payer = 'member'
      then nullif(p_payload ->> 'payer_member_id', '')::uuid end;
    if v_payer = 'member' and not exists (
         select 1 from public.members m
          where m.id = v_payer_member and m.workspace_id = p_workspace_id) then
      perform public.refuse('DKG11', '{"field": "payer_member_id", "reason": "unknown"}'::jsonb, 'unknown payer member');
    end if;
  end if;

  if v_id is null then
    if coalesce(p_expected_revision, 0) <> 0 then
      raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', 0)::text;
    end if;
    -- #5201: an open debit of this space with something left, which no other live bill names.
    if v_source_line is not null then
      -- The gate of the other bank writes: no assistant's token, the bank import on, and the right to read it.
      if public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'bankImport')
         or not (public.bank_statement_reader(p_workspace_id)
                 or public.has_permission(p_workspace_id, 'recordOutgoingPayments')) then
        raise exception 'you may not read the bank statements' using errcode = 'DKN01';
      end if;
      if v_kind <> 'bill' or not exists (
           select 1 from public.bank_statement_lines l
            where l.id = v_source_line and l.workspace_id = p_workspace_id and l.amount_cents < 0
              and l.state = 'open' and l.invoice_id is null and public.bank_line_left_cents(l) > 0) then
        raise exception 'a bill is recorded from an open debit of this space''s bank' using errcode = 'DKB02';
      end if;
      if exists (select 1 from public.purchase_documents d
                  where d.workspace_id = p_workspace_id and d.source_bank_line_id = v_source_line
                    and d.state not in ('rejected', 'cancelled')) then
        raise exception 'this bank movement already has a bill' using errcode = 'DKB01';
      end if;
    end if;
    -- #4512: a category named by identity or by its code is one of the business's own; none is a draft not yet categorised
    if nullif(p_payload ->> 'category_id', '') is not null or v_cat_given is not null then
      select r.category_id, r.snapshot into v_cat_id, v_cat_text
        from public.expense_category_resolve(p_workspace_id, nullif(p_payload ->> 'category_id', '')::uuid, v_cat_given, null) r;
    end if;
    insert into public.purchase_documents
      (workspace_id, kind, currency, category, category_id, supplier_id, original_reference, original_date,
       received_on, service_from, service_to, due_on, submitter_member_id, payer_kind,
       payer_member_id, original_document_id, source_bank_line_id)
    values
      (p_workspace_id, v_kind, v_currency, coalesce(v_cat_text, ''), v_cat_id,
       v_supplier, left(coalesce(p_payload ->> 'original_reference', ''), 200),
       nullif(p_payload ->> 'original_date', '')::date, nullif(p_payload ->> 'received_on', '')::date,
       nullif(p_payload ->> 'service_from', '')::date, nullif(p_payload ->> 'service_to', '')::date,
       nullif(p_payload ->> 'due_on', '')::date, v_me, v_payer, v_payer_member, v_original, v_source_line)
    returning * into v_doc;
  else
    select * into v_doc from public.purchase_documents
     where id = v_id and workspace_id = p_workspace_id for update;
    if v_doc.id is null then
      perform public.refuse('DKG11', '{"field": "purchase", "reason": "unknown"}'::jsonb, 'unknown purchase');
    end if;
    if v_doc.kind = 'member_receipt' and v_doc.submitter_member_id <> v_me then
      raise exception 'not your purchase' using errcode = 'DKN01';
    end if;
    if v_doc.kind <> 'member_receipt' and not v_manager then
      raise exception 'not allowed to capture supplier bills' using errcode = 'DKN01';
    end if;
    if v_doc.kind <> v_kind then perform public.refuse('DKG11', '{"field": "kind", "reason": "changed"}'::jsonb, 'the kind of a purchase does not change'); end if;
    if v_doc.state <> 'draft' then
      perform public.refuse('DKD01', jsonb_build_object('state', v_doc.state), 'only a draft can be edited');
    end if;
    if v_doc.revision <> coalesce(p_expected_revision, 0) then
      raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', v_doc.revision)::text;
    end if;
    if nullif(p_payload ->> 'category_id', '') is not null or v_cat_given is not null then
      -- the draft keeps a category retired since; a new pick is an active one
      select r.category_id, r.snapshot into v_cat_id, v_cat_text
        from public.expense_category_resolve(p_workspace_id, nullif(p_payload ->> 'category_id', '')::uuid, v_cat_given, v_doc.category_id) r;
    end if;
    update public.purchase_documents set
        revision = revision + 1,
        currency = v_currency,
        category = coalesce(v_cat_text, ''),
        category_id = v_cat_id,
        supplier_id = v_supplier,
        original_reference = left(coalesce(p_payload ->> 'original_reference', ''), 200),
        original_date = nullif(p_payload ->> 'original_date', '')::date,
        received_on = case when p_payload ? 'received_on' then nullif(p_payload ->> 'received_on', '')::date else received_on end,
        service_from = case when p_payload ? 'service_from' then nullif(p_payload ->> 'service_from', '')::date else service_from end,
        service_to = case when p_payload ? 'service_to' then nullif(p_payload ->> 'service_to', '')::date else service_to end,
        due_on = nullif(p_payload ->> 'due_on', '')::date,
        payer_kind = case when p_payload ? 'payer_kind' then v_payer else payer_kind end,
        payer_member_id = case when p_payload ? 'payer_kind' then v_payer_member else payer_member_id end,
        original_document_id = v_original
      where id = v_doc.id
      returning * into v_doc;
  end if;
  perform public.purchase_write_lines(p_workspace_id, v_doc.id, p_payload -> 'lines');
  -- The rate goes with the currency: back in the space's currency, a draft
  -- keeps none.
  if v_currency = v_ws.currency_code then
    delete from public.document_exchange_rates x
     where x.workspace_id = p_workspace_id and x.document_kind = 'purchase' and x.document_id = v_doc.id;
  elsif jsonb_typeof(p_payload -> 'exchange_rate') = 'object' then
    perform public.purchase_exchange_rate_write(p_workspace_id, v_doc.id, v_me, p_payload -> 'exchange_rate');
  else
    delete from public.document_exchange_rates x
     where x.workspace_id = p_workspace_id and x.document_kind = 'purchase'
       and x.document_id = v_doc.id and x.currency <> v_currency;
  end if;
  v_result := jsonb_build_object('purchase_id', v_doc.id, 'revision', v_doc.revision,
                                 'state', v_doc.state);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'save', v_digest, v_result);
end;
$function$
