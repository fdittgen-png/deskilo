-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accept_commitment_variance_v1(p_workspace_id uuid, p_occurrence_id uuid, p_purchase_id uuid, p_line_no integer, p_amount_cents bigint, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_event uuid;
  v_ref text;
  v_id uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select mem.id into v_me from public.members mem
   where mem.workspace_id = p_workspace_id and mem.user_id = auth.uid() and mem.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.feature_effective(p_workspace_id, 'purchases')
     or not (public.feature_effective(p_workspace_id, 'premisesLease')
             or public.feature_effective(p_workspace_id, 'externalRooms')
             or public.feature_effective(p_workspace_id, 'scheduledExpenses')) then
    raise exception 'purchases and the premises lease are switched off in this space';
  end if;
  if not public.has_permission(p_workspace_id, 'managePurchases') then
    raise exception 'you may not link supplier bills';
  end if;
  if p_request_id is null then raise exception 'a request id is required'; end if;
  v_digest := md5(v_me::text || p_occurrence_id::text || p_purchase_id::text || coalesce(p_line_no, 0)::text
                  || coalesce(p_amount_cents, 0)::text || btrim(coalesce(p_reason, '')));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'commitment_variance', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));

  if public.validation_requires(p_workspace_id, 'commitment_variance', p_amount_cents::int) then
    -- Checked now, so a request that cannot be applied is never submitted;
    -- the confirmation checks again against what is there then.
    begin
      perform public.commitment_variance_write(p_workspace_id, p_occurrence_id, p_purchase_id, p_line_no,
        p_amount_cents, p_reason, p_request_id, v_me);
      raise exception using errcode = 'P0001', message = 'variance-dry-run';
    exception when others then
      if sqlerrm <> 'variance-dry-run' then raise; end if;
    end;
    select d.original_reference into v_ref from public.purchase_documents d where d.id = p_purchase_id;
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (p_workspace_id, 'commitment_variance', 'submitted', v_me, v_me,
            jsonb_build_object('occurrence_id', p_occurrence_id, 'purchase_id', p_purchase_id,
                               'line_no', p_line_no, 'amount_cents', p_amount_cents,
                               'reason', left(btrim(p_reason), 300), 'reference', coalesce(v_ref, ''),
                               'due_on', (select o.due_on from public.expense_occurrences o where o.id = p_occurrence_id),
                               'request_id', p_request_id),
            'pending')
    returning id into v_event;
    return public.purchase_request_end(p_workspace_id, p_request_id, 'commitment_variance', v_digest,
      jsonb_build_object('pending', true, 'event_id', v_event));
  end if;

  v_id := public.commitment_variance_write(p_workspace_id, p_occurrence_id, p_purchase_id, p_line_no,
    p_amount_cents, p_reason, p_request_id, v_me);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'commitment_variance', v_digest,
    jsonb_build_object('variance_id', v_id));
end;
$function$
