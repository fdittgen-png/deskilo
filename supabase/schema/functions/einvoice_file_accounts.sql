-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_file_accounts(p_xml text)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
  return (
    select coalesce(array_agg(distinct a.said collate "C"), '{}')
      from (select upper(regexp_replace(x.id, '\s', '', 'g')) as said
              from xmltable('//*[local-name()="PayeeFinancialAccount"]/*[local-name()="ID"]
                             | //*[local-name()="PayeePartyCreditorFinancialAccount"]/*[local-name()="IBANID" or local-name()="ProprietaryID"]'
                            passing xmlparse(document p_xml) columns id text path 'string(.)') x) a
     where a.said <> '');
exception when data_exception or internal_error then
  return null;
end;
$function$
