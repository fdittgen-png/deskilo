-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_statements_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_open text[] := array['document_id', 'document_origin', 'invoice_id', 'accepted_difference_minor', 'revision', 'confirmed_by'];
begin
  if old.state = 'confirmed'
     and (to_jsonb(old) - public.system_column_names() - v_open) is distinct from (to_jsonb(new) - public.system_column_names() - v_open) then
    perform public.refuse('DKO18', '{"reason": "statement_confirmed"}'::jsonb, 'a confirmed statement is not changed');
  end if;
  return new;
end;
$function$
