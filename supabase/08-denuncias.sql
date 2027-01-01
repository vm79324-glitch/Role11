-- Bora, Uruguaiana! — 08: denúncia pelo usuário (submit_report)
-- Aplicar no SQL Editor do Supabase DEPOIS do 05, do 06 e do 07.
-- Aditivo, transacional e idempotente: não apaga tabela nem dado real.
--
-- Por que existe: o cliente ganhou botão "Denunciar" em rolê real, lugar
-- real e estabelecimento real (2026-12-31, sessão da noite), mas a tabela
-- reports nasceu com target_id uuid enquanto events/places têm id text e
-- os estabelecimentos reais conferidos na fonte oficial ainda vivem no
-- cliente com id em texto (slug do nome). Denunciar direto na tabela
-- falharia no tipo e pularia qualquer trava anti-spam.
--
-- O que faz:
--   1. reports.target_id vira text (se ainda for uuid), sem perder linha;
--   2. garante details/status/priority (priority = 'maxima' quando o
--      motivo envolve menor de 18 anos);
--   3. cria public.submit_report(tipo, alvo, motivo, detalhes), função
--      security definer que só aceita usuário logado e ativo
--      (is_active_user() do 04), motivo da lista fechada do app, alvo em
--      formato seguro e detalhes até 500 caracteres; detecta a coluna do
--      denunciante que existir (reporter_id/user_id/created_by/
--      profile_id, como o 04) e grava nela;
--   4. anti-spam: denúncia repetida (mesma pessoa, mesmo alvo, mesmo
--      motivo, ainda aberta) devolve a existente em vez de duplicar, e
--      cada pessoa envia no máximo 10 denúncias por dia;
--   5. escrita direta em reports sai do cliente (insert revogado de
--      authenticated/anon): denúncia só entra pela função; leitura segue
--      a política do 04 (próprias + administrador).
-- Antes deste SQL, o app mostra "denúncia ainda sendo preparada no
-- servidor" — nunca finge que enviou. Nenhuma referência a
-- posts/admins/birth_date.

begin;

set local lock_timeout = '5s';
set local statement_timeout = '60s';

do $$
declare
  v_tipo_alvo text;
begin
  if to_regclass('public.reports') is null then
    raise exception '08 abortado: public.reports não existe. Rodar o 04b e reportar.';
  end if;

  select data_type into v_tipo_alvo
    from information_schema.columns
   where table_schema = 'public' and table_name = 'reports'
     and column_name = 'target_id';
  if v_tipo_alvo is null then
    raise exception '08 abortado: reports.target_id não existe. Rodar o 04b e reportar.';
  end if;
  if v_tipo_alvo = 'uuid' then
    alter table public.reports
      alter column target_id type text using target_id::text;
    raise notice '08: reports.target_id convertido de uuid para text (linhas preservadas)';
  end if;

  alter table public.reports
    add column if not exists details text not null default '',
    add column if not exists status text not null default 'open',
    add column if not exists priority text not null default 'normal',
    add column if not exists created_at timestamptz not null default now();
  update public.reports set priority = 'normal' where priority is null;
  update public.reports set priority = 'maxima'
   where reason = 'abuso_menor' and priority <> 'maxima';
end $$;

create or replace function public.submit_report(
  p_target_type text,
  p_target_id text,
  p_reason text,
  p_details text default ''
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_coluna text;
  v_id uuid;
  v_hoje integer;
begin
  if v_uid is null then
    raise exception 'denúncia exige login';
  end if;
  if not public.is_active_user() then
    raise exception 'conta bloqueada ou inativa não denuncia';
  end if;
  if p_target_type not in ('event', 'business', 'place') then
    raise exception 'tipo de alvo inválido';
  end if;
  if p_target_id is null or p_target_id !~ '^[A-Za-z0-9_-]{1,80}$' then
    raise exception 'alvo inválido';
  end if;
  if p_reason not in ('golpe', 'falso', 'abuso_menor', 'dado_pessoal',
                      'horario_errado', 'outro') then
    raise exception 'motivo inválido';
  end if;

  select column_name into v_coluna
    from information_schema.columns
   where table_schema = 'public' and table_name = 'reports'
     and column_name in ('reporter_id', 'user_id', 'created_by', 'profile_id')
   order by case column_name when 'reporter_id' then 1
                             when 'user_id' then 2
                             when 'created_by' then 3 else 4 end
   limit 1;
  if v_coluna is null then
    raise exception 'reports sem coluna de denunciante conhecida';
  end if;

  -- Repetida ainda aberta: devolve a existente, sem duplicar.
  execute format(
    'select id from public.reports where %I = $1 and target_type = $2 '
    'and target_id = $3 and reason = $4 and status in (''open'', ''reviewing'') '
    'order by created_at desc limit 1', v_coluna)
    into v_id using v_uid, p_target_type, p_target_id, p_reason;
  if v_id is not null then
    return v_id;
  end if;

  execute format(
    'select count(*) from public.reports where %I = $1 '
    'and created_at >= now() - interval ''1 day''', v_coluna)
    into v_hoje using v_uid;
  if v_hoje >= 10 then
    raise exception 'limite de denúncias por dia atingido';
  end if;

  execute format(
    'insert into public.reports (%I, target_type, target_id, reason, '
    'details, status, priority) values ($1, $2, $3, $4, $5, ''open'', $6) '
    'returning id', v_coluna)
    into v_id
    using v_uid, p_target_type, p_target_id, p_reason,
          left(coalesce(p_details, ''), 500),
          case when p_reason = 'abuso_menor' then 'maxima' else 'normal' end;
  return v_id;
end;
$$;

revoke all on function public.submit_report(text, text, text, text)
  from public, anon;
grant execute on function public.submit_report(text, text, text, text)
  to authenticated;

-- Denúncia só pela função: sem insert direto do cliente.
revoke insert on public.reports from anon, authenticated;

-- Conferência final (esperado: target_id_texto=true, funcao_existe=true,
-- anon_executa=false, authenticated_executa=true,
-- cliente_insere_direto=false).
select
  (select data_type = 'text' from information_schema.columns
    where table_schema = 'public' and table_name = 'reports'
      and column_name = 'target_id') as target_id_texto,
  to_regprocedure('public.submit_report(text,text,text,text)') is not null
    as funcao_existe,
  has_function_privilege('anon',
    'public.submit_report(text,text,text,text)', 'execute') as anon_executa,
  has_function_privilege('authenticated',
    'public.submit_report(text,text,text,text)', 'execute')
    as authenticated_executa,
  has_table_privilege('authenticated', 'public.reports', 'insert')
    as cliente_insere_direto,
  (select count(*) from public.reports where status = 'open')
    as denuncias_abertas;

commit;

notify pgrst, 'reload schema';
