-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release reads the two names it knows and asks the sending service as before)
--
-- The check before an invoice is issued also says whether the business has a platform that sends its bills: yes or no,
-- and nothing else about it. Whoever issues may not read the platform's settings, so the app had to ask the sending
-- service to learn that there is none.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text
language sql as $$
  select case when position(p_old in p_def) > 0 then replace(p_def, p_old, p_new) end
$$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.invoice_issue_draft(uuid,uuid,text,text,uuid,text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$  v_parties jsonb;
begin$a$, $b$  v_parties jsonb;
  v_sending boolean;
begin$b$);
  -- after the right to issue was checked
  v_def := pg_temp.anchor_replace(v_def, $a$  end if;
  begin
$a$, $b$  end if;
  -- whether a platform is stored, and nothing else about it: whoever issues may not read its settings
  v_sending := exists (select 1 from public.einvoice_credentials c where c.workspace_id = p_workspace_id);
  begin
$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$'parties', null)$a$, $b$'parties', null, 'sending_in_use', v_sending)$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$'parties', v_detail::jsonb)$a$, $b$'parties', v_detail::jsonb, 'sending_in_use', v_sending)$b$);
  if v_def is null then
    raise exception 'invoice_issue_draft is not the expected text' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1556);
