-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_adjustment_say_v1(p_adjustment_id uuid, p_what text, p_seen_state text, p_credit_note_id uuid DEFAULT NULL::uuid, p_refund_id uuid DEFAULT NULL::uuid, p_sentence text DEFAULT NULL::text, p_owes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_record public.payment_adjustments;
  v_intent public.payment_intents;
  v_last public.payment_adjustment_answers;
  v_sentence text := nullif(btrim(p_sentence), '');
  v_asks boolean;
begin
  select * into v_record from public.payment_adjustments where id = p_adjustment_id;
  if v_record.id is null
     or not (v_record.workspace_id in (select public.workspaces_permitting(array['viewFinances', 'issueInvoices']))) then
    raise exception 'not allowed to answer for the payments of this workspace' using errcode = 'DKN01';
  end if;
  -- the provider's reports take the same lock: the record cannot turn while it is answered
  select * into v_intent from public.payment_intents where id = v_record.intent_id for update;
  select * into v_record from public.payment_adjustments where id = p_adjustment_id;
  if v_record.state is distinct from p_seen_state then
    raise exception 'the provider changed this record meanwhile' using errcode = 'DKW02';
  end if;
  v_asks := case v_record.kind when 'fee' then v_record.state = 'done' else public.payment_adjustment_holds(v_record.state) end;
  if not v_asks then
    raise exception 'this record holds no money: nothing is to be said of it' using errcode = 'DK409';
  end if;
  if p_what is null or p_what not in ('credit_note', 'refund', 'fee', 'words')
     or (p_what = 'credit_note') <> (p_credit_note_id is not null) or (p_what = 'refund') <> (p_refund_id is not null)
     or (p_what = 'words' and v_sentence is null) or length(v_sentence) > 500 then
    raise exception 'an answer names a credit note, a refund, a fee or a sentence' using errcode = 'DK409';
  end if;
  if p_what = 'credit_note' and not exists (
       select 1 from public.invoices c where c.id = p_credit_note_id and c.workspace_id = v_record.workspace_id
          and c.credit_of_invoice_id is not null and c.voided_at is null and public.member_pays_for(v_intent.member_id, c.member_id)) then
    raise exception 'this is not a credit note of the customer' using errcode = 'DK409', detail = 'document_gone';
  end if;
  if p_what = 'refund' and not exists (
       select 1 from public.credit_note_refunds f where f.id = p_refund_id and f.workspace_id = v_record.workspace_id
          and f.status = 'confirmed' and public.member_pays_for(v_intent.member_id, f.member_id)) then
    raise exception 'this is not a recorded refund of the customer' using errcode = 'DK409', detail = 'document_gone';
  end if;
  -- asked wherever it is not a fee, and only there
  if (p_what = 'fee' or v_record.kind = 'fee') <> (p_owes is null) or p_owes not in ('yes', 'no', 'undecided') then
    raise exception 'whether the customer owes the money again is to be said' using errcode = 'DK409';
  end if;
  select * into v_last from public.payment_adjustment_answers where adjustment_id = v_record.id order by position desc limit 1;
  if v_last.id is null
     or (v_last.what, v_last.credit_note_id, v_last.refund_id, v_last.sentence, v_last.owes, v_last.turns)
        is distinct from (p_what, p_credit_note_id, p_refund_id, v_sentence, p_owes, v_record.turns) then
    insert into public.payment_adjustment_answers
      (workspace_id, adjustment_id, position, what, credit_note_id, refund_id, sentence, owes, turns, said_by_member_id)
    values (v_record.workspace_id, v_record.id, greatest(coalesce(v_last.position, 0), 0) + 1, p_what, p_credit_note_id, p_refund_id, v_sentence, p_owes,
            v_record.turns, (select m.id from public.members m
                              where m.workspace_id = v_record.workspace_id and m.user_id = auth.uid() and m.status = 'active'));
  end if;
  perform public.payment_reversal_mark_follows(v_intent.id, true);
  return public.payment_adjustments_v1(v_record.workspace_id, v_intent.id) -> 0;
end;
$function$
