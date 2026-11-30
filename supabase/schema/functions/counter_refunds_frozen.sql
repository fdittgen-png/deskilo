CREATE OR REPLACE FUNCTION public.counter_refunds_frozen()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  -- only the cascade of a business's own deletion is let through (its row is already gone), never an update
  if tg_op = 'DELETE' and pg_trigger_depth() > 1 and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  raise exception 'a refund is never edited or deleted' using errcode = 'DKL03';
end;
$function$
