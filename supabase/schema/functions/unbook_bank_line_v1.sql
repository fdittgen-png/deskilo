-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unbook_bank_line_v1(p_line_id uuid, p_reason text, p_request_id uuid, p_entry_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_in bigint;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.purchase_requests;
  v_digest text;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_ids uuid[];
  v_entry public.bank_line_entries;
begin
  select workspace_id, amount_cents into v_ws, v_in from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, case when v_in < 0 then 'recordOutgoingPayments' else 'issueInvoices' end);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  v_digest := md5(jsonb_build_object('line_id', p_line_id, 'entry_id', p_entry_id, 'reason', v_reason)::text);
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_done := public.request_stored(v_ws, p_request_id);
  if v_done.id is not null then
    if v_done.operation <> 'unbook_bank_line_v1' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  if v_reason = '' then
    raise exception 'state why the entry is undone' using errcode = 'DKB02';
  end if;
  if char_length(v_reason) > 300 then
    raise exception 'the reason is longer than 300 characters' using errcode = 'DKB02';
  end if;
  v_ids := array(select e.id from public.bank_line_entries_of(p_line_id) e where p_entry_id is null or e.id = p_entry_id);
  if cardinality(v_ids) = 0 then
    raise exception 'this movement carries no such entry' using errcode = 'DKB01';
  end if;
  if cardinality(v_ids) > 1 then
    raise exception 'this movement carries several entries: name the one to undo' using errcode = 'DKB02';
  end if;
  select * into v_entry from public.bank_line_entries where id = v_ids[1];
  if v_line.amount_cents > 0 and v_entry.direction = 'cost' and public.bank_line_left_cents(v_line) < v_entry.amount_cents then
    raise exception 'the payments or the income of this movement need this fee: undo one of them first' using errcode = 'DKB04';
  end if;
  if public.book_period_closed(v_ws, v_entry.entry_day) then
    perform public.refuse('DKB06', jsonb_build_object('day', v_entry.entry_day, 'what', 'entry'),
      'this entry is dated inside a closed period of the books');
  end if;
  insert into public.bank_line_entries (workspace_id, line_id, direction, amount_cents, category_id, category, vat_rate_id,
    vat_percent, net_cents, tax_cents, deductible_cents, entry_day, undoes_entry_id, reason, request_id, actor_member_id)
  values (v_ws, v_line.id, v_entry.direction, v_entry.amount_cents, v_entry.category_id, v_entry.category, v_entry.vat_rate_id,
    v_entry.vat_percent, v_entry.net_cents, v_entry.tax_cents, v_entry.deductible_cents, v_entry.entry_day, v_entry.id, v_reason,
    p_request_id, v_me);
  return public.request_finish(v_ws, p_request_id, 'unbook_bank_line_v1', v_digest, jsonb_build_object(
    'id', v_line.id, 'entry_id', v_entry.id, 'entries', public.bank_line_entries_json(v_line.id),
    'left_cents', public.bank_line_left_cents(v_line), 'status', public.bank_line_status(v_line), 'replayed', false));
end;
$function$
