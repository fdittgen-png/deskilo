-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_counter_sell(p_p session_entitlement_products, p_member uuid, p_line uuid, p_units integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date := public.workspace_today(p_p.workspace_id);
begin
  if p_p.legacy ->> 'table' = 'credit_products' then
    insert into public.member_credits
      (workspace_id, member_id, product_id, half_days, purchased_at, expires_at, source, price_cents, vat_rate_id, counter_line_id)
    select c.workspace_id, p_member, c.id, c.half_days, public.business_now(c.workspace_id),
           case when c.validity_months is null then null else public.business_now(c.workspace_id) + make_interval(months => c.validity_months) end,
           'carnet', c.price_cents, c.vat_rate_id, p_line
      from public.credit_products c, generate_series(1, p_units)
     where c.workspace_id = p_p.workspace_id and c.id = (p_p.legacy ->> 'id')::uuid;
  elsif p_p.legacy ->> 'table' = 'packages' then
    insert into public.quota_extensions (workspace_id, member_id, period, half_days, counter_line_id)
    select k.workspace_id, p_member, to_char(v_today, 'YYYY-MM'), k.days * 2, p_line
      from public.packages k, generate_series(1, p_units)
     where k.workspace_id = p_p.workspace_id and k.id = (p_p.legacy ->> 'id')::uuid;
  end if;
end
$function$
