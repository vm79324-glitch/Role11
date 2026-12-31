-- 2. Interesse em rolê: distinguir "vou ir" de "tenho interesse" ----------
do $$
declare
  v_participa text := current_setting('bora.participa', true);
  v_check text;
  v_pol record;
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
  if exists (select 1 from public.event_interests
              where kind is null or kind not in ('vou', 'interesse')) then
    update public.event_interests
       set kind = 'interesse'
     where kind is null or kind not in ('vou', 'interesse');
  end if;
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

  alter table public.event_interests enable row level security;
  revoke all on table public.event_interests from public, anon, authenticated;
  grant select, insert, update, delete on public.event_interests to authenticated;
    -- Derruba TODA política antiga da tabela (permissiva extra se soma
    -- em OR e furaria a trava), menos as restritivas de idade do 05.
  for v_pol in
    select policyname from pg_policies
     where schemaname = 'public' and tablename = 'event_interests'
       and policyname not like '%\_age\_gate\_%'
  loop
    execute format('drop policy %I on public.event_interests', v_pol.policyname);
  end loop;
  drop policy if exists event_interests_read_own on public.event_interests;
  create policy event_interests_read_own on public.event_interests
    for select to authenticated
    using (user_id = auth.uid() or public.is_admin());
  -- A subconsulta em events passa pelo RLS + trava de idade do 05:
  -- menor não marca interesse em rolê 16+/18+ nem em rascunho.
  -- Subconsulta em events só se events.status existir; sem ela, a
  -- política cai para dono + participação (nunca 42P01/42703).
  if to_regclass('public.events') is not null
     and exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'events'
                    and column_name = 'status') then
    v_check := 'user_id = auth.uid() and ' || v_participa
      || ' and exists (select 1 from public.events e '
      || 'where e.id::text = event_interests.event_id::text '
      || 'and e.status::text = ''published'')';
  else
    raise notice 'events/status ausente: interesse sem subconsulta em events.';
    v_check := 'user_id = auth.uid() and ' || v_participa;
  end if;
  drop policy if exists event_interests_insert_own on public.event_interests;
  execute format(
    'create policy event_interests_insert_own on public.event_interests '
    || 'for insert to authenticated with check (%s)', v_check);
  drop policy if exists event_interests_update_own on public.event_interests;
  execute format(
    'create policy event_interests_update_own on public.event_interests '
    || 'for update to authenticated '
    || 'using (user_id = auth.uid() or public.is_admin()) '
    || 'with check (%s)', v_check);
  drop policy if exists event_interests_delete_own on public.event_interests;
  create policy event_interests_delete_own on public.event_interests
    for delete to authenticated
    using (user_id = auth.uid() or public.is_admin());
end $$;

-- 3. Interesse em lugar (ponto turístico/arredores) -------------------------
