-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two rows of export_tables; export_my_data patched at one anchor: two keys more)
--
-- #4997 -- the class publication tables of #4993 (1153) reach the exports. A business's workbook carries whether it
-- publishes its classes and which classes it lists (class_public_workspaces, class_listings: whole tables, as every
-- row of export_tables). A person's own export carries their consent to be listed as a teacher (without the account
-- id, which is theirs and names nobody else) and, for each business where a class booking made them a guest, that a
-- guest key links them there: the business and the guest's member record only, never the key itself.

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('class_public_workspaces', null),
('class_listings', null);
-- END EXPORT TABLE ROWS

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
  v_def text := pg_get_functiondef('public.export_my_data(uuid)'::regprocedure);
  v_new text;
begin
  v_new := pg_temp.anchor_replace(v_def,
    $o$                                      and c.member_id = v_me.id)
  );
end;$o$,
    $n$                                      and c.member_id = v_me.id)
  ) || jsonb_build_object(
    -- #4997 -- their consent to be listed as a teacher in the class directory, without the account id
    'class_teacher_opt_ins', (select coalesce(jsonb_agg(jsonb_build_object(
                                 'workspace_id', t.workspace_id, 'practitioner_id', t.practitioner_id,
                                 'member_id', t.member_id)), '[]'::jsonb)
                                from public.class_teacher_opt_ins t
                               where t.workspace_id = p_workspace_id and t.account_id = auth.uid()),
    -- #4997 -- that a guest key links them to this business's guest record: the key itself never leaves
    'class_guest_keys', (select coalesce(jsonb_agg(jsonb_build_object(
                            'workspace_id', g.workspace_id, 'member_id', g.member_id, 'has_key', true)), '[]'::jsonb)
                           from public.class_guest_keys g
                          where g.workspace_id = p_workspace_id and g.account_id = auth.uid())
  );
end;$n$);
  if v_new is null then
    raise exception '1159: the end of export_my_data is not where expected' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1159);
