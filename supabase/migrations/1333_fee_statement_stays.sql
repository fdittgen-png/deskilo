-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two columns with a default, one trigger function; the commands and what they answer keep their form)
--
-- A teacher's confirmed statement stays with the person it was confirmed for.
--
--   * A line names its teacher's member when the statement is confirmed, and the teacher reads the lines that name them.
--   * A teacher without an account reads the statements confirmed so far once their entry gets its first account.
--   * What is there already without a member is the business's to read.

-- what is there now counts as settled; what comes from here on starts open
-- audience: all row readers (whoever reads a line reads whose it is, whoever reads a teacher's entry reads whether it has
-- an account)
alter table public.session_fee_lines add column owner_known boolean not null default true;
alter table public.session_fee_lines alter column owner_known set default false;
alter table public.session_practitioners add column had_account boolean not null default true;
alter table public.session_practitioners alter column had_account set default false;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $do$
declare
  v_def text;
begin
  -- whose a line is may be written on a confirmed statement; what it says and what it pays may not
  v_def := replace(pg_get_functiondef('public.session_fee_lines_guard()'::regprocedure), E'\r', '');
  v_def := pg_temp.anchor_replace(v_def, $o$to_jsonb(old) - public.system_column_names() - 'member_id' end;$o$,
    $n$to_jsonb(old) - public.system_column_names() - 'member_id' - 'owner_known' end;$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$to_jsonb(new) - public.system_column_names() - 'member_id' end;$o$,
    $n$to_jsonb(new) - public.system_column_names() - 'member_id' - 'owner_known' end;$n$);
  if v_def is null then
    raise exception 'an anchor of session_fee_lines_guard is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  v_def := replace(pg_get_functiondef('public.session_fee_statement_confirm_v1(uuid, uuid, int, uuid, boolean, bigint, boolean)'::regprocedure), E'\r', '');
  v_def := pg_temp.anchor_replace(v_def, $o$set member_id = p.member_id
    from public.session_practitioners p where l.statement_id = t.id and p.id = l.practitioner_id and p.member_id is not null;$o$,
    $n$set member_id = p.member_id, owner_known = p.had_account
    from public.session_practitioners p where l.statement_id = t.id and p.id = l.practitioner_id;$n$);
  if v_def is null then
    raise exception 'an anchor of session_fee_statement_confirm_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  v_def := replace(pg_get_functiondef('public.session_fee_my_statements_v1(uuid)'::regprocedure), E'\r', '');
  v_def := pg_temp.anchor_replace(v_def, $o$
          join public.session_practitioners p on p.id = l.practitioner_id
         where l.statement_id = t.id and coalesce(l.member_id, p.member_id) = v_me$o$, $n$
         where l.statement_id = t.id and l.member_id = v_me$n$);
  if v_def is null then
    raise exception 'an anchor of session_fee_my_statements_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$do$;

-- Before a teacher's entry is written: it keeps that it had an account, also once the account is gone.
create function public.session_practitioners_account()
returns trigger language plpgsql security definer set search_path = public as $function$
begin
  new.had_account := new.member_id is not null or case when tg_op = 'UPDATE' then old.had_account else new.had_account end;
  return new;
end;
$function$;
revoke execute on function public.session_practitioners_account() from public, anon, authenticated;
create trigger session_practitioners_account before insert or update on public.session_practitioners
  for each row execute function public.session_practitioners_account();

-- After an entry got its first account: the statements confirmed for the teacher before it are theirs to read.
create function public.session_practitioners_first_account()
returns trigger language plpgsql security definer set search_path = public as $function$
begin
  update public.session_fee_lines l set member_id = new.member_id, owner_known = true
    from public.session_fee_statements t
   where l.workspace_id = new.workspace_id and l.practitioner_id = new.id and not l.owner_known
     and t.id = l.statement_id and t.state = 'confirmed';
  return null;
end;
$function$;
revoke execute on function public.session_practitioners_first_account() from public, anon, authenticated;
create trigger session_practitioners_first_account after update of member_id on public.session_practitioners
  for each row when (new.member_id is not null and not old.had_account)
  execute function public.session_practitioners_first_account();

select public.set_deskilo_schema_version(1333);
