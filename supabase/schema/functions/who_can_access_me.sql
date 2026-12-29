-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.who_can_access_me(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members := public.my_active_member(p_workspace_id);
  -- the asker's record and those joined with it: the one that was kept decides for all
  v_mine uuid[] := public.member_records(v_me.id);
  v_people jsonb;
  v_answer jsonb;
  v_grants jsonb;
begin
  -- the people of each line, read once for all rights
  select coalesce(jsonb_object_agg(l.line, l.ids), '{}'::jsonb) into v_people from (
    select r.line, jsonb_agg(distinct h.member_id) as ids
      from (values ('finances', 'viewFinances'), ('finances', 'issueInvoices'),
                   ('members_admin', 'manageMembers'),
                   ('negotiations', 'viewNegotiations'), ('negotiations', 'manageNegotiations'),
                   -- contact details are read for the invoices too, the birthday by whoever looks after privacy
                   ('personal', 'viewPersonalData'), ('personal', 'issueInvoices'), ('personal', 'managePrivacy'),
                   ('pay', 'viewPay'), ('pay', 'managePay'),
                   ('client_records', 'readClientRecords'), ('client_records', 'administerClientRecords')) r (line, permission)
      join public.members_permitted(p_workspace_id, array['viewFinances', 'issueInvoices', 'manageMembers', 'viewNegotiations',
             'manageNegotiations', 'viewPersonalData', 'managePrivacy', 'viewPay', 'managePay', 'readClientRecords',
             'administerClientRecords']) h on h.permission = r.permission
     where h.member_id <> v_me.id
     group by r.line) l;
  v_answer := jsonb_build_object(
    'finances', coalesce(v_people->'finances', '[]'::jsonb),
    'members_admin', coalesce(v_people->'members_admin', '[]'::jsonb),
    'negotiations', coalesce(v_people->'negotiations', '[]'::jsonb),
    'profile', (select coalesce(jsonb_agg(m.id order by m.id), '[]'::jsonb) from public.members m
                 where m.workspace_id = p_workspace_id and m.status = 'active' and m.user_id is not null and m.id <> v_me.id
                   and public.member_may_manage_profile(m, v_me)),
    'reservations', 'all_members',
    'messages', 'participants_only');
  if public.mcp_is_delegated() then
    return v_answer;
  end if;
  v_answer := v_answer || jsonb_build_object('personal', coalesce(v_people->'personal', '[]'::jsonb));
  if public.feature_effective(p_workspace_id, 'employees')
     and (exists (select 1 from public.employment_terms t where t.member_id = any (v_mine))
          or exists (select 1 from public.employee_bank_revisions b where b.member_id = any (v_mine))) then
    v_answer := v_answer || jsonb_build_object('pay', coalesce(v_people->'pay', '[]'::jsonb));
  end if;
  if public.feature_effective(p_workspace_id, 'clientRecords')
     and exists (select 1 from public.client_records r where r.workspace_id = p_workspace_id and r.member_id = any (v_mine)) then
    -- whoever can open one of the records now: by a way to the record itself, or as the author of a note in it. Without one
    -- of the two rights there is no way, so only their holders are asked about.
    v_answer := v_answer || jsonb_build_object('client_records', (
      select coalesce(jsonb_agg(c.id order by c.id), '[]'::jsonb)
        from (select e::uuid as id from jsonb_array_elements_text(coalesce(v_people->'client_records', '[]'::jsonb)) e) c
       where exists (
          select 1 from public.client_records r
           where r.workspace_id = p_workspace_id and r.member_id = any (v_mine)
             and (public.client_record_access_of(p_workspace_id, c.id, r.member_id, r.category,
                                                 case when r.category = 'sensitive' then r.author_member_id end) is not null
                  or exists (select 1 from public.client_record_note_revisions n
                              where n.record_id = r.id and n.author_member_id = c.id
                                and not exists (select 1 from public.client_record_note_revisions l
                                                 where l.note_id = n.note_id and l.revision > n.revision)
                                and public.client_record_access_of(p_workspace_id, c.id, r.member_id, n.category, c.id) is not null)))));
  end if;
  select jsonb_agg(x.name order by x.name collate "C", x.id) into v_grants from (
    select distinct p.id, coalesce(public.profile_full_name(p), '') as name
      from public.billing_access_grants g join public.profiles p on p.id = g.principal_user_id
     where g.workspace_id = p_workspace_id and g.financial_subject_id = any (v_mine) and g.revoked_at is null
       and g.principal_user_id <> v_me.user_id) x;
  return v_answer || case when v_grants is null then '{}'::jsonb else jsonb_build_object('billing_documents', v_grants) end;
end;
$function$
