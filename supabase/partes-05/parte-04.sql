-- 7. Gatilhos de proteção ---------------------------------------------------
create or replace function public.protect_age_band()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Empresa só com 18+.
  if new.account_type = 'empresa' and coalesce(new.age_band, '') <> '18+' then
    raise exception 'Conta de empresa exige faixa etária 18+.'
      using errcode = 'check_violation';
  end if;
  if tg_op = 'INSERT' then
    if new.age_band is not null and new.age_declared_at is null then
      new.age_declared_at := now();
    end if;
    return new;
  end if;
  -- Adolescente não se promove a 18+ sozinho; só o administrador corrige.
  if old.age_band = '14-17' and new.age_band = '18+'
     and not public.is_admin() then
    raise exception 'Troca de faixa etária de adolescente exige o administrador.'
      using errcode = 'check_violation';
  end if;
  if new.age_band is distinct from old.age_band then
    new.age_declared_at := now();
  end if;
  return new;
end $$;

-- Espelho account_blocked <-> status/is_active. Nome zz_ de propósito:
-- gatilhos BEFORE disparam em ordem alfabética, então este roda DEPOIS
-- de protect_age_band/protect_profile (04) e espelha o estado final —
-- inclusive bloqueio/desbloqueio pelas funções admin_* do 03, que só
-- mexem em status.
create or replace function public.sync_account_blocked()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'UPDATE'
     and new.account_blocked is distinct from old.account_blocked
     and new.status is not distinct from old.status
     and new.is_active is not distinct from old.is_active then
    -- Mudou só o espelho (código legado): ele manda no status.
    new.status := case when new.account_blocked then 'blocked' else 'active' end;
    new.is_active := not new.account_blocked;
  else
    new.account_blocked :=
      (new.status = 'blocked' or not coalesce(new.is_active, true));
  end if;
  return new;
end $$;

do $$
begin
  drop trigger if exists protect_age_band on public.profiles;
  create trigger protect_age_band
    before insert or update on public.profiles
    for each row execute function public.protect_age_band();
  drop trigger if exists zz_sync_account_blocked on public.profiles;
  create trigger zz_sync_account_blocked
    before insert or update on public.profiles
    for each row execute function public.sync_account_blocked();
  -- Cliente declara a própria faixa e a ciência do responsável;
  -- age_declared_at/account_blocked/status nunca pelo cliente.
  grant insert (age_band, guardian_ack_at) on public.profiles to authenticated;
  grant update (age_band, guardian_ack_at) on public.profiles to authenticated;
end $$;

-- 8. Conferência final (só contagens/flags, sem dado pessoal) ---------------
-- Esperado: birth_date_existe=false, account_blocked_existe=true,
-- tabelas_com_age_rating=3, current_user_age_sem_birth_date=true
-- (ou a função não existe), funcoes_legadas_com_birth_date=0.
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
    as politicas_idade;

commit;

notify pgrst, 'reload schema';
