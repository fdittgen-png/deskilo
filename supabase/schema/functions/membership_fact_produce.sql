-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_fact_produce(p_workspace uuid, p_user uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_issuer text;
  v_ref text;
  v_member text;
  v_status text;
  v_binding record;
  v_state public.membership_fact_state;
  v_count int := 0;
begin
  if p_workspace is null or p_user is null then
    return 0;
  end if;
  select issuer into v_issuer from public.identity_authority where kind = 'oidc';
  if v_issuer is null then
    return 0;
  end if;
  -- A workspace deleted in this transaction is still named by its birth record.
  v_ref := coalesce((select w.network_id from public.workspaces w where w.id = p_workspace),
                    public.installation_id()::text || ':' || p_workspace::text);
  select m.status into v_member from public.members m
   where m.workspace_id = p_workspace and m.user_id = p_user
   order by case m.status when 'active' then 0 when 'paused' then 1 when 'pending' then 2 else 3 end
   limit 1;
  for v_binding in select distinct on (b.subject) b.subject, b.status from public.identity_bindings b
                    where b.installation_id = public.installation_id()
                      and b.local_user_id = p_user and b.issuer = v_issuer
                      and (b.status = 'active'
                           or not exists (select 1 from public.identity_bindings a
                                           where a.installation_id = b.installation_id and a.issuer = b.issuer
                                             and a.subject = b.subject and a.status = 'active'))
                    order by b.subject, (b.status = 'active') desc, b.bound_at desc, b.id loop
    v_status := case when v_binding.status = 'active' then coalesce(v_member, 'tombstone')
                     else 'tombstone' end;
    perform pg_advisory_xact_lock(hashtextextended(
      'membership_fact:' || v_binding.subject || ':' || v_ref, 2563));
    select * into v_state from public.membership_fact_state
     where issuer = v_issuer and subject = v_binding.subject and network_id = v_ref for update;
    if v_state.revision is null then
      if v_status = 'tombstone' then
        continue;
      end if;
      insert into public.membership_fact_state (issuer, subject, network_id, revision, status)
      values (v_issuer, v_binding.subject, v_ref, nextval('public.membership_fact_revision'), v_status)
      returning * into v_state;
    elsif v_state.status = v_status then
      continue;
    else
      update public.membership_fact_state
         set revision = nextval('public.membership_fact_revision'), status = v_status,
             last_asserted_at = null
       where issuer = v_issuer and subject = v_binding.subject and network_id = v_ref
      returning * into v_state;
    end if;
    v_count := v_count + public.membership_fact_enqueue(v_state);
  end loop;
  return v_count;
end;
$function$
