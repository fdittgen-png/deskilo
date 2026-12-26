-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_members_match_payments_at(p_workspace_id uuid, p_member_ids uuid[], p_cutoff timestamp with time zone)
 RETURNS SETOF invoice_match_payments
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return query select (jsonb_populate_record(null::public.invoice_match_payments, h.image)).*
    from (select distinct on (s.subject_id) s.*
            from (select x.* from public.invoice_match_history x
                   where x.workspace_id = p_workspace_id and x.subject = 'part' and x.at < p_cutoff
                     and x.invoice_id = any (array(select i.id from public.invoices i
                                                    where i.workspace_id = p_workspace_id and i.member_id = any (p_member_ids)))
                  union all
                  select x.* from public.invoice_match_history x
                   where x.workspace_id = p_workspace_id and x.subject = 'part' and x.at < p_cutoff
                     and x.subject_id = any (array(select h2.subject_id from public.invoice_match_history h2
                                                    where h2.workspace_id = p_workspace_id and h2.subject = 'part'
                                                      and (h2.image ->> 'payment_ledger_id')::uuid = any (array(
                                                        select le.id from public.ledger_entries le
                                                         where le.workspace_id = p_workspace_id and le.member_id = any (p_member_ids)
                                                           and le.kind = 'credit'))))) s
           order by s.subject_id, s.at desc, s.seq desc) h
   where h.op <> 'delete';
end
$function$
