-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_link_mirror_put(p_kind text, p_mine uuid, p_other uuid, p_record uuid, p_me uuid, p_asked_by uuid, p_request uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_state text;
begin
  if p_kind = 'supplier' then
    select id, state into v_id, v_state from public.party_links
     where supplier_id = p_record and target_workspace_id = p_other and state in ('requested', 'confirmed') for update;
    if v_state = 'confirmed' then
      return v_id;
    end if;
    if v_id is not null then
      update public.party_links set state = 'confirmed', decided_at = now() where id = v_id;
    else
      insert into public.party_links (workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id,
                                      requested_by, decided_at)
      values (p_mine, 'supplier', p_record, p_other, 'confirmed', p_request, p_me, now())
      on conflict (workspace_id, request_id) do nothing
      returning id into v_id;
    end if;
    if v_id is not null then
      insert into public.party_link_decisions (link_id, workspace_id, decided_by) values (v_id, p_other, p_asked_by)
      on conflict (link_id) do update set decided_by = excluded.decided_by;
    end if;
  else
    select id, state into v_id, v_state from public.billing_party_links
     where member_id = p_record and target_workspace_id = p_other and state in ('requested', 'confirmed') for update;
    if v_state = 'confirmed' then
      return v_id;
    end if;
    if v_id is not null then
      update public.billing_party_links set state = 'confirmed', decided_at = now() where id = v_id;
    else
      insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, state, request_id,
                                              requested_by, decided_at)
      values (p_mine, p_record, p_other, 'confirmed', p_request, p_me, now())
      on conflict (workspace_id, request_id) do nothing
      returning id into v_id;
    end if;
    if v_id is not null then
      insert into public.billing_party_link_decisions (link_id, workspace_id, decided_by) values (v_id, p_other, p_asked_by)
      on conflict (link_id) do update set decided_by = excluded.decided_by;
    end if;
  end if;
  return v_id;
end;
$function$
