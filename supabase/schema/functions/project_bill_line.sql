-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_bill_line(title text, e project_entries)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
 qty numeric := case when e.kind='Time' then round(e.minutes/60.0,6) else coalesce(e.quantity,1) end;
 minor numeric := power(10, public.currency_minor_digits((select x.currency_code from public.workspaces x where x.id=e.workspace_id)));
 line jsonb := jsonb_build_object('description',title||' · '||e.label,'quantity',qty,'unit',case when e.kind='Time' then 'hour' else coalesce(e.unit,'piece') end);
 net bigint;
 gross bigint;
 rate numeric;
begin
 if e.cost_net is null then return line||jsonb_build_object('gross_cents',round(e.cost*minor*qty)); end if;
 net:=round(e.cost_net*minor*qty);
 rate:=coalesce(
  (select l.tax_rate_percent from public.purchase_lines l
    join public.purchase_documents d on d.workspace_id=l.workspace_id and d.id=l.purchase_id
   where d.workspace_id=e.workspace_id and d.supplier_id=e.supplier and d.kind='bill' and d.state in ('pending','approved')
    and l.tax_rate_percent is not null order by d.created_datetime desc,l.line_no limit 1),
  -- the usual rate of the country, for the VAT the supplier charges: read as it stands, also where the business itself charges none
  public.vat_rate_percent_at((select r.id from public.vat_rates r where r.workspace_id=e.workspace_id and r.is_default and r.active limit 1),e.day));
 if rate is null then return line||jsonb_build_object('gross_cents',net); end if;
 gross:=round(net*(100+rate)/100);
 return line||jsonb_build_object('gross_cents',gross,'net_cents',net,'tax_cents',gross-net,'tax_rate_percent',rate);
end $function$
