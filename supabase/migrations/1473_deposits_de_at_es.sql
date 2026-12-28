-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three countries that refused a deposit invoice make one; an app of the last release reads the same documents)
--
-- Deposit invoices in Germany, Austria and Spain.
--
--   * The VAT of a deposit invoice stands in the return on the day its money came in: nothing while it is unpaid, a part on
--     the day of that part. An invoice that is no deposit keeps its day.
--   * After a change of the VAT rate Germany takes the new rate for the whole sale. The sold lines stand whole at it, and the
--     deposit is taken off with its own amount and tax at the old rate, so the group of the old rate comes out below zero.
--   * Austria and Spain have no rule recorded for that: their final invoice is refused, as before.

-- ── 1. the rows ──
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('issuing_gate', 'AT', 'quote_deposit', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'A deposit invoice before the supply, taken off in the final invoice with its tax: UStG 1994 par. 11 (1) no. 1 and 4 (RIS), read 28 Dec 2026', false),
('issuing_gate', 'AT', 'quote_deposit_vat_on_receipt', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'VAT on money received before the supply arises in the period in which it came in: UStG 1994 par. 19 (2) no. 1 a (RIS), read 28 Dec 2026', false),
('issuing_gate', 'DE', 'quote_deposit', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'A deposit invoice before the supply, taken off in the final invoice with its tax: UStG par. 14 (4) no. 6 and (5), https://www.gesetze-im-internet.de/ustg_1980/__14.html, read 28 Dec 2026', false),
('issuing_gate', 'DE', 'quote_deposit_new_rate_whole', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'After a change of the VAT rate the new rate applies to the whole sale, also to the part paid in advance, and the tax on the advance is corrected in the period of the supply: UStG par. 27 (1), https://www.gesetze-im-internet.de/ustg_1980/__27.html, read 28 Dec 2026', false),
('issuing_gate', 'DE', 'quote_deposit_vat_on_receipt', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'VAT on money received before the supply arises in the period in which it came in, goods and services: UStG par. 13 (1) no. 1 a sentence 4, https://www.gesetze-im-internet.de/ustg_1980/__13.html, read 28 Dec 2026', false),
('issuing_gate', 'ES', 'quote_deposit', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'An invoice for an advance, issued through the national channel (F1, or F2 without a tax number): RD 1619/2012 art. 2 (1), 6 (1) i, 7 (1) c and 11, https://www.boe.es/buscar/act.php?id=BOE-A-2012-14696, read 28 Dec 2026', false),
('issuing_gate', 'ES', 'quote_deposit_vat_on_receipt', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'VAT on an advance falls due when it is collected, for the amounts received: Ley 37/1992 art. 75.Dos, https://www.boe.es/buscar/act.php?id=BOE-A-1992-28740, read 28 Dec 2026', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- Whether the VAT of a deposit invoice of a seller in [p_country] falls due with its money and not with the invoice. The row
-- has one meaning on every day, so an invoice of any date is read by it.
create function public.deposit_vat_on_receipt(p_country text)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce((select (t.value ->> 'supported')::boolean
                     from public.tax_reference t
                    where t.domain = 'issuing_gate' and t.key = 'quote_deposit_vat_on_receipt'
                      and t.country = upper(btrim(coalesce(p_country, '')))
                    order by t.valid_from desc limit 1), false)
$fn$;

-- Whether the VAT rate of the supply applies to the whole sale in the country of the business, also to what was paid in advance
-- at another rate. The opposite of deposit_rate_kept; a country has one of the two, or none and refuses.
create function public.deposit_new_rate_whole(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce((select (t.value ->> 'supported')::boolean
                     from public.workspaces w
                     join public.tax_reference t
                       on t.domain = 'issuing_gate' and t.key = 'quote_deposit_new_rate_whole'
                      and t.country = upper(btrim(coalesce(w.country_code, '')))
                      and t.valid_from <= public.workspace_today(w.id)
                      and (t.valid_to is null or t.valid_to > public.workspace_today(w.id))
                    where w.id = p_workspace_id
                    order by t.valid_from desc limit 1), false)
$fn$;

revoke execute on function public.deposit_vat_on_receipt(text) from public, anon, authenticated;
revoke execute on function public.deposit_new_rate_whole(uuid) from public, anon, authenticated;

-- ── 2. the functions that learn it ──
-- replaces `p_old` where it stands exactly once, else null
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- Restates the function [p_function] with [p_old] replaced by [p_new]; an anchor that is not there exactly once stops the file.
create or replace function pg_temp.patch(p_function text, p_old text, p_new text) returns void language plpgsql as $fn$
declare
  v text := pg_temp.anchor_replace(pg_get_functiondef(p_function::regprocedure), p_old, p_new);
begin
  if v is null then raise exception '%: its anchor is not there exactly once', p_function using errcode = 'DK409'; end if;
  execute v;
end
$fn$;

select pg_temp.patch('public.vat_return_parts(uuid,date,date)', $a$    -- paymentsOf: the instalments recorded one by one, capped at the$a$,
  $a$    -- a deposit that was asked is dated by its money alone, its credit note by the refund: a cash rule's last day is counted
    -- from a supply, and there was none yet
    if exists (select 1 from jsonb_array_elements(inv.lines) l where l #>> '{commercial,deposit,role}' = 'asked')
       and public.deposit_vat_on_receipt(coalesce(nullif(inv.legal_snapshot ->> 'seller_country', ''), v_country)) then
      v_rule := 'receipt';
      v_backstop := 'none';
    end if;

    -- paymentsOf: the instalments recorded one by one, capped at the$a$);

-- where the new rate applies to the whole sale there is no pair of lines: the answer names the lines of the deposits whose
-- rate changed, once deposit_shares found that none is higher than what it was paid for
select pg_temp.patch('public.deposit_rate_pairs(public.standalone_invoice_drafts,jsonb,jsonb,text)', $a$or not public.deposit_rate_kept(v_ws.id) then
    return '[]'::jsonb;$a$, $a$or not public.deposit_rate_kept(v_ws.id) then
    if public.deposit_new_rate_whole(v_ws.id) and exists (select 1 from jsonb_array_elements(v_shares) s where (s ->> 'changed')::boolean) then
      if exists (select 1 from jsonb_array_elements(v_shares) s where (s ->> 'rest')::bigint > 0) then return null; end if;
      return jsonb_build_object('corrected', (select jsonb_agg(v_deposits -> ((s ->> 'o')::int - 1) #> '{l,commercial,line_id}')
                                                from jsonb_array_elements(v_shares) s where (s ->> 'changed')::boolean));
    end if;
    return '[]'::jsonb;$a$);
select pg_temp.patch('public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts,jsonb,text)', $a$  v_pairs jsonb;
$a$, $a$  v_pairs jsonb;
  v_corrected jsonb := '[]'::jsonb; -- the lines that take off a deposit of another rate where the new one applies to the whole sale
$a$);
select pg_temp.patch('public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts,jsonb,text)', $a$    v_lines := v_pairs || v_lines;$a$,
  $a$    if jsonb_typeof(v_pairs) = 'object' then
      v_corrected := v_pairs -> 'corrected';
      -- the sale became cheaper than what was paid for it: that is money to give back, not an invoice
      if (select sum((l #>> '{commercial,amounts,gross_minor}')::bigint) from jsonb_array_elements(p_lines || v_lines) l) < 0 then
        return '{"lines": [], "missing": ["deposit_exceeds"]}'::jsonb;
      end if;
    else
      v_lines := v_pairs || v_lines;
    end if;$a$);
select pg_temp.patch('public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts,jsonb,text)', $a$from jsonb_array_elements(p_lines || v_lines) l
        group by$a$, $a$from jsonb_array_elements(p_lines || v_lines) l
        -- the group of an old rate comes out below zero there, by exactly the deposit it takes off
        where not v_corrected @> jsonb_build_array(coalesce(l #> '{commercial,line_id}', 'null'::jsonb))
        group by$a$);

-- ── 3. the day of the money ──
-- A payment of such a deposit invoice counts on the day the money came in, however it was assigned: the return, the books and
-- the app date the tax by `matched_at`. Where the books of that day are closed it stays in the open period.
create function public.deposit_payment_day()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_at timestamptz;
begin
  select (le.occurred_on + time '12:00') at time zone coalesce(nullif(w.timezone, ''), 'UTC') into v_at
    from public.invoices i
    join public.workspaces w on w.id = i.workspace_id
    join public.ledger_entries le on le.id = new.payment_ledger_id
   where i.id = new.invoice_id and le.occurred_on < public.workspace_today(w.id)
     and public.deposit_vat_on_receipt(coalesce(nullif(i.legal_snapshot ->> 'seller_country', ''), w.country_code))
     and exists (select 1 from jsonb_array_elements(i.lines) l where l #>> '{commercial,deposit,role}' = 'asked')
     and not public.book_period_closed(w.id, le.occurred_on);
  new.matched_at := coalesce(v_at, new.matched_at);
  return new;
end
$fn$;
revoke execute on function public.deposit_payment_day() from public, anon, authenticated;
create trigger invoice_match_payments_deposit_day before insert on public.invoice_match_payments
  for each row execute function public.deposit_payment_day();

-- ── 4. the day on the document ──
-- A deposit invoice made from money that came in before its day names that day on its lines, where the documents, the
-- electronic invoice and the national records read it. A deposit asked first has no such day.
select pg_temp.patch('public.order_deposit_issue(public.customer_orders,public.members,bigint,uuid,date)',
  $a$public.order_deposit_draft_lines(p_order, v_id, null, p_amount) -> 'lines', p_order.id)$a$,
  $a$(select jsonb_agg(case when p_day < v_today then jsonb_set(l, '{deposit,received_on}', to_jsonb(p_day)) else l end order by o)
             from jsonb_array_elements(public.order_deposit_draft_lines(p_order, v_id, null, p_amount) -> 'lines') with ordinality x (l, o)), p_order.id)$a$);
select pg_temp.patch('public.standalone_invoice_issue_core(uuid,public.members,public.standalone_invoice_drafts)',
  $a$'charges', v_in #>> '{deposit,charges}')$a$, $a$'charges', v_in #>> '{deposit,charges}', 'received_on', v_in #>> '{deposit,received_on}')$a$);

select public.set_deskilo_schema_version(1473);
