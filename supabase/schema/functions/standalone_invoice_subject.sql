-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.standalone_invoice_subject(p_workspace_id uuid, p_subject uuid)
 RETURNS members
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_subject public.members;
begin
  select * into v_subject from public.members m
   where m.id = p_subject and m.workspace_id = p_workspace_id
     and public.billing_customer_ok(p_workspace_id, m.id);
  if v_subject.id is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'unknown_subject';
  end if;
  return v_subject;
end $function$
