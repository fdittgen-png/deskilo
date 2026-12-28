-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.send_customer_quote_v1(p_workspace_id uuid, p_quote_id uuid, p_revision integer, p_expected_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_dry jsonb;
  v_frozen jsonb;
begin
  v_actor := public.customer_quote_actor(p_workspace_id);
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  select * into v_rev from public.customer_quote_revisions r
   where r.quote_id = v_q.id and r.revision = p_revision for update;
  if v_rev.id is null then raise exception 'unknown revision' using errcode = 'DKQ01'; end if;
  if v_rev.status = 'sent' then
    -- sending again answers the same frozen revision, with no second reference
    return jsonb_build_object('quote_id', v_q.id, 'reference', v_q.reference,
                              'revision', v_rev.revision, 'replayed', true);
  end if;
  if v_q.status not in ('draft', 'sent') then
    raise exception 'this quote can no longer be sent' using errcode = 'DKQ03';
  end if;
  if v_rev.draft_version is distinct from p_expected_version then
    raise exception 'the draft changed since it was read' using errcode = 'DKQ02';
  end if;
  if v_rev.valid_until < public.workspace_today(p_workspace_id) then
    raise exception 'the offer is already past its validity' using errcode = 'DKQ04';
  end if;
  perform public.document_lines_complete(p_workspace_id, v_rev.lines);
  perform public.document_prices_current(p_workspace_id, v_q.subject_member_id, v_rev.lines, v_rev.issued_on, null, null, null);
  v_dry := public.customer_quote_dry_run(p_workspace_id, v_actor, v_q.subject_member_id,
                                         v_rev.lines, v_rev.issued_on,
                                         public.document_goods_abroad(p_workspace_id, v_q.subject_member_id, v_rev.header, v_rev.lines, v_q.id, null));
  v_dry := public.goods_abroad_joined(v_dry, public.document_goods_abroad(p_workspace_id, v_q.subject_member_id,
                                                                              v_rev.header, v_rev.lines, v_q.id, null));
  if jsonb_array_length(v_dry -> 'missing') > 0 then
    raise exception 'the quote is not complete' using errcode = 'DKQ06',
      detail = array_to_string(array(select jsonb_array_elements_text(v_dry -> 'missing')), ',');
  end if;
  if v_q.reference is null then
    update public.customer_quotes
       set reference = public.next_document_number(p_workspace_id, 'quote')
     where id = v_q.id returning * into v_q;
  end if;
  v_frozen := jsonb_build_object(
    'reference', v_q.reference, 'revision', v_rev.revision, 'subject_id', v_q.subject_member_id,
    'issued_on', v_rev.issued_on, 'valid_until', v_rev.valid_until,
    'buyer_reference', v_rev.buyer_reference, 'purchase_order', v_rev.purchase_order, 'notes', v_rev.notes,
    'lines_input', v_rev.lines,
    'header', v_rev.header,
    'lines', v_dry #> '{result,lines}',
    'totals', jsonb_build_object('total_cents', v_dry #> '{result,total_cents}',
                                 'currency', v_dry #> '{result,currency}',
                                 'vat_totals', v_dry #> '{result,vat_totals}'));
  update public.customer_quote_revisions r
     set superseded_at = now()
   where r.quote_id = v_q.id and r.status = 'sent' and r.superseded_at is null;
  update public.customer_quote_revisions set
    status = 'sent', frozen = v_frozen, sent_at = now(), sent_by_member_id = v_actor.id,
    content_digest = encode(sha256(convert_to(v_frozen::text, 'UTF8')), 'hex')
   where id = v_rev.id returning * into v_rev;
  update public.customer_quotes set status = 'sent' where id = v_q.id;
  return jsonb_build_object('quote_id', v_q.id, 'reference', v_q.reference,
                            'revision', v_rev.revision, 'digest', v_rev.content_digest, 'replayed', false);
end
$function$
