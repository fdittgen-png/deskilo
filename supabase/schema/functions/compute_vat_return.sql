-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.compute_vat_return(p_workspace uuid, p_start date, p_end date)
 RETURNS TABLE(direction text, percent numeric, category text, tax_point date, credit_note boolean, correction boolean, corrects uuid, gross_cents bigint, net_cents bigint, vat_cents bigint, invoice_count integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
begin
  if p_workspace is null or not exists (
       select 1 from public.workspaces_permitting(array['viewFinances']) w
        where w = p_workspace) then
    raise exception 'not allowed to read this workspace''s VAT';
  end if;
  if p_start is null or p_end is null or p_end < p_start then
    raise exception 'invalid period';
  end if;
  return query
    select a.direction, a.percent, a.category, a.tax_point, a.credit_note,
           a.correction, a.corrects,
           sum(a.gross_cents)::bigint, sum(a.net_cents)::bigint,
           (sum(a.gross_cents) - sum(a.net_cents))::bigint,
           count(distinct a.invoice_id)::int
      from public.vat_return_lines(p_workspace, p_start, p_end) a
     group by a.direction, a.percent, a.category, a.tax_point, a.credit_note,
              a.correction, a.corrects
     order by a.direction desc, a.correction, a.percent desc, a.category,
              a.tax_point, a.credit_note, a.corrects;
end;
$function$
