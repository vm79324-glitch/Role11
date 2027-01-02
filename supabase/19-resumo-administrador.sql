-- Conecta Uruguaiana — 19: resumo do administrador
-- Só números agregados, sem dado pessoal. Só administrador confirmado.
create or replace function public.admin_dashboard_summary()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'apenas_administrador' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'usuarios', (select count(*) from public.profiles),
    'usuarios_bloqueados', (select count(*) from public.profiles where status = 'blocked' or account_blocked),
    'encontros_publicados', (select count(*) from public.events where status = 'published'),
    'empresas_ocultas', (select count(*) from public.businesses where status = 'approved' and not public_visible),
    'empresas_ativas', (select count(*) from public.businesses where status = 'approved' and public_visible),
    'empresas_pendentes', (select count(*) from public.businesses where status = 'pending'),
    'denuncias_abertas', (select count(*) from public.reports where status in ('open','reviewing')),
    'denuncias_prioritarias', (select count(*) from public.reports
      where status in ('open','reviewing')
        and (reason = 'abuso_menor' or priority in ('maxima','alta','high','urgent'))),
    'favoritos', (select count(*) from public.favorites),
    'interesses', (select count(*) from public.event_interests)
                + (select count(*) from public.place_interests)
  );
end;
$$;
revoke all on function public.admin_dashboard_summary() from public, anon;
grant execute on function public.admin_dashboard_summary() to authenticated;

-- Conferência (sem expor pessoa): função existe e visitante não executa.
select
  to_regprocedure('public.admin_dashboard_summary()') is not null as funcao_existe,
  has_function_privilege('anon', 'public.admin_dashboard_summary()', 'execute') as anon_executa,
  has_function_privilege('authenticated', 'public.admin_dashboard_summary()', 'execute') as authenticated_executa;
