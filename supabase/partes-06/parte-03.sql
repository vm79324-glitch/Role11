-- 0b. Expressão de participação (05) com fallback para o 04 ----------------
-- Guardada em GUC local para as políticas dinâmicas abaixo.
do $$
begin
  if exists (select 1 from pg_proc p
              join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.proname = 'can_participate'
               and p.pronargs = 0) then
    perform set_config('bora.participa', 'public.can_participate()', true);
  elsif exists (select 1 from pg_proc p
                 join pg_namespace n on n.oid = p.pronamespace
                where n.nspname = 'public'
                  and p.proname = 'is_active_user' and p.pronargs = 0) then
    raise notice 'can_participate() ausente (05 nao aplicado?): usando is_active_user().';
    perform set_config('bora.participa', 'public.is_active_user()', true);
  else
    raise notice 'can_participate()/is_active_user() ausentes: participacao sem trava extra (rodar 04/05).';
    perform set_config('bora.participa', 'true', true);
  end if;
end $$;

-- 1. Lugares: colunas do app + leitura pública só do publicado ------------
do $$
declare
  v_cols text;
  v_pol record;
begin
  if to_regclass('public.places') is not null then
    alter table public.places
      add column if not exists detail text not null default '',
      add column if not exists location_text text not null default '',
      add column if not exists kind text not null default 'turismo',
      add column if not exists photo_url text,
      add column if not exists status text not null default 'draft',
      add column if not exists age_rating smallint not null default 0,
      add column if not exists has_alcohol boolean not null default false;
    -- Backfill a partir das colunas antigas, só onde estiver vazio.
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'places'
                  and column_name = 'note') then
      if exists (select 1 from public.places
                  where coalesce(detail, '') = '' and note is not null) then
        update public.places
           set detail = coalesce(nullif(detail, ''), note, '');
      end if;
    end if;
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'places'
                  and column_name = 'address') then
      if exists (select 1 from public.places
                  where coalesce(location_text, '') = ''
                    and address is not null) then
        update public.places
           set location_text = coalesce(nullif(location_text, ''), address, '');
      end if;
    end if;
    if exists (select 1 from public.places
                where kind not in ('turismo', 'arredores')
                   or status::text not in
                      ('draft', 'published', 'approved', 'removed')) then
      update public.places
         set kind = case when kind in ('turismo', 'arredores')
                         then kind else 'turismo' end,
             status = case when status::text in
                                ('draft', 'published', 'approved', 'removed')
                           then status else 'draft' end;
    end if;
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
    -- Derruba TODA política antiga da tabela (permissiva extra se soma
    -- em OR e furaria a trava), menos as restritivas de idade do 05.
    for v_pol in
      select policyname from pg_policies
       where schemaname = 'public' and tablename = 'places'
         and policyname not like '%\_age\_gate\_%'
    loop
      execute format('drop policy %I on public.places', v_pol.policyname);
    end loop;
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

