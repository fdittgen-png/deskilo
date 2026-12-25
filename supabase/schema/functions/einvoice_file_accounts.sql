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
    select coalesce(array_agg(distinct a.said collate "C") filter (where a.said is not null), '{}')
      from (select public.einvoice_account_form(x.id, coalesce(nullif(x.branch, ''), nullif(x.institution, ''), nullif(x.clearing, ''), x.bic)) as said
              from xmltable('//*[local-name()="PayeeFinancialAccount"]/*[local-name()="ID"]
                             | //*[local-name()="PayeePartyCreditorFinancialAccount"]/*[local-name()="IBANID" or local-name()="ProprietaryID"]'
                            passing xmlparse(document p_xml) columns id text path 'string(.)',
                            branch text path 'string(../*[local-name()="FinancialInstitutionBranch"]/*[local-name()="ID"])',
                            institution text path 'string(../*[local-name()="FinancialInstitutionBranch"]/*[local-name()="FinancialInstitution"]/*[local-name()="ID"])',
                            clearing text path 'string(../../*[local-name()="PayeeSpecifiedCreditorFinancialInstitution"]/*[local-name()!="BICID" and substring(local-name(), string-length(local-name()) - 1)="ID"])',
                            bic text path 'string(../../*[local-name()="PayeeSpecifiedCreditorFinancialInstitution"]/*[local-name()="BICID"])') x) a);
exception when data_exception or internal_error then
  return null;
end;
$function$
