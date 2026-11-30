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
begin
  for f in
    select pi.id, pi.provider, pi.order_id, pi.currency, pi.provider_fee_cents as fee,
           coalesce(le.occurred_on, (le.created_at at time zone coalesce(nullif(p_tz, ''), 'UTC'))::date) as day
      from public.payment_intents pi
      join public.ledger_entries le on le.id = pi.ledger_entry_id
     where pi.workspace_id = p_workspace_id and pi.status in ('captured', 'reversed')
       and pi.provider_fee_cents is not null and pi.provider_fee_cents > 0
       and upper(pi.provider_fee_currency) = upper(p_currency)
       and coalesce(le.occurred_on, (le.created_at at time zone coalesce(nullif(p_tz, ''), 'UTC'))::date) between p_from and p_to
     order by 6, pi.order_id
  loop
    v_lines := public.posting_line(p_issuer_site_id, 'fees', f.provider, f.day, f.fee, true);
    -- Reverse charge: the standard rate group of the space's country on the day.
    select r.value ->> 'group', (r.value ->> 'percent')::numeric into v_grp, v_pct
      from public.tax_reference r
     where r.domain = 'rate' and r.country = upper(btrim(p_country))
       and r.value ->> 'category' = 'S'
       and r.valid_from <= f.day and (r.valid_to is null or r.valid_to > f.day)
     order by (r.value ->> 'percent')::numeric desc
     limit 1;
    if v_grp is not null and v_grp <> '' and v_pct is not null and v_pct > 0 then
      v_vat := round(f.fee * v_pct / 100);
      v_lines := v_lines
        || public.posting_line(p_issuer_site_id, 'vat_input', v_grp, f.day, v_vat, true)
        || public.posting_line(p_issuer_site_id, 'vat_output', v_grp, f.day, v_vat, false);
    end if;
    v_lines := v_lines || public.posting_line(p_issuer_site_id, 'clearing', f.provider, f.day, f.fee, false);
    v_out := v_out || public.posting_entry('purchases', 'expense', f.day, f.id, f.order_id, upper(f.currency), v_lines);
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
