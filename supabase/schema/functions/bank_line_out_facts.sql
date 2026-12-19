-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_out_facts(p_workspace_id uuid, p_payment_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with lines as (
    select l.value_date, l.reference
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id
       and l.outgoing_payment_id is not null
       and l.outgoing_payment_id = p_payment_id
    union all
    select l.value_date, l.reference
      from public.bank_line_payments b
      join public.bank_statement_lines l on l.id = b.line_id
     where b.workspace_id = p_workspace_id
       and b.outgoing_payment_id = p_payment_id
  )
  select case when (select count(*) from lines) = 1 then
    (select jsonb_build_object('value_date', value_date)
            || case when reference <> '' then jsonb_build_object('bank_reference', reference) else '{}'::jsonb end
       from lines)
  else '{}'::jsonb end;
$function$
