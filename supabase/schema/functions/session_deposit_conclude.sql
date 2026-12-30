-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_deposit_conclude(p_deposit uuid, p_kept boolean)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_d public.session_deposits;
  v_actor public.members;
  v_treatment text;
  v_credit uuid;
  v_indemnity uuid;
begin
  select * into v_d from public.session_deposits d where d.id = p_deposit for update;
  if v_d.state <> 'paid' or v_d.outcome is not null then
    return v_d.outcome;
  end if;
  v_treatment := case when p_kept then public.deposit_kept_treatment(v_d.workspace_id) else 'returned' end;
  select m.* into v_actor from public.invoices i join public.members m on m.id = i.issuer_member_id where i.id = v_d.invoice_id;
  if v_treatment in ('indemnity', 'returned') then
    v_credit := public.invoice_credit_note_whole_core(v_d.workspace_id, v_d.invoice_id, v_actor,
                  md5('session_deposit_conclude:' || v_d.id::text)::uuid);
  end if;
  if v_treatment = 'indemnity' then
    v_indemnity := public.session_deposit_indemnity_issue(v_d, v_actor);
  end if;
  update public.session_deposits
     set outcome = v_treatment, outcome_at = public.business_now(v_d.workspace_id), credit_note_id = coalesce(v_credit, credit_note_id),
         indemnity_invoice_id = v_indemnity
   where id = v_d.id;
  return v_treatment;
end;
$function$
