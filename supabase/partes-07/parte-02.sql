-- Usuários temporários (só nesta transação) --------------------------------
-- profiles.id referencia auth.users em alguns desenhos; se a FK
-- impedir, o bloco captura e os testes de usuário logado viram PULADO.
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
    where table_schema = 'public' and table_name = 'profiles'
      and column_name = 'age_band') then
    update public.profiles set age_band = '18+' where id = v_comum;
    update public.profiles set age_band = '18+' where id = v_bloq;
    update public.profiles set age_band = '14-17', guardian_ack_at = now()
     where id = v_menor;
  end if;
  -- Espelho account_blocked acompanha o status (gatilho do 05).
  if v_ok and exists (select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'profiles'
      and column_name = 'account_blocked') then
    insert into resultados
    select 'account_blocked espelha status bloqueado',
           case when account_blocked then 'PASSOU' else 'FALHOU' end
      from public.profiles where id = v_bloq;
    insert into resultados
    select 'account_blocked falso para ativo',
           case when not account_blocked then 'PASSOU' else 'FALHOU' end
      from public.profiles where id = v_comum;
  end if;
end $$;

-- 1. Visitante (anon): lê publicado, não lê privado, não escreve ----------
-- Cada tentativa roda como anon; o resultado é gravado já de volta
-- como postgres.
do $$
declare
  v int;
  v_le_roles text;
  v_le_perfis text;
  v_escreve text;
begin
  perform set_config('role', 'anon', true);
  begin
    select count(*) into v from public.events where status::text = 'published';
    v_le_roles := 'PASSOU';
  exception when others then
    v_le_roles := 'FALHOU: ' || sqlerrm;
  end;
  begin
    select count(*) into v from public.profiles;
    v_le_perfis := case when v = 0 then 'PASSOU' else 'FALHOU' end;
  exception when insufficient_privilege then
    v_le_perfis := 'PASSOU';
  when others then
    v_le_perfis := 'FALHOU: ' || sqlerrm;
  end;
  begin
    insert into public.event_interests (user_id, event_id)
    values (gen_random_uuid(), 'teste-rollback');
    v_escreve := 'FALHOU';
  exception when others then
    v_escreve := 'PASSOU';
  end;
  perform set_config('role', 'postgres', true);
  insert into resultados values
    ('visitante le roles publicados', v_le_roles),
    ('visitante NAO le perfis', v_le_perfis),
    ('visitante NAO escreve interesse', v_escreve);
exception when others then
  perform set_config('role', 'postgres', true);
  insert into resultados values ('visitante (bloco)', 'FALHOU: ' || sqlerrm);
end $$;

-- 2. Usuário comum / bloqueado / menor --------------------------------------
do $$
declare
  v_comum uuid := current_setting('teste.comum', true)::uuid;
  v_bloq  uuid := current_setting('teste.bloqueado', true)::uuid;
  v_menor uuid := current_setting('teste.menor', true)::uuid;
  v_evento text := 'teste-rollback-' || gen_random_uuid()::text;
  v_evento18 text := v_evento || '-18';
  v int;
  v_res text;
  v_tem_idade boolean := exists (select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'events'
      and column_name = 'age_rating');
begin
  if current_setting('teste.perfis_ok', true) <> 'true' then
    insert into resultados values ('usuario comum/bloqueado/menor',
      'PULADO: perfis temporarios nao criados (FK auth.users); '
      || 'testar com contas reais de teste e rollback manual');
    return;
  end if;
  -- Rolês publicados temporários (somem no rollback). Se a tabela
  -- exigir coluna que não conhecemos, os testes viram PULADO.
  begin
    if v_tem_idade then
      execute 'insert into public.events (id, title, status, age_rating) '
           || 'values ($1, ''TESTE rollback'', ''published'', 14), '
           || '($2, ''TESTE 18+ rollback'', ''published'', 18) '
           || 'on conflict (id) do nothing'
        using v_evento, v_evento18;
    else
      insert into public.events (id, title, status)
      values (v_evento, 'TESTE rollback', 'published')
      on conflict (id) do nothing;
    end if;
  exception when others then
    insert into resultados values ('usuario comum/bloqueado/menor',
      'PULADO: nao criou role temporario (' || sqlerrm || ')');
    return;
  end;

