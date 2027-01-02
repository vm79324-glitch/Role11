-- Bora, Uruguaiana! — 09: baixar meus dados (export_my_data)
-- Aplicar no SQL Editor do Supabase DEPOIS do 05, do 06, do 07 e do 08.
-- Aditivo, transacional e idempotente: não apaga nem altera dado algum.
--
-- Por que existe: o botão "Baixar meus dados" do aplicativo (acesso e
-- portabilidade da LGPD) já baixa o que está no aparelho; logado com
-- Google, ele chama esta função para incluir os dados da conta no
-- servidor. Antes deste SQL, o arquivo avisa que a parte do servidor
-- ainda está sendo ativada — nunca finge que incluiu.
--
-- O que faz:
--   1. cria public.export_my_data(), função security definer que só
--      aceita usuário logado e devolve SOMENTE as linhas da própria
--      pessoa (auth.uid()), nunca de outra;
--   2. percorre as tabelas conhecidas do aplicativo e, em cada uma,
--      detecta a coluna de dono que existir (o banco real nasceu de
--      versões diferentes, como no 04 e no 08); tabela ausente é
--      pulada e tabela sem coluna de dono conhecida é relatada no
--      resultado em vez de quebrar a exportação;
--   3. inclui e-mail e data de criação da conta de login e se a conta
--      é a administradora (só o sim/não da própria pessoa);
--   4. limite de 1000 linhas por tabela, mais que suficiente nesta
--      etapa; senha, token e segredo nunca saem daqui.
-- app_settings fica de fora: é configuração do aplicativo, não dado
-- pessoal. Nenhuma referência a posts/admins/birth_date.

begin;

set local lock_timeout = '5s';
set local statement_timeout = '60s';

create or replace function public.export_my_data()
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_tabelas jsonb := '{}'::jsonb;
  v_email text;
  v_criada_em timestamptz;
  v_admin boolean := false;
  spec record;
  v_coluna text;
  v_linhas jsonb;
begin
  if v_uid is null then
    raise exception 'exportação exige login';
  end if;

  -- Conta de login (só a própria). Se auth.users não estiver legível
  -- neste ambiente, a exportação continua sem essa parte.
  begin
    select email, created_at into v_email, v_criada_em
      from auth.users where id = v_uid;
  exception when others then
    v_email := null;
    v_criada_em := null;
  end;

  if to_regclass('public.admin_users') is not null then
    execute 'select exists (select 1 from public.admin_users where user_id = $1)'
      into v_admin using v_uid;
  end if;

  for spec in
    select * from (values
      ('profiles',        array['id']),
      ('event_interests', array['user_id','profile_id','created_by']),
      ('place_interests', array['user_id','profile_id','created_by']),
      ('favorites',       array['user_id','profile_id']),
      ('submissions',     array['user_id','created_by','profile_id']),
      ('reports',         array['reporter_id','user_id','created_by','profile_id']),
      ('businesses',      array['owner_id','user_id','created_by','profile_id']),
      ('business_members',array['user_id','profile_id','member_id']),
      ('owner_claims',    array['user_id','profile_id','claimant_id','created_by']),
      ('reviews',         array['user_id','profile_id','author_id','created_by']),
      ('notifications',   array['user_id','profile_id','recipient_id']),
      ('promo_likes',     array['user_id','profile_id']),
      ('events',          array['organizer_id','created_by','user_id','owner_id','profile_id']),
      ('deals',           array['created_by','user_id','owner_id']),
      ('promos',          array['created_by','user_id','owner_id'])
    ) as t(tabela, colunas)
  loop
    if to_regclass('public.' || spec.tabela) is null then
      continue;
    end if;

    select column_name into v_coluna
      from information_schema.columns
     where table_schema = 'public'
       and table_name = spec.tabela
       and column_name = any (spec.colunas)
     order by array_position(spec.colunas, column_name)
     limit 1;

    if v_coluna is null then
      v_tabelas := v_tabelas || jsonb_build_object(
        spec.tabela,
        jsonb_build_object('status', 'sem_coluna_de_dono_conhecida'));
      continue;
    end if;

    -- ::text dos dois lados: funciona se a coluna de dono for uuid ou
    -- texto, sem depender de como a tabela nasceu.
    execute format(
      'select coalesce(jsonb_agg(to_jsonb(t)), ''[]''::jsonb) '
      'from (select * from public.%I where %I::text = $1::text '
      'limit 1000) t', spec.tabela, v_coluna)
      into v_linhas using v_uid;

    v_tabelas := v_tabelas || jsonb_build_object(spec.tabela, v_linhas);
  end loop;

  return jsonb_build_object(
    'gerado_em', now(),
    'conta', jsonb_build_object(
      'email', v_email,
      'criada_em', v_criada_em,
      'administrador', v_admin),
    'tabelas', v_tabelas);
end;
$$;

revoke all on function public.export_my_data() from public, anon;
grant execute on function public.export_my_data() to authenticated;

-- Conferência final (esperado: funcao_existe=true, anon_executa=false,
-- authenticated_executa=true).
select
  to_regprocedure('public.export_my_data()') is not null as funcao_existe,
  has_function_privilege('anon', 'public.export_my_data()', 'execute')
    as anon_executa,
  has_function_privilege('authenticated', 'public.export_my_data()',
    'execute') as authenticated_executa;

commit;

notify pgrst, 'reload schema';
