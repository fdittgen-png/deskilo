-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_quote_decide(p_workspace_id uuid, p_quote_id uuid, p_revision integer, p_decision text, p_decided_on date, p_source text, p_evidence text, p_recorder uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_today date := public.workspace_today(p_workspace_id);
begin
  if p_decision not in ('accepted', 'declined') then
    raise exception 'unknown decision' using errcode = 'DKQ06', detail = 'decision';
  end if;
  if p_source is null or p_source not in ('received_outside_app', 'verbal', 'email', 'other', 'linked_business')
     or (p_source = 'linked_business') <> (p_recorder is null) then
    raise exception 'the source of the decision is unknown' using errcode = 'DKQ06', detail = 'source';
  end if;
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  if v_q.status <> 'sent' then
    raise exception 'only a sent quote is decided' using errcode = 'DKQ03';
  end if;
  select * into v_rev from public.customer_quote_revisions r
   where r.quote_id = v_q.id and r.revision = p_revision;
  if v_rev.id is null or v_rev.status <> 'sent' or v_rev.superseded_at is not null then
    raise exception 'only the current sent revision is decided' using errcode = 'DKQ03';
  end if;
  if exists (select 1 from public.customer_quote_revisions r where r.quote_id = v_q.id and r.status = 'draft') then
    raise exception 'an amendment is open: discard it first' using errcode = 'DKQ03';
  end if;
  if p_decided_on is null or p_decided_on > v_today or p_decided_on < v_rev.issued_on then
    raise exception 'the date of the decision is out of range' using errcode = 'DKQ06', detail = 'decided_on';
  end if;
  if p_decision = 'accepted' and p_decided_on > v_rev.valid_until then
    raise exception 'the offer had expired on that date' using errcode = 'DKQ04';
  end if;
  -- and it still holds when the issuer records it: expiry is read on the business's
  -- own clock at recording time, not only against the date that was typed
  if p_decision = 'accepted' and v_today > v_rev.valid_until then
    raise exception 'the offer has expired: it can no longer be accepted' using errcode = 'DKQ04';
  end if;
  insert into public.customer_quote_decisions
    (quote_id, workspace_id, revision_id, decision, decided_on, source, evidence, recorded_by_member_id, recorded_by_issuer)
  values (v_q.id, p_workspace_id, v_rev.id, p_decision, p_decided_on, p_source,
          coalesce(btrim(p_evidence), ''), p_recorder, p_recorder is not null);
  update public.customer_quotes set status = p_decision where id = v_q.id;
  return jsonb_build_object('quote_id', v_q.id, 'decision', p_decision, 'revision', v_rev.revision,
                            'recorded_by_issuer', p_recorder is not null);
end
$function$
