-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (project_work_v1 gains the action 'update', patched at an asserted anchor of its live definition)
--
-- A project is changed on the form it was created with: its name, customer, category, dates, hours and budget.
--   * The caller is an active member with the right to issue invoices, never a delegated assistant (command_actor); the
--     invoicing feature is on, as for every action of the door.
--   * The same rules as the create: the customer is a billing subject of the business (standalone_invoice_subject), the
--     name and the text are within their lengths, the last day is not before the first (the table's checks), and the
--     category is by identity the business's own and active, else DKX04 (freelance_projects_category_rules).
--   * A project of another business is not found: DKG11 (project, unknown).
--   * A period that would leave an entry outside it is refused: DKG11 (day, outside_project); nothing changes.
--   * A project whose kept text names no category and that is saved without a pick keeps its text (the category rules
--     link it when the text is a category's label).
--   * The other actions keep their meaning: an app that never sends 'update' sees no change.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if position(p_old in p_def) = 0 then
    return null;
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

do $patch$
declare
  v_def text;
  v_new text;
begin
  v_def := pg_get_functiondef('public.project_work_v1(uuid, text, jsonb)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $o$  return '{}';
 end if;
 select * into strict p from public.freelance_projects$o$,
    $n$  return '{}';
 elsif op='update' then
  perform public.command_actor(w,'issueInvoices','standaloneInvoicing');
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  update public.freelance_projects set customer=(data->>'customer')::uuid,title=data->>'title',category=data->>'category',
   category_id=nullif(data->>'category_id','')::uuid,starts=(data->>'starts')::date,ends=(data->>'ends')::date,
   hours=(data->>'hours')::numeric,budget=(data->>'budget')::numeric
   where workspace_id=w and id=key_id returning * into p;
  if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
  if exists(select from public.project_entries x where x.workspace_id=w and x.project=p.id and (x.day<p.starts or x.day>p.ends)) then
   perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'an entry lies outside the project dates');
  end if;
  return '{}';
 end if;
 select * into strict p from public.freelance_projects$n$);
  if v_new is null then
    raise exception 'project_work_v1: anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

select public.set_deskilo_schema_version(1165);
