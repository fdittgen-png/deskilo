-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the delegated-token denial on the two project tables)
--
-- #5004's freelance projects (1155) created freelance_projects and project_entries with row level security and no
-- grant to any client role, reached only through project_work_v1; they lacked the restrictive denial every table
-- carries against an assistant's delegated token, so the MCP activation readiness (pgTAP 79, 96, 98) refused to turn
-- the assistant on. The denial is added; who may read or write them does not change.

create policy mcp_delegated_deny on public.freelance_projects as restrictive for all to authenticated
  using (not public.mcp_is_delegated()) with check (not public.mcp_is_delegated());
create policy mcp_delegated_deny on public.project_entries as restrictive for all to authenticated
  using (not public.mcp_is_delegated()) with check (not public.mcp_is_delegated());

select public.set_deskilo_schema_version(1163);
