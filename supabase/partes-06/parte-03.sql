  alter table public.event_interests enable row level security;
  revoke all on table public.event_interests from public, anon, authenticated;
  grant select, insert, update, delete on public.event_interests to authenticated;
  drop policy if exists event_interests_read_own on public.event_interests;
  create policy event_interests_read_own on public.event_interests
    for select to authenticated
    using (user_id = auth.uid() or public.is_admin());
  -- A subconsulta em events passa pelo RLS + trava de idade do 05:
  -- menor não marca interesse em rolê 16+/18+ nem em rascunho.
  drop policy if exists event_interests_insert_own on public.event_interests;
  execute format(
    'create policy event_interests_insert_own on public.event_interests '
    || 'for insert to authenticated with check (user_id = auth.uid() and %s '
    || 'and exists (select 1 from public.events e '
    || 'where e.id::text = event_interests.event_id::text '
    || 'and e.status::text = ''published''))', v_participa);
  drop policy if exists event_interests_update_own on public.event_interests;
  execute format(
    'create policy event_interests_update_own on public.event_interests '
    || 'for update to authenticated '
    || 'using (user_id = auth.uid() or public.is_admin()) '
    || 'with check (user_id = auth.uid() and %s '
    || 'and exists (select 1 from public.events e '
    || 'where e.id::text = event_interests.event_id::text '
    || 'and e.status::text = ''published''))', v_participa);
  drop policy if exists event_interests_delete_own on public.event_interests;
  create policy event_interests_delete_own on public.event_interests
    for delete to authenticated
    using (user_id = auth.uid() or public.is_admin());
end $$;

-- 3. Interesse em lugar (ponto turístico/arredores) -------------------------
-- place_id nasce com o MESMO tipo de places.id (text ou uuid, conforme
-- o banco real): FK entre tipos diferentes abortaria a transação.
do $$
declare
  v_participa text := current_setting('bora.participa', true);
  v_place_id_type text;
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
  update public.place_interests
     set kind = 'interesse' where kind is null or kind not in ('vou', 'interesse');

  alter table public.place_interests enable row level security;
  revoke all on table public.place_interests from public, anon, authenticated;
  grant select, insert, update, delete on public.place_interests to authenticated;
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

