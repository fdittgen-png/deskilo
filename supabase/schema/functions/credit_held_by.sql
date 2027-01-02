-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_held_by(p_credit_id uuid, p_at timestamp with time zone DEFAULT 'infinity'::timestamp with time zone)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select i.id
    from public.ledger_entries le
    join public.invoices i on i.workspace_id = le.workspace_id and i.member_id = le.member_id and i.period = le.period
   where le.id = p_credit_id and le.kind = 'credit' and le.allocation_mode = 'legacy'
     and i.credit_of_invoice_id is null
     and i.issued_at < p_at and (i.voided_at is null or i.voided_at >= p_at)
     and exists (
       select 1 from jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) l
        where l ->> 'kind' = le.category
          and case when jsonb_typeof(l -> 'amount_cents') = 'number' then (l ->> 'amount_cents')::numeric < 0 else false end
          and case when l ? 'credit_id' then l ->> 'credit_id' = le.id::text
                   -- An older line names no entry. One that reads like no credit of the month does not say whose it is: then the
                   -- credit counts as used up, as it did when that invoice was made.
                   else i.issued_at >= le.created_at
                    and (l ->> 'label' is not distinct from le.description
                         or not exists (select 1 from public.ledger_entries o
                                         where o.member_id = le.member_id and o.period = le.period and o.kind = 'credit'
                                           and o.category = le.category and o.allocation_mode = 'legacy'
                                           and o.created_at <= i.issued_at and o.description = l ->> 'label')) end)
   order by i.issued_at, i.id
   limit 1;
$function$
