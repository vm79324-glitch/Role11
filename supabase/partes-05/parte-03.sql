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

revoke execute on function public.my_age_band() from public;
revoke execute on function public.can_see_age_rating(smallint) from public;
revoke execute on function public.can_participate() from public;
grant execute on function public.my_age_band() to anon, authenticated;
grant execute on function public.can_see_age_rating(smallint)
  to anon, authenticated;
grant execute on function public.can_participate() to authenticated;

-- 6. Políticas restritivas por idade ---------------------------------------
-- RESTRICTIVE: somam-se (AND) às políticas permissivas do 04, sem
-- recriá-las. Leitura por faixa; escrita só até a própria faixa e só
-- participando (administrador passa por can_see/can_participate).
do $$
declare
  v_tbl text;
begin
  foreach v_tbl in array array['events', 'businesses', 'places'] loop
    if to_regclass('public.' || v_tbl) is not null then
      execute format('drop policy if exists %I on public.%I',
                     v_tbl || '_age_gate_anon', v_tbl);
      execute format(
        'create policy %I on public.%I as restrictive for select '
        'to anon using (age_rating <= 14)',
        v_tbl || '_age_gate_anon', v_tbl);
      execute format('drop policy if exists %I on public.%I',
                     v_tbl || '_age_gate_auth', v_tbl);
      execute format(
        'create policy %I on public.%I as restrictive for select '
        'to authenticated using (public.can_see_age_rating(age_rating))',
        v_tbl || '_age_gate_auth', v_tbl);
      execute format('drop policy if exists %I on public.%I',
                     v_tbl || '_age_gate_insert', v_tbl);
      execute format(
        'create policy %I on public.%I as restrictive for insert '
        'to authenticated with check (public.can_participate() '
        'and public.can_see_age_rating(age_rating))',
        v_tbl || '_age_gate_insert', v_tbl);
      execute format('drop policy if exists %I on public.%I',
                     v_tbl || '_age_gate_update', v_tbl);
      execute format(
        'create policy %I on public.%I as restrictive for update '
        'to authenticated using (public.can_see_age_rating(age_rating)) '
        'with check (public.can_participate() '
        'and public.can_see_age_rating(age_rating))',
        v_tbl || '_age_gate_update', v_tbl);
    end if;
  end loop;
end $$;

