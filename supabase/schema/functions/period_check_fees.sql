-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.period_check_fees(p_section jsonb, p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_kept datemultirange := public.provider_fee_days_kept(p_workspace_id);
  v_fees jsonb;
begin
  if not public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id) then return p_section; end if;
  with fees as materialized (
    select f.*, f.fee_currency = upper(w.currency_code) as posted, f.day <@ v_kept as kept,
           public.provider_fee_kind_on(p_workspace_id, f.provider, f.day) as kind,
           public.workspace_charges_vat_on(p_workspace_id, f.day) as charges_vat
      from public.provider_fees(p_workspace_id, p_from, p_to) f join public.workspaces w on w.id = p_workspace_id
  ), named (rank, reason, provider, currency, cents, documents) as (
    select 1, 'fee_other_currency', f.provider, f.fee_currency, sum(f.fee_cents), count(*) from fees f where not f.posted group by 3, 4
    union all
    select 2, 'fee_kind_missing', f.provider, f.fee_currency, sum(f.fee_cents), count(*) from fees f
     where f.posted and not f.kept and f.kind is null group by 3, 4
    union all
    select 3, 'fee_vat_to_check', null, f.fee_currency, sum(f.fee_cents), count(*) from fees f
     where not f.charges_vat and coalesce(f.kind, 'reverse_charge') = 'reverse_charge' group by 4
  )
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('reason', n.reason, 'provider', n.provider, 'currency', n.currency,
                                                        'amount_cents', n.cents, 'documents', n.documents))
                   order by n.rank, n.provider, n.currency)
    into v_fees from named n;
  return p_section || case when v_fees is null then '{}'::jsonb else jsonb_build_object('fees', v_fees) end;
end;
$function$
