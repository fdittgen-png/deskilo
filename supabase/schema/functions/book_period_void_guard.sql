CREATE OR REPLACE FUNCTION public.book_period_void_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if old.voided_at is null and new.voided_at is not null
     and public.book_period_closed(new.workspace_id, public.book_local_day(new.workspace_id, new.issued_at)) then
    raise exception 'this invoice belongs to a closed period of the books: issue a credit note in the open period instead';
  end if;
  return new;
end;
$function$
