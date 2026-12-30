-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_legal_paper_freeze()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_chosen text;
  v_facts jsonb;
begin
  select w.paper,
         public.country_papers(
           public.invoice_issuer_country(new.workspace_id, new.legal_snapshot),
           (coalesce(new.issued_at, public.business_now(new.workspace_id)) at time zone w.timezone)::date)
    into v_chosen, v_facts
    from public.workspaces w where w.id = new.workspace_id;
  new.paper := case
    when v_chosen is not null and (v_facts -> 'papers') ? v_chosen then v_chosen
    when (v_facts -> 'papers') ? (v_facts ->> 'paper') then v_facts ->> 'paper'
    else v_facts -> 'papers' ->> 0
  end;
  return new;
end;
$function$
