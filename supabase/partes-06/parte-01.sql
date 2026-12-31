-- Bora, Uruguaiana! — 06: dados reais, lugares e interesses (REVISADO)
-- Aplicar no SQL Editor do Supabase DEPOIS do 05 corrigido (idade
-- mínima 14+, faixa etária sem data de nascimento) e ANTES do 07.
-- Aditivo, transacional e idempotente: não apaga tabela nem dado real.
-- Não depende de birth_date nem de coluna que o 05 não tenha criado:
-- age_rating/has_alcohol são garantidos aqui também, por segurança.
--
-- Por que existe (achados da leitura pública em 2026-12-31):
--   * events/businesses já respondem ao visitante (vazios por enquanto);
--   * places NÃO tinha SELECT para anon e faltavam detail/location_text/
--     kind/photo_url — ponto turístico real não aparecia no app;
--   * event_interests não tinha kind ('vou' x 'interesse');
--   * não havia interesse em lugar nem contagem pública de lugares.
-- O cliente já lê tudo isto com fallback honesto: antes deste SQL,
-- lugares reais ficam fora e a tela mostra exemplos rotulados.
-- Interesse exige can_participate() do 05 (conta ativa + faixa
-- declarada + responsável se 14-17); sem o 05, cai para
-- is_active_user() do 04 — mas a ordem certa é 05 -> 06 -> 07.

begin;

set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- 0. Expressão de participação (05) com fallback para o 04 -----------------
-- Guardada em GUC local para as políticas dinâmicas abaixo.
do $$
begin
  if exists (select 1 from pg_proc p
              join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.proname = 'can_participate'
               and p.pronargs = 0) then
    perform set_config('bora.participa', 'public.can_participate()', true);
  else
    raise notice 'can_participate() ausente (05 nao aplicado?): usando is_active_user().';
    perform set_config('bora.participa', 'public.is_active_user()', true);
  end if;
end $$;

-- 1. Lugares: colunas do app + leitura pública só do publicado ------------
do $$
declare
  v_cols text;
begin
  if to_regclass('public.places') is not null then
    alter table public.places
      add column if not exists detail text not null default '',
      add column if not exists location_text text not null default '',
      add column if not exists kind text not null default 'turismo',
      add column if not exists photo_url text,
      add column if not exists status text not null default 'draft',
      add column if not exists age_rating smallint not null default 0,
      add column if not exists has_alcohol boolean not null default false;
    -- Backfill a partir das colunas antigas, só onde estiver vazio.
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'places'
                  and column_name = 'note') then
      update public.places set detail = coalesce(nullif(detail, ''), note, '');
    end if;
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'places'
                  and column_name = 'address') then
      update public.places
         set location_text = coalesce(nullif(location_text, ''), address, '');
    end if;
    update public.places
       set kind = case when kind in ('turismo', 'arredores') then kind else 'turismo' end,
           status = case when status::text in ('draft', 'published', 'approved', 'removed')
                         then status else 'draft' end;
    if not exists (select 1 from pg_constraint
                    where conname = 'places_kind_check'
                      and conrelid = 'public.places'::regclass) then
      alter table public.places add constraint places_kind_check
        check (kind in ('turismo', 'arredores'));
    end if;
    if not exists (select 1 from pg_constraint
                    where conname = 'places_photo_url_check'
                      and conrelid = 'public.places'::regclass) then
      alter table public.places add constraint places_photo_url_check
        check (photo_url is null or photo_url ~ '^https://');
    end if;

