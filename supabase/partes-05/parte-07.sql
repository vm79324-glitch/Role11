-- 8. Conferência final (só contagens/flags, sem dado pessoal) ---------------
-- Esperado: birth_date_existe=false, account_blocked_existe=true,
-- tabelas_com_age_rating=3, current_user_age_sem_birth_date=true
-- (ou a função não existe), funcoes_legadas_com_birth_date=0,
-- gatilhos_legados_quebrados=0, politicas_com_posts=0.
-- funcoes_legadas_quebradas pode ser > 0 (revogadas, sem uso).
select
  exists (select 1 from information_schema.columns
           where table_schema = 'public' and table_name = 'profiles'
             and column_name = 'birth_date') as birth_date_existe,
  exists (select 1 from information_schema.columns
           where table_schema = 'public' and table_name = 'profiles'
             and column_name = 'account_blocked') as account_blocked_existe,
  (select count(*) from information_schema.columns
    where table_schema = 'public' and column_name = 'age_rating'
      and table_name in ('events', 'businesses', 'places'))
    as tabelas_com_age_rating,
  not exists (select 1 from pg_proc p
               join pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'public'
                and p.proname = 'current_user_age'
                and p.prosrc ilike '%birth_date%')
    as current_user_age_sem_birth_date,
  (select count(*) from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.prosrc ilike '%birth_date%')
    as funcoes_legadas_com_birth_date,
  (select count(*) from public.profiles where age_band = '14-17')
    as perfis_14_17,
  (select count(*) from public.profiles where age_band = '18+')
    as perfis_18_mais,
  (select count(*) from public.profiles where age_band is null)
    as perfis_sem_faixa,
  (select count(*) from pg_policies
    where schemaname = 'public' and policyname like '%\_age\_gate\_%')
    as politicas_idade,
  -- Quarentena: gatilhos/políticas quebrados devem ser 0. Funções
  -- quebradas podem sobrar (execute revogado; ex.: admin_delete_content
  -- antiga) — contagem informativa, não é falha.
  (select count(*) from pg_trigger t
     join pg_class c on c.oid = t.tgrelid
     join pg_namespace n on n.oid = c.relnamespace
     join pg_proc p on p.oid = t.tgfoid
    where not t.tgisinternal and n.nspname in ('public', 'auth')
      and pg_temp.bora_legado_quebrado(p.prosrc))
    as gatilhos_legados_quebrados,
  (select count(*) from pg_policies
    where schemaname = 'public'
      and (coalesce(qual, '') || ' ' || coalesce(with_check, ''))
          ~ '\mposts\M')
    as politicas_com_posts,
  (select count(*) from pg_proc p
     join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and pg_temp.bora_legado_quebrado(p.prosrc))
    as funcoes_legadas_quebradas;

drop function if exists pg_temp.bora_quarentena(boolean);
drop function if exists pg_temp.bora_legado_quebrado(text);

commit;

notify pgrst, 'reload schema';
