-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.provider_settlement_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_country text, p_tz text, p_currency text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '[]'::jsonb;
  f record;
  po record;
  v_lines jsonb;
  v_grp text;
  v_pct numeric;
  v_vat bigint;
  v_kind text;
  v_kept datemultirange := public.provider_fee_days_kept(p_workspace_id);
begin
  for f in
    select * from public.provider_fees(p_workspace_id, p_from, p_to) x where x.fee_currency = upper(p_currency) order by x.day, x.order_id
  loop
    v_kind := case when f.day <@ v_kept then 'reverse_charge'
                   when not public.workspace_charges_vat_on(p_workspace_id, f.day) then 'vat_free'
                   else coalesce(public.provider_fee_kind_on(p_workspace_id, f.provider, f.day), 'reverse_charge') end;
    -- The standard rate group of the space's country on the day.
    select r.value ->> 'group', (r.value ->> 'percent')::numeric into v_grp, v_pct
      from public.tax_reference r
     where r.domain = 'rate' and r.country = upper(btrim(p_country))
       and r.value ->> 'category' = 'S'
       and r.valid_from <= f.day and (r.valid_to is null or r.valid_to > f.day)
     order by (r.value ->> 'percent')::numeric desc
     limit 1;
    -- On an invoice with VAT the amount the provider keeps contains it; a service from abroad comes without, and the VAT
    -- owed on it is worked out on top.
    v_vat := case when v_kind = 'vat_free' or coalesce(v_grp, '') = '' or coalesce(v_pct, 0) <= 0 then 0
                  when v_kind = 'vat_on_invoice' then round(f.fee_cents * v_pct / (100 + v_pct))
                  else round(f.fee_cents * v_pct / 100) end;
    v_lines := public.posting_line(p_issuer_site_id, 'fees', f.provider, f.day,
                                   f.fee_cents - case when v_kind = 'vat_on_invoice' then v_vat else 0 end, true)
      || public.posting_line(p_issuer_site_id, 'vat_input', v_grp, f.day, v_vat, true);
    if v_kind = 'reverse_charge' then
      v_lines := v_lines || public.posting_line(p_issuer_site_id, 'vat_output', v_grp, f.day, v_vat, false);
    end if;
    v_lines := v_lines || public.posting_line(p_issuer_site_id, 'clearing', f.provider, f.day, f.fee_cents, false);
    v_out := v_out || public.posting_entry('purchases', 'expense', f.day, f.id, f.order_id, f.currency, v_lines);
  end loop;
  for po in
    select p.id, p.provider, p.payout_id, p.currency, p.amount_cents, p.arrival_date
      from public.provider_payouts p
     where p.workspace_id = p_workspace_id and p.status = 'paid' and p.amount_cents > 0
       and p.arrival_date between p_from and p_to
       and upper(p.currency) = upper(p_currency)
     order by p.arrival_date, p.payout_id
  loop
    v_out := v_out || public.posting_entry('bank', 'receipt', po.arrival_date, po.id, po.payout_id, po.currency,
      public.posting_line(p_issuer_site_id, 'bank', null, po.arrival_date, po.amount_cents, true)
      || public.posting_line(p_issuer_site_id, 'clearing', po.provider, po.arrival_date, po.amount_cents, false));
  end loop;
  return v_out;
end;
$function$
