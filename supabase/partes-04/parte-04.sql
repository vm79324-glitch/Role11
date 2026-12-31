-- ---------------------------------------------------------------------------

do $$
declare
  v_tbl text;
  v_pol record;
  v_col record;
begin
  foreach v_tbl in array array[
    'admin_users','app_settings','business_members','businesses','deals',
    'event_interests','events','favorites','notifications','owner_claims',
    'places','profiles','promo_likes','promos','reports','reviews',
    'submissions',
    'business_hours','interests','moderation_actions','payments',
    'subscriptions'
  ] loop
    if to_regclass('public.' || v_tbl) is null then
      continue;
    end if;
    execute format('alter table public.%I enable row level security', v_tbl);
    for v_pol in
      select policyname from pg_policies
       where schemaname = 'public' and tablename = v_tbl
    loop
      execute format('drop policy %I on public.%I', v_pol.policyname, v_tbl);
    end loop;
    for v_col in
      select column_name from information_schema.columns
       where table_schema = 'public' and table_name = v_tbl
    loop
      execute format('revoke all (%I) on table public.%I from public, anon, authenticated',
                     v_col.column_name, v_tbl);
    end loop;
    execute format('revoke all on table public.%I from public, anon, authenticated', v_tbl);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 4. Núcleo: profiles, businesses, events, places, reports, admin_users
--    (dono detectado entre nomes prováveis; sem dono detectável, escrita
--    fica só com o administrador — nunca abre para todo mundo)
-- ---------------------------------------------------------------------------

do $$
declare
  v_owner text;
  v_organizer text;
  v_reporter text;
  v_owner_cond text;
  v_org_cond text;
  v_rep_cond text;
begin
  select column_name into v_owner from information_schema.columns
   where table_schema = 'public' and table_name = 'businesses'
     and column_name in ('owner_id','user_id','created_by','profile_id')
   order by case column_name when 'owner_id' then 1 when 'user_id' then 2
                             when 'created_by' then 3 else 4 end
   limit 1;
  select column_name into v_organizer from information_schema.columns
   where table_schema = 'public' and table_name = 'events'
     and column_name in ('organizer_id','created_by','user_id','owner_id','profile_id')
   order by case column_name when 'organizer_id' then 1 when 'created_by' then 2
                             when 'user_id' then 3 when 'owner_id' then 4 else 5 end
   limit 1;
  select column_name into v_reporter from information_schema.columns
   where table_schema = 'public' and table_name = 'reports'
     and column_name in ('reporter_id','user_id','created_by','profile_id')
   order by case column_name when 'reporter_id' then 1 when 'user_id' then 2
                             when 'created_by' then 3 else 4 end
   limit 1;

  v_owner_cond := case when v_owner is not null
                       then format('%I::text = auth.uid()::text', v_owner)
                       else 'false' end;
  v_org_cond := case when v_organizer is not null
                     then format('%I::text = auth.uid()::text', v_organizer)
                     else 'false' end;
  v_rep_cond := case when v_reporter is not null
                     then format('%I::text = auth.uid()::text', v_reporter)
                     else 'false' end;

  -- profiles: anon nada; authenticated lê o próprio (admin, todos);
  -- insert só das colunas do app; update só nome/foto que existirem.
  grant select on public.profiles to authenticated;
  grant insert (id, account_type, display_name) on public.profiles to authenticated;
  if exists (select 1 from information_schema.columns
              where table_schema = 'public' and table_name = 'profiles'
                and column_name = 'name')
     and exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'profiles'
                    and column_name = 'avatar_url') then
    grant update (display_name, name, avatar_url) on public.profiles to authenticated;
  else
    grant update (display_name) on public.profiles to authenticated;
  end if;
  create policy profiles_read_own_or_admin on public.profiles
    for select to authenticated
    using (id = auth.uid() or public.is_admin());
  create policy profiles_insert_own on public.profiles
    for insert to authenticated
    with check (id = auth.uid());
  create policy profiles_update_own_or_admin on public.profiles
    for update to authenticated
    using (id = auth.uid() or public.is_admin())
    with check (id = auth.uid() or public.is_admin());

  -- businesses: público só aprovada; dono vê as próprias; admin vê todas
  -- (inclusive pendentes, que é a lista do ADM). Dono ativo cria como
  -- pendente e não se aprova: update de não-admin não grava 'approved'.
  grant select on public.businesses to anon, authenticated;
  grant insert, update, delete on public.businesses to authenticated;
  execute format(
    'create policy businesses_read on public.businesses '
    || 'for select to anon, authenticated '
    || 'using (status = ''approved'' or %s or public.is_admin())', v_owner_cond);
  execute format(
    'create policy businesses_insert on public.businesses '
    || 'for insert to authenticated '
    || 'with check (public.is_admin() or (%s and public.is_active_user() '
    || 'and status = ''pending''))', v_owner_cond);
  execute format(
    'create policy businesses_update on public.businesses '
    || 'for update to authenticated '
    || 'using (%s or public.is_admin()) '
    || 'with check (public.is_admin() or (%s and public.is_active_user() '
    || 'and status <> ''approved''))', v_owner_cond, v_owner_cond);
  execute format(
    'create policy businesses_delete on public.businesses '
    || 'for delete to authenticated '
    || 'using (%s or public.is_admin())', v_owner_cond);

  -- events: anon/authenticated leem só publicado de organizador ativo (ou
  -- curadoria sem organizador); dono vê os próprios; admin vê todos. É
  -- isto que torna seguro o SELECT anon dado direto no banco.
  grant select on public.events to anon, authenticated;
  grant insert, update, delete on public.events to authenticated;
  if v_organizer = 'organizer_id' then
    create policy events_read on public.events
      for select to anon, authenticated
      using (
        (status = 'published' and (organizer_id is null
                                   or public.profile_is_active(organizer_id)))
        or organizer_id = auth.uid()
