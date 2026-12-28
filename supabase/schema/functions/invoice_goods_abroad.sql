-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_goods_abroad(p_draft standalone_invoice_drafts)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_order uuid := coalesce(p_draft.origin_order_id, p_draft.deposit_order_id);
  v_quote uuid := coalesce(p_draft.origin_quote_id, p_draft.deposit_quote_id);
  v_header jsonb;
  v_lines jsonb := p_draft.lines;
begin
  if v_order is not null then
    -- the confirmed revision, also while a change of it is open
    select r.header, r.lines into v_header, v_lines from public.customer_order_revisions r
     where r.order_id = v_order and r.status = 'confirmed' order by r.revision desc limit 1;
  elsif v_quote is not null then
    select r.header, r.lines into v_header, v_lines from public.customer_quote_revisions r
     where r.quote_id = v_quote and r.status = 'sent'
     order by exists (select 1 from public.customer_quote_decisions d where d.revision_id = r.id) desc, r.revision desc limit 1;
  end if;
  return public.document_goods_abroad(p_draft.workspace_id, p_draft.subject_member_id, v_header, coalesce(v_lines, p_draft.lines),
                                      v_quote, v_order,
                                      -- the number is checked on the day of the invoice, and a deposit has no rule
                                      jsonb_build_object('on_day', true, 'deposit', coalesce(p_draft.deposit_order_id, p_draft.deposit_quote_id) is not null));
end
$function$
