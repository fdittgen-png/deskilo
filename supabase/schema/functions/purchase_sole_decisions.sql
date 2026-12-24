-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_sole_decisions(p_workspace_id uuid, p_purchase_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', e.id, 'what', e.payload ->> 'what', 'amount_cents', (e.payload ->> 'amount_cents')::bigint,
           'currency', e.payload ->> 'currency', 'at', e.decided_at,
           'who', (select public.account_display_name(m.user_id) from public.members m where m.id = e.actor_member_id))
           || case when e.payload -> 'test_side' = 'true'::jsonb then '{"test_side": true}'::jsonb else '{}'::jsonb end
         order by e.decided_at desc, e.id), '[]'::jsonb)
    from public.events e
   where e.workspace_id = p_workspace_id and e.type = 'sole_decision'
     and e.payload ->> 'purchase_id' = p_purchase_id::text
     and public.event_readable(e.workspace_id, e.type, e.actor_member_id, e.subject_member_id);
$function$
