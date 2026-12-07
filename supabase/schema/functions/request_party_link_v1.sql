-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_party_link_v1(p_workspace_id uuid, p_kind text, p_subject_id uuid, p_code text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l public.party_links;
  c public.billing_party_link_codes;
  v_me uuid;
  v_hash text := public.billing_party_link_code_hash(p_code);
begin
  if public.party_link_right(p_kind) is null then
    raise exception 'a link names a teacher or a supplier' using errcode = 'DKU07';
  end if;
  v_me := public.command_actor(p_workspace_id, public.party_link_right(p_kind), null,
                               'only someone who manages the teachers or the suppliers asks for their link');
  if p_request_id is null then
    raise exception 'a link request names its request id' using errcode = 'DKU07';
  end if;
  -- a replay: the link this request made, asked with this code
  select * into l from public.party_links where workspace_id = p_workspace_id and request_id = p_request_id;
  if l.id is not null then
    if l.subject_kind <> p_kind or coalesce(l.practitioner_id, l.supplier_id) <> p_subject_id or not exists (
         select 1 from public.billing_party_link_codes k where k.party_link_id = l.id and k.code_hash = v_hash) then
      raise exception 'this request id was used for another link' using errcode = 'DKU07';
    end if;
    return public.party_link_answer(l, true);
  end if;
  if (p_kind = 'teacher' and not exists (select 1 from public.session_practitioners p
                                          where p.id = p_subject_id and p.workspace_id = p_workspace_id))
     or (p_kind = 'supplier' and not exists (select 1 from public.suppliers s
                                              where s.id = p_subject_id and s.workspace_id = p_workspace_id)) then
    raise exception 'unknown link subject' using errcode = 'DKU04';
  end if;
  select * into c from public.billing_party_link_codes where code_hash = v_hash for update;
  if c.id is null or c.revoked_at is not null or c.used_at is not null or c.expires_at <= now()
     or c.workspace_id = p_workspace_id then
    raise exception 'a teacher or supplier is linked to another business that exists' using errcode = 'DKU06';
  end if;
  -- a live link of this subject to this business is the answer: asked twice, it is asked once
  select * into l from public.party_links
   where coalesce(practitioner_id, supplier_id) = p_subject_id and target_workspace_id = c.workspace_id
     and state in ('requested', 'confirmed');
  if l.id is not null then
    return public.party_link_answer(l, true);
  end if;
  insert into public.party_links (workspace_id, subject_kind, practitioner_id, supplier_id, target_workspace_id,
                                  request_id, requested_by)
  values (p_workspace_id, p_kind, case when p_kind = 'teacher' then p_subject_id end,
          case when p_kind = 'supplier' then p_subject_id end, c.workspace_id, p_request_id, v_me)
  returning * into l;
  update public.billing_party_link_codes set used_at = now(), party_link_id = l.id where id = c.id;
  return public.party_link_answer(l, false);
end;
$function$
