  ] loop
    if to_regprocedure(v_sig) is not null then
      execute format('revoke all on function %s from public, anon', v_sig);
      execute format('grant execute on function %s to authenticated', v_sig);
    else
      raise notice 'funcao do app % nao existe neste banco: nada a conceder.', v_sig;
    end if;
  end loop;
end $$;

revoke all on function public.is_admin() from public;
revoke all on function public.profile_is_active(uuid) from public;
grant execute on function public.is_admin() to anon, authenticated;
grant execute on function public.profile_is_active(uuid) to anon, authenticated;
revoke all on function public.am_i_admin() from public, anon;
grant execute on function public.am_i_admin() to authenticated;
revoke all on function public.is_active_user() from public, anon;
grant execute on function public.is_active_user() to authenticated;

-- ---------------------------------------------------------------------------
-- 7. PostgREST: recarregar o cache de esquema (entregue no commit)
-- ---------------------------------------------------------------------------

notify pgrst, 'reload schema';

commit;

-- ---------------------------------------------------------------------------
-- 8. OPCIONAL, COMENTADO — só depois de ajustar o app (ver cabeçalho)
-- ---------------------------------------------------------------------------
-- Grant por coluna em profiles, sem email/role/blocked_*/updated_at:
--   revoke select on public.profiles from authenticated;
--   grant select (id, account_type, display_name, status, created_at)
--     on public.profiles to authenticated;
--   notify pgrst, 'reload schema';
-- Pré-requisitos: POST de perfil com ?select=id,account_type,display_name,
-- status; nenhum select=* em profiles no cliente.
--
-- Privilégios padrão para objetos futuros (conferir a Q13 do 04b antes):
--   alter default privileges for role postgres in schema public
--     revoke all on tables from anon, authenticated;
--   alter default privileges for role postgres in schema public
--     revoke all on sequences from anon, authenticated;
--   alter default privileges for role postgres in schema public
--     revoke execute on functions from public, anon, authenticated;

-- Conferência final: uma linha, só contagens/booleanos, sem dado pessoal.
-- Esperado: colunas_diretas_ok=true, profiles_is_active_ok=true,
-- admins_paralela_existe=false, anon_em_privadas=0,
-- anon_select_businesses_events=2, authenticated_select_nucleo=4,
-- tabelas_reais_com_rls = tabelas_reais_existentes (17 neste banco),
-- escrita_anon=0, escrita_anon_views=0.
select
  (exists (select 1 from information_schema.columns
            where table_schema = 'public' and table_name = 'businesses'
              and column_name = 'neighborhood')
   and exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'events'
                  and column_name in ('period', 'location_text')
                group by table_name having count(*) = 2))
    as colunas_diretas_ok,
  exists (select 1 from information_schema.columns
           where table_schema = 'public' and table_name = 'profiles'
             and column_name = 'is_active' and data_type = 'boolean'
             and is_nullable = 'NO')
    as profiles_is_active_ok,
  (to_regclass('public.admins') is not null) as admins_paralela_existe,
  (select count(*) from information_schema.role_table_grants
    where table_schema = 'public' and grantee in ('anon', 'PUBLIC')
      and table_name in ('profiles','reports','notifications','submissions',
                         'owner_claims','favorites','event_interests',
                         'promo_likes','business_members','app_settings',
                         'admin_users'))
    as anon_em_privadas,
  (select count(*) from information_schema.role_table_grants
    where table_schema = 'public' and grantee = 'anon'
      and privilege_type = 'SELECT'
      and table_name in ('businesses', 'events'))
    as anon_select_businesses_events,
  (select count(*) from information_schema.role_table_grants
    where table_schema = 'public' and grantee = 'authenticated'
      and privilege_type = 'SELECT'
      and table_name in ('profiles', 'reports', 'businesses', 'events'))
    as authenticated_select_nucleo,
  (select count(*) from pg_class c
     join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and c.relname in ('admin_users','app_settings','business_members',
                        'businesses','deals','event_interests','events',
                        'favorites','notifications','owner_claims','places',
                        'profiles','promo_likes','promos','reports',
                        'reviews','submissions'))
    as tabelas_reais_existentes,
  (select count(*) from pg_class c
     join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and c.relrowsecurity
      and c.relname in ('admin_users','app_settings','business_members',
                        'businesses','deals','event_interests','events',
                        'favorites','notifications','owner_claims','places',
                        'profiles','promo_likes','promos','reports',
                        'reviews','submissions'))
    as tabelas_reais_com_rls,
  (select count(*) from information_schema.role_table_grants
    where table_schema = 'public' and grantee in ('anon', 'PUBLIC')
      and privilege_type in ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE')
      and table_name in ('admin_users','app_settings','business_members',
                         'businesses','deals','event_interests','events',
                         'favorites','notifications','owner_claims','places',
                         'profiles','promo_likes','promos','reports',
                         'reviews','submissions'))
    as escrita_anon,
  (select count(*) from information_schema.role_table_grants
    where table_schema = 'public' and grantee in ('anon', 'PUBLIC')
      and privilege_type in ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE',
                             'REFERENCES', 'TRIGGER')
      and table_name in ('event_interest_counts', 'place_rating_summary',
                         'promo_like_counts'))
    as escrita_anon_views;
