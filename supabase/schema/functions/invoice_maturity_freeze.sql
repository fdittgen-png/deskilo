-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_maturity_freeze()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text;
  v_day date;
begin
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz
    from public.workspaces w where w.id = new.workspace_id;
  v_day := (new.issued_at at time zone v_tz)::date;
  if new.source = 'standalone' and new.due_on is not null then
    insert into public.invoice_maturities (workspace_id, invoice_id, due_on, basis, terms_days, evidence)
    values (new.workspace_id, new.id, new.due_on, 'document_term', greatest(new.due_on - v_day, 0),
            'the due date confirmed on the standalone invoice draft');
    return new;
  end if;
  insert into public.invoice_maturities (workspace_id, invoice_id, due_on, basis, terms_days, evidence)
  select new.workspace_id, new.id, d.due_on, d.basis, d.terms_days, d.evidence
    from public.invoice_terms_due(new.workspace_id, new.member_id, v_day) d;
  return new;
end
$function$
