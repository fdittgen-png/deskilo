-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reset_workspace(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only owners may reset the workspace' using errcode = 'DKN01';
  end if;

  perform public.retention_refuse_unless_eligible('books', public.retention_assess_records(
    p_workspace_id, array['books'],
    (select coalesce(jsonb_agg(jsonb_build_object('issuer_site_id', x.site_id, 'document_date', x.day)), '[]'::jsonb)
       from (select l.site_id, max((l.created_at at time zone w.timezone)::date) as day
               from public.ledger_entries l join public.workspaces w on w.id = l.workspace_id
              where l.workspace_id = p_workspace_id
              group by l.site_id) x)));

  delete from public.event_decisions d
    using public.events e
    where d.event_id = e.id and e.workspace_id = p_workspace_id;
  delete from public.events where workspace_id = p_workspace_id;

  -- #1229 — the one place the append-only rule is deliberately stood
  -- down, for the one operation whose whole purpose is to empty the
  -- workspace. `true` makes it local to this transaction.
  perform set_config('deskilo.ledger_reset',
                     'public.ledger_entries'::regclass::oid::text, true);
  delete from public.ledger_entries where workspace_id = p_workspace_id;
  perform set_config('deskilo.ledger_reset', '', true);

  delete from public.quota_extensions where workspace_id = p_workspace_id;
  delete from public.reservations where workspace_id = p_workspace_id;

  delete from public.plan_images where workspace_id = p_workspace_id;
  delete from public.seat_accessories where workspace_id = p_workspace_id;
  delete from public.seats where workspace_id = p_workspace_id;
  delete from public.desks where workspace_id = p_workspace_id;
  delete from public.offices where workspace_id = p_workspace_id;
  delete from public.levels where workspace_id = p_workspace_id;
end;
$function$
