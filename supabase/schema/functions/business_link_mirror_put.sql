-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_link_mirror_put(p_kind text, p_mine uuid, p_other uuid, p_record uuid, p_me uuid, p_asked_by uuid, p_request uuid, p_confirm boolean)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  select o.link_id into v_id from public.business_links_of(p_kind, p_mine) o
   where o.record_id = p_record and o.target_id = p_other and o.state = 'requested';
  if p_kind = 'supplier' then
    if v_id is null then
      insert into public.party_links (workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id,
                                      requested_by, decided_at)
      values (p_mine, 'supplier', p_record, p_other, case when p_confirm then 'confirmed' else 'requested' end, p_request,
              p_me, case when p_confirm then now() end)
      returning id into v_id;
    elsif p_confirm then
      update public.party_links set state = 'confirmed', decided_at = now() where id = v_id;
    end if;
    if p_confirm then
      insert into public.party_link_decisions (link_id, workspace_id, decided_by) values (v_id, p_other, p_asked_by)
      on conflict (link_id) do update set decided_by = excluded.decided_by;
    end if;
  else
    if v_id is null then
      insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, state, request_id,
                                              requested_by, decided_at)
      values (p_mine, p_record, p_other, case when p_confirm then 'confirmed' else 'requested' end, p_request,
              p_me, case when p_confirm then now() end)
      returning id into v_id;
    elsif p_confirm then
      update public.billing_party_links set state = 'confirmed', decided_at = now() where id = v_id;
    end if;
    if p_confirm then
      insert into public.billing_party_link_decisions (link_id, workspace_id, decided_by) values (v_id, p_other, p_asked_by)
      on conflict (link_id) do update set decided_by = excluded.decided_by;
    end if;
  end if;
  return v_id;
end;
$function$
