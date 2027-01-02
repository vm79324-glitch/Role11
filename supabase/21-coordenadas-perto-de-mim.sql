-- Conecta Uruguaiana — SQL 21: coordenadas para "Perto de mim"
-- Coordenadas obtidas em 02/01/2027 a partir dos endereços oficiais já
-- cadastrados (Turismo/Prefeitura), geocodificados um a um e conferidos
-- pelo endereço retornado. Lugar rural sem correspondência confiável fica
-- SEM coordenada de propósito: o aplicativo não inventa distância.
-- Idempotente: pode rodar de novo; não apaga nada.

begin;

-- Pontos turísticos (12)
update public.places set lat = -29.756248, lng = -57.087259 where name = 'Praça Barão do Rio Branco';
update public.places set lat = -29.75707,  lng = -57.08426  where name = 'Catedral Diocesana Sant''Ana';
update public.places set lat = -29.74981,  lng = -57.09056  where name = 'Orla do Rio Uruguai';
update public.places set lat = -29.74305,  lng = -57.09318  where name = 'Ponte Internacional Agustín Justo – Getúlio Vargas';
update public.places set lat = -29.75596,  lng = -57.08814  where name = 'Teatro Municipal Rosalina Pandolfo Lisboa';
update public.places set lat = -29.75715,  lng = -57.08789  where name = 'Biblioteca Luiz Guilherme do Prado Veppo';
update public.places set lat = -29.75393,  lng = -57.08557  where name = 'Museu Raul Vurlod Pont';
update public.places set lat = -29.75717,  lng = -57.08659  where name = 'Centro Cultural Dr. Pedro Marini';
update public.places set lat = -29.75573,  lng = -57.08881  where name = 'Clube Comercial';
update public.places set lat = -29.75713,  lng = -57.08687  where name = 'Museu Crioulo';
update public.places set lat = -29.75037,  lng = -57.08312  where name = 'Museu do Rio Uruguai';
update public.places set lat = -29.76030,  lng = -57.07816  where name = 'Esplanada da Estação Férrea';

-- Arredores com correspondência confiável (3 de 8)
update public.places set lat = -29.53931, lng = -56.80727 where name = 'Barragem Sanchuri';
update public.places set lat = -29.87599, lng = -56.81491 where name = 'Estância Timbaúva';
update public.places set lat = -29.71558, lng = -57.09518 where name = 'Paso de los Libres (Argentina)';
-- Sem coordenada (endereço rural sem correspondência confiável):
-- Bodega Sossego, Canto Queijaria, Gruta da Nossa Senhora Aparecida,
-- Praia da Formosa, Quinta Paraíso.

-- Estabelecimentos (13) — continuam ocultos até contrato; a coordenada
-- só é usada quando a empresa for ativada (ou na visão do administrador).
update public.businesses set latitude = -29.75111, longitude = -57.08704 where name = 'Café Havanna';
update public.businesses set latitude = -29.75417, longitude = -57.08785 where name = 'Cicci Delicatéssen, Café e Bistrô';
update public.businesses set latitude = -29.75687, longitude = -57.08410 where name = 'Colonial Padaria';
update public.businesses set latitude = -29.75691, longitude = -57.08880 where name = 'Quiero Café';
update public.businesses set latitude = -29.75820, longitude = -57.08299 where name = 'Bodegón da Esquina — Av. Presidente Vargas';
update public.businesses set latitude = -29.75173, longitude = -57.08496 where name = 'Bodegón da Esquina — Domingos de Almeida';
update public.businesses set latitude = -29.75746, longitude = -57.08788 where name = 'Café da Praça Gastro Pub';
update public.businesses set latitude = -29.75295, longitude = -57.08955 where name = 'Casa Modelo';
update public.businesses set latitude = -29.75479, longitude = -57.08803 where name = 'Casarão Restaurante e Pizzaria';
update public.businesses set latitude = -29.75259, longitude = -57.09021 where name = 'De La Deni';
update public.businesses set latitude = -29.75859, longitude = -57.09390 where name = 'Bar do Reci';
update public.businesses set latitude = -29.74993, longitude = -57.08320 where name = 'Ferrovia Bar';
update public.businesses set latitude = -29.76237, longitude = -57.08249 where name = 'A Biroska Bar e Pub LGBT';

-- Encontro na Praça (mesma coordenada da praça).
-- Carnaval fica sem coordenada: a fonte informa só a avenida, sem ponto.
update public.events set latitude = -29.756248, longitude = -57.087259
 where title = 'Feira da Comunidade — abertura de 2027';

commit;

-- Verificação
select 'places' as tabela, count(*) as total, count(lat) as com_coordenada from public.places
union all
select 'businesses', count(*), count(latitude) from public.businesses
union all
select 'events', count(*), count(latitude) from public.events;
select count(*) as empresas_publicas from public.businesses where public_visible = true;
