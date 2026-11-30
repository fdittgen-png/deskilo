-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.resolve_einvoice_manually_v1(p_id uuid, p_actor uuid, p_outcome text, p_reason text, p_evidence text, p_verdict jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_member public.members;
  v_row public.invoice_transmissions;
begin
  if p_outcome not in ('accepted', 'rejected', 'failed') then
    raise exception 'invalid resolution' using errcode = '22023';
  end if;
  if coalesce(trim(p_reason), '') = '' or coalesce(trim(p_evidence), '') = ''
  then
    raise exception 'a reason and the evidence are required'
      using errcode = '22023';
  end if;
  select workspace_id into v_ws from public.invoice_transmissions
    where id = p_id;
  if v_ws is null then
    return jsonb_build_object('resolved', false, 'detail', 'unknown');
  end if;
  select * into v_member from public.members
    where workspace_id = v_ws and user_id = p_actor and status = 'active';
  if not found or not (v_member.is_admin or v_member.is_owner
      or public.member_has_permission(v_member.id, 'issueInvoices')) then
    raise exception 'not allowed to resolve this transmission'
      using errcode = '42501';
  end if;
  -- the claim of the dispatch is still live: it may be running, and `failed` would let the same
  -- document be claimed and sent again
  if p_outcome = 'failed' and exists (select 1 from public.invoice_transmissions t
       where t.id = p_id and t.phase = 'uncertain' and t.deadline is not null and t.deadline > now()) then
    return jsonb_build_object('resolved', false, 'phase', 'uncertain', 'detail', 'claim_live');
  end if;
  update public.invoice_transmissions
    set phase = p_outcome, resolved_by = p_actor,
        resolved_reason = left(trim(p_reason), 300),
        resolved_evidence = left(trim(p_evidence), 1000),
        resolved_at = now(), detail = 'resolved_manually',
        verdict = coalesce(p_verdict, verdict)
    where id = p_id and phase = 'uncertain'
      -- the write holds the same condition: the row moves only when its claim has ended
      and not (p_outcome = 'failed' and deadline is not null and deadline > now())
    returning * into v_row;
  if not found then
    select * into v_row from public.invoice_transmissions where id = p_id;
    return jsonb_build_object('resolved', false, 'phase', v_row.phase);
  end if;
  return jsonb_build_object('resolved', true, 'phase', v_row.phase);
end;
$function$
