    alter table public.places enable row level security;
    -- Leitura pública sem colunas sensíveis: só colunas seguras que
    -- existirem (inclui age_rating/has_alcohol, que as políticas
    -- restritivas do 05 leem). Escrita continua só do administrador.
    select string_agg(quote_ident(column_name), ', ' order by ordinal_position)
      into v_cols
      from information_schema.columns
     where table_schema = 'public' and table_name = 'places'
       and column_name in ('id', 'name', 'cat', 'area', 'note', 'tag',
                           'address', 'detail', 'location_text', 'kind',
                           'photo_url', 'status', 'age_rating', 'has_alcohol',
                           'lat', 'lng', 'created_at', 'updated_at');
    execute 'revoke all on table public.places from public, anon, authenticated';
    execute format('grant select (%s) on public.places to anon, authenticated', v_cols);
    execute 'grant insert, update, delete on public.places to authenticated';
    drop policy if exists places_read on public.places;
    create policy places_read on public.places
      for select to anon, authenticated
      using (status::text in ('published', 'approved') or public.is_admin());
    drop policy if exists places_write_admin on public.places;
    create policy places_write_admin on public.places
      for insert to authenticated with check (public.is_admin());
    drop policy if exists places_update_admin on public.places;
    create policy places_update_admin on public.places
      for update to authenticated
      using (public.is_admin()) with check (public.is_admin());
    drop policy if exists places_delete_admin on public.places;
    create policy places_delete_admin on public.places
      for delete to authenticated using (public.is_admin());
  end if;
end $$;

-- 2. Interesse em rolê: distinguir "vou ir" de "tenho interesse" ----------
do $$
declare
  v_participa text := current_setting('bora.participa', true);
begin
  if to_regclass('public.event_interests') is null then
    raise notice 'event_interests nao existe: secao pulada, auditar no 04b.';
    return;
  end if;
  if not exists (select 1 from information_schema.columns
                  where table_schema = 'public'
                    and table_name = 'event_interests'
                    and column_name = 'user_id')
     or not exists (select 1 from information_schema.columns
                     where table_schema = 'public'
                       and table_name = 'event_interests'
                       and column_name = 'event_id') then
    raise notice 'event_interests sem user_id/event_id: secao pulada, auditar.';
    return;
  end if;
  alter table public.event_interests
    add column if not exists kind text not null default 'interesse';
  update public.event_interests
     set kind = 'interesse' where kind is null or kind not in ('vou', 'interesse');
  alter table public.event_interests
    alter column kind set default 'interesse',
    alter column kind set not null;
  if not exists (select 1 from pg_constraint
                  where conname = 'event_interests_kind_check'
                    and conrelid = 'public.event_interests'::regclass) then
    alter table public.event_interests add constraint event_interests_kind_check
      check (kind in ('vou', 'interesse'));
  end if;
  -- Uma marca por pessoa/rolê (o cliente usa upsert). Só cria o índice
  -- único se não houver duplicado; duplicado é dado para revisar, não
  -- para apagar em silêncio.
  if not exists (select 1 from public.event_interests
                  group by user_id, event_id having count(*) > 1) then
    create unique index if not exists event_interests_user_event_uidx
      on public.event_interests (user_id, event_id);
  else
    raise notice 'event_interests tem duplicados: indice unico nao criado, revisar.';
  end if;

