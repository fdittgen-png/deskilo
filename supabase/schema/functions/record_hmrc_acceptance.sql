-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_hmrc_acceptance(p_declaration_id uuid, p_holder text, p_form_bundle text, p_processing_date text, p_charge_ref text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  update public.hmrc_submissions
     set state = 'accepted', form_bundle_number = left(btrim(coalesce(p_form_bundle, '')), 100),
         processing_date = left(coalesce(p_processing_date, ''), 60),
         charge_ref_number = left(coalesce(p_charge_ref, ''), 100)
   where declaration_id = p_declaration_id and holder = p_holder and state = 'in_flight'
     and btrim(coalesce(p_form_bundle, '')) <> '';
  if not found then
    raise exception 'this submission is no longer yours' using errcode = '55P03';
  end if;
end;
$function$
