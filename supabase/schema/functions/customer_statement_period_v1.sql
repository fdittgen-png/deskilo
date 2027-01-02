-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_statement_period_v1(p_workspace_id uuid, p_member_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_ws public.workspaces;
  v_tz text;
  v_a timestamptz;
  v_b timestamptz;
  v_open jsonb;
  v_prev jsonb;
  v_next jsonb;
  v_close jsonb;
  v_moves jsonb := '[]'::jsonb;
  v_history timestamptz;
  v_instants timestamptz[];
  t timestamptz;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select * into v_member from public.members
   where id = p_member_id and workspace_id = p_workspace_id;
  if v_member.id is null or not public.may_view_member_finances(p_member_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_from > p_to or p_to - p_from > 3660 then
    raise exception 'a period statement names its first and last day, at most ten years apart'
      using errcode = '22023';
  end if;
  select * into v_ws from public.workspaces where id = p_workspace_id;
  v_tz := coalesce(nullif(v_ws.timezone, ''), 'UTC');
  v_a := p_from::timestamp at time zone v_tz;
  v_b := (p_to + 1)::timestamp at time zone v_tz;
  v_open := public.customer_statement_items_keyed(p_workspace_id, p_member_id, v_a);
  v_prev := v_open;
  -- Every instant at which something of this customer changed; each one
  -- is a reading of their open items, so a period holds at most a thousand.
  select array_agg(x order by x) into v_instants from (
    select distinct x from (
      select i.issued_at from public.invoices i
       where i.workspace_id = p_workspace_id and i.member_id = any (public.member_records(p_member_id))
      union all
      select i.voided_at from public.invoices i
       where i.workspace_id = p_workspace_id and i.member_id = any (public.member_records(p_member_id))
      union all
      select le.created_at from public.ledger_entries le
       where le.workspace_id = p_workspace_id and le.member_id = any (public.member_records(p_member_id)) and le.kind = 'credit'
      union all
      select coalesce(a.happened_at, a.created_datetime) from public.purchase_obligations o
        join public.purchase_settlement_allocations a on a.workspace_id = o.workspace_id and a.obligation_id = o.id
        join public.ledger_entries le on le.id = o.legacy_member_credit_id
       where o.workspace_id = p_workspace_id and le.member_id = any (public.member_records(p_member_id))
      union all
      select cm.moved_at from public.ledger_credit_moves cm
       where cm.workspace_id = p_workspace_id and cm.from_member_id = any (public.member_records(p_member_id))
      union all
      select p.matched_at from public.invoice_match_payments p
       where p.workspace_id = p_workspace_id and p.booked_at is not null
         and p.invoice_id in (select i.id from public.invoices i
                               where i.workspace_id = p_workspace_id and i.member_id = any (public.member_records(p_member_id)))
      union all
      select h.at from public.invoice_match_history h
       where h.workspace_id = p_workspace_id
         and h.invoice_id in (select i.id from public.invoices i
                               where i.workspace_id = p_workspace_id and i.member_id = any (public.member_records(p_member_id)))
    ) s(x)
    where x >= v_a and x < v_b
    order by 1
  ) q;
  if coalesce(cardinality(v_instants), 0) > 1000 then
    raise exception 'too many changes in this period: choose a shorter one' using errcode = '54000';
  end if;
  foreach t in array coalesce(v_instants, '{}')
  loop
    v_next := public.customer_statement_items_keyed(p_workspace_id, p_member_id, t + interval '1 microsecond');
    v_moves := v_moves || public.customer_statement_moves(p_workspace_id, p_member_id, v_prev, v_next, t, v_tz);
    v_prev := v_next;
  end loop;
  v_close := public.customer_statement_items_keyed(p_workspace_id, p_member_id, v_b);
  -- Nothing changes after the last instant; were it to, it is still shown.
  v_moves := v_moves || public.customer_statement_moves(p_workspace_id, p_member_id, v_prev, v_close,
                                                         v_b - interval '1 microsecond', v_tz);
  v_history := public.invoice_match_history_from(p_workspace_id);
  return (
    with opening as (
      select e.value ->> 'currency' as currency, sum((e.value ->> 'amount_cents')::bigint) as cents
        from jsonb_each(v_open) e group by 1
    ),
    closing as (
      select e.value ->> 'currency' as currency, sum((e.value ->> 'amount_cents')::bigint) as cents
        from jsonb_each(v_close) e group by 1
    ),
    moves as (select m.value as mv, m.value ->> 'currency' as currency from jsonb_array_elements(v_moves) m),
    currencies as (
      select currency from opening union select currency from closing union select currency from moves
    )
    select jsonb_build_object(
             'member_id', v_member.id,
             'from', p_from,
             'to', p_to,
             'history_from', v_history,
             'reconstructed_before', v_a < v_history,
             'currencies', coalesce(jsonb_agg(jsonb_build_object(
               'currency', c.currency,
               'opening_cents', coalesce((select o.cents from opening o where o.currency = c.currency), 0),
               'closing_cents', coalesce((select l.cents from closing l where l.currency = c.currency), 0),
               'movements', coalesce((select jsonb_agg(m.mv order by m.mv ->> 'at', m.mv ->> 'kind' desc, m.mv ->> 'label')
                                        from moves m where m.currency = c.currency), '[]'::jsonb))
             order by c.currency), '[]'::jsonb))
      from currencies c
  );
end;
$function$
