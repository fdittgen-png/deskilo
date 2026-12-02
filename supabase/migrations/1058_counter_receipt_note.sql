-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- #4583 -- a counter sale carries the customer's note: the till's note cell and its basket set it on the draft, the
-- receipt prints it. A finalized receipt is never edited (counter_receipts_frozen), so the note it was sold with stays.
--
--   counter_receipts.note           the note, trimmed, in plain text (no control character but a line break or a
--                                   tab); null for none.
--   counter_receipt_draft_v1        restated from 1055: the body's `note` (at most 500 characters of plain text, refused
--                                   in words otherwise: receipt_essentials_missing, note) is kept on the receipt and
--                                   answered back.

alter table public.counter_receipts add column note text;
-- audience: all row readers

-- ── the draft keeps the note ─────────────────────────────────────────────────
-- restates 1055: 10 of 120 lines change
-- (its definition: the note read, kept and answered back, nothing else changed)
create or replace function public.counter_receipt_draft_v1(p_workspace_id uuid, p_request_id uuid, p_receipt_id uuid, p_expected_revision integer, p_body jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_ws public.workspaces;
  v_rec public.counter_receipts;
  v_cur text;
  v_basis text;
  v_subject uuid;
  v_kind text;
  v_ref text;
  v_tp date;
  v_calc jsonb;
  r jsonb;
  v_no int := 0;
  v_id uuid;
  v_result jsonb;
  v_state text;
  v_session uuid;
  v_note text;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or coalesce(jsonb_typeof(p_body), '') <> 'object' then
    perform public.refuse('DKL02', '{"reason": "request"}'::jsonb, 'a draft is made with a request id and its fields');
  end if;
  v_digest := md5(coalesce(p_receipt_id::text, '') || '|' || coalesce(p_expected_revision::text, '') || '|' || p_body::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_draft', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_ws from public.workspaces w where w.id = p_workspace_id;
  -- the business's own currency: a sale in another one is not a counter sale of this business
  v_cur := upper(coalesce(nullif(p_body ->> 'currency', ''), v_ws.currency_code));
  if v_cur is distinct from upper(v_ws.currency_code) then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'currency';
  end if;
  v_basis := coalesce(nullif(p_body ->> 'price_basis', ''), 'gross');
  v_kind := coalesce(nullif(p_body ->> 'source_kind', ''), 'counter');
  v_ref := coalesce(p_body ->> 'source_ref', '');
  if v_basis not in ('gross', 'net') or v_cur !~ '^[A-Z]{3}$' or v_kind !~ '^[a-z_]{1,32}$' or char_length(v_ref) > 200 then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'header';
  end if;
  -- #4583: the customer's note, printed on the receipt; none is null
  v_note := nullif(btrim(coalesce(p_body ->> 'note', '')), '');
  if char_length(v_note) > 500 or v_note ~ '[\x01-\x08\x0b-\x1f\x7f]' then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'note';
  end if;
  begin v_subject := nullif(p_body ->> 'financial_subject_id', '')::uuid; exception when invalid_text_representation then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'financial_subject';
  end;
  if v_subject is not null and not exists (select 1 from public.members m where m.id = v_subject and m.workspace_id = p_workspace_id) then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'financial_subject';
  end if;
  -- with the till sessions on, a sale belongs to the open session of its till
  if public.feature_effective(p_workspace_id, 'counterTillSessions') then
    v_session := public.counter_open_session(p_workspace_id, p_body ->> 'till_id');
  end if;
  v_tp := public.workspace_today(p_workspace_id);
  -- #4575: the receipt a supervisor's discount approval names, for counter_line_prices (a new sale has none yet)
  perform set_config('deskilo.counter_receipt', coalesce(p_receipt_id::text, ''), true);
  v_calc := public.counter_lines_of(p_workspace_id, public.counter_line_prices(p_workspace_id, v_kind, p_body -> 'lines'), v_cur, v_basis, v_tp);
  if jsonb_array_length(v_calc -> 'missing') > 0 then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02',
      detail = (select string_agg(x, ',') from jsonb_array_elements_text(v_calc -> 'missing') x);
  end if;
  if p_receipt_id is null then
    insert into public.counter_receipts (workspace_id, currency, price_basis, financial_subject_id, source_kind, source_ref, created_by_member_id,
                                         total_minor, tax_minor, note)
    values (p_workspace_id, v_cur, v_basis, v_subject, v_kind, v_ref, v_me,
            (v_calc #>> '{totals,gross_minor}')::bigint, (v_calc #>> '{totals,tax_minor}')::bigint, v_note)
    returning * into v_rec;
  else
    select * into v_rec from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
    if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
      raise exception 'this receipt is not an open draft' using errcode = 'DKL04';
    end if;
    if p_expected_revision is distinct from v_rec.revision then
      raise exception 'this receipt changed meanwhile' using errcode = 'DKL10';
    end if;
    -- a card authorization of this sale was asked for the offer as it was: the lines may change, but never below what the
    -- card holds (the sale could not be settled), and money already accepted is flagged for an explicit reconciliation
    -- (an authorization still out is flagged when its answer comes, 0895)
    if coalesce((select sum(t.amount_minor) from public.counter_tenders t
                  where t.receipt_id = v_rec.id and t.kind = 'card' and t.state in ('requested', 'accepted', 'unknown')), 0)
       > (v_calc #>> '{totals,gross_minor}')::bigint then
      raise exception 'the card tenders of this sale exceed the new total' using errcode = 'DKL06', detail = 'tender_sum';
    end if;
    update public.counter_tenders set reconciliation = 'needed'
     where receipt_id = v_rec.id and kind = 'card' and state = 'accepted' and reconciliation is null;
    update public.counter_receipts set currency = v_cur, price_basis = v_basis, financial_subject_id = v_subject,
           source_kind = v_kind, source_ref = v_ref, note = v_note, revision = revision + 1,
           total_minor = (v_calc #>> '{totals,gross_minor}')::bigint, tax_minor = (v_calc #>> '{totals,tax_minor}')::bigint
     where id = v_rec.id returning * into v_rec;
    delete from public.counter_receipt_lines where receipt_id = v_rec.id;
  end if;
  for r in select value from jsonb_array_elements(v_calc -> 'lines') loop
    v_no := v_no + 1;
    insert into public.counter_receipt_lines (workspace_id, receipt_id, line_no, item_id, variant_id, quantity, frozen, net_minor, tax_minor, gross_minor)
    values (p_workspace_id, v_rec.id, v_no, nullif(r ->> 'item_id', '')::uuid, nullif(r ->> 'variant_id', '')::uuid,
            (r #>> '{line,commercial,quantity}')::numeric, (r -> 'line') || jsonb_build_object('input', r -> 'input'),
            (r #>> '{line,commercial,amounts,net_minor}')::bigint, (r #>> '{line,commercial,amounts,tax_minor}')::bigint,
            (r #>> '{line,commercial,amounts,gross_minor}')::bigint);
  end loop;
  if v_session is not null then
    update public.counter_receipts set till_session_id = v_session where id = v_rec.id;
  end if;
  v_state := public.counter_operation_state(p_workspace_id, 'issue_receipt');
  v_result := jsonb_build_object('receipt_id', v_rec.id, 'revision', v_rec.revision, 'state', 'draft',
    'currency', v_cur, 'price_basis', v_basis, 'note', coalesce(v_note, ''), 'totals', v_calc -> 'totals',
    'lines', (select jsonb_agg(x -> 'line') from jsonb_array_elements(v_calc -> 'lines') x),
    'issue_receipt', v_state, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_draft', v_digest, v_result);
end;
$function$;
revoke execute on function public.counter_receipt_draft_v1(uuid, uuid, uuid, int, jsonb) from public, anon;
grant execute on function public.counter_receipt_draft_v1(uuid, uuid, uuid, int, jsonb) to authenticated;

select public.set_deskilo_schema_version(1058);
