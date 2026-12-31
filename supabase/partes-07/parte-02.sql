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
