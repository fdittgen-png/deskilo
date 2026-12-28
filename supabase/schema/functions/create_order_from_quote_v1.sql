-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_order_from_quote_v1(p_workspace_id uuid, p_quote_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_o public.customer_orders;
  v_new public.customer_order_revisions;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  -- the quote row is the lock: two requests for the same quote meet here
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  select * into v_o from public.customer_orders o where o.origin_quote_id = v_q.id;
  if v_o.id is not null then
    return jsonb_build_object('order_id', v_o.id, 'status', v_o.status, 'replayed', true);
  end if;
  if v_q.status = 'draft' then
    perform public.document_lines_complete(p_workspace_id, (select r.lines from public.customer_quote_revisions r
                                             where r.quote_id = v_q.id and r.status = 'draft'));
  end if;
  if v_q.status <> 'accepted' then
    raise exception 'only an accepted quote becomes an order' using errcode = 'DKQ03';
  end if;
  if exists (select 1 from public.customer_quote_conversions c where c.quote_id = v_q.id)
     or exists (select 1 from public.standalone_invoice_drafts d
                 where d.origin_quote_id = v_q.id and d.status = 'issued') then
    raise exception 'this quote was already invoiced' using errcode = 'DKQ03';
  end if;
  select r.* into v_rev from public.customer_quote_decisions d
    join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = v_q.id;
  insert into public.customer_orders (workspace_id, subject_member_id, origin_quote_id)
  values (p_workspace_id, v_q.subject_member_id, v_q.id)
  returning * into v_o;
  insert into public.customer_order_revisions
    (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, payment_term_profile_id,
     header)
  values (v_o.id, p_workspace_id, 1, public.workspace_today(p_workspace_id),
          -- the quote's day wanted, unless it is already past on the order's date or beyond the limit from it
          (select d from (select public.document_day(v_rev.header ->> 'requested_on') d) x
            where x.d between public.workspace_today(p_workspace_id)
                          and public.document_day_latest(public.workspace_today(p_workspace_id))),
          coalesce(nullif(v_rev.purchase_order, ''), v_rev.buyer_reference), v_rev.notes,
          public.document_lines_past_dropped(public.customer_order_lines_from_quote(v_rev), public.workspace_today(p_workspace_id)),
          v_rev.payment_term_profile_id,
          -- the quote's way of handing over and its addresses as it holds them; a quote that says no way leaves the
          -- order a new document, which takes the business's
          public.document_addresses_set(p_workspace_id, v_q.subject_member_id,
            public.customer_order_header_defaults(p_workspace_id, v_q.subject_member_id)
            || case when v_rev.header ? 'delivery_mode'
                    then jsonb_build_object('delivery_mode', v_rev.header -> 'delivery_mode')
                    else public.document_handover_defaults(p_workspace_id, 'sales') end
            || case when v_rev.header ? 'goods_way'
                    then jsonb_build_object('goods_way', v_rev.header -> 'goods_way') else '{}'::jsonb end
            || case when v_rev.header ? 'buyer_vat_id'
                    then jsonb_build_object('buyer_vat_id', v_rev.header -> 'buyer_vat_id') else '{}'::jsonb end
            || case when v_rev.header ? 'delivery_term'
                    then jsonb_build_object('delivery_term', v_rev.header -> 'delivery_term') else '{}'::jsonb end
            || case when v_rev.header ? 'addresses'
                    then jsonb_build_object('addresses', v_rev.header -> 'addresses') else '{}'::jsonb end
            -- a charge the quote does without does not come back with the first save of its order
            || case when v_rev.header ? 'charges_declined'
                    then jsonb_build_object('charges_declined', v_rev.header -> 'charges_declined') else '{}'::jsonb end
            || jsonb_build_object('currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id))))
  returning * into v_new;
  insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset)
  select p_workspace_id, 'order', d.prefix, d.date_part, d.reset
    from public.number_sequence_defaults('order') d
  on conflict (workspace_id, journal) do nothing;
  return jsonb_build_object('order_id', v_o.id, 'status', v_o.status, 'revision', v_new.revision,
                            'version', v_new.draft_version, 'replayed', false);
end
$function$
