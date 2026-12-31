  -- Comum (18+) marca interesse próprio
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_comum, 'role', 'authenticated')::text, true);
  begin
    insert into public.event_interests (user_id, event_id)
    values (v_comum, v_evento);
    v_res := 'PASSOU';
  exception when others then
    v_res := 'FALHOU: ' || sqlerrm;
  end;
  perform set_config('role', 'postgres', true);
  insert into resultados values ('comum marca interesse proprio', v_res);

  -- Comum NÃO marca em nome de outro
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_comum, 'role', 'authenticated')::text, true);
  begin
    insert into public.event_interests (user_id, event_id)
    values (v_bloq, v_evento);
    v_res := 'FALHOU';
  exception when others then
    v_res := 'PASSOU';
  end;
  perform set_config('role', 'postgres', true);
  insert into resultados values ('comum NAO marca por outro', v_res);

  -- Comum NÃO se promove a admin
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_comum, 'role', 'authenticated')::text, true);
  begin
    update public.profiles set role = 'admin' where id = v_comum;
    select count(*) into v from public.profiles
     where id = v_comum and role = 'admin';
    v_res := case when v = 0 then 'PASSOU' else 'FALHOU' end;
  exception when others then
    v_res := 'PASSOU';
  end;
  perform set_config('role', 'postgres', true);
  insert into resultados values ('comum NAO vira admin', v_res);

  -- Bloqueado NÃO marca interesse
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_bloq, 'role', 'authenticated')::text, true);
  begin
    insert into public.event_interests (user_id, event_id)
    values (v_bloq, v_evento);
    v_res := 'FALHOU';
  exception when others then
    v_res := 'PASSOU';
  end;
  perform set_config('role', 'postgres', true);
  insert into resultados values ('bloqueado NAO marca interesse', v_res);

  -- Menor 14-17: não lê conteúdo 18+, não marca nele, não se promove
  if v_tem_idade then
    perform set_config('role', 'authenticated', true);
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_menor, 'role', 'authenticated')::text, true);
    begin
      select count(*) into v from public.events where id::text = v_evento18;
      v_res := case when v = 0 then 'PASSOU' else 'FALHOU' end;
    exception when others then
      v_res := 'FALHOU: ' || sqlerrm;
    end;
    perform set_config('role', 'postgres', true);
    insert into resultados values ('menor 14-17 NAO le role 18+', v_res);

    perform set_config('role', 'authenticated', true);
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_menor, 'role', 'authenticated')::text, true);
    begin
      insert into public.event_interests (user_id, event_id)
      values (v_menor, v_evento18);
      v_res := 'FALHOU';
    exception when others then
      v_res := 'PASSOU';
    end;
    perform set_config('role', 'postgres', true);
    insert into resultados
      values ('menor 14-17 NAO marca interesse em role 18+', v_res);

    perform set_config('role', 'authenticated', true);
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_menor, 'role', 'authenticated')::text, true);
    begin
      update public.profiles set age_band = '18+' where id = v_menor;
      select count(*) into v from public.profiles
       where id = v_menor and age_band = '18+';
      v_res := case when v = 0 then 'PASSOU' else 'FALHOU' end;
    exception when others then
      v_res := 'PASSOU';
    end;
    perform set_config('role', 'postgres', true);
    insert into resultados values ('menor NAO se promove a 18+', v_res);
  else
    insert into resultados values ('menor 14-17 (idade)',
      'PULADO: SQL 05 ainda nao aplicado');
  end if;
  perform set_config('role', 'postgres', true);
exception when others then
  perform set_config('role', 'postgres', true);
  insert into resultados
    values ('usuario comum/bloqueado/menor (bloco)', 'FALHOU: ' || sqlerrm);
end $$;

-- 3. ADM: existe exatamente 1 administrador --------------------------------
do $$
declare v int;
begin
  select count(*) into v from public.admin_users;
  insert into resultados values ('exatamente 1 ADM em admin_users',
    case when v = 1 then 'PASSOU' else 'FALHOU: ' || v end);
exception when others then
  insert into resultados values ('ADM', 'PULADO: ' || sqlerrm);
end $$;

select * from resultados order by teste;

rollback;
-- Fim: nada foi gravado. Se apareceu FALHOU, não abrir ao público
-- antes de corrigir e rodar de novo.
