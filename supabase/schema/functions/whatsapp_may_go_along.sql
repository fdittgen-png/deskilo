-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_may_go_along(p_src jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive way(workspace_id, origin, step) as (
    select (p_src ->> 'workspace_id')::uuid, p_src -> 'forwarded_from', 0
    union all
    select o.workspace_id, o.forwarded_from, w.step + 1
      from way w
      cross join lateral (
        select n.workspace_id, n.forwarded_from from public.member_notes n
         where w.origin ->> 'kind' = 'member_note' and n.id = (w.origin ->> 'message_id')::uuid
        union all
        select i.workspace_id, q.forwarded_from from public.space_inquiry_messages q
          join public.space_inquiries i on i.id = q.inquiry_id
         where w.origin ->> 'kind' = 'inquiry_message' and q.id = (w.origin ->> 'message_id')::uuid
        union all
        select null::uuid, a.forwarded_from from public.account_messages a
         where w.origin ->> 'kind' = 'account_message' and a.id = (w.origin ->> 'message_id')::uuid
        union all
        select null::uuid, g.forwarded_from from public.account_group_messages g
         where w.origin ->> 'kind' = 'group_message' and g.id = (w.origin ->> 'message_id')::uuid) o
     where w.step < 20)
  select not (p_src ->> 'no_forward')::boolean and not (p_src ->> 'is_notice')::boolean
     and not exists (select 1 from way
                      where workspace_id is not null and not public.feature_effective(workspace_id, 'messageForwarding'));
$function$
