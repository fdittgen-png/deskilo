-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.party_link_answer(l party_links, p_replayed boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('link_id', l.id, 'subject_kind', l.subject_kind,
                            'subject_id', coalesce(l.practitioner_id, l.supplier_id), 'state', l.state,
                            'target_workspace_id', l.target_workspace_id, 'requested_at', l.requested_at,
                            'decided_at', l.decided_at, 'revoked_at', l.revoked_at, 'replayed', p_replayed)
$function$
