-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_statement_v1(p_workspace_id uuid, p_member_id uuid, p_as_of date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_ws public.workspaces;
  v_cutoff timestamptz;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select * into v_member from public.members
   where id = p_member_id and workspace_id = p_workspace_id;
  if v_member.id is null or not public.may_view_member_finances(p_member_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if p_as_of is null then
    raise exception 'a statement names its date' using errcode = '22023';
  end if;
  select * into v_ws from public.workspaces where id = p_workspace_id;
  v_cutoff := ((p_as_of + 1)::timestamp at time zone coalesce(nullif(v_ws.timezone, ''), 'UTC'));
  return (
    with items as (
      select * from public.customer_statement_items(p_workspace_id, p_member_id, v_cutoff)
    ),
    currencies as (select distinct i.currency from items i)
    select jsonb_build_object(
             'member_id', v_member.id,
             'as_of', p_as_of,
             'cutoff', v_cutoff,
             'history_from', public.invoice_match_history_from(p_workspace_id),
             'currencies', coalesce(jsonb_agg(jsonb_build_object(
               'currency', c.currency,
               'still_due_cents', coalesce((select sum(i.amount_cents) from items i
                                             where i.currency = c.currency and i.kind = 'invoice'), 0),
               'unapplied_cents', coalesce(-(select sum(i.amount_cents) from items i
                                              where i.currency = c.currency and i.kind = 'credit'), 0),
               'balance_cents', coalesce((select sum(i.amount_cents) from items i where i.currency = c.currency), 0),
               'invoices', coalesce((select jsonb_agg(i.line order by i.sort_at, i.sort_key) from items i
                                      where i.currency = c.currency and i.kind = 'invoice'), '[]'::jsonb),
               'credits', coalesce((select jsonb_agg(i.line order by i.sort_at, i.item_id) from items i
                                     where i.currency = c.currency and i.kind = 'credit'), '[]'::jsonb))
             order by c.currency), '[]'::jsonb))
      from currencies c
  );
end;
$function$
