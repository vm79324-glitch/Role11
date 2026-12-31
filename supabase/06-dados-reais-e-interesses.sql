-- Bora, Uruguaiana! — 06: dados reais, lugares e interesses
-- Preparado em 2026-12-31. Aplicar DEPOIS do 04 (endurecimento, já aplicado
-- e conferido) e do 05 (idade mínima 14+). Aditivo, transacional e
-- idempotente: não apaga tabela nem dado real.
--
-- Por que existe (achados da leitura pública em 2026-12-31):
--   * events/businesses já respondem ao visitante (vazios por enquanto);
--   * places NÃO tinha SELECT para anon e faltavam detail/location_text/
--     kind/photo_url — ponto turístico real não aparecia no app;
--   * event_interests não tinha kind ('vou' x 'interesse');
--   * não havia interesse em lugar nem contagem pública de lugares.
-- O cliente já lê tudo isto com fallback honesto: antes deste SQL, lugares
-- reais ficam fora e a tela mostra exemplos rotulados.

begin;

-- 1. Lugares: colunas do app + leitura pública só do publicado ------------
do $$
declare
  v_cols text;
begin
  if to_regclass('public.places') is not null then
    alter table public.places
      add column if not exists detail text not null default '',
      add column if not exists location_text text not null default '',
      add column if not exists kind text not null default 'turismo',
      add column if not exists photo_url text,
      add column if not exists status text not null default 'draft';
    -- Backfill a partir das colunas antigas, só onde estiver vazio.
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'places'
                  and column_name = 'note') then
      update public.places set detail = coalesce(nullif(detail, ''), note, '');
    end if;
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'places'
                  and column_name = 'address') then
      update public.places
         set location_text = coalesce(nullif(location_text, ''), address, '');
    end if;
    update public.places
       set kind = case when kind in ('turismo', 'arredores') then kind else 'turismo' end,
           status = case when status in ('draft', 'published', 'approved', 'removed')
                         then status else 'draft' end;
    if not exists (select 1 from pg_constraint
                    where conname = 'places_kind_check'
                      and conrelid = 'public.places'::regclass) then
      alter table public.places add constraint places_kind_check
        check (kind in ('turismo', 'arredores'));
    end if;
    if not exists (select 1 from pg_constraint
                    where conname = 'places_photo_url_check'
                      and conrelid = 'public.places'::regclass) then
      alter table public.places add constraint places_photo_url_check
        check (photo_url is null or photo_url ~ '^https://');
    end if;

    alter table public.places enable row level security;
    -- Leitura pública sem telefone/colunas sensíveis: só colunas seguras
    -- que existirem. Escrita continua só do administrador (curadoria).
    begin
      select string_agg(quote_ident(column_name), ', ' order by ordinal_position)
        into v_cols
        from information_schema.columns
       where table_schema = 'public' and table_name = 'places'
         and column_name in ('id', 'name', 'cat', 'area', 'note', 'tag',
                             'address', 'detail', 'location_text', 'kind',
                             'photo_url', 'status', 'age_rating', 'has_alcohol',
                             'lat', 'lng', 'created_at', 'updated_at');
      execute format('revoke all on table public.places from public, anon, authenticated');
      execute format('grant select (%s) on public.places to anon, authenticated', v_cols);
      execute format('grant insert, update, delete on public.places to authenticated');
    end;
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
begin
  if to_regclass('public.event_interests') is not null then
    alter table public.event_interests
      add column if not exists kind text not null default 'interesse';
    update public.event_interests
       set kind = 'interesse' where kind not in ('vou', 'interesse');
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

    alter table public.event_interests enable row level security;
    revoke all on table public.event_interests from public, anon, authenticated;
    grant select, insert, update, delete on public.event_interests to authenticated;
    drop policy if exists event_interests_read_own on public.event_interests;
    create policy event_interests_read_own on public.event_interests
      for select to authenticated
      using (user_id = auth.uid() or public.is_admin());
    drop policy if exists event_interests_insert_own on public.event_interests;
    create policy event_interests_insert_own on public.event_interests
      for insert to authenticated
      with check (user_id = auth.uid() and public.is_active_user()
                  and exists (select 1 from public.events e
                               where e.id::text = event_interests.event_id::text
                                 and e.status = 'published'));
    drop policy if exists event_interests_update_own on public.event_interests;
    create policy event_interests_update_own on public.event_interests
      for update to authenticated
      using (user_id = auth.uid() or public.is_admin())
      with check (user_id = auth.uid() and public.is_active_user());
    drop policy if exists event_interests_delete_own on public.event_interests;
    create policy event_interests_delete_own on public.event_interests
      for delete to authenticated
      using (user_id = auth.uid() or public.is_admin());
  end if;
end $$;

-- 3. Interesse em lugar (ponto turístico/arredores) -------------------------
create table if not exists public.place_interests (
  user_id uuid not null references public.profiles (id) on delete cascade,
  place_id text not null references public.places (id) on delete cascade,
  kind text not null default 'interesse' check (kind in ('vou', 'interesse')),
  created_at timestamptz not null default now(),
  primary key (user_id, place_id)
);
alter table public.place_interests enable row level security;
revoke all on table public.place_interests from public, anon, authenticated;
grant select, insert, update, delete on public.place_interests to authenticated;
drop policy if exists place_interests_read_own on public.place_interests;
create policy place_interests_read_own on public.place_interests
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());
drop policy if exists place_interests_insert_own on public.place_interests;
create policy place_interests_insert_own on public.place_interests
  for insert to authenticated
  with check (user_id = auth.uid() and public.is_active_user()
              and exists (select 1 from public.places p
                           where p.id::text = place_interests.place_id::text
                             and p.status::text in ('published', 'approved')));
drop policy if exists place_interests_update_own on public.place_interests;
create policy place_interests_update_own on public.place_interests
  for update to authenticated
  using (user_id = auth.uid() or public.is_admin())
  with check (user_id = auth.uid() and public.is_active_user());
drop policy if exists place_interests_delete_own on public.place_interests;
create policy place_interests_delete_own on public.place_interests
  for delete to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- 4. Contagens públicas (só números, sem quem marcou) -----------------------
-- Views de contagem agregada: nenhum dado pessoal sai daqui. Escrita de
-- cliente revogada explicitamente, como no 04.
drop view if exists public.event_interest_counts;
create view public.event_interest_counts as
  select event_id::text as event_id,
         count(*) filter (where kind = 'vou')::int as vou,
         count(*) filter (where kind = 'interesse')::int as interesse,
         count(*)::int as total
    from public.event_interests
   group by event_id;
drop view if exists public.place_interest_counts;
create view public.place_interest_counts as
  select place_id::text as place_id,
         count(*) filter (where kind = 'vou')::int as vou,
         count(*) filter (where kind = 'interesse')::int as interesse,
         count(*)::int as total
    from public.place_interests
   group by place_id;
revoke all on table public.event_interest_counts, public.place_interest_counts
  from public, anon, authenticated;
revoke insert, update, delete, truncate, references, trigger
  on table public.event_interest_counts, public.place_interest_counts
  from public, anon, authenticated;
grant select on public.event_interest_counts, public.place_interest_counts
  to anon, authenticated;

-- 5. Estabelecimentos reais: contato, horário, foto autorizada e fonte ----
-- Foto da fachada só aparece com photo_status='approved' (moderação do ADM)
-- e crédito/licença registrados. Nunca copiar foto do Google Maps/Street
-- View ou de terceiros sem licença/autorização.
do $$
begin
  if to_regclass('public.businesses') is not null then
    alter table public.businesses
      add column if not exists phone text,
      add column if not exists hours_text text,
      add column if not exists photo_url text,
      add column if not exists photo_credit text,
      add column if not exists photo_license text,
      add column if not exists photo_status text not null default 'none',
      add column if not exists source_url text,
      add column if not exists verified_at date;
    update public.businesses
       set photo_status = 'none'
     where photo_status not in ('none', 'pending', 'approved', 'rejected');
    if not exists (select 1 from pg_constraint
                    where conname = 'businesses_photo_status_check'
                      and conrelid = 'public.businesses'::regclass) then
      alter table public.businesses add constraint businesses_photo_status_check
        check (photo_status in ('none', 'pending', 'approved', 'rejected'));
    end if;
    if not exists (select 1 from pg_constraint
                    where conname = 'businesses_photo_url_check'
                      and conrelid = 'public.businesses'::regclass) then
      alter table public.businesses add constraint businesses_photo_url_check
        check (photo_url is null or photo_url ~ '^https://');
    end if;
  end if;
end $$;

-- 6. Conferência final (só contagens/flags, sem dado pessoal) ---------------
select
  (select count(*) from public.events where status = 'published') as roles_publicados,
  (select count(*) from public.businesses where status = 'approved') as empresas_aprovadas,
  (select count(*) from public.places
    where status::text in ('published', 'approved')) as lugares_publicados,
  has_table_privilege('anon', 'public.places', 'select') as anon_le_lugares,
  has_table_privilege('anon', 'public.event_interests', 'select') as anon_le_interesses,
  has_table_privilege('anon', 'public.place_interests', 'select') as anon_le_interesses_lugar,
  has_table_privilege('anon', 'public.event_interest_counts', 'select') as anon_le_contagem_roles,
  has_table_privilege('anon', 'public.place_interest_counts', 'select') as anon_le_contagem_lugares;

commit;

notify pgrst, 'reload schema';
