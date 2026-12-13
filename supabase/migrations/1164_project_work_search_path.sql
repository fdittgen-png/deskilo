-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the projects' one way in resolves names in public only)
--
-- #5006 -- project_work_v1 runs with its owner's rights and pinned its search_path to public and pg_temp. pg_temp is a
-- schema every caller can create in, so a caller could plant a table or function the definer then resolves by name
-- (pgTAP 230, check B). The function names nothing in pg_temp: its path is public alone. Its body and grants stay.

alter function public.project_work_v1(uuid, text, jsonb) set search_path = public;

select public.set_deskilo_schema_version(1164);
