-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_use_word(p_table text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_table in ('invoices', 'standalone_invoice_drafts') then 'invoice'
    when p_table in ('customer_quotes', 'customer_quote_revisions') then 'quote'
    when p_table in ('customer_orders', 'customer_order_revisions') then 'order'
    when p_table = 'freelance_projects' then 'project'
    when p_table ~ '^(stock_|goods_)' then 'stock'
    when p_table ~ '^(purchase_|einvoice_inbox|expense_)' then 'purchase'
    when p_table ~ '^(ledger_|payment_|bank_line_|member_credits|credit_note_refunds|outgoing_payments|counter_)' then 'payment'
    when p_table ~ '^(reservation|session|class_|guest_passes|usage_records)' then 'booking'
    else 'other' end;
$function$
