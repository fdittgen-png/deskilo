-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- The German till export says which day close each record belongs to.
--
--   * A business with several sites can close each of them by itself, so one day can have several closes. Each receipt, cash
--     movement and refund of counter_dsfinvk_period_v1 names the close its till session was counted in (`day_close`, empty: none
--     yet) and the site of its till (`site_id`, empty: none).
--   * A correction and a refund of another way than cash have no till session of their own: they go with the receipt that
--     was sold, as the report of the day close counts them.

-- ── which close, which site ──
-- The day close and the site of the till session [p_session_id]; without one, of the receipt [p_receipt_id] or of the one it corrects.
create function public.counter_dsfinvk_filed_under(p_workspace_id uuid, p_session_id uuid, p_receipt_id uuid)
returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('site_id', coalesce(max(t.site_id::text), ''), 'day_close', coalesce(max(d.number), ''))
    from public.counter_till_sessions s
    join public.counter_tills t on t.workspace_id = s.workspace_id and t.id = s.till_id
    left join public.counter_day_closes d on d.workspace_id = s.workspace_id and d.id = s.day_close_id
   where s.workspace_id = p_workspace_id
     and s.id = coalesce(p_session_id,
           (select coalesce(r.till_session_id, o.till_session_id) from public.counter_receipts r
              left join public.counter_receipts o on o.workspace_id = r.workspace_id and o.id = r.corrects_receipt_id
             where r.workspace_id = p_workspace_id and r.id = p_receipt_id))
$$;
revoke execute on function public.counter_dsfinvk_filed_under(uuid, uuid, uuid) from public, anon, authenticated;

-- ── the period ──
-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
do $patch$
declare v_def text := pg_get_functiondef('public.counter_dsfinvk_period_v1(uuid, date, date)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$ and t.state = 'accepted'), '[]'::jsonb))
        order by r.finalized_at, r.number)$o$,
    $n$ and t.state = 'accepted'), '[]'::jsonb))
        || public.counter_dsfinvk_filed_under(p_workspace_id, r.till_session_id, r.id)
        order by r.finalized_at, r.number)$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$counter_dsfinvk_transfer_tse(p_workspace_id, e.request_id)) order by$o$,
    $n$counter_dsfinvk_transfer_tse(p_workspace_id, e.request_id))
        || public.counter_dsfinvk_filed_under(p_workspace_id, e.session_id, null) order by$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$counter_dsfinvk_transfer_tse(p_workspace_id, f.request_id)) order by$o$,
    $n$counter_dsfinvk_transfer_tse(p_workspace_id, f.request_id))
        || public.counter_dsfinvk_filed_under(p_workspace_id, f.till_session_id, f.receipt_id) order by$n$);
  if v_def is null then raise exception 'counter_dsfinvk_period_v1 is not the function this was written for' using errcode = 'P0001'; end if;
  execute v_def;
end $patch$;

select public.set_deskilo_schema_version(1579);
