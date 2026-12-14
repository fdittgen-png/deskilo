-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the check takes three more format names; every stored statement keeps its own)
--
-- #5067 (part 2) -- three more bank file formats are kept: camt.052 (the ISO 20022 account report), CFONB 120 (the
-- French banks' statement of 120-character records) and QIF (Quicken Interchange Format). The app reads them as it
-- reads the others; a statement stores the name of the format it was read in.
alter table public.bank_statements drop constraint bank_statements_format_check;
alter table public.bank_statements add constraint bank_statements_format_check
  check (format in ('camt053', 'camt054', 'camt052', 'cfonb120', 'mt940', 'coda', 'ofx', 'qif', 'csv'));

select public.set_deskilo_schema_version(1188);
