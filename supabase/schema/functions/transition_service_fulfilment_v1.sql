-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.transition_service_fulfilment_v1(p_workspace_id uuid, p_fulfilment_id uuid, p_expected_revision integer, p_to text, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_f public.service_fulfilments;
  v_prior public.service_fulfilment_transitions;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_digest text;
  v_from text;
begin
  v_actor := public.service_fulfilment_actor(p_workspace_id);
  if p_request_id is null then
    raise exception 'a request identity is needed' using errcode = 'DKF06', detail = 'request_id';
  end if;
  if p_to not in ('started', 'done', 'cancelled') then
    raise exception 'unknown step' using errcode = 'DKF06', detail = 'state';
  end if;
  select * into v_f from public.service_fulfilments f
   where f.id = p_fulfilment_id and f.workspace_id = p_workspace_id for update;
  if v_f.id is null then raise exception 'unknown engagement' using errcode = 'DKF01', detail = 'fulfilment'; end if;
  v_digest := public.service_fulfilment_digest(
    concat_ws('|', p_fulfilment_id::text, p_expected_revision::text, p_to, v_reason));
  -- a step answered before is its own answer again, however late the retry
  select * into v_prior from public.service_fulfilment_transitions t
   where t.workspace_id = p_workspace_id and t.request_id = p_request_id;
  if v_prior.id is not null then
    if v_prior.fulfilment_id <> v_f.id or v_prior.request_digest <> v_digest then
      raise exception 'this request was used for something else' using errcode = 'DKF05', detail = 'request';
    end if;
    return jsonb_build_object('fulfilment', public.service_fulfilment_json(v_f), 'replayed', true);
  end if;
  if v_f.revision is distinct from p_expected_revision then
    raise exception 'the engagement moved on: read it again' using errcode = 'DKF02', detail = v_f.revision::text;
  end if;
  if not ((v_f.state = 'ordered' and p_to in ('started', 'cancelled'))
          or (v_f.state = 'started' and p_to in ('done', 'cancelled'))) then
    raise exception 'that step is not allowed from this state' using errcode = 'DKF04', detail = v_f.state;
  end if;
  if p_to = 'cancelled' and v_reason = '' then
    raise exception 'a cancellation needs a reason' using errcode = 'DKF06', detail = 'reason';
  end if;
  v_from := v_f.state;
  update public.service_fulfilments set state = p_to, revision = revision + 1 where id = v_f.id
    returning * into v_f;
  insert into public.service_fulfilment_transitions
    (workspace_id, fulfilment_id, revision, from_state, to_state, actor_member_id, reason,
     request_id, request_digest)
  values (p_workspace_id, v_f.id, v_f.revision, v_from, p_to, v_actor.id, v_reason, p_request_id, v_digest);
  return jsonb_build_object('fulfilment', public.service_fulfilment_json(v_f), 'replayed', false);
end
$function$
