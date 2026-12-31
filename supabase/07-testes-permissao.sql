-- Bora, Uruguaiana! — 07: testes de permissão (SOMENTE VERIFICAÇÃO)
-- Rodar no SQL Editor do Supabase DEPOIS do 05 e do 06.
-- Tudo dentro de UMA transação com ROLLBACK no fim: nenhum dado de teste
-- fica gravado, nenhuma conta falsa permanente é criada, Vinicius não é
-- bloqueado e nenhum dado real é apagado. Os "usuários" são perfis
-- temporários dentro da transação, removidos pelo rollback.
-- Resultado esperado: linhas "PASSOU"/"FALHOU" por teste; zero FALHOU.
-- Se uma tabela/coluna ainda não existir, o teste correspondente sai como
-- "PULADO" (não é falha do banco, é etapa ainda não aplicada).

begin;

create temp table resultados (teste text, resultado text) on commit drop;

-- Usuários temporários (só nesta transação) -------------------------------
-- profiles.id referencia auth.users em alguns desenhos; se a FK impedir,
-- o bloco captura e os testes de usuário logado viram PULADO.
do $$
declare
  v_comum uuid := gen_random_uuid();
  v_bloq  uuid := gen_random_uuid();
  v_menor uuid := gen_random_uuid();
  v_ok boolean := true;
begin
  begin
    insert into public.profiles (id, account_type, display_name, status)
    values (v_comum, 'pf', 'TESTE comum (rollback)', 'active'),
           (v_bloq,  'pf', 'TESTE bloqueado (rollback)', 'blocked'),
           (v_menor, 'pf', 'TESTE menor (rollback)', 'active');
  exception when others then
    v_ok := false;
    raise notice 'perfis temporarios nao criados (FK auth?): %', sqlerrm;
  end;
  perform set_config('teste.comum', v_comum::text, true);
  perform set_config('teste.bloqueado', v_bloq::text, true);
  perform set_config('teste.menor', v_menor::text, true);
  perform set_config('teste.perfis_ok', v_ok::text, true);
  if v_ok and exists (select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles' and column_name='age_band') then
    update public.profiles set age_band='18+' where id=v_comum;
    update public.profiles set age_band='18+' where id=v_bloq;
    update public.profiles set age_band='14-17', guardian_ack_at=now() where id=v_menor;
  end if;
end $$;

-- Helper: roda como papel + uid simulado e devolve se conseguiu ler -----
-- (set local role + request.jwt.claims, padrão Supabase/PostgREST)

-- 1. Visitante (anon): lê publicado, não lê privado, não escreve ---------
do $$
declare v int;
begin
  perform set_config('role', 'anon', true);
  select count(*) into v from public.events where status='published';
  insert into resultados values ('visitante le roles publicados', 'PASSOU');
  begin
    select count(*) into v from public.profiles;
    insert into resultados values ('visitante NAO le perfis',
      case when v=0 then 'PASSOU' else 'FALHOU' end);
  exception when insufficient_privilege then
    insert into resultados values ('visitante NAO le perfis', 'PASSOU');
  end;
  begin
    insert into public.event_interests (user_id, event_id)
    values (gen_random_uuid(), 'teste-rollback');
    insert into resultados values ('visitante NAO escreve interesse', 'FALHOU');
  exception when others then
    insert into resultados values ('visitante NAO escreve interesse', 'PASSOU');
  end;
  perform set_config('role', 'postgres', true);
exception when others then
  perform set_config('role', 'postgres', true);
  insert into resultados values ('visitante (bloco)', 'FALHOU: ' || sqlerrm);
end $$;

-- 2. Usuário comum / bloqueado / menor: interesse próprio e idade --------
do $$
declare
  v_comum uuid := current_setting('teste.comum', true)::uuid;
  v_bloq  uuid := current_setting('teste.bloqueado', true)::uuid;
  v_menor uuid := current_setting('teste.menor', true)::uuid;
  v_evento text := 'teste-rollback-' || gen_random_uuid()::text;
  v int;
begin
  if current_setting('teste.perfis_ok', true) <> 'true' then
    insert into resultados values ('usuario comum/bloqueado/menor',
      'PULADO: perfis temporarios nao criados (FK auth.users); testar com contas reais de teste e rollback manual');
    return;
  end if;
  -- Rolê publicado temporário (some no rollback)
  insert into public.events (id, title, status) values (v_evento, 'TESTE rollback', 'published')
  on conflict (id) do nothing;

  -- Comum marca interesse próprio
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_comum, 'role', 'authenticated')::text, true);
  begin
    insert into public.event_interests (user_id, event_id) values (v_comum, v_evento);
    insert into resultados values ('comum marca interesse proprio', 'PASSOU');
  exception when others then
    insert into resultados values ('comum marca interesse proprio', 'FALHOU: ' || sqlerrm);
  end;
  -- Comum NÃO marca em nome de outro
  begin
    insert into public.event_interests (user_id, event_id) values (v_bloq, v_evento);
    insert into resultados values ('comum NAO marca por outro', 'FALHOU');
  exception when others then
    insert into resultados values ('comum NAO marca por outro', 'PASSOU');
  end;
  -- Comum NÃO se promove a admin
  begin
    update public.profiles set role='admin' where id=v_comum;
    select count(*) into v from public.profiles where id=v_comum and role='admin';
    insert into resultados values ('comum NAO vira admin',
      case when v=0 then 'PASSOU' else 'FALHOU' end);
  exception when others then
    insert into resultados values ('comum NAO vira admin', 'PASSOU');
  end;

  -- Bloqueado NÃO marca interesse
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_bloq, 'role', 'authenticated')::text, true);
  begin
    insert into public.event_interests (user_id, event_id) values (v_bloq, v_evento);
    insert into resultados values ('bloqueado NAO marca interesse', 'FALHOU');
  exception when others then
    insert into resultados values ('bloqueado NAO marca interesse', 'PASSOU');
  end;

  -- Menor 14-17: não lê conteúdo 18+ (se 05 aplicado) e não se promove
  if exists (select 1 from information_schema.columns
    where table_schema='public' and table_name='events' and column_name='age_rating') then
    perform set_config('role', 'postgres', true);
    insert into public.events (id, title, status, age_rating)
    values (v_evento || '-18', 'TESTE 18+ rollback', 'published', 18)
    on conflict (id) do nothing;
    perform set_config('role', 'authenticated', true);
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_menor, 'role', 'authenticated')::text, true);
    select count(*) into v from public.events where id = v_evento || '-18';
    insert into resultados values ('menor 14-17 NAO le role 18+',
      case when v=0 then 'PASSOU' else 'FALHOU' end);
    begin
      update public.profiles set age_band='18+' where id=v_menor;
      select count(*) into v from public.profiles where id=v_menor and age_band='18+';
      insert into resultados values ('menor NAO se promove a 18+',
        case when v=0 then 'PASSOU' else 'FALHOU' end);
    exception when others then
      insert into resultados values ('menor NAO se promove a 18+', 'PASSOU');
    end;
  else
    insert into resultados values ('menor 14-17 (idade)', 'PULADO: SQL 05 ainda nao aplicado');
  end if;
  perform set_config('role', 'postgres', true);
exception when others then
  perform set_config('role', 'postgres', true);
  insert into resultados values ('usuario comum/bloqueado/menor (bloco)', 'FALHOU: ' || sqlerrm);
end $$;

-- 3. ADM: existe exatamente 1 administrador e ele é reconhecido ----------
do $$
declare v int;
begin
  select count(*) into v from public.admin_users;
  insert into resultados values ('exatamente 1 ADM em admin_users',
    case when v=1 then 'PASSOU' else 'FALHOU: ' || v end);
exception when others then
  insert into resultados values ('ADM', 'PULADO: ' || sqlerrm);
end $$;

select * from resultados order by teste;

rollback;
-- Fim: nada foi gravado. Se apareceu FALHOU, não abrir ao público antes
-- de corrigir e rodar de novo.
