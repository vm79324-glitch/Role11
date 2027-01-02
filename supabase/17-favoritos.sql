-- 17-favoritos.sql — Favoritos sincronizados (Bora, Uruguaiana!)
-- Amplia public.favorites (antes só lugares) para encontros,
-- estabelecimentos e lugares. Cada pessoa só vê/altera os próprios
-- favoritos (RLS favorites_own já existente). Idempotente.
begin;

alter table public.favorites add column if not exists target_kind text;
alter table public.favorites add column if not exists target_id text;
alter table public.favorites add column if not exists target_name text;
alter table public.favorites add column if not exists age_rating integer;

-- Linhas antigas de lugares ganham o novo formato.
update public.favorites
   set target_kind = 'place', target_id = place_id
 where target_kind is null and place_id is not null;

alter table public.favorites drop constraint if exists favorites_pkey;
alter table public.favorites alter column place_id drop not null;
alter table public.favorites alter column target_kind set not null;
alter table public.favorites alter column target_id set not null;
do $$
begin
  if not exists (select 1 from pg_constraint
                  where conname = 'favorites_pkey'
                    and conrelid = 'public.favorites'::regclass) then
    alter table public.favorites
      add constraint favorites_pkey primary key (user_id, target_kind, target_id);
  end if;
end $$;

do $$
begin
  if not exists (select 1 from pg_constraint
                  where conname = 'favorites_target_kind_check'
                    and conrelid = 'public.favorites'::regclass) then
    alter table public.favorites add constraint favorites_target_kind_check
      check (target_kind in ('event','business','place'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'favorites_target_id_check'
                    and conrelid = 'public.favorites'::regclass) then
    alter table public.favorites add constraint favorites_target_id_check
      check (target_id ~ '^[A-Za-z0-9_-]{1,80}$');
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'favorites_age_rating_check'
                    and conrelid = 'public.favorites'::regclass) then
    alter table public.favorites add constraint favorites_age_rating_check
      check (age_rating is null or age_rating in (0,14,16,18));
  end if;
end $$;

create unique index if not exists favorites_user_target_uidx
  on public.favorites (user_id, target_kind, target_id);

alter table public.favorites enable row level security;
revoke all on public.favorites from anon, public;
grant select, insert, update, delete on public.favorites to authenticated;

-- Limite simples anti-abuso: no máximo 200 favoritos por conta.
create or replace function public.limitar_favoritos()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from public.favorites where user_id = new.user_id) >= 200
     and not exists (select 1 from public.favorites
                      where user_id = new.user_id
                        and target_kind = new.target_kind
                        and target_id = new.target_id) then
    raise exception 'Limite de 200 favoritos atingido.' using errcode = 'P0001';
  end if;
  return new;
end $$;
drop trigger if exists trg_limitar_favoritos on public.favorites;
create trigger trg_limitar_favoritos
  before insert on public.favorites
  for each row execute function public.limitar_favoritos();

select
  exists(select 1 from information_schema.columns
          where table_schema='public' and table_name='favorites'
            and column_name='target_kind') as tem_target_kind,
  has_table_privilege('authenticated','public.favorites','select') as auth_le,
  has_table_privilege('anon','public.favorites','select') as anon_le,
  (select count(*) from pg_policies
    where schemaname='public' and tablename='favorites') as politicas;

commit;
