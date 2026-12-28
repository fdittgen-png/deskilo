-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_kept_by(p_credit invoices)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_final public.invoices;
  v_deposit public.invoices;
  v_number text;
begin
  if p_credit.credit_of_invoice_id is null then return null; end if;
  v_number := public.deposit_deducted_by(p_credit.credit_of_invoice_id);
  if v_number is not null then return v_number; end if;
  select * into v_final from public.invoices i where i.id = p_credit.credit_of_invoice_id;
  for v_deposit in
    select i.* from public.invoices i
     where i.workspace_id = p_credit.workspace_id
       and i.id in (select (l #>> '{commercial,deposit,invoice_id}')::uuid from jsonb_array_elements(p_credit.lines) l
                     where l #>> '{commercial,deposit,role}' = 'deducted') loop
    if v_deposit.voided_at is not null then return v_deposit.number; end if;
    v_number := public.deposit_deducted_by(v_deposit.id, v_final.id);
    if v_number is not null then return v_number; end if;
    -- a credit note from before the final invoice is in its line already, so what is left is compared, not whether one exists
    if v_deposit.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
                                          where c.workspace_id = v_deposit.workspace_id and c.credit_of_invoice_id = v_deposit.id
                                            and c.voided_at is null), 0)
       <> (select -sum((l ->> 'amount_cents')::bigint) from jsonb_array_elements(v_final.lines) l
            where l #>> '{commercial,deposit,invoice_id}' = v_deposit.id::text and l #>> '{commercial,deposit,role}' = 'deducted') then
      return coalesce((select c.number from public.invoices c
                        where c.workspace_id = v_deposit.workspace_id and c.credit_of_invoice_id = v_deposit.id and c.voided_at is null
                        order by c.issued_at desc limit 1), v_deposit.number);
    end if;
  end loop;
  if exists (select 1 from jsonb_array_elements(p_credit.lines) l where l #>> '{commercial,deposit,role}' = 'deducted')
     and exists (
       select 1 from (
         select l from jsonb_array_elements(v_final.lines) l
         union all
         select l from public.invoices n cross join lateral jsonb_array_elements(n.lines) l
          where n.workspace_id = v_final.workspace_id and n.credit_of_invoice_id = v_final.id and n.voided_at is null
            and n.id <> p_credit.id) x
        group by (x.l ->> 'vat_percent')::numeric, x.l ->> 'vat_category'
       having sum((x.l #>> '{commercial,amounts,gross_minor}')::bigint) < 0) then
    return v_final.number;
  end if;
  return null;
end
$function$
