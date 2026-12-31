-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.open_service_fulfilment_v1(p_workspace_id uuid, p_request_id uuid, p_source jsonb, p_scope jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_kind text;
  v_id uuid;
  v_line uuid;
  v_digest text;
  v_prior public.service_fulfilment_transitions;
  v_src jsonb;
  v_direct jsonb;
  v_new uuid := gen_random_uuid();
  v_f public.service_fulfilments;
begin
  v_actor := public.service_fulfilment_actor(p_workspace_id);
  if p_request_id is null then
    raise exception 'a request identity is needed' using errcode = 'DKF06', detail = 'request_id';
  end if;
  if p_source is null or jsonb_typeof(p_source) <> 'object' then
    raise exception 'the source is missing' using errcode = 'DKF06', detail = 'source';
  end if;
  v_kind := p_source ->> 'kind';
  v_digest := public.service_fulfilment_digest(
    jsonb_build_object('source', p_source, 'scope', coalesce(p_scope, 'null'::jsonb))::text);
  -- the same request, answered before: its engagement, never a second one
  select * into v_prior from public.service_fulfilment_transitions t
   where t.workspace_id = p_workspace_id and t.request_id = p_request_id;
  if v_prior.id is not null then
    if v_prior.revision <> 1 or v_prior.request_digest <> v_digest then
      raise exception 'this request was used for something else' using errcode = 'DKF05', detail = 'request';
    end if;
    select * into v_f from public.service_fulfilments where id = v_prior.fulfilment_id;
    return jsonb_build_object('fulfilment', public.service_fulfilment_json(v_f),
                              'created', false, 'replayed', true);
  end if;
  if v_kind = 'direct' then
    v_direct := public.service_fulfilment_direct_scope(p_workspace_id, p_scope);
    v_src := jsonb_build_object('kind', 'direct', 'id', v_new, 'revision', null, 'line_id', gen_random_uuid(),
      'subject_id', v_direct -> 'subject_id', 'scope', v_direct -> 'scope');
  elsif v_kind in ('quote', 'invoice') then
    begin
      v_id := (p_source ->> 'id')::uuid;
      v_line := (p_source ->> 'line_id')::uuid;
    exception when others then
      raise exception 'the source is not understood' using errcode = 'DKF06', detail = 'source';
    end;
    -- An invoice line is resolved and its engagement inserted under the invoice's row
    -- lock, the same lock `link_service_fulfilment_invoice_v1` takes: a link and an open
    -- of one line cannot both commit, each answers the other's engagement. (A key-share
    -- reference to the invoice, a payment match, still goes through.)
    if v_kind = 'invoice' then
      perform 1 from public.invoices i where i.id = v_id and i.workspace_id = p_workspace_id for no key update;
    end if;
    -- the quote cannot be set aside while a service is opened from it
    if v_kind = 'quote' then
      perform 1 from public.customer_quotes q where q.id = v_id and q.workspace_id = p_workspace_id for share;
    end if;
    v_src := public.service_fulfilment_source(p_workspace_id, v_kind, v_id, v_line);
  else
    raise exception 'unknown kind of source' using errcode = 'DKF06', detail = 'kind';
  end if;
  -- the subject's engagement of this canonical line, if it already exists
  select * into v_f from public.service_fulfilments f
   where f.workspace_id = p_workspace_id and f.source_kind = v_src ->> 'kind'
     and f.source_id = (v_src ->> 'id')::uuid and f.source_line_id = (v_src ->> 'line_id')::uuid;
  if v_f.id is null then
    begin
      insert into public.service_fulfilments
        (id, workspace_id, subject_member_id, source_kind, source_id, source_revision, source_line_id,
         item_id, variant_id, scope)
      values (case when v_src ->> 'kind' = 'direct' then (v_src ->> 'id')::uuid else gen_random_uuid() end,
              p_workspace_id, (v_src ->> 'subject_id')::uuid, v_src ->> 'kind', (v_src ->> 'id')::uuid,
              nullif(v_src ->> 'revision', '')::integer, (v_src ->> 'line_id')::uuid,
              (v_direct ->> 'item_id')::uuid, (v_direct ->> 'variant_id')::uuid, v_src -> 'scope')
      on conflict (workspace_id, source_kind, source_id, source_line_id) do nothing
      returning * into v_f;
      if v_f.id is not null then
        insert into public.service_fulfilment_transitions
          (workspace_id, fulfilment_id, revision, from_state, to_state, actor_member_id, reason,
           request_id, request_digest)
        values (p_workspace_id, v_f.id, 1, null, 'ordered', v_actor.id, '', p_request_id, v_digest);
        return jsonb_build_object('fulfilment', public.service_fulfilment_json(v_f),
                                  'created', true, 'replayed', false);
      end if;
    exception when unique_violation then
      -- the same request committed first, in another session: its answer, never an error
      select * into v_prior from public.service_fulfilment_transitions t
       where t.workspace_id = p_workspace_id and t.request_id = p_request_id;
      if v_prior.id is null then raise; end if;
      if v_prior.revision <> 1 or v_prior.request_digest <> v_digest then
        raise exception 'this request was used for something else' using errcode = 'DKF05', detail = 'request';
      end if;
      select * into v_f from public.service_fulfilments where id = v_prior.fulfilment_id;
      return jsonb_build_object('fulfilment', public.service_fulfilment_json(v_f),
                                'created', false, 'replayed', true);
    end;
    -- a concurrent open of the same line won: it is that engagement
    select * into v_f from public.service_fulfilments f
     where f.workspace_id = p_workspace_id and f.source_kind = v_src ->> 'kind'
       and f.source_id = (v_src ->> 'id')::uuid and f.source_line_id = (v_src ->> 'line_id')::uuid;
  end if;
  return jsonb_build_object('fulfilment', public.service_fulfilment_json(v_f),
                            'created', false, 'replayed', false);
end
$function$
