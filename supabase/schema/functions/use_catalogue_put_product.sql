-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_put_product(p_workspace_id uuid, p_legacy jsonb, p_row jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_currency text;
begin
  select coalesce(nullif(w.currency_code, ''), 'EUR') into v_currency from public.workspaces w where w.id = p_workspace_id;
  insert into public.session_entitlement_products as p
    (workspace_id, kind, name, sessions, quota_period, quota, validity_days, price_minor, currency, active,
     unit, validity_rule, validity_months, quota_basis, share_pct, fee_rule, legacy)
  values (p_workspace_id, p_row ->> 'kind', p_row ->> 'name', (p_row ->> 'sessions')::int, p_row ->> 'quota_period',
          null, null, coalesce((p_row ->> 'price_minor')::bigint, 0), v_currency, coalesce((p_row ->> 'active')::boolean, true),
          p_row ->> 'unit', p_row ->> 'validity_rule', (p_row ->> 'validity_months')::int,
          coalesce(p_row ->> 'quota_basis', 'fixed'), (p_row ->> 'share_pct')::int, coalesce(p_row ->> 'fee_rule', 'price'), p_legacy)
  on conflict (workspace_id, (legacy ->> 'table'), (legacy ->> 'id')) where legacy is not null do update
    set name = excluded.name, sessions = excluded.sessions, price_minor = excluded.price_minor, active = excluded.active,
        validity_rule = excluded.validity_rule, validity_months = excluded.validity_months, share_pct = excluded.share_pct,
        revision = p.revision + 1
  returning p.id into v_id;
  return v_id;
end
$function$
