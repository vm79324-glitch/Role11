-- 4. Travas de vocabulário --------------------------------------------------
do $$
declare
  v record;
begin
  for v in
    select * from (values
      ('profiles',   'profiles_age_band_check',
       'age_band is null or age_band in (''14-17'', ''18+'')'),
      ('events',     'events_age_rating_check',
       'age_rating in (0, 14, 16, 18)'),
      ('businesses', 'businesses_age_rating_check',
       'age_rating in (0, 14, 16, 18)'),
      ('places',     'places_age_rating_check',
       'age_rating in (0, 14, 16, 18)'),
      ('events',     'events_alcohol_age_check',
       'not has_alcohol or age_rating = 18'),
      ('businesses', 'businesses_alcohol_age_check',
       'not has_alcohol or age_rating = 18'),
      ('places',     'places_alcohol_age_check',
       'not has_alcohol or age_rating = 18')
    ) as t(tabela, trava, regra)
  loop
    if to_regclass('public.' || v.tabela) is not null
       and not exists (select 1 from pg_constraint
                        where conname = v.trava
                          and conrelid = ('public.' || v.tabela)::regclass) then
      execute format('alter table public.%I add constraint %I check (%s)',
                     v.tabela, v.trava, v.regra);
    end if;
  end loop;
  if to_regclass('public.events') is not null
     and exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'events'
                    and column_name = 'period')
     and not exists (select 1 from pg_constraint
                      where conname = 'events_madrugada_age_check'
                        and conrelid = 'public.events'::regclass) then
    alter table public.events
      add constraint events_madrugada_age_check
      check (period <> 'madrugada' or age_rating = 18);
  end if;
end $$;

-- 5. Funções de faixa -------------------------------------------------------

-- is_admin() é do 04; se faltar (ordem trocada), cria a versão mínima
-- a partir do que existir (admin_users e/ou profiles.role), para as
-- funções/políticas abaixo não abortarem por função ausente.
do $$
declare
  v_expr text;
begin
  if exists (select 1 from pg_proc p
              join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.proname = 'is_admin'
               and p.pronargs = 0) then
    return;
  end if;
  raise notice 'is_admin() ausente (04 nao aplicado?): criando versao minima.';
  if to_regclass('public.admin_users') is not null
     and exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'profiles'
                    and column_name = 'role') then
    v_expr := 'exists (select 1 from public.admin_users a '
           || 'where a.user_id = auth.uid()) or exists '
           || '(select 1 from public.profiles p where p.id = auth.uid() '
           || 'and p.role = ''admin'')';
  elsif to_regclass('public.admin_users') is not null then
    v_expr := 'exists (select 1 from public.admin_users a '
           || 'where a.user_id = auth.uid())';
  elsif exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'profiles'
                   and column_name = 'role') then
    v_expr := 'exists (select 1 from public.profiles p '
           || 'where p.id = auth.uid() and p.role = ''admin'')';
  else
    v_expr := 'false';
  end if;
  execute format(
    'create or replace function public.is_admin() returns boolean '
    'language sql stable security definer set search_path = public '
    'as $fn$ select auth.uid() is not null and (%s) $fn$', v_expr);
  revoke all on function public.is_admin() from public;
  grant execute on function public.is_admin() to anon, authenticated;
end $$;

create or replace function public.my_age_band()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select p.age_band from public.profiles p where p.id = auth.uid()
$$;

create or replace function public.can_see_age_rating(p_rating smallint)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(p_rating, 14) <= 14
      or public.my_age_band() = '18+'
      or public.is_admin()
$$;

-- Participar (marcar interesse, publicar) exige conta ativa, faixa
-- declarada e, para 14-17, ciência do responsável registrada.
create or replace function public.can_participate()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_admin() or exists (
    select 1 from public.profiles p
     where p.id = auth.uid()
       and p.status = 'active'
       and coalesce(p.is_active, true)
       and not coalesce(p.account_blocked, false)
       and (p.age_band = '18+'
            or (p.age_band = '14-17' and p.guardian_ack_at is not null)))
$$;

