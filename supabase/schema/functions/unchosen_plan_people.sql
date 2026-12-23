-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unchosen_plan_people(p_workspace_id uuid)
 RETURNS TABLE(member_id uuid, share integer, monthly_minor bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.id, m.subscription_pct,
         coalesce((select b.fee_cents from public.fee_bands b
                    where b.workspace_id = m.workspace_id and b.from_pct < m.subscription_pct
                      and m.subscription_pct <= b.to_pct
                    limit 1), 0)::bigint
    from public.members m
    join public.workspaces w on w.id = m.workspace_id
    -- the same person here and on the other side of the pair, from where a member is copied with their share
    cross join lateral (
      select array_agg(o.id) as ids
        from public.members o join public.workspaces ow on ow.id = o.workspace_id
       where o.id = m.id or (m.user_id is not null and o.user_id = m.user_id and ow.pair_id = w.pair_id)) person
   where m.workspace_id = p_workspace_id and m.status = 'active' and not m.is_kiosk
     and m.subscription_pct = 100 and m.overage_policy <> 'payg'
     and not (m.origin <> 'founder' and not m.is_owner and m.co_owner <> 'active'
              and (coalesce(w.billing_rules -> 'new_member_defaults' ->> 'subscription_pct', '') = '100'
                   or (m.origin = 'invited' and public.new_member_share(w.id) = 100)))
     and not exists (select 1 from public.member_term_changes c
                      where c.member_id = any(person.ids) and c.kind = 'share')
     and not exists (select 1 from public.events e
                      where e.type = 'subscription_change' and e.subject_member_id = any(person.ids)
                        and e.status not in ('rejected', 'expired', 'withdrawn'))
     and not exists (select 1 from public.price_negotiations n
                      where n.member_id = any(person.ids) and n.status <> 'rejected')
     and not exists (select 1 from public.invoices i
                      where i.member_id = m.id and i.voided_at is null
                        and (i.kind = 'subscription' or i.lines @> '[{"kind": "subscription"}]'::jsonb))
     and not exists (select 1 from public.sample_data_records s
                      where s.table_name = 'members' and s.record_id = m.id);
$function$
