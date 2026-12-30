-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sell_credit(p_workspace_id uuid, p_member_id uuid, p_product_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_product public.credit_products;
  v_day date;
  v_period text;
  v_vat numeric;
  v_bill text;
  v_ledger uuid;
  v_credit uuid;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'only someone who issues invoices sells a carnet' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'placeBooking') then
    raise exception 'place booking is off in this workspace' using errcode = '55000';
  end if;
  if not public.feature_effective(p_workspace_id, 'carnets') then
    raise exception 'carnets are off in this workspace' using errcode = 'DKN02';
  end if;
  select * into v_member from public.members
   where id = p_member_id and workspace_id = p_workspace_id and status = 'active';
  if v_member.id is null then
    raise exception 'not an active member of this workspace' using errcode = 'DKN02';
  end if;
  select * into v_product from public.credit_products
   where id = p_product_id and workspace_id = p_workspace_id and active;
  if v_product.id is null then
    raise exception 'unknown or inactive carnet' using errcode = 'DKN02';
  end if;

  v_day := public.workspace_today(p_workspace_id);
  v_period := to_char(v_day, 'YYYY-MM');
  if public.workspace_charges_vat(p_workspace_id) then
    select coalesce(public.vat_rate_percent_at(v_product.vat_rate_id, v_day),
                    public.workspace_default_vat_percent(p_workspace_id, v_day))
      into v_vat;
  else
    v_vat := 0;
  end if;

  -- a carnet at 0.00 leaves no charge on the account
  if v_product.price_cents > 0 then
    -- a bill being made is waited for: this stands on it or on the next
    perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
    v_bill := public.member_open_charge_period(p_member_id, v_period);
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, vat_percent, occurred_on, text_facts)
    values (p_workspace_id, p_member_id, 'charge', 'package', v_product.price_cents,
            v_product.name, v_bill, v_vat,
            case when v_bill <> v_period then v_day end,
            case when v_bill <> v_period then public.charge_day_facts(v_product.name, v_day) end)
    returning id into v_ledger;
  end if;

  insert into public.member_credits
    (workspace_id, member_id, product_id, half_days, purchased_at, expires_at,
     source, price_cents, vat_rate_id, ledger_entry_id)
  values (p_workspace_id, p_member_id, v_product.id, v_product.half_days, public.business_now(p_workspace_id),
          case when v_product.validity_months is null then null
               else public.business_now(p_workspace_id) + make_interval(months => v_product.validity_months) end,
          'carnet', v_product.price_cents, v_product.vat_rate_id, v_ledger)
  returning id into v_credit;
  return v_credit;
end $function$
