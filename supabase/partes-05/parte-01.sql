-- Bora, Uruguaiana! — 05: idade mínima 14 anos
-- Preparado em 2026-12-31, depois da decisão do dono: idade mínima 14 anos.
-- O 04 (endurecimento) já foi aplicado e conferido: este é o próximo passo,
-- antes do 06. Rodar inteiro no SQL Editor do Supabase.
-- Aditivo, transacional e idempotente: não apaga tabela nem dado.
--
-- Desenho (minimização, LGPD art. 14 + Lei 15.211/2025 ECA Digital):
--   * profiles.age_band guarda SÓ a faixa ('14-17' ou '18+'), nunca a data
--     de nascimento. Menor de 14 não tem faixa válida: não cria conta.
--   * profiles.guardian_ack_at registra quando a ciência do responsável foi
--     declarada (obrigatória para '14-17' antes de publicar/marcar).
--   * events/businesses/places.age_rating: 0=Livre, 14, 16, 18.
--     Bebida alcoólica (has_alcohol) e período madrugada forçam 18.
--   * Leitura: políticas RESTRICTIVE somam-se às permissivas do 04.
--     Anônimo e '14-17' só leem age_rating <= 14; '18+' lê tudo;
--     administrador lê tudo. Sem faixa declarada = padrão mais protetivo.
--   * Ninguém se promove de '14-17' para '18+' sozinho (gatilho): a troca
--     exige administrador, até existir verificação de idade confiável.
--     Autodeclaração não basta para conteúdo proibido a menores de 18
--     (ECA Digital, art. 9º, § 1º): o app não oferece esse conteúdo.
--   * Empresa: conta 'empresa' exige age_band = '18+' (gatilho).

begin;

-- 1. Colunas (guardadas por existência da tabela) -------------------------
do $$
begin
  if to_regclass('public.profiles') is not null then
    alter table public.profiles
      add column if not exists age_band text,
      add column if not exists guardian_ack_at timestamptz,
      add column if not exists age_declared_at timestamptz;
  end if;
  if to_regclass('public.events') is not null then
    alter table public.events
      add column if not exists age_rating smallint not null default 14,
      add column if not exists has_alcohol boolean not null default false;
  end if;
  if to_regclass('public.businesses') is not null then
    alter table public.businesses
      add column if not exists age_rating smallint not null default 0,
      add column if not exists has_alcohol boolean not null default false;
  end if;
  if to_regclass('public.places') is not null then
    alter table public.places
      add column if not exists age_rating smallint not null default 0,
      add column if not exists has_alcohol boolean not null default false;
  end if;
end $$;

-- 2. Travas de vocabulário --------------------------------------------------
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
  -- Madrugada é sempre 18+ (só se a coluna period existir, pós-04).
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

-- 3. Funções de faixa -------------------------------------------------------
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

revoke execute on function public.my_age_band() from public, anon;
revoke execute on function public.can_see_age_rating(smallint) from public, anon;
grant execute on function public.my_age_band() to authenticated;
grant execute on function public.can_see_age_rating(smallint) to authenticated;

-- 4. Políticas restritivas de leitura por idade -----------------------------
-- RESTRICTIVE: somam-se (AND) às políticas permissivas do 04, sem precisar
-- recriá-las. Anônimo não executa can_see_age_rating: a regra dele é direta.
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
