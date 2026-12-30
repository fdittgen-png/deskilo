-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_overdue_receivables(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_overview_scope(
    p_workspace_id, 'sales.overdue_receivables', p_from, p_to);
  v_currency text := v_scope ->> 'currency';
  v_amount bigint; v_count int; v_unknown int; v_held int; v_mixed boolean;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  with states as (
    select s.state
      from public.invoices i
      cross join lateral public.invoice_dunning_state_core(i.id, public.business_now(p_workspace_id)) s(state)
     where i.workspace_id = p_workspace_id and i.voided_at is null
       and i.settled_by_invoice_id is null and i.total_cents > 0
  )
  select coalesce(sum((state ->> 'collectible_cents')::bigint) filter (
           where state ->> 'phase' = 'overdue' and state ->> 'hold' is null), 0),
         count(*) filter (where state ->> 'phase' = 'overdue' and state ->> 'hold' is null),
         count(*) filter (where state ->> 'phase' = 'unknown_maturity'),
         count(*) filter (where state ->> 'phase' = 'overdue' and state ->> 'hold' is not null),
         coalesce(bool_or(state ->> 'phase' = 'overdue'
                          and upper(state ->> 'currency') <> v_currency), false)
    into v_amount, v_count, v_unknown, v_held, v_mixed
    from states;
  if v_mixed then
    v_quality := v_quality || 'unavailable'::text;
    v_reasons := v_reasons || 'currency_mix'::text;
  end if;
  if not (v_scope ->> 'current')::boolean then
    v_quality := v_quality || 'not_recorded'::text;
    v_reasons := v_reasons || 'current_state'::text;
  end if;
  return jsonb_build_object(
    'kpi', 'sales.overdue_receivables', 'version', 1,
    'from', p_from, 'to', p_to, 'currency', v_currency,
    'value', case when v_mixed then null else v_amount::text end,
    'count', v_count, 'unknown_due_count', v_unknown, 'held_count', v_held,
    'quality', to_jsonb(v_quality), 'reasons', to_jsonb(v_reasons),
    'computed_at', public.business_now(p_workspace_id));
end
$function$
