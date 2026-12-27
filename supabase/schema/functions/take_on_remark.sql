-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_remark(p_workspace uuid, p_kind text, p_rows uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_except uuid[];
  -- the rights are the same for every line: they are asked once
  v_reads jsonb := public.same_person_reads(p_workspace) || '{"detail": false}';
  v_list jsonb;
  r record;
  v_own jsonb;
  v_all jsonb;
begin
  if p_kind not in ('customers', 'suppliers') then return; end if;
  v_list := public.same_person_reads(p_workspace, p_kind);
  v_except := array(select public.take_on_withdrawn(p_workspace, 'customers') union all select public.take_on_withdrawn(p_workspace, 'suppliers'));
  for r in
    select t.id, public.take_on_person_facts(p_kind, t.data) as facts, coalesce(a.remarks, '[]'::jsonb) as alike
      from public.take_on_rows t left join public.take_on_written_alike(p_workspace, p_kind, p_rows, v_except) a on a.id = t.id
     where t.id = any (p_rows) and t.data is not null
  loop
    v_own := public.same_person_hits(p_workspace, r.facts, p_reads => v_reads, p_except => v_except) -> 'hits';
    -- whoever brings such a file reads its list, so without a hit of their own there is none for everybody either
    v_all := case when v_own = '[]'::jsonb then v_own
                  else public.same_person_hits(p_workspace, r.facts, p_reads => v_list, p_except => v_except) -> 'hits' end;
    v_own := public.take_on_remarks_of(v_own, r.alike);
    v_all := public.take_on_remarks_of(v_all, r.alike);
    continue when v_own = '[]'::jsonb;
    if v_all <> '[]'::jsonb then update public.take_on_rows set remarks = v_all where id = r.id; end if;
    if v_own <> v_all then
      insert into public.take_on_row_remarks (row_id, workspace_id, reader_id, remarks) values (r.id, p_workspace, auth.uid(), v_own)
      on conflict (row_id) do update set reader_id = excluded.reader_id, remarks = excluded.remarks;
    end if;
  end loop;
end;
$function$
