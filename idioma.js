"use strict";
/* Idiomas da fronteira: português (padrão) e espanhol rioplatense simples.
   Seletor PT/ES no topo, escolha guardada só neste aparelho. Primeira vez:
   segue o idioma do aparelho (espanhol abre em espanhol). Traduz a
   interface — topo, menu, seções, fronteira e botões essenciais, inclusive
   botões criados depois (cards). Nome de empresa, evento, lugar e pessoa
   nunca é traduzido: o dicionário só tem frases da interface. */
(function () {
  var CHAVE = "conecta-uruguaiana-idioma";

  /* Frases exatas da interface: português -> espanhol. */
  var DICIONARIO = {
    "Pular para o conteúdo": "Saltar al contenido",
    "🌙 Escuro": "🌙 Oscuro",
    "☀ Claro": "☀ Claro",
    "Entrar": "Ingresar",
    "Minha conta": "Mi cuenta",
    "Seus dados, favoritos, encontros e preferências em um só lugar. Nada aqui é público: sem foto de perfil e sem contato privado.":
      "Tus datos, favoritos, encuentros y preferencias en un solo lugar. Nada acá es público: sin foto de perfil y sin contacto privado.",
    "Entrar ou criar conta": "Ingresar o crear cuenta",
    "Dados básicos": "Datos básicos",
    "Encontros marcados": "Encuentros marcados",
    "Avaliações e fotos": "Evaluaciones y fotos",
    "Idioma e tema": "Idioma y tema",
    "Ver favoritos": "Ver favoritos",
    "Ver agenda": "Ver agenda",
    "Ver minhas fotos": "Ver mis fotos",
    "Ajustar lembretes": "Ajustar recordatorios",
    "Alternar tema": "Cambiar tema",
    "Baixar ou apagar dados": "Descargar o borrar datos",
    "Mostrar e-mail": "Mostrar correo",
    "Ocultar e-mail": "Ocultar correo",
    "Encontros, empresas e turismo": "Encuentros, empresas y turismo",
    "Agenda da semana": "Agenda de la semana",
    "Estabelecimentos": "Establecimientos",
    "Pontos turísticos": "Puntos turísticos",
    "Roteiros": "Recorridos",
    "Anunciar": "Publicar",
    "Destaques de hoje": "Destacados de hoy",
    "Não perca seus encontros": "No te pierdas tus encuentros",
    "Lembrete gratuito dos encontros marcados, mesmo com o aplicativo fechado.":
      "Recordatorio gratuito de los encuentros marcados, incluso con la aplicación cerrada.",
    "Ativar notificações": "Activar notificaciones",
    "Agora não": "Ahora no",
    "Sem spam: no máximo um aviso por dia. No iPhone, adicione à tela inicial.":
      "Sin spam: máximo un aviso por día. En iPhone, agregala a la pantalla de inicio.",
    "Sobre o aplicativo": "Sobre la aplicación",
    "Encontros, empresas e turismo em Uruguaiana/RS, de":
      "Encuentros, empresas y turismo en Uruguaiana/RS, de",
    "dia": "día",
    "e de": "y de",
    "noite": "noche",
    ". Sem chat em grupo.": ". Sin chat grupal.",
    "Esporte": "Deporte",
    "Jovens": "Jóvenes",
    "Rimas e música": "Rimas y música",
    "Estudo e trabalho": "Estudio y trabajo",
    "Cultura": "Cultura",
    "Natureza": "Naturaleza",
    "Comida e noite": "Comida y noche",
    "Sem conteúdo real, a tela mostra": "Sin contenido real, la pantalla muestra",
    "exemplos rotulados": "ejemplos rotulados",
    "Criado por": "Creado por",
    ", de Uruguaiana.": ", de Uruguaiana.",
    "Clima em Uruguaiana": "Clima en Uruguaiana",
    "Clima": "Clima",
    "Carregando o clima…": "Cargando el clima…",
    "Tentar novamente": "Intentar de nuevo",
    "Fonte gratuita:": "Fuente gratuita:",
    ". Sem pedir sua localização.": ". Sin pedir tu ubicación.",
    "Fronteira — Paso de los Libres": "Frontera — Paso de los Libres",
    "Fronteira": "Frontera",
    "Carregando a cotação…": "Cargando la cotización…",
    "Cotação de referência: varia ao longo do dia e casas de câmbio praticam outro valor. Confira antes de trocar.":
      "Cotización de referencia: varía durante el día y las casas de cambio tienen otro valor. Confirmá antes de cambiar.",
    "Para atravessar": "Para cruzar",
    "Documento:": "Documento:",
    "RG físico emitido há no máximo 10 anos ou passaporte válido. CNH não serve para a migração.":
      "DNI físico emitido hace máximo 10 años o pasaporte válido. La licencia de conducir no sirve para migraciones.",
    "Registro:": "Registro:",
    "registre entrada e saída na migração, mesmo em visita de poucas horas.":
      "registrá la entrada y la salida en migraciones, incluso en una visita de pocas horas.",
    "Horário:": "Horario:",
    "ponte aberta 24 horas para carros particulares e ônibus de turismo.":
      "puente abierto 24 horas para autos particulares y ómnibus de turismo.",
    "De carro:": "En auto:",
    "CNH válida, documento do veículo impresso e Carta Verde impressa.":
      "Licencia válida, documento del vehículo impreso y Carta Verde impresa.",
    "Menores:": "Menores:",
    "documento válido e, conforme o caso, autorização de viagem.":
      "documento válido y, según el caso, autorización de viaje.",
    "Sem informação oficial de fila em tempo real. Regras podem mudar: confirme antes de sair.":
      "Sin información oficial de filas en tiempo real. Las reglas pueden cambiar: confirmá antes de salir.",
    "Fontes:": "Fuentes:",
    "(cotação gratuita) ·": "(cotización gratuita) ·",
    "Turismo de Uruguaiana": "Turismo de Uruguaiana",
    "Instalar no aparelho": "Instalar en el dispositivo",
    "Instalar o aplicativo": "Instalar la aplicación",
    "Funciona no iPhone, Android e computador. Sem loja e sem custo.":
      "Funciona en iPhone, Android y computadora. Sin tienda y sin costo.",
    "Buscar na cidade": "Buscar en la ciudad",
    "Buscar": "Buscar",
    "Encontros, estabelecimentos e pontos turísticos. Sem acento também funciona.":
      "Encuentros, establecimientos y puntos turísticos. Sin acento también funciona.",
    "O que você procura?": "¿Qué buscás?",
    "📍 Perto de mim": "📍 Cerca de mí",
    "Perto de mim": "Cerca de mí",
    "Limpar busca": "Limpiar búsqueda",
    "Limpar filtros": "Limpiar filtros",
    "Sugestões de busca": "Sugerencias de búsqueda",
    "Filtros da busca": "Filtros de búsqueda",
    "Categoria": "Categoría",
    "Todas": "Todas",
    "Empresas": "Empresas",
    "Turismo": "Turismo",
    "Bairro": "Barrio",
    "Todos os bairros": "Todos los barrios",
    "Ordenar por": "Ordenar por",
    "Relevância": "Relevancia",
    "Nome": "Nombre",
    "Distância": "Distancia",
    "Avaliação": "Evaluación",
    "Nada encontrado. Tente outra palavra ou limpe os filtros.":
      "Nada encontrado. Probá otra palabra o limpiá los filtros.",
    "“Perto de mim” usa sua localização só ao tocar e não guarda nada. Toque de novo para desligar.":
      "“Cerca de mí” usa tu ubicación solo al tocar y no guarda nada. Tocá de nuevo para desactivar.",
    "Carregando conteúdo…": "Cargando contenido…",
    "Meus favoritos": "Mis favoritos",
    "Favoritos": "Favoritos",
    "Guardados neste aparelho. Com login, também na sua conta.":
      "Guardados en este dispositivo. Con ingreso, también en tu cuenta.",
    "Nenhum favorito ainda. Toque em “Favoritar” em um card.":
      "Ningún favorito todavía. Tocá “Favorito” en una tarjeta.",
    "Lembretes": "Recordatorios",
    "Lembrar encontros que marquei": "Recordar los encuentros que marqué",
    "Gratuito e sem spam. No iPhone, adicione à tela inicial.":
      "Gratuito y sin spam. En iPhone, agregala a la pantalla de inicio.",
    "Encontros reais dos próximos 7 dias, por dia.":
      "Encuentros reales de los próximos 7 días, por día.",
    "Nenhum encontro real nos próximos 7 dias. Veja os encontros abaixo ou anuncie o seu.":
      "Ningún encuentro real en los próximos 7 días. Mirá los encuentros abajo o publicá el tuyo.",
    "Encontros e eventos": "Encuentros y eventos",
    "Encontros": "Encuentros",
    "Todos": "Todos",
    "Dia": "Día",
    "Noite": "Noche",
    "Madrugada": "Madrugada",
    "Todos os tipos": "Todos los tipos",
    "Selos:": "Sellos:",
    "Livre": "Libre",
    "Nenhum encontro neste filtro.": "Ningún encuentro en este filtro.",
    "Estabelecimentos com horário de funcionamento.":
      "Establecimientos con horario de atención.",
    "Só abertos agora": "Solo abiertos ahora",
    "Durante o dia": "Durante el día",
    "À noite": "De noche",
    "De madrugada": "De madrugada",
    "Estabelecimentos em breve. Estamos fechando parcerias na cidade.":
      "Establecimientos muy pronto. Estamos cerrando alianzas en la ciudad.",
    "Nenhum ponto turístico nesta busca.": "Ningún punto turístico en esta búsqueda.",
    "Arredores": "Alrededores",
    "Nenhum lugar dos arredores nesta busca.": "Ningún lugar de los alrededores en esta búsqueda.",
    "Três passeios curtos, só com lugares reais já cadastrados. Tempo é":
      "Tres paseos cortos, solo con lugares reales ya registrados. El tiempo es",
    "estimativa": "estimación",
    ": confirme horários de visita no local.": ": confirmá los horarios de visita en el lugar.",
    "A pé · Centro": "A pie · Centro",
    "Centro histórico a pé": "Centro histórico a pie",
    "🕐 Estimativa: 1h30 a 2h30, sem contar visitas internas.":
      "🕐 Estimación: 1h30 a 2h30, sin contar visitas internas.",
    "Rota": "Ruta",
    "Paradas próximas, em ordem de caminhada. Museus e teatro podem estar fechados fora de horário de visita.":
      "Paradas cercanas, en orden de caminata. Museos y teatro pueden estar cerrados fuera del horario de visita.",
    "Rota completa a pé": "Ruta completa a pie",
    "Ver no mapa": "Ver en el mapa",
    "Fim de tarde · Rio": "Atardecer · Río",
    "Orla e pôr do sol": "Costanera y atardecer",
    "🕐 Estimativa: 1h a 2h. Chegue antes do pôr do sol e confira o":
      "🕐 Estimación: 1h a 2h. Llegá antes del atardecer y mirá el",
    "clima": "clima",
    "A ponte é para apreciar da orla neste roteiro. Para atravessar, veja a seção":
      "El puente es para mirar desde la costanera en este recorrido. Para cruzar, mirá la sección",
    "Outro país · Documentos": "Otro país · Documentos",
    "Dia na fronteira": "Día en la frontera",
    "🕐 Estimativa: meio dia a um dia. A migração pode demorar.":
      "🕐 Estimación: medio día a un día. Migraciones puede demorar.",
    "Praça Barão do Rio Branco (saída)": "Praça Barão do Rio Branco (salida)",
    "Orla do Rio Uruguai (volta)": "Orla do Rio Uruguai (vuelta)",
    "RG físico de até 10 anos ou passaporte. Registre entrada e saída na migração, mesmo em visita curta. Menores podem precisar de autorização. Detalhes em":
      "DNI físico de hasta 10 años o pasaporte. Registrá entrada y salida en migraciones, incluso en visita corta. Los menores pueden necesitar autorización. Detalles en",
    "Transporte": "Transporte",
    "Rota completa": "Ruta completa",
    "Roteiros de sugestão, sem preço nem horário prometido. A rota abre no mapa do aparelho.":
      "Recorridos sugeridos, sin precio ni horario prometido. La ruta se abre en el mapa del dispositivo.",
    "Mapa da cidade": "Mapa de la ciudad",
    "Mapa": "Mapa",
    "Encontros, empresas parceiras, turismo e arredores em um só mapa.":
      "Encuentros, empresas aliadas, turismo y alrededores en un solo mapa.",
    "Abrir o mapa": "Abrir el mapa",
    "O mapa carrega só ao tocar, para o aplicativo abrir leve.":
      "El mapa carga solo al tocar, para que la aplicación abra liviana.",
    "Empresas": "Empresas",
    "Turismo": "Turismo",
    "Ver todos os pinos": "Ver todos los pines",
    "Arraste para mover. Toque em um pino para ver o resumo e a rota. Empresa só aparece após contrato e ativação.":
      "Arrastrá para mover. Tocá un pin para ver el resumen y la ruta. Una empresa solo aparece tras contrato y activación.",
    "Anunciar um encontro ou evento": "Publicar un encuentro o evento",
    "Anúncio:": "Publicación:",
    ". Empresas: mensalidade com desconto.": ". Empresas: cuota mensual con descuento.",
    "Nome do encontro ou evento": "Nombre del encuentro o evento",
    "Período": "Período",
    "Tipo": "Tipo",
    "Local (bairro ou ponto de referência)": "Lugar (barrio o punto de referencia)",
    "Horário": "Horario",
    "Classificação etária do encontro": "Clasificación por edad del encuentro",
    "18+ (bebida, noite adulta ou madrugada)": "18+ (bebida, noche adulta o madrugada)",
    "Vai ter bebida alcoólica (classifica como 18+)":
      "Habrá bebida alcohólica (clasifica como 18+)",
    "Publicar anúncio — R$ 5": "Publicar aviso — R$ 5",
    "Demonstração: sem cobrança. Não informe telefone, documento ou link.":
      "Demostración: sin cobro. No pongas teléfono, documento ni enlace.",
    "Conta": "Cuenta",
    "Você é pessoa física ou empresa?": "¿Sos persona física o empresa?",
    "Pessoa física": "Persona física",
    "Empresa": "Empresa",
    "Sua faixa etária (obrigatório)": "Tu franja de edad (obligatorio)",
    "Somente": "Solo",
    "14 anos ou mais": "14 años o más",
    ". Informe apenas a faixa etária, não a data de nascimento.":
      ". Indicá solo la franja de edad, no la fecha de nacimiento.",
    "Tenho menos de 14 anos": "Tengo menos de 14 años",
    "Tenho de 14 a 17 anos": "Tengo de 14 a 17 años",
    "Tenho 18 anos ou mais": "Tengo 18 años o más",
    "Meu responsável sabe e acompanha meu uso.":
      "Mi responsable sabe y acompaña mi uso.",
    "Declaro, sob minha responsabilidade, que tenho 18 anos ou mais. Sei que declaração falsa pode bloquear minha conta.":
      "Declaro, bajo mi responsabilidad, que tengo 18 años o más. Sé que una declaración falsa puede bloquear mi cuenta.",
    "Não pedimos documento nem foto. Guardamos só a faixa etária e a data desta confirmação.":
      "No pedimos documento ni foto. Guardamos solo la franja de edad y la fecha de esta confirmación.",
    "Entrar com Google": "Ingresar con Google",
    "Escolha o tipo de conta e declare a faixa etária. Empresa: somente 18+.":
      "Elegí el tipo de cuenta y declaré tu franja de edad. Empresa: solo 18+.",
    "Sair da conta": "Salir de la cuenta",
    "Continuar com Google — conferindo o servidor…":
      "Continuar con Google — verificando el servidor…",
    "Ao continuar, você concorda com os": "Al continuar, aceptás los",
    "Termos e regras": "Términos y reglas",
    "e com a": "y la",
    "Política de privacidade": "Política de privacidad",
    "Seu nome ou apelido": "Tu nombre o apodo",
    "Nome do estabelecimento": "Nombre del establecimiento",
    "Horário de funcionamento": "Horario de atención",
    "Foto da fachada (link da foto do estabelecimento)":
      "Foto de la fachada (enlace de la foto del establecimiento)",
    "Crédito da foto (quem fotografou)": "Crédito de la foto (quién la sacó)",
    "Tenho autorização para publicar esta foto, com o crédito acima. A foto será revisada.":
      "Tengo autorización para publicar esta foto, con el crédito indicado. La foto será revisada.",
    "Salvar neste aparelho": "Guardar en este dispositivo",
    "Demonstração local: nada é enviado ao servidor. A conta oficial é o acesso com Google.":
      "Demostración local: nada se envía al servidor. La cuenta oficial es el ingreso con Google.",
    "Minhas fotos enviadas": "Mis fotos enviadas",
    "Foto enviada fica oculta até a aprovação. Depois aparece no card, com crédito.":
      "La foto enviada queda oculta hasta la aprobación. Después aparece en la tarjeta, con crédito.",
    "Privacidade e segurança": "Privacidad y seguridad",
    "Privacidade": "Privacidad",
    "Sem senha, documento ou pagamento. Com Google, nome e e-mail criam sua conta.":
      "Sin contraseña, documento ni pago. Con Google, nombre y correo crean tu cuenta.",
    "Se pedirem senha, código ou Pix em nome do aplicativo, desconfie.":
      "Si te piden contraseña, código o Pix en nombre de la aplicación, desconfiá.",
    "Adolescentes:": "Adolescentes:",
    "sem chat nem contato privado com adultos. Denúncia envolvendo menor é prioridade máxima.":
      "sin chat ni contacto privado con adultos. Una denuncia que involucra a un menor es prioridad máxima.",
    "Leia:": "Leé:",
    "Seus dados:": "Tus datos:",
    "baixe uma cópia. Senha e código nunca entram no arquivo.":
      "descargá una copia. La contraseña y el código nunca entran en el archivo.",
    "Baixar meus dados": "Descargar mis datos",
    "Apagar meus dados deste aparelho": "Borrar mis datos de este dispositivo",
    "Apagar minha conta": "Borrar mi cuenta",
    "“Apagar minha conta” exclui a conta do servidor. Baixe seus dados antes, se desejar.":
      "“Borrar mi cuenta” elimina la cuenta del servidor. Descargá tus datos antes, si querés.",
    "Telefones úteis": "Teléfonos útiles",
    "Emergências e serviços da cidade. Toque em":
      "Emergencias y servicios de la ciudad. Tocá",
    "Ligar": "Llamar",
    "Buscar telefone": "Buscar teléfono",
    "Nenhum telefone encontrado.": "Ningún teléfono encontrado.",
    "Fontes oficiais:": "Fuentes oficiales:",
    "Prefeitura": "Municipalidad",
    "Saúde": "Salud",
    "Aeroporto e rodoviária": "Aeropuerto y terminal de ómnibus",
    ". Conferidos em 02/01/2027.": ". Verificados el 02/01/2027.",
    "Ônibus, rodoviária, aeroporto e táxi. Horários podem mudar: confirme antes de sair.":
      "Ómnibus, terminal, aeropuerto y taxi. Los horarios pueden cambiar: confirmá antes de salir.",
    "🚌 Ônibus urbano": "🚌 Ómnibus urbano",
    "Tarifa: R$ 5,30": "Tarifa: R$ 5,30",
    "Horários e rotas oficiais": "Horarios y rutas oficiales",
    "📞 Ligar": "📞 Llamar",
    "Traçar rota": "Cómo llegar",
    "Dúvidas: Secretaria de Transporte,": "Consultas: Secretaría de Transporte,",
    "🧳 Rodoviária": "🧳 Terminal de ómnibus",
    "Horários e passagens: confirme no guichê ou no site da rodoviária.":
      "Horarios y pasajes: confirmá en la boletería o en el sitio de la terminal.",
    "Site da rodoviária": "Sitio de la terminal",
    "✈️ Aeroporto Rubem Berta": "✈️ Aeropuerto Rubem Berta",
    "Voos do aeroporto": "Vuelos del aeropuerto",
    "🚕 Táxi e aplicativo": "🚕 Taxi y aplicación",
    "Pontos divulgados pelo Turismo municipal:": "Paradas publicadas por Turismo municipal:",
    "Rodoviária": "Terminal de ómnibus",
    "Praça do Barão": "Praça do Barão",
    "Aplicativo: confirme disponibilidade no próprio aplicativo e confira placa e motorista antes de entrar.":
      "Aplicación: confirmá la disponibilidad en la propia aplicación y revisá patente y conductor antes de subir.",
    "Não há horário oficial atual publicado da linha coletiva local. Confirme na rodoviária antes de sair.":
      "No hay horario oficial actual publicado de la línea local. Confirmá en la terminal antes de salir.",
    "Documentos e registro na migração estão na seção":
      "Documentos y registro en migraciones están en la sección",
    "📞 Confirmar": "📞 Confirmar",
    "Ver documentos": "Ver documentos",
    "Onde buscar atendimento na cidade. Horários podem mudar: confirme antes de sair.":
      "Dónde buscar atención en la ciudad. Los horarios pueden cambiar: confirmá antes de salir.",
    "Emergência com risco de vida: ligue 192 (SAMU)":
      "Emergencia con riesgo de vida: llamá al 192 (SAMU)",
    ", gratuito, 24 horas. Este aplicativo não dá orientação médica.":
      ", gratuito, 24 horas. Esta aplicación no da orientación médica.",
    "Atendimento móvel de urgência e emergência, gratuito, 24 horas.":
      "Atención móvil de urgencia y emergencia, gratuita, 24 horas.",
    "📞 Ligar 192": "📞 Llamar al 192",
    "24 horas, todos os dias.": "24 horas, todos los días.",
    "Urgências que não podem esperar.": "Urgencias que no pueden esperar.",
    "Hospital e Pronto Socorro para casos graves. Em risco de vida, ligue 192.":
      "Hospital y urgencias para casos graves. Con riesgo de vida, llamá al 192.",
    "📞 Pronto Socorro": "📞 Urgencias",
    "💊 Farmácia Básica Municipal": "💊 Farmacia Básica Municipal",
    "Segunda a sexta, das 8h às 18h, sem fechar ao meio-dia. Medicamentos do SUS; leve receita e documento.":
      "Lunes a viernes, de 8 a 18 h, sin cerrar al mediodía. Medicamentos del SUS; llevá receta y documento.",
    "Postos de saúde por bairro (ESF e UBS)": "Centros de salud por barrio (ESF y UBS)",
    "Consultas de rotina, vacinação e acompanhamento. Central:":
      "Consultas de rutina, vacunación y seguimiento. Central:",
    "— informe o ramal do posto.": "— indicá el interno del centro.",
    "Para empresas": "Para empresas",
    "Sua empresa no guia da cidade: mapa, busca, horário, rota e contato direto. Sem comissão sobre vendas.":
      "Tu empresa en la guía de la ciudad: mapa, búsqueda, horario, ruta y contacto directo. Sin comisión sobre ventas.",
    "Lançamento: 50% de desconto": "Lanzamiento: 50% de descuento",
    "Nos 3 primeiros meses, para as primeiras 50 empresas pagantes. Sem fidelidade no plano mensal.":
      "En los 3 primeros meses, para las primeras 50 empresas pagantes. Sin permanencia en el plan mensual.",
    "Presença": "Presencia",
    "Grátis": "Gratis",
    "Nome e categoria": "Nombre y categoría",
    "Bairro e cidade": "Barrio y ciudad",
    "Sem taxa de ativação": "Sin costo de activación",
    "Falar sobre o plano": "Hablar sobre el plan",
    "Quero participar": "Quiero participar",
    "/mês": "/mes",
    "Lançamento: R$ 9,90/mês": "Lanzamiento: R$ 9,90/mes",
    "Foto de capa e até 5 fotos": "Foto de portada y hasta 5 fotos",
    "Mapa, horário e rota": "Mapa, horario y ruta",
    "Contato direto e descrição": "Contacto directo y descripción",
    "Selo “Aberto agora”": "Sello “Abierto ahora”",
    "Plano completo": "Plan completo",
    "Lançamento: R$ 19,90/mês": "Lanzamiento: R$ 19,90/mes",
    "Tudo do Essencial": "Todo lo del Esencial",
    "Até 12 fotos": "Hasta 12 fotos",
    "Prioridade na categoria": "Prioridad en la categoría",
    "1 oferta e 2 eventos por mês": "1 oferta y 2 eventos por mes",
    "Lançamento: R$ 39,90/mês": "Lanzamiento: R$ 39,90/mes",
    "Tudo do Plus": "Todo lo del Plus",
    "Posição premium da categoria": "Posición premium de la categoría",
    "Destaque na página inicial": "Destacado en la página inicial",
    "Destaque identificado como publicidade": "Destacado identificado como publicidad",
    "Encontros e eventos": "Encuentros y eventos",
    "Encontro comunitário aprovado:": "Encuentro comunitario aprobado:",
    "grátis": "gratis",
    ". Anúncio de encontro por 7 dias:": ". Aviso de encuentro por 7 días:",
    ". Evento comercial por 15 dias:": ". Evento comercial por 15 días:",
    "Anunciar encontro": "Publicar encuentro",
    "Cobrança ainda não ativa. Valores de lançamento, confirmados no contrato. A empresa só aparece após contrato e ativação; antes, fica oculta. Sem promessa de clientes ou faturamento.":
      "Cobro todavía no activo. Valores de lanzamiento, confirmados en el contrato. La empresa solo aparece tras contrato y activación; antes, queda oculta. Sin promesa de clientes ni facturación.",
    "Cadastro de interesse, sem cobrança e sem compromisso. A empresa não aparece no aplicativo por este cadastro; só após contrato e ativação. Responsável maior de 18 anos, com login Google.":
      "Registro de interés, sin cobro y sin compromiso. La empresa no aparece en la aplicación por este registro; solo tras contrato y activación. Responsable mayor de 18 años, con inicio de sesión de Google.",
    "Nome da empresa": "Nombre de la empresa",
    "Nome do responsável (18+)": "Nombre del responsable (18+)",
    "Categoria": "Categoría",
    "Bairro": "Barrio",
    "Telefone ou WhatsApp": "Teléfono o WhatsApp",
    "E-mail de contato": "Correo de contacto",
    "Plano de interesse": "Plan de interés",
    "Ainda não sei": "Todavía no sé",
    "Presença — grátis": "Presencia — gratis",
    "Sou maior de 18 anos e responsável por este cadastro.": "Soy mayor de 18 años y responsable de este registro.",
    "Autorizo o contato sobre os planos. Sem cobrança por este cadastro.": "Autorizo el contacto sobre los planes. Sin cobro por este registro.",
    "Usamos só estes dados para contato comercial. Você pode baixar ou apagar seus dados na seção Conta. Não envie senha, código ou documento.":
      "Usamos solo estos datos para contacto comercial. Podés descargar o borrar tus datos en la sección Cuenta. No envíes contraseña, código ni documento.",
    "Enviar interesse": "Enviar interés",
    "Contato e contrato": "Contacto y contrato",
    "Contato": "Contacto",
    "Responsável pelo aplicativo:": "Responsable de la aplicación:",
    ". Dúvidas, correções ou problemas com a conta: envie um e-mail.":
      ". Consultas, correcciones o problemas con la cuenta: enviá un correo.",
    "Enviar e-mail": "Enviar correo",
    "Não envie senha, código ou documento. Risco imediato:":
      "No envíes contraseña, código ni documento. Riesgo inmediato:",
    ". Criança ou adolescente em risco:": ". Niño o adolescente en riesgo:",
    "Administrador": "Administrador",
    "Área do administrador. Cada ação é conferida no servidor e registrada.":
      "Área del administrador. Cada acción se verifica en el servidor y queda registrada.",
    "Atualizar listas": "Actualizar listas",
    "Usuários": "Usuarios",
    "Bloquear e desbloquear quem quebrar as regras.":
      "Bloquear y desbloquear a quien rompa las reglas.",
    "Denúncias": "Denuncias",
    "Golpe, encontro falso, abuso e conteúdo ilegal para revisar.":
      "Estafa, encuentro falso, abuso y contenido ilegal para revisar.",
    "Empresas pendentes": "Empresas pendientes",
    "Aprovar ou recusar estabelecimentos novos.":
      "Aprobar o rechazar establecimientos nuevos.",
    "Empresas e contratos": "Empresas y contratos",
    "Empresa oculta aparece só para você. Ative para o público só depois do contrato fechado.":
      "La empresa oculta aparece solo para vos. Activala para el público solo después del contrato cerrado.",
    "Avaliações pendentes": "Evaluaciones pendientes",
    "Aprovar ou não aprovar nota e comentário antes de aparecer.":
      "Aprobar o no la nota y el comentario antes de que aparezcan.",
    "Fotos pendentes": "Fotos pendientes",
    "Confira a foto e a autorização. Aprovada, ela aparece no card com crédito.":
      "Revisá la foto y la autorización. Aprobada, aparece en la tarjeta con crédito.",
    "Eventos de fontes oficiais": "Eventos de fuentes oficiales",
    "Candidatos coletados automaticamente. Nada aparece para o público sem a sua aprovação. Confira data, local e classificação na fonte.":
      "Candidatos recolectados automáticamente. Nada aparece para el público sin tu aprobación. Confirmá fecha, lugar y clasificación en la fuente.",
    "Conteúdo": "Contenido",
    "Remover encontro ou evento que não deveria estar no ar.":
      "Quitar un encuentro o evento que no debería estar publicado.",
    "Avaliações": "Evaluaciones",
    "Nota e comentário aparecem após aprovação. Sem link, e-mail ou telefone. O autor não é identificado.":
      "La nota y el comentario aparecen tras la aprobación. Sin enlace, correo ni teléfono. El autor no se identifica.",
    "Sua nota": "Tu nota",
    "Comentário (opcional, até 280 caracteres)": "Comentario (opcional, hasta 280 caracteres)",
    "Fechar": "Cerrar",
    "Apagar minha avaliação": "Borrar mi evaluación",
    "Enviar para aprovação": "Enviar para aprobación",
    "Enviar foto": "Enviar foto",
    "Foto de fachada ou do local, reduzida no aparelho. Fica oculta até a aprovação. Envio somente para maiores de 18 anos.":
      "Foto de la fachada o del lugar, reducida en el dispositivo. Queda oculta hasta la aprobación. Envío solo para mayores de 18 años.",
    "Foto do local": "Foto del lugar",
    "Crédito da foto": "Crédito de la foto",
    "Tenho autorização para publicar esta foto, com o crédito acima.":
      "Tengo autorización para publicar esta foto, con el crédito indicado.",
    "Não há menor de 18 anos identificável na foto.":
      "No hay ningún menor de 18 años identificable en la foto.",
    "Cancelar": "Cancelar",
    "Denunciar": "Denunciar",
    "A denúncia vai apenas à administração, sem seu nome para a pessoa denunciada. Não informe dados pessoais. Risco imediato:":
      "La denuncia va solo a la administración, sin tu nombre para la persona denunciada. No pongas datos personales. Riesgo inmediato:",
    "ou": "o",
    ". Menor de 18 anos: prioridade máxima.": ". Menor de 18 años: prioridad máxima.",
    "Motivo": "Motivo",
    "Golpe ou cobrança falsa": "Estafa o cobro falso",
    "Encontro, lugar ou informação falsa": "Encuentro, lugar o información falsa",
    "Risco ou abuso envolvendo menor de 18 anos":
      "Riesgo o abuso que involucra a un menor de 18 años",
    "Dado pessoal de alguém exposto": "Dato personal de alguien expuesto",
    "Horário, endereço ou telefone errado": "Horario, dirección o teléfono equivocado",
    "Outro problema": "Otro problema",
    "Detalhes (opcional, até 500 caracteres)": "Detalles (opcional, hasta 500 caracteres)",
    "Enviar denúncia": "Enviar denuncia",
    "Isso não tem volta.": "Esto no tiene vuelta atrás.",
    "Serão apagados perfil, marcações, favoritos, avaliações, empresas, anúncios e a conta no aplicativo. Denúncias ficam sem seu nome, por segurança. Sua conta Google não é apagada.":
      "Se borrarán perfil, marcas, favoritos, evaluaciones, empresas, avisos y la cuenta en la aplicación. Las denuncias quedan sin tu nombre, por seguridad. Tu cuenta de Google no se borra.",
    "Para confirmar, digite": "Para confirmar, escribí",
    "Apagar minha conta para sempre": "Borrar mi cuenta para siempre",
    "Conecta Uruguaiana — encontros, empresas e turismo.":
      "Conecta Uruguaiana — encuentros, empresas y turismo.",
    "Início": "Inicio",
    /* Botões e estados criados pelo app.js (cards e mensagens curtas). */
    "Vou ir": "Voy",
    "Tenho interesse": "Me interesa",
    "Favoritar": "Favorito",
    "☆ Favoritar": "☆ Favorito",
    "★ Favorito": "★ Favorito",
    "Compartilhar": "Compartir",
    "Avaliar": "Evaluar",
    "☆ Avaliar": "☆ Evaluar",
    "📷 Enviar foto": "📷 Enviar foto",
    "Aberto agora": "Abierto ahora",
    "Aberto agora (fechamento a confirmar)": "Abierto ahora (cierre a confirmar)",
    "Fechado agora": "Cerrado ahora",
    "Hoje": "Hoy",
    "Amanhã": "Mañana",
    "Exemplo": "Ejemplo",
    "Sua empresa no aplicativo": "Tu empresa en la aplicación",
    "Anuncie aqui sua empresa": "Publicá acá tu empresa",
    "Anuncie aqui seu evento": "Publicá acá tu evento",
    "Oculto — aguardando contrato": "Oculto — esperando contrato",
    "Ativar para o público": "Activar para el público",
    "Desativar": "Desactivar",
    "Aprovar": "Aprobar",
    "Não aprovar": "No aprobar",
    "Aprovar e publicar": "Aprobar y publicar",
    "Aprovar foto": "Aprobar foto",
    "Bloquear": "Bloquear",
    "Desbloquear": "Desbloquear",
    "Remover": "Quitar",
    "Conta Google conectada": "Cuenta de Google conectada",
    "Conta Google conectada.": "Cuenta de Google conectada.",
    "Conta de empresa": "Cuenta de empresa",
    "Conta de pessoa física": "Cuenta de persona física",
    "Entrar ou criar conta": "Ingresar o crear cuenta",
    "Usar tema escuro": "Usar tema oscuro",
    "Usar tema claro": "Usar tema claro",
    "Tema escuro": "Tema oscuro",
    "Tema claro": "Tema claro",
    "Atalhos principais": "Accesos principales",
    "Navegação principal": "Navegación principal",
    "Todas as seções": "Todas las secciones",
    "Filtrar por período": "Filtrar por período",
    "Filtrar por tipo": "Filtrar por tipo",
    "Filtrar estabelecimentos": "Filtrar establecimientos",
    "Filtrar pinos do mapa": "Filtrar pines del mapa",
    "Tipo de conta": "Tipo de cuenta",
    "Legenda dos pinos": "Leyenda de los pines",
    "Fechar ajuda de instalação": "Cerrar ayuda de instalación",
    "Ex.: café, praça, padaria, rimas…": "Ej.: café, plaza, panadería, rimas…",
    "Ex.: hospital, rodoviária, prefeitura…": "Ej.: hospital, terminal, municipalidad…",
    "Ex.: Encontro de rimas na praça": "Ej.: Encuentro de rimas en la plaza",
    "Ex.: Praça Barão do Rio Branco": "Ej.: Praça Barão do Rio Branco",
    "Ex.: sábado, 19h": "Ej.: sábado, 19 h",
    "Conte como foi, sem dados pessoais.": "Contá cómo fue, sin datos personales.",
    "Descreva o ocorrido, sem dados pessoais.": "Describí lo ocurrido, sin datos personales.",
    "Prévia da foto escolhida": "Vista previa de la foto elegida",
    "Mapa interativo de Uruguaiana. Arraste para mover e toque em um pino para ver o resumo.":
      "Mapa interactivo de Uruguaiana. Arrastrá para mover y tocá un pin para ver el resumen.",
    "Aproximar o mapa": "Acercar el mapa",
    "Afastar o mapa": "Alejar el mapa",
    "Voltar ao centro de Uruguaiana": "Volver al centro de Uruguaiana",
    "Carregando": "Cargando",
    "Clima indisponível agora.": "Clima no disponible ahora.",
    "Chance de chuva: leve guarda-chuva ou prefira lugar coberto.":
      "Probabilidad de lluvia: llevá paraguas o preferí un lugar cubierto.",
    "Chuva forte": "Lluvia fuerte",
    "Chuva gelada": "Lluvia helada",
    "Chuva leve": "Lluvia leve",
    "Chuva": "Lluvia",
    "Cotação de referência da fonte.": "Cotización de referencia de la fuente.",
    "Nenhuma avaliação aprovada ainda.": "Ninguna evaluación aprobada todavía.",
    "Nenhum encontro ou evento no servidor ainda.":
      "Ningún encuentro o evento en el servidor todavía.",
    "Nenhum estabelecimento neste filtro.": "Ningún establecimiento en este filtro.",
    "Encontros reais, com contagem real.": "Encuentros reales, con conteo real.",
    "Lugares reais publicados no servidor, com contagem real.":
      "Lugares reales publicados en el servidor, con conteo real.",
    "Link copiado! Cola onde quiser compartilhar.":
      "¡Enlace copiado! Pegalo donde quieras compartir.",
    "Declare sua faixa etária. Idade mínima: 14 anos.":
      "Declará tu franja de edad. Edad mínima: 14 años.",
    "Entre com Google em Conta para marcar presença.":
      "Ingresá con Google en Cuenta para marcar presencia.",
    "Enviar foto é somente para maiores de 18 anos.":
      "Enviar foto es solo para mayores de 18 años.",
    "Evento sem título": "Evento sin título",
    "Lugares do mapa em lista": "Lugares del mapa en lista",
    "Mesmos lugares dos pinos, em texto. Toque em um nome para ver o resumo e a rota.":
      "Los mismos lugares de los pines, en texto. Tocá un nombre para ver el resumen y la ruta.",
    "Alimentação": "Alimentación",
    "Comércio": "Comercio",
    "Serviços": "Servicios",
    "Beleza e saúde": "Belleza y salud",
    "Bar e noite (18+)": "Bar y noche (18+)",
    "Cultura e lazer": "Cultura y ocio",
    "Outro": "Otro",
    "Essencial — R$ 19,90/mês": "Esencial — R$ 19,90/mes",
    "Plus — R$ 39,90/mês": "Plus — R$ 39,90/mes",
    "Destaque — R$ 79,90/mês": "Destacado — R$ 79,90/mes",
    "Fontes oficiais conferidas em 02/01/2027:":
      "Fuentes oficiales verificadas el 02/01/2027:",
    "Prefeitura — Serviços": "Municipalidad — Servicios",
    "Horários e rotas": "Horarios y recorridos",
    "Decreto da tarifa": "Decreto de la tarifa",
    "Turismo — aeroporto e rodoviária": "Turismo — aeropuerto y terminal",
    "Turismo — táxis": "Turismo — taxis",
    "Prefeitura — ESF, UPA e Pronto Socorro": "Municipalidad — ESF, UPA y Emergencias",
    "Prefeitura — Postos de saúde": "Municipalidad — Centros de salud",
    "Turismo — Saúde": "Turismo — Salud",
    "Ministério da Saúde — SAMU 192": "Ministerio de Salud — SAMU 192",
    "Ex.: Padaria Central": "Ej.: Panadería Central",
    "Seu nome": "Tu nombre",
    "Ex.: Centro": "Ej.: Centro",
    "Ex.: seg a sáb, 8h às 18h": "Ej.: lun a sáb, 8 a 18 h",
    "Ex.: foto enviada pelo estabelecimento": "Ej.: foto enviada por el establecimiento",
    "1 estrela": "1 estrella",
    "2 estrelas": "2 estrellas",
    "3 estrelas": "3 estrellas",
    "4 estrelas": "4 estrellas",
    "5 estrelas": "5 estrellas",
    "Ver a Ponte Internacional no mapa do aplicativo":
      "Ver el Puente Internacional en el mapa de la aplicación"
  };

  /* Trechos dinâmicos com nome/número no meio: traduz só o trecho da
     interface e preserva nome de empresa, evento e lugar. */
  var PADROES = [
    [/^Você marcou: (.+) — hoje$/, "Marcaste: $1 — hoy"],
    [/^Você marcou: (.+) — amanhã$/, "Marcaste: $1 — mañana"],
    [/^Você marcou: (.+)$/, "Marcaste: $1"],
    [/^(\d+) resultados nos grupos abaixo\.$/, "$1 resultados en los grupos de abajo."],
    [/^1 resultado nos grupos abaixo\.$/, "1 resultado en los grupos de abajo."],
    [/^(\d+) pessoas vão$/, "$1 personas van"],
    [/^1 pessoa vai$/, "1 persona va"],
    [/^(\d+) têm interesse$/, "$1 tienen interés"],
    [/^1 tem interesse$/, "1 tiene interés"],
    [/^a cerca de (.+) de você$/, "a unos $1 de vos"],
    [/^Denunciando: (.+)$/, "Denunciando: $1"],
    [/^Avaliar (.+)$/, "Evaluar $1"],
    [/^Compartilhar (.+)$/, "Compartir $1"],
    [/^Denunciar (.+)$/, "Denunciar $1"],
    [/^Enviar foto de (.+)$/, "Enviar foto de $1"],
    [/^Ligar para (.+)$/, "Llamar a $1"],
    [/^Traçar rota até (.+)$/, "Trazar ruta hasta $1"],
    [/^Foto de (.+)$/, "Foto de $1"],
    [/^Foto da fachada de (.+) em breve$/, "Foto de la fachada de $1 muy pronto"],
    [/^Foto de (.+) em breve$/, "Foto de $1 muy pronto"],
    [/^Cotação de (.+)$/, "Cotización de $1"],
    [/^Sensação (.+)$/, "Sensación $1"],
    [/^Mínima (.+) · Máxima (.+)$/, "Mínima $1 · Máxima $2"],
    [/^Vento (.+)$/, "Viento $1"],
    [/^chuva (\d+)%$/, "lluvia $1%"],
    [/^(.+) \(exemplo\)$/, "$1 (ejemplo)"],
    [/^(.+) — exemplo$/, "$1 — ejemplo"]
  ];
  var PADROES_VOLTA = [
    [/^Marcaste: (.+) — hoy$/, "Você marcou: $1 — hoje"],
    [/^Marcaste: (.+) — mañana$/, "Você marcou: $1 — amanhã"],
    [/^Marcaste: (.+)$/, "Você marcou: $1"],
    [/^(\d+) resultados en los grupos de abajo\.$/, "$1 resultados nos grupos abaixo."],
    [/^1 resultado en los grupos de abajo\.$/, "1 resultado nos grupos abaixo."],
    [/^(\d+) personas van$/, "$1 pessoas vão"],
    [/^1 persona va$/, "1 pessoa vai"],
    [/^(\d+) tienen interés$/, "$1 têm interesse"],
    [/^1 tiene interés$/, "1 tem interesse"],
    [/^a unos (.+) de vos$/, "a cerca de $1 de você"],
    [/^Evaluar (.+)$/, "Avaliar $1"],
    [/^Compartir (.+)$/, "Compartilhar $1"],
    [/^Llamar a (.+)$/, "Ligar para $1"],
    [/^Trazar ruta hasta (.+)$/, "Traçar rota até $1"],
    [/^Cotización de (.+)$/, "Cotação de $1"],
    [/^Sensación (.+)$/, "Sensação $1"],
    [/^Mínima (.+) · Máxima (.+)$/, "Mínima $1 · Máxima $2"],
    [/^Viento (.+)$/, "Vento $1"],
    [/^lluvia (\d+)%$/, "chuva $1%"]
  ];

  var VOLTA = {};
  Object.keys(DICIONARIO).forEach(function (pt) {
    var es = DICIONARIO[pt];
    if (es !== pt && !(es in VOLTA)) VOLTA[es] = pt;
  });

  function traduzirTexto(texto, paraEspanhol) {
    var limpo = texto.trim();
    if (!limpo) return texto;
    var mapa = paraEspanhol ? DICIONARIO : VOLTA;
    var padroes = paraEspanhol ? PADROES : PADROES_VOLTA;
    var novo = null;
    if (Object.prototype.hasOwnProperty.call(mapa, limpo)) novo = mapa[limpo];
    else {
      for (var i = 0; i < padroes.length; i++) {
        if (padroes[i][0].test(limpo)) { novo = limpo.replace(padroes[i][0], padroes[i][1]); break; }
      }
    }
    if (novo === null || novo === limpo) return texto;
    var inicio = texto.match(/^\s*/)[0];
    var fim = texto.match(/\s*$/)[0];
    return inicio + novo + fim;
  }

  var idiomaAtual = "pt";
  var aplicando = false;

  function aplicarNaArvore(raiz) {
    var paraEspanhol = idiomaAtual === "es";
    var walker = document.createTreeWalker(raiz, NodeFilter.SHOW_TEXT, {
      acceptNode: function (no) {
        var pai = no.parentElement;
        if (!pai) return NodeFilter.FILTER_REJECT;
        var tag = pai.tagName;
        if (tag === "SCRIPT" || tag === "STYLE" || tag === "TEXTAREA") {
          return NodeFilter.FILTER_REJECT;
        }
        return NodeFilter.FILTER_ACCEPT;
      }
    });
    var nos = [];
    while (walker.nextNode()) nos.push(walker.currentNode);
    nos.forEach(function (no) {
      var novo = traduzirTexto(no.nodeValue, paraEspanhol);
      if (novo !== no.nodeValue) no.nodeValue = novo;
    });
    var elementos = raiz.querySelectorAll
      ? raiz.querySelectorAll("[placeholder],[aria-label],[title],[alt]") : [];
    elementos.forEach(function (el) {
      ["placeholder", "aria-label", "title", "alt"].forEach(function (attr) {
        if (!el.hasAttribute(attr)) return;
        var atual = el.getAttribute(attr);
        var novo = traduzirTexto(atual, paraEspanhol);
        if (novo !== atual) el.setAttribute(attr, novo);
      });
    });
  }

  function atualizarSeletor() {
    document.querySelectorAll("[data-idioma]").forEach(function (botao) {
      var ativo = botao.getAttribute("data-idioma") === idiomaAtual;
      botao.setAttribute("aria-pressed", ativo ? "true" : "false");
      botao.classList.toggle("ativo", ativo);
    });
  }

  function aplicarIdioma(idioma) {
    idiomaAtual = idioma === "es" ? "es" : "pt";
    document.documentElement.setAttribute("lang", idiomaAtual === "es" ? "es" : "pt-BR");
    document.documentElement.setAttribute("data-idioma", idiomaAtual);
    document.title = idiomaAtual === "es"
      ? "Conecta Uruguaiana — Encuentros, empresas y turismo"
      : "Conecta Uruguaiana — Encontros, empresas e turismo";
    aplicando = true;
    try { aplicarNaArvore(document.body); } finally { aplicando = false; }
    atualizarSeletor();
  }

  function escolhaGuardada() {
    try {
      var valor = localStorage.getItem(CHAVE);
      return valor === "pt" || valor === "es" ? valor : null;
    } catch (e) { return null; }
  }
  function idiomaDoAparelho() {
    var nav = (navigator.language || "pt").toLowerCase();
    return nav.indexOf("es") === 0 ? "es" : "pt";
  }

  /* Botões criados depois (cards, mensagens) também traduzem. */
  var observador = new MutationObserver(function (mudancas) {
    if (aplicando || idiomaAtual !== "es") return;
    aplicando = true;
    try {
      mudancas.forEach(function (m) {
        if (m.type === "characterData") {
          var novo = traduzirTexto(m.target.nodeValue, true);
          if (novo !== m.target.nodeValue) m.target.nodeValue = novo;
        }
        m.addedNodes.forEach(function (no) {
          if (no.nodeType === 1) aplicarNaArvore(no);
          else if (no.nodeType === 3) {
            var novo = traduzirTexto(no.nodeValue, true);
            if (novo !== no.nodeValue) no.nodeValue = novo;
          }
        });
      });
    } finally { aplicando = false; }
  });

  document.addEventListener("DOMContentLoaded", function () {
    aplicarIdioma(escolhaGuardada() || idiomaDoAparelho());
    observador.observe(document.body, {
      childList: true, subtree: true, characterData: true
    });
    document.querySelectorAll("[data-idioma]").forEach(function (botao) {
      botao.addEventListener("click", function () {
        var novo = botao.getAttribute("data-idioma");
        try { localStorage.setItem(CHAVE, novo); } catch (e) { /* sem armazenamento */ }
        aplicarIdioma(novo);
      });
    });
  });

  /* “Baixar meus dados” inclui a preferência; “Apagar meus dados deste
     aparelho” volta ao idioma do aparelho. */
  window.idiomaAtualApp = function () { return idiomaAtual; };
  window.idiomaVoltarAoAparelho = function () {
    try { localStorage.removeItem(CHAVE); } catch (e) { /* sem armazenamento */ }
    aplicarIdioma(idiomaDoAparelho());
  };
})();
