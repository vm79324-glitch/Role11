-- place_id nasce com o MESMO tipo de places.id (text ou uuid, conforme
-- o banco real): FK entre tipos diferentes abortaria a transação.
do $$
declare
  v_participa text := current_setting('bora.participa', true);
  v_place_id_type text;
  v_pol record;
begin
  if to_regclass('public.places') is null
     or to_regclass('public.profiles') is null then
    raise notice 'places/profiles ausentes: place_interests nao criada.';
    return;
  end if;
  select format_type(a.atttypid, a.atttypmod) into v_place_id_type
    from pg_attribute a
   where a.attrelid = 'public.places'::regclass
     and a.attname = 'id' and not a.attisdropped;
  if v_place_id_type is null then
    raise notice 'places sem coluna id: place_interests nao criada.';
    return;
  end if;
  execute format(
    'create table if not exists public.place_interests ('
    || 'user_id uuid not null references public.profiles (id) on delete cascade, '
    || 'place_id %s not null references public.places (id) on delete cascade, '
    || 'kind text not null default ''interesse'' '
    || 'check (kind in (''vou'', ''interesse'')), '
    || 'created_at timestamptz not null default now(), '
    || 'primary key (user_id, place_id))', v_place_id_type);
  alter table public.place_interests
    add column if not exists kind text not null default 'interesse',
    add column if not exists created_at timestamptz not null default now();
  if exists (select 1 from public.place_interests
              where kind is null or kind not in ('vou', 'interesse')) then
    update public.place_interests
       set kind = 'interesse'
     where kind is null or kind not in ('vou', 'interesse');
  end if;

  alter table public.place_interests enable row level security;
  revoke all on table public.place_interests from public, anon, authenticated;
  grant select, insert, update, delete on public.place_interests to authenticated;
    -- Derruba TODA política antiga da tabela (permissiva extra se soma
    -- em OR e furaria a trava), menos as restritivas de idade do 05.
  for v_pol in
    select policyname from pg_policies
     where schemaname = 'public' and tablename = 'place_interests'
       and policyname not like '%\_age\_gate\_%'
  loop
    execute format('drop policy %I on public.place_interests', v_pol.policyname);
  end loop;
  drop policy if exists place_interests_read_own on public.place_interests;
  create policy place_interests_read_own on public.place_interests
    for select to authenticated
    using (user_id = auth.uid() or public.is_admin());
  drop policy if exists place_interests_insert_own on public.place_interests;
  execute format(
    'create policy place_interests_insert_own on public.place_interests '
    || 'for insert to authenticated with check (user_id = auth.uid() and %s '
    || 'and exists (select 1 from public.places p '
    || 'where p.id::text = place_interests.place_id::text '
    || 'and p.status::text in (''published'', ''approved'')))', v_participa);
  drop policy if exists place_interests_update_own on public.place_interests;
  execute format(
    'create policy place_interests_update_own on public.place_interests '
    || 'for update to authenticated '
    || 'using (user_id = auth.uid() or public.is_admin()) '
    || 'with check (user_id = auth.uid() and %s '
    || 'and exists (select 1 from public.places p '
    || 'where p.id::text = place_interests.place_id::text '
    || 'and p.status::text in (''published'', ''approved'')))', v_participa);
  drop policy if exists place_interests_delete_own on public.place_interests;
  create policy place_interests_delete_own on public.place_interests
    for delete to authenticated
    using (user_id = auth.uid() or public.is_admin());
end $$;

-- 4. Contagens públicas (só números, sem quem marcou) -----------------------
-- Views de contagem agregada: nenhum dado pessoal sai daqui. Escrita de
-- cliente revogada explicitamente, como no 04.
do $$
begin
  if to_regclass('public.event_interests') is not null
     and exists (select 1 from information_schema.columns
                  where table_schema = 'public'
                    and table_name = 'event_interests'
                    and column_name = 'kind') then
    drop view if exists public.event_interest_counts;
    create view public.event_interest_counts as
      select event_id::text as event_id,
             count(*) filter (where kind = 'vou')::int as vou,
             count(*) filter (where kind = 'interesse')::int as interesse,
             count(*)::int as total
        from public.event_interests
       group by event_id;
    revoke all on table public.event_interest_counts
      from public, anon, authenticated;
    grant select on public.event_interest_counts to anon, authenticated;
  end if;
  if to_regclass('public.place_interests') is not null then
    drop view if exists public.place_interest_counts;
    create view public.place_interest_counts as
      select place_id::text as place_id,
             count(*) filter (where kind = 'vou')::int as vou,
             count(*) filter (where kind = 'interesse')::int as interesse,
             count(*)::int as total
        from public.place_interests
       group by place_id;
    revoke all on table public.place_interest_counts
      from public, anon, authenticated;
    grant select on public.place_interest_counts to anon, authenticated;
  end if;
end $$;

