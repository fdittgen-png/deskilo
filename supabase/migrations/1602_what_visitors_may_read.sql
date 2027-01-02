-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one row in the list of what visitors may read; every app keeps its answers)
--
-- The receipts of a till ask how much of a corrected line came back already. Visitors of a shown business were refused that answer, and
-- the page then offered goods to be taken back that are back. counter_goods_taken_back_v1 only reads, for whoever reads the receipts
-- and the stock: a visitor gets what the person whose sight they have gets.
-- test/lint/look_readings_test.dart asks for such a row, or a reason against it, for every reading of the app.

insert into public.look_readings (kind, name) values
('function', 'counter_goods_taken_back_v1');

select public.set_deskilo_schema_version(1602);
