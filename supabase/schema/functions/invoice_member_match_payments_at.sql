-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_member_match_payments_at(p_workspace_id uuid, p_member_id uuid, p_cutoff timestamp with time zone)
 RETURNS SETOF invoice_match_payments
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (jsonb_populate_record(null::public.invoice_match_payments, h.image)).*
    from (select distinct on (s.subject_id) s.*
            from public.invoice_match_history s
           where s.workspace_id = p_workspace_id and s.subject = 'part' and s.at < p_cutoff
             and (s.invoice_id in (select i.id from public.invoices i
                                    where i.workspace_id = p_workspace_id and i.member_id = p_member_id)
                  or s.subject_id in (select h2.subject_id from public.invoice_match_history h2
                                       where h2.workspace_id = p_workspace_id and h2.subject = 'part'
                                         and (h2.image ->> 'payment_ledger_id')::uuid in (
                                           select le.id from public.ledger_entries le
                                            where le.workspace_id = p_workspace_id and le.member_id = p_member_id
                                              and le.kind = 'credit')))
           order by s.subject_id, s.at desc, s.seq desc) h
   where h.op <> 'delete';
$function$
