-- Let a store belong to several categories.
-- stores.category_ids is the full list. stores.category_id stays as the first
-- one, so app versions already on users' phones keep working.
-- Safe to run more than once.

begin;

alter table public.stores
  add column if not exists category_ids text[] not null default '{}';

update public.stores
set category_ids = array[category_id::text]
where category_ids = '{}'
  and nullif(category_id::text, '') is not null;

create or replace function public.sync_store_categories()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  new_id text := nullif(new.category_id::text, '');
  old_id text;
  old_ids text[] := '{}';
begin
  if tg_op = 'UPDATE' then
    old_id := nullif(old.category_id::text, '');
    old_ids := old.category_ids;
  end if;

  -- Only category_id was written (older app, imports): swap that one category
  -- and keep the rest.
  if new.category_ids is not distinct from old_ids
     and new_id is distinct from old_id then
    new.category_ids := array_remove(array_remove(old_ids, old_id), new_id);
    if new_id is not null then
      new.category_ids := array_prepend(new_id, new.category_ids);
    end if;
  end if;

  new.category_ids := coalesce(new.category_ids, '{}');
  new.category_id := new.category_ids[1];
  return new;
end;
$$;

drop trigger if exists sync_store_categories on public.stores;
create trigger sync_store_categories
before insert or update of category_id, category_ids on public.stores
for each row execute function public.sync_store_categories();

-- A deleted category disappears from every store that had it.
create or replace function public.remove_deleted_category_from_stores()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.stores
  set category_ids = array_remove(category_ids, old.id::text)
  where old.id::text = any (category_ids);
  return old;
end;
$$;

drop trigger if exists remove_deleted_category_from_stores on public.categories;
create trigger remove_deleted_category_from_stores
after delete on public.categories
for each row execute function public.remove_deleted_category_from_stores();

commit;

notify pgrst, 'reload schema';
