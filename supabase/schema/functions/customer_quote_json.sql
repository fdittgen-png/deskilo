-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_quote_json(q customer_quotes)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'quote_id', q.id, 'subject_id', q.subject_member_id, 'reference', q.reference, 'status', q.status,
    -- an accepted quote that was set aside: when and why; null for every other
    'set_aside', case when q.set_aside_at is not null then jsonb_build_object('at', q.set_aside_at, 'reason', q.set_aside_reason) end,
    -- the deposit that stands on it, null without one
    'deposit', public.quote_deposit_json(q.id),
    -- derived, never stored: an unaccepted offer past its validity on the business clock
    'expired', q.status = 'sent' and not exists (
      select 1 from public.customer_quote_revisions r
       where r.quote_id = q.id and r.status = 'sent' and r.superseded_at is null
         and r.valid_until >= public.workspace_today(q.workspace_id)),
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'issued_on', r.issued_on, 'valid_until', r.valid_until,
        'buyer_reference', r.buyer_reference, 'purchase_order', r.purchase_order, 'notes', r.notes,
        'payment_term_profile_id', r.payment_term_profile_id,
        'header', r.header,
        -- the goods go to another country than the customer's, while the VAT stays the customer's
        'tax_place_warning', public.document_tax_place_warning(r.header, r.lines),
        -- what can be invoiced of its goods and what is missing; a revision that no longer holds asks nothing
        'goods_abroad', case when r.superseded_at is null then
          public.document_goods_abroad(q.workspace_id, q.subject_member_id, r.header, r.lines, q.id, null) end,
        'lines', case when r.status = 'sent' then r.frozen -> 'lines' else r.lines end,
        -- #4996: each line's number by its identity (a sent revision's lines are the frozen ones, which carry none)
        'line_numbers', public.document_line_numbers(r.lines),
        -- where each line's price comes from, its list price and the percentage taken off it
        'line_prices', public.document_line_prices(r.lines),
        -- the address of each line that says its own
        'line_addresses', public.document_line_addresses(r.lines),
        -- what a draft still misses, by the names a refusal uses
        'missing', case when r.status = 'draft' then to_jsonb(public.document_lines_missing(r.workspace_id, r.lines)) else '[]'::jsonb end,
        'totals', case when r.status = 'sent' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'sent_at', r.sent_at, 'superseded', r.superseded_at is not null)
        order by r.revision)
      from public.customer_quote_revisions r where r.quote_id = q.id), '[]'::jsonb),
    'decision', (select jsonb_build_object(
        'decision', d.decision, 'revision', r.revision, 'decided_on', d.decided_on,
        'source', d.source, 'evidence', d.evidence, 'recorded_at', d.recorded_at,
        'recorded_by_issuer', d.recorded_by_issuer)
      from public.customer_quote_decisions d
      join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = q.id),
    'order', (select jsonb_build_object('order_id', o.id, 'reference', o.reference, 'status', o.status)
      from public.customer_orders o where o.origin_quote_id = q.id),
    'conversion', (select jsonb_build_object('invoice_id', c.invoice_id, 'converted_at', c.converted_at)
      from public.customer_quote_conversions c where c.quote_id = q.id));
$function$
