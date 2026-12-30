-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.buy_package(p_workspace_id uuid, p_package_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_pkg public.packages;
  v_day date;
  v_period text;
  v_ext_id uuid;
  v_vat numeric;
  v_bill text;
  v_unit int;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  select * into v_member from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_member.id is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  if coalesce(v_member.overage_policy, 'blocked') <> 'package' then
    raise exception 'member is not on the package plan' using errcode = 'DKN02';
  end if;

  select * into v_pkg from public.packages
    where id = p_package_id and workspace_id = p_workspace_id and active;
  if v_pkg.id is null then raise exception 'unknown or inactive package' using errcode = 'DKN02'; end if;

  -- #744 — the member's negotiated package price, the catalogue otherwise.
  v_unit := coalesce(public.negotiated_item_price(v_member.id, 'packages', v_pkg.id),
                     v_pkg.price_cents);
  v_day := public.workspace_today(p_workspace_id);
  v_period := to_char(v_day, 'YYYY-MM');

  if v_unit <= 0 then
    perform public.refuse('DKG11', '{"field": "price", "reason": "package_no_price"}'::jsonb,
                          'a package without a price is not bought');
  end if;
  insert into public.quota_extensions
    (workspace_id, member_id, period, half_days)
  values (p_workspace_id, v_member.id, v_period, v_pkg.days * 2)
  returning id into v_ext_id;

  if public.workspace_charges_vat(p_workspace_id) then
    select coalesce(
        public.vat_rate_percent_at(v_pkg.vat_rate_id, v_day),
        public.workspace_default_vat_percent(p_workspace_id, v_day))
      into v_vat;
  else
    v_vat := 0;
  end if;

  -- the half-days are of this month; what they cost goes onto the first bill that is still to come
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  v_bill := public.member_open_charge_period(v_member.id, v_period);
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description,
     period, vat_percent, occurred_on, text_facts)
  values (
    p_workspace_id, v_member.id, 'charge', 'package', v_unit,
    v_pkg.name || ' (' || v_pkg.days || 'd)', v_bill, v_vat,
    case when v_bill <> v_period then v_day end,
    case when v_bill <> v_period then public.charge_day_facts(v_pkg.name || ' (' || v_pkg.days || 'd)', v_day) end
  );

  return v_ext_id;
end;
$function$
