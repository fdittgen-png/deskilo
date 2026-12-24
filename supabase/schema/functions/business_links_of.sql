-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_links_of(p_kind text, p_mine uuid)
 RETURNS TABLE(link_id uuid, record_id uuid, target_id uuid, state text, request_id uuid, requested_at timestamp with time zone, decided_at timestamp with time zone, revoked_at timestamp with time zone, revoked_by uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select l.id, l.supplier_id, l.target_workspace_id, l.state, l.request_id, l.requested_at, l.decided_at, l.revoked_at, l.revoked_by
    from public.party_links l where p_kind = 'supplier' and l.workspace_id = p_mine and l.subject_kind = 'supplier'
  union all
  select l.id, l.member_id, l.target_workspace_id, l.state, l.request_id, l.requested_at, l.decided_at, l.revoked_at, l.revoked_by
    from public.billing_party_links l where p_kind = 'customer' and l.workspace_id = p_mine
$function$
