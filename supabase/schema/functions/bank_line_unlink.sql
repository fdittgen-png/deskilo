-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_unlink(p_ws uuid, p_me uuid, p_line_id uuid, p_kind text, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_line public.bank_statement_lines;
  v_done public.bank_line_unlinks;
  v_link public.bank_line_links;
  v_reason text := left(btrim(coalesce(p_reason, '')), 300);
  v_id uuid;
begin
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_unlinks
   where workspace_id = p_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'unlink_id', v_done.id, 'link_id', v_done.link_id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_reason = '' then
    raise exception 'state why the movement is detached' using errcode = 'DKB02';
  end if;
  select * into v_link from public.bank_line_links k
   where k.line_id = p_line_id and k.kind = p_kind
     and ((p_kind = 'declared' and k.payment_ledger_id = v_line.payment_ledger_id)
          or (p_kind = 'refund' and k.invoice_id = v_line.invoice_id))
     and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id);
  if v_link.id is null then
    raise exception 'this movement is attached to nothing' using errcode = 'DKB01';
  end if;
  if p_kind = 'declared' and exists (select 1 from public.bank_line_receipts r where r.line_id = p_line_id) then
    raise exception 'another customer''s payment stands beside this one: undo that first' using errcode = 'DKB04';
  end if;
  insert into public.bank_line_unlinks (workspace_id, line_id, link_id, reason, request_id, actor_member_id)
  values (p_ws, p_line_id, v_link.id, v_reason, p_request_id, p_me)
  returning id into v_id;
  -- Open again: the declared payment keeps its invoices, the refund stays recorded; a line may take them again.
  if p_kind = 'declared' then
    update public.bank_statement_lines
       set payment_ledger_id = null, matched_by_member_id = null, matched_at = null
     where id = p_line_id
    returning * into v_line;
  else
    update public.bank_statement_lines
       set invoice_id = null, refund_id = null, matched_by_member_id = null, matched_at = null
     where id = p_line_id
    returning * into v_line;
  end if;
  return jsonb_build_object('id', p_line_id, 'unlink_id', v_id, 'link_id', v_link.id,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$function$
