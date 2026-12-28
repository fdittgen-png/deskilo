-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a country that refused every deposit invoice makes one for money received; an app of the last release reads the same documents)
--
-- Deposit invoices in Spain, for money that has come in.
--
--   * A payment on a confirmed order gets its deposit invoice there, one for each payment.
--   * An invoice that asks for a deposit before the money comes stays refused, on a quote and on an order: the tax agency's
--     answers describe that case only for works of public bodies and for continuing supplies.
--   * Which of the two a country has is a row of the reference: `quote_deposit` says both, `order_deposit_received` the second alone.

-- ── 1. the row ──
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('issuing_gate', 'ES', 'order_deposit_received', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'A deposit invoice for money received on an order, one for each payment; asking for a deposit before the money is not covered. The VAT on an advance falls due when it is collected: Ley 37/1992 art. 75.Dos, https://www.boe.es/buscar/act.php?id=BOE-A-1992-28740 ; the period is the one in which it falls due: AEAT, Preguntas frecuentes SII (version 1.1) of 25 Nov 2026, answer 3.12, https://sede.agenciatributaria.gob.es/static_files/Sede/Procedimiento_ayuda/G417/FicherosSuministros/V_1_1/FaqGral/FAQs%20SII%2025_11_2026.pdf, read 28 Dec 2026', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- Whether money received on an order gets a deposit invoice in the country of the business [p_workspace_id]: where a deposit
-- may be asked, and where the reference says that only money received gets one.
create function public.received_deposit_supported(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.quote_deposit_supported(p_workspace_id)
      or coalesce((select (t.value ->> 'supported')::boolean
                     from public.workspaces w
                     join public.tax_reference t
                       on t.domain = 'issuing_gate' and t.key = 'order_deposit_received'
                      and t.country = upper(btrim(coalesce(w.country_code, '')))
                      and t.valid_from <= public.workspace_today(w.id)
                      and (t.valid_to is null or t.valid_to > public.workspace_today(w.id))
                    where w.id = p_workspace_id
                    order by t.valid_from desc limit 1), false)
$fn$;
revoke execute on function public.received_deposit_supported(uuid) from public, anon, authenticated;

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

-- money that is recorded on an order
select pg_temp.patch('public.order_deposit_applies(public.customer_orders)',
  'public.quote_deposit_supported(p_order.workspace_id)', 'public.received_deposit_supported(p_order.workspace_id)');
select pg_temp.patch('public.order_deposit_none_reason(uuid,date)',
  'public.quote_deposit_supported(w.id)', 'public.received_deposit_supported(w.id)');

-- a deposit that is asked: the refusal says whether money received would get its invoice
select pg_temp.patch('public.order_deposit_order(uuid,uuid)',
  $a$jsonb_build_object('reason', 'country', $a$,
  $a$jsonb_build_object('reason', case when public.received_deposit_supported(p_workspace_id) then 'received_only' else 'country' end, $a$);
select pg_temp.patch('public.quote_deposit_quote(uuid,uuid)',
  $a$jsonb_build_object('reason', 'country', $a$,
  $a$jsonb_build_object('reason', case when public.received_deposit_supported(p_workspace_id) then 'received_only' else 'country' end, $a$);

select public.set_deskilo_schema_version(1478);
