-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_input_left_out_v1(p_workspace_id uuid, p_start date, p_end date)
 RETURNS TABLE(purchase_id uuid, reason text, kind text, number text, supplier text, day date, tax_cents bigint, currency text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
declare
  v_on boolean;
begin
  perform public.command_actor(p_workspace_id, 'viewFinances', null, 'you may not read the books');
  if p_start is null or p_end is null or p_end < p_start then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  v_on := public.feature_effective(p_workspace_id, 'inputVat');
  return query
    with named as (
      select t.purchase_id, t.day, t.tax_cents,
             case when not v_on then 'input_vat_off' else coalesce(t.reason, case when not t.dated then 'no_date' end) end as reason
        from public.purchase_tax_lines(p_workspace_id) t
    ), bills as (
      select n.purchase_id, n.reason, n.day, sum(n.tax_cents)::bigint as tax_cents
        from named n where n.reason is not null group by n.purchase_id, n.reason, n.day
    )
    select b.purchase_id, b.reason, d.kind, d.original_reference,
           coalesce(nullif(d.supplier_snapshot ->> 'name', ''), s.name, ''), b.day, b.tax_cents, d.currency
      from bills b
      join public.purchase_documents d on d.id = b.purchase_id
      left join public.suppliers s on s.workspace_id = d.workspace_id and s.id = d.supplier_id
     where b.day between p_start and p_end
        or (b.reason in ('no_rate', 'no_share', 'tax_not_rate', 'no_exchange_rate') and b.day < p_start
            and exists (select 1 from public.vat_declarations v
                         where v.workspace_id = p_workspace_id and v.status = 'filed' and v.period_end < p_start
                           and b.day between v.period_start and v.period_end))
     order by b.day, d.original_reference, b.purchase_id;
end;
$function$
