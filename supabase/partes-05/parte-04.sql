-- 2b. Quarentena, 2ª passada: agora incluindo current_user_age() se o
-- reparo não a tiver curado (sobrecarga exótica). Se curou, ela fica.
select pg_temp.bora_quarentena(true);

-- 3. Normalização dos dados existentes (antes das travas) ------------------
-- Valores fora do vocabulário viram o padrão mais protetivo; conteúdo
-- com bebida/madrugada/bar vira 18+. Nenhuma linha é apagada.
do $$
begin
  -- UPDATE só se houver linha para corrigir: não dispara gatilho
  -- legado (nem o nosso) à toa, e tabela vazia é pulada em silêncio.
  if exists (select 1 from public.profiles
              where age_band is not null
                and age_band not in ('14-17', '18+')) then
    update public.profiles set age_band = null
     where age_band is not null and age_band not in ('14-17', '18+');
  end if;
  -- Bloqueio legado (account_blocked) manda no status; e vice-versa.
  if exists (select 1 from public.profiles
              where account_blocked and status <> 'blocked') then
    update public.profiles
       set status = 'blocked', is_active = false
     where account_blocked and status <> 'blocked';
  end if;
  if exists (select 1 from public.profiles
              where account_blocked is distinct from
                    (status = 'blocked'
                     or not coalesce(is_active, true))) then
    update public.profiles
       set account_blocked = (status = 'blocked'
                              or not coalesce(is_active, true))
     where account_blocked is distinct from
           (status = 'blocked' or not coalesce(is_active, true));
  end if;
  alter table public.profiles
    alter column account_blocked set default false,
    alter column account_blocked set not null;

  if to_regclass('public.events') is not null then
    if exists (select 1 from public.events where has_alcohol is null) then
      update public.events set has_alcohol = false where has_alcohol is null;
    end if;
    if exists (select 1 from public.events
                where age_rating is null
                   or age_rating not in (0, 14, 16, 18)) then
      update public.events set age_rating = 14
       where age_rating is null or age_rating not in (0, 14, 16, 18);
    end if;
    if exists (select 1 from public.events
                where has_alcohol and age_rating <> 18) then
      update public.events set age_rating = 18 where has_alcohol;
    end if;
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'events'
                  and column_name = 'period') then
      if exists (select 1 from public.events
                  where period = 'madrugada' and age_rating <> 18) then
        update public.events set age_rating = 18 where period = 'madrugada';
      end if;
    end if;
    alter table public.events
      alter column age_rating set default 14,
      alter column age_rating set not null,
      alter column has_alcohol set default false,
      alter column has_alcohol set not null;
  end if;
  if to_regclass('public.businesses') is not null then
    if exists (select 1 from public.businesses
                where has_alcohol is null) then
      update public.businesses set has_alcohol = false
       where has_alcohol is null;
    end if;
    if exists (select 1 from public.businesses
                where age_rating is null
                   or age_rating not in (0, 14, 16, 18)) then
      update public.businesses set age_rating = 14
       where age_rating is null or age_rating not in (0, 14, 16, 18);
    end if;
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'businesses'
                  and column_name = 'category') then
      if exists (select 1 from public.businesses
                  where category = 'bar_noite'
                    and (not has_alcohol or age_rating <> 18)) then
        update public.businesses
           set has_alcohol = true, age_rating = 18
         where category = 'bar_noite';
      end if;
    end if;
    if exists (select 1 from public.businesses
                where has_alcohol and age_rating <> 18) then
      update public.businesses set age_rating = 18 where has_alcohol;
    end if;
    alter table public.businesses
      alter column age_rating set default 0,
      alter column age_rating set not null,
      alter column has_alcohol set default false,
      alter column has_alcohol set not null;
  end if;
  if to_regclass('public.places') is not null then
    if exists (select 1 from public.places where has_alcohol is null) then
      update public.places set has_alcohol = false where has_alcohol is null;
    end if;
    if exists (select 1 from public.places
                where age_rating is null
                   or age_rating not in (0, 14, 16, 18)) then
      update public.places set age_rating = 14
       where age_rating is null or age_rating not in (0, 14, 16, 18);
    end if;
    if exists (select 1 from public.places
                where has_alcohol and age_rating <> 18) then
      update public.places set age_rating = 18 where has_alcohol;
    end if;
    alter table public.places
      alter column age_rating set default 0,
      alter column age_rating set not null,
      alter column has_alcohol set default false,
      alter column has_alcohol set not null;
  end if;
end $$;

