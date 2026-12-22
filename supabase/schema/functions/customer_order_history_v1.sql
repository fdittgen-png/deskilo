-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_history_v1(p_workspace_id uuid, p_order_id uuid, p_limit integer DEFAULT NULL::integer, p_before jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o public.customer_orders;
  v_paged boolean := p_limit is not null or p_before is not null;
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 50);
  v_at timestamptz;
  v_rank integer;
  v_id uuid;
  v_events jsonb;
  v_next jsonb;
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  select * into v_o from public.customer_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if p_before is not null then
    begin
      v_at := (p_before ->> 'at')::timestamptz;
      v_rank := (p_before ->> 'rank')::integer;
      v_id := (p_before ->> 'id')::uuid;
    exception when data_exception then
      v_at := null;
    end;
    if v_at is null or v_rank is null or v_id is null then
      raise exception 'the page to continue from is not one this history gave' using errcode = 'DKQ06', detail = 'before';
    end if;
  end if;

  with found as (
    select e.*, row_number() over (order by e.at desc, e.rank desc, e.id desc) as n
      from public.customer_order_events(v_o) e
     where p_before is null or (e.at, e.rank, e.id) < (v_at, v_rank, v_id)
  )
  select coalesce(jsonb_agg(
             jsonb_build_object('kind', f.kind, 'at', f.at, 'member_id', f.member_id,
               'actor', (select coalesce(nullif(btrim(public.profile_person_name(p)), ''), nullif(btrim(p.display_name), ''))
                           from public.members m join public.profiles p on p.id = m.user_id
                          where m.id = f.member_id and m.workspace_id = p_workspace_id))
             || jsonb_strip_nulls(jsonb_build_object('revision', f.revision, 'reason', f.reason,
                  'delivery_id', f.delivery_id, 'invoice_id', f.invoice_id, 'invoice_number', f.invoice_number))
             -- a page is newest first; the whole history stays oldest first
             order by case when v_paged then f.n else -f.n end)
           filter (where not v_paged or f.n <= v_limit), '[]'::jsonb),
         -- the last event of a full page, when another follows it
         (select jsonb_build_object('at', l.at, 'rank', l.rank, 'id', l.id) from found l
           where l.n = v_limit and exists (select 1 from found x where x.n > v_limit))
    into v_events, v_next
    from found f;
  if not v_paged then return v_events; end if;
  return jsonb_build_object('events', v_events, 'next', v_next);
end;
$function$
