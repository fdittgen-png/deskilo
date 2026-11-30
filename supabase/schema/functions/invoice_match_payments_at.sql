-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_match_payments_at(p_workspace_id uuid, p_cutoff timestamp with time zone)
 RETURNS SETOF invoice_match_payments
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (jsonb_populate_record(null::public.invoice_match_payments, h.image)).*
    from (select distinct on (s.subject_id) s.*
            from public.invoice_match_history s
           where s.workspace_id = p_workspace_id and s.subject = 'part' and s.at < p_cutoff
           order by s.subject_id, s.at desc, s.seq desc) h
   where h.op <> 'delete';
$function$
