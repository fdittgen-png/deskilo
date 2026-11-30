-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_target(p_workspace_id uuid, p_operation text, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_member public.members;
  v_event public.events;
  v_name text;
begin
  -- #1623 — nor a percentage or a status the workflow would refuse.
  if p_operation = 'request_subscription_change'
     and (coalesce(p_args->>'pct', '') !~ '^\d{1,3}$'
          or (p_args->>'pct')::integer not between 0 and 100) then
    raise exception using errcode = '22023', message = 'pct';
  end if;
  if p_operation = 'request_member_status_change'
     and coalesce(p_args->>'status', '') not in ('active', 'paused', 'exited') then
    raise exception using errcode = '22023', message = 'status';
  end if;
  -- #1624 — a decision is yes or no, never something to guess at.
  if p_operation = 'respond_to_validation'
     and coalesce(p_args->>'accept', '') not in ('true', 'false') then
    raise exception using errcode = '22023', message = 'accept';
  end if;
  -- #1622 — a request a person could never approve is not put to them.
  if p_operation = 'request_invoice_issue'
     and coalesce(p_args->>'period', '') !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception using errcode = '22023', message = 'period';
  end if;
  if p_operation in ('request_invoice_void', 'request_refund') then
    select * into v_invoice from public.invoices
     where id = public.mcp_uuid_arg(p_args, 'invoice_id') and workspace_id = p_workspace_id;
    if v_invoice.id is null then return null; end if;
    return jsonb_build_object('kind', 'invoice', 'id', v_invoice.id, 'number', v_invoice.number,
      'total_cents', v_invoice.total_cents, 'currency', v_invoice.currency, 'period', v_invoice.period,
      'revision', md5(to_jsonb(v_invoice)::text));
  elsif p_operation in ('request_invoice_issue', 'request_member_status_change', 'request_subscription_change') then
    select * into v_member from public.members
     where id = public.mcp_uuid_arg(p_args, 'member_id') and workspace_id = p_workspace_id;
    if v_member.id is null then return null; end if;
    select coalesce(nullif(v_member.managed_name, ''), p.display_name, '') into v_name
      from (select 1) x left join public.profiles p on p.id = v_member.user_id;
    return jsonb_build_object('kind', 'member', 'id', v_member.id, 'name', v_name,
      'status', v_member.status, 'subscription_pct', v_member.subscription_pct,
      'revision', md5(to_jsonb(v_member)::text));
  elsif p_operation = 'respond_to_validation' then
    select * into v_event from public.events
     where id = public.mcp_uuid_arg(p_args, 'event_id') and workspace_id = p_workspace_id;
    -- #4146 -- an event the caller may not read is answered as one not found.
    if v_event.id is null
       or not public.booking_event_visible(v_event.workspace_id, v_event.reservation_id)
       or public.event_readable(v_event.workspace_id, v_event.type,
                                v_event.actor_member_id, v_event.subject_member_id) is not true then
      return null;
    end if;
    return jsonb_build_object('kind', 'event', 'id', v_event.id, 'type', v_event.type,
      'status', v_event.status, 'revision', md5(to_jsonb(v_event)::text));
  end if;
  return null;
end;
$function$
