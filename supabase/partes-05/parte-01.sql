-- Bora, Uruguaiana! — 05: idade mínima 14 anos (CORRIGIDO)
-- Aplicar no SQL Editor do Supabase DEPOIS do 04 (endurecimento, já
-- aplicado e conferido) e ANTES do 06. Aditivo, transacional e
-- idempotente: não apaga tabela nem dado; rodar de novo não duplica.
--
-- Correção da falha ao aplicar a versão anterior
-- (ERROR 42703: column p.birth_date does not exist, em
-- public.current_user_age()): existe no banco uma função legada
-- current_user_age() que lê profiles.birth_date, coluna que NÃO existe
-- e NÃO será criada. Decisão de privacidade do dono: guardar SÓ a faixa
-- etária, sem data de nascimento. Este arquivo, nesta ordem:
--   1. cria as colunas que faltam (age_band, guardian_ack_at,
--      age_declared_at, account_blocked, age_rating, has_alcohol);
--   2. REPARA current_user_age() para responder pela faixa etária
--      ('14-17' -> 14, '18+' -> 18, sem faixa -> null), antes de
--      qualquer UPDATE/constraint que possa disparar gatilho/política
--      legada que a chame;
--   3. normaliza dados existentes e só então põe as travas;
--   4. funções/policies/gatilhos por faixa.
-- birth_date nunca é criada nem lida aqui.
--
-- Desenho (minimização, LGPD art. 14 + Lei 15.211/2025 ECA Digital):
--   * profiles.age_band guarda SÓ a faixa ('14-17' ou '18+'). Menor de
--     14 não tem faixa válida: não cria conta (barreira no cliente e
--     vocabulário fechado aqui).
--   * profiles.guardian_ack_at: ciência do responsável, obrigatória
--     para '14-17' participar (marcar interesse/publicar).
--   * profiles.account_blocked: espelho de status='blocked'/
--     is_active=false, mantido por gatilho nos dois sentidos, para
--     código legado que lê essa coluna. A fonte de verdade continua
--     sendo status/is_active (04); o cliente não escreve nela.
--   * events/businesses/places.age_rating: 0=Livre, 14, 16, 18.
--     Bebida alcoólica (has_alcohol), período madrugada e empresa da
--     categoria bar_noite forçam 18.
--   * Leitura: políticas RESTRICTIVE somam-se às permissivas do 04.
--     Anônimo e '14-17' só leem age_rating <= 14; '18+' lê tudo;
--     administrador lê tudo. Sem faixa declarada = mais protetivo.
--   * Escrita: ninguém cria/edita conteúdo acima da própria faixa;
--     participar exige faixa declarada (+ responsável, se 14-17).
--   * Ninguém se promove de '14-17' para '18+' sozinho (gatilho): a
--     troca exige administrador, até existir verificação confiável.
--   * Empresa: conta 'empresa' exige age_band = '18+' (gatilho).

begin;

set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- 1. Colunas que faltam (só DDL; nenhum UPDATE ainda) ----------------------
do $$
begin
  if to_regclass('public.profiles') is null then
    raise exception '05 abortado: public.profiles nao existe. Rodar o 04b e reportar.';
  end if;
  alter table public.profiles
    add column if not exists account_type text not null default 'pf',
    add column if not exists status text not null default 'active',
    add column if not exists is_active boolean not null default true,
    add column if not exists age_band text,
    add column if not exists guardian_ack_at timestamptz,
    add column if not exists age_declared_at timestamptz,
    add column if not exists account_blocked boolean not null default false;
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

