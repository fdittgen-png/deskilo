-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.financial_subject_command_v1(p_kind text, p_invoice_id uuid, p_request_id uuid, p_text text, p_part jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invoices;
  v_actor public.members;
  v_digest text;
  v_old public.financial_command_receipts;
  v_res jsonb;
begin
  select * into v_inv from public.invoices where id = p_invoice_id;
  if v_inv.id is null then raise exception 'unknown invoice' using errcode = 'DKB02'; end if;
  v_actor := public.my_active_member(v_inv.workspace_id);
  if not public.has_permission(v_inv.workspace_id, 'issueInvoices') then
    raise exception 'not allowed to issue invoices' using errcode = 'DKN01';
  end if;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKB02'; end if;
  v_digest := encode(sha256(convert_to((jsonb_build_object(
    'kind', p_kind, 'invoice_id', p_invoice_id, 'text', coalesce(p_text, '')
  ) || case when p_part is null then '{}'::jsonb else jsonb_build_object('part', p_part) end)::text, 'UTF8')), 'hex');

  perform pg_advisory_xact_lock(hashtextextended(
    'financial_command:' || v_inv.workspace_id::text || ':' || v_actor.id::text
      || ':' || p_request_id::text, 0));
  select * into v_old from public.financial_command_receipts r
   where r.workspace_id = v_inv.workspace_id
     and r.actor_member_id = v_actor.id and r.request_id = p_request_id;
  if found then
    if v_old.command_kind <> p_kind or v_old.payload_digest <> v_digest then
      raise exception 'request conflict: this request id was used for another command' using errcode = 'DKG30';
    end if;
    if v_old.state = 'applied' then
      return jsonb_build_object('pending', false, 'replayed', true);
    end if;
    return jsonb_build_object('pending', true, 'event_id', v_old.event_id, 'replayed', true);
  end if;

  if p_kind = 'invoice_void' then
    v_res := public.request_invoice_void(p_invoice_id, coalesce(p_text, ''), p_part);
  else
    v_res := public.request_refund(p_invoice_id, coalesce(p_text, ''), (p_part ->> 'amount_cents')::integer,
      (p_part ->> 'day')::date, p_part ->> 'way');
  end if;
  insert into public.financial_command_receipts
    (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state,
     event_id, subject_invoice_id)
  values (v_inv.workspace_id, v_actor.id, p_request_id, p_kind, v_digest,
    case when (v_res->>'pending')::boolean then 'pending' else 'applied' end,
    case when (v_res->>'pending')::boolean then (v_res->>'event_id')::uuid end,
    p_invoice_id);
  return v_res;
end;
$function$
