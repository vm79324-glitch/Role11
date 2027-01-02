"use strict";

/* Conecta Uruguaiana — versão inicial instalável (PWA).
   Lê encontros publicados, estabelecimentos aprovados e pontos turísticos do
   servidor gratuito quando existirem; sem dado real (ou sem conexão), mostra
   exemplos claramente rotulados. Login com Google e interesses reais de quem
   está logado ficam mais abaixo. Sem senha própria e sem cobrança. */

const TIPOS = {
  esporte: "Esporte", jovens: "Jovens", rimas: "Rimas e música",
  cursos: "Estudo e trabalho", cultura: "Cultura", natureza: "Natureza",
  noite: "Comida e noite"
};
const PERIODOS = { dia: "Dia", noite: "Noite", madrugada: "Madrugada" };
/* Idade mínima 14 anos (decisão do dono). Classificação por conteúdo:
   0=Livre, 14, 16, 18. Faixa declarada: "14-17" ou "18+" (sem data de
   nascimento). Sem declaração, vale o padrão mais protetivo: só Livre/14+. */
const IDADES = { 0: "Livre", 14: "14+", 16: "16+", 18: "18+" };
function idadeSegura(valor) {
  const n = Number(valor);
  return [0, 14, 16, 18].includes(n) ? n : 14;
}
function seloIdade(idade) {
  const n = idadeSegura(idade);
  return `<span class="etiqueta idade-${n}" aria-label="Classificação etária: ${IDADES[n]}">${IDADES[n]}</span>`;
}

/* Encontros de EXEMPLO (contagens também são exemplos). */
const ROLES_EXEMPLO = [
  { id: "bike", titulo: "Passeio de bicicleta", tipo: "esporte", periodo: "dia",
    local: "Saída da Praça Barão do Rio Branco (exemplo)", horario: "domingo, 8h", idade: 0,
    vao: 18, interesse: 26 },
  { id: "jovens", titulo: "Encontro de jovens", tipo: "jovens", periodo: "noite",
    local: "Parcão (exemplo)", horario: "sexta, 19h", idade: 14, vao: 32, interesse: 41 },
  { id: "rimas", titulo: "Encontro de rimas", tipo: "rimas", periodo: "noite",
    local: "Praça Barão do Rio Branco (exemplo)", horario: "sábado, 20h", idade: 14,
    vao: 23, interesse: 35 },
  { id: "curso", titulo: "Curso de qualificação", tipo: "cursos", periodo: "dia",
    local: "Centro (exemplo)", horario: "segunda a sexta, 14h", idade: 14, vao: 12, interesse: 30 },
  { id: "teatro", titulo: "Palestra no Teatro Rosalina", tipo: "cultura", periodo: "noite",
    local: "Teatro Municipal Rosalina Pandolfo Lisboa (exemplo)", horario: "quinta, 19h30", idade: 0,
    vao: 45, interesse: 58 },
  { id: "caminhada", titulo: "Caminhada no Parcão", tipo: "natureza", periodo: "dia",
    local: "Parcão (exemplo)", horario: "sábado, 7h30", idade: 0, vao: 9, interesse: 14 },
  { id: "violao", titulo: "Roda de violão e mate", tipo: "rimas", periodo: "madrugada",
    local: "Orla do Rio Uruguai (exemplo)", horario: "sábado, 0h30", idade: 18, vao: 7, interesse: 11 },
  { id: "feira", titulo: "Feira de artesanato", tipo: "cultura", periodo: "dia",
    local: "Praça Barão do Rio Branco (exemplo)", horario: "domingo, 10h", idade: 0,
    vao: 27, interesse: 39 }
];

/* Estabelecimentos REAIS de Uruguaiana, conferidos na fonte oficial de
   turismo da Prefeitura em 31/12/2026 e reconferidos em 01/01/2027 (endereço, telefone e horário).
   Foto de fachada: nenhuma foto do Google Maps/Street View é copiada —
   o card mostra espaço elegante + botão "Ver no Google Maps" (rota e
   fotos lá), até o dono enviar/autorizar foto própria com crédito.
   horarios: [dia da semana 0=domingo..6=sábado, abre, fecha] em minutos;
   fecha > 1440 = madrugada do dia seguinte; fecha null = só abertura
   conhecida na fonte (não inventamos o fechamento). */
const FONTE_TURISMO = "Turismo de Uruguaiana (Prefeitura)";
const CONFERIDO_EM = "01/01/2027";
/* Aberto agora pela hora de Uruguaiana, usando só horário conferido.
   Sem fechamento na fonte, diz "abriu às Xh" sem inventar o resto. */
function estadoAberto(e) {
  if (!Array.isArray(e.horarios) || !e.horarios.length) return "";
  const agora = new Date(new Date().toLocaleString("en-US", { timeZone: "America/Sao_Paulo" }));
  const dia = agora.getDay();
  const minutos = agora.getHours() * 60 + agora.getMinutes();
  for (const [d, abre, fecha] of e.horarios) {
    if (d === dia && minutos >= abre && (fecha === null || minutos < Math.min(fecha, 1440)))
      return fecha === null ? "Aberto agora (fechamento a confirmar)" : "Aberto agora";
    if (d === (dia + 6) % 7 && fecha !== null && fecha > 1440 && minutos < fecha - 1440)
      return "Aberto agora";
  }
  return "Fechado agora";
}
function linkMaps(nome, endereco) {
  return "https://www.google.com/maps/search/?api=1&query=" +
    encodeURIComponent(nome + ", " + endereco + ", Uruguaiana, RS");
}
function iniciais(nome) {
  return nome.replace(/[^A-Za-zÀ-ÿ ]/g, "").split(/\s+/).filter(Boolean)
    .slice(0, 2).map(p => p[0].toUpperCase()).join("") || "U";
}

/* Pontos turísticos reais da cidade (sem foto até confirmar uma foto do
   lugar exato com uso liberado). Contagens de exemplo. */
const TURISMO = [
  { id: "praca", nome: "Praça Barão do Rio Branco", idade: 0, detalhe: "O coração do Centro, ponto de encontro da cidade.", vao: 54, interesse: 80 },
  { id: "parcao", nome: "Parcão", idade: 0, detalhe: "Parque para caminhada, esporte e mate com a galera.", vao: 38, interesse: 52 },
  { id: "ponte", nome: "Ponte Internacional", idade: 0, detalhe: "A ponte sobre o Rio Uruguai, ligando Uruguaiana a Paso de los Libres.", vao: 61, interesse: 90 },
  { id: "orla", nome: "Orla do Rio Uruguai", idade: 0, detalhe: "Pôr do sol na beira do rio.", vao: 47, interesse: 73 },
  { id: "teatro-rosalina", nome: "Teatro Municipal Rosalina Pandolfo Lisboa", idade: 0, detalhe: "Palco de peças, palestras e formaturas da cidade.", vao: 22, interesse: 34 },
  { id: "catedral", nome: "Catedral Sant'Ana", idade: 0, detalhe: "Marco histórico e religioso no Centro.", vao: 15, interesse: 21 }
];
const ARREDORES = [
  { id: "sossego", nome: "Bodega Sossego", idade: 18, detalhe: "Vinícola nos arredores de Uruguaiana; degustação de vinho só para maiores de 18 anos, com agendamento.", vao: 13, interesse: 29 },
  { id: "libres", nome: "Paso de los Libres", idade: 0, detalhe: "A cidade argentina do outro lado da ponte.", vao: 44, interesse: 66 },
  { id: "sanchuri", nome: "Barragem Sanchuri", idade: 0, detalhe: "Passeio de natureza nos arredores da cidade.", vao: 10, interesse: 18 },
  { id: "formosa", nome: "Praia da Formosa", idade: 0, detalhe: "Banho de rio nos dias de calor.", vao: 19, interesse: 31 }
];

/* Coordenadas conferidas (SQL 21) para a lista local/offline. */
const COORDENADAS_LOCAIS = {
  "Praça Barão do Rio Branco": [-29.756248, -57.087259],
  "Ponte Internacional": [-29.74305, -57.09318],
  "Orla do Rio Uruguai": [-29.74981, -57.09056],
  "Teatro Municipal Rosalina Pandolfo Lisboa": [-29.75596, -57.08814],
  "Catedral Sant'Ana": [-29.75707, -57.08426],
  "Paso de los Libres": [-29.71558, -57.09518],
  "Barragem Sanchuri": [-29.53931, -56.80727]
};
function coordLocal(nome) {
  const c = COORDENADAS_LOCAIS[nome];
  return c ? { lat: c[0], lng: c[1] } : null;
}
const CHAVE_ESTADO = "bora-uruguaiana-v1";
const MAX_ANUNCIOS_LOCAIS = 20;

/* Tudo que volta do armazenamento do aparelho é tratado como não confiável:
   só entra no estado o que passar nestas conferências (tipo, tamanho e
   valores permitidos). Isso impede que um dado adulterado no aparelho vire
   HTML/script na tela ou quebre o aplicativo. */
function textoLimpo(valor, maximo) {
  return typeof valor === "string" ? valor.replace(/\s+/g, " ").trim().slice(0, maximo) : "";
}
function idSeguro(valor) {
  return typeof valor === "string" && /^[a-z0-9-]{1,60}$/.test(valor) ? valor : null;
}
function contagemSegura(valor) {
  const n = Number(valor);
  return Number.isFinite(n) ? Math.min(100000, Math.max(0, Math.floor(n))) : 0;
}
function anuncioSeguro(bruto) {
  if (!bruto || typeof bruto !== "object") return null;
  const id = idSeguro(bruto.id);
  const titulo = textoLimpo(bruto.titulo, 80);
  const local = textoLimpo(bruto.local, 110);
  const horario = textoLimpo(bruto.horario, 30);
  if (!id || titulo.length < 3 || local.length < 3 || horario.length < 3) return null;
  if (!Object.prototype.hasOwnProperty.call(TIPOS, bruto.tipo)) return null;
  if (!Object.prototype.hasOwnProperty.call(PERIODOS, bruto.periodo)) return null;
  return { id, titulo, local, horario, tipo: bruto.tipo, periodo: bruto.periodo,
           idade: idadeSegura(bruto.idade),
           vao: contagemSegura(bruto.vao), interesse: contagemSegura(bruto.interesse) };
}
function estadoSeguro(bruto) {
  const limpo = { marcas: {}, anuncios: [], conta: null, faixa: null, responsavel: false, idadeConfirmadaEm: null, favoritos: [], lembretes: false, lembretesAvisados: {}, notificacoesEscolha: null };
  if (!bruto || typeof bruto !== "object") return limpo;
  if (bruto.marcas && typeof bruto.marcas === "object") {
    for (const [id, marca] of Object.entries(bruto.marcas)) {
      if (idSeguro(id) && (marca === "vou" || marca === "interesse")) limpo.marcas[id] = marca;
    }
  }
  if (Array.isArray(bruto.anuncios)) {
    const vistos = new Set();
    for (const item of bruto.anuncios) {
      const anuncio = anuncioSeguro(item);
      if (anuncio && !vistos.has(anuncio.id)) { vistos.add(anuncio.id); limpo.anuncios.push(anuncio); }
      if (limpo.anuncios.length >= MAX_ANUNCIOS_LOCAIS) break;
    }
  }
  if (Array.isArray(bruto.favoritos)) {
    const vistosFav = new Set();
    for (const f of bruto.favoritos) {
      if (!f || typeof f !== "object") continue;
      const tipo = ["event","business","place"].includes(f.tipo) ? f.tipo : null;
      const id = idRealSeguro(String(f.id || ""));
      const nome = textoLimpo(String(f.nome || ""), 80);
      const secao = ["roles","estabelecimentos","turismo","arredores"].includes(f.secao) ? f.secao : "sobre";
      if (!tipo || !id || nome.length < 2 || vistosFav.has(tipo+":"+id)) continue;
      vistosFav.add(tipo+":"+id);
      limpo.favoritos.push({ tipo, id, nome, secao, idade: idadeSegura(f.idade) });
      if (limpo.favoritos.length >= 200) break;
    }
  }
  limpo.lembretes = bruto.lembretes === true;
  if (bruto.notificacoesEscolha === "sim" || bruto.notificacoesEscolha === "nao")
    limpo.notificacoesEscolha = bruto.notificacoesEscolha;
  if (bruto.lembretesAvisados && typeof bruto.lembretesAvisados === "object") {
    for (const [id, dia] of Object.entries(bruto.lembretesAvisados)) {
      if (idRealSeguro(id) && typeof dia === "string" && /^\d{4}-\d{2}-\d{2}$/.test(dia))
        limpo.lembretesAvisados[id] = dia;
    }
  }
  if (bruto.faixa === "14-17" || bruto.faixa === "18+") limpo.faixa = bruto.faixa;
  limpo.responsavel = bruto.responsavel === true;
  /* Registro mínimo da confirmação de maioridade: só a data, sem documento. */
  if (limpo.faixa === "18+" && typeof bruto.idadeConfirmadaEm === "string" &&
      /^\d{4}-\d{2}-\d{2}$/.test(bruto.idadeConfirmadaEm))
    limpo.idadeConfirmadaEm = bruto.idadeConfirmadaEm;
  if (bruto.conta && typeof bruto.conta === "object") {
    const tipo = bruto.conta.tipo === "empresa" ? "empresa" : "pf";
    const nome = textoLimpo(bruto.conta.nome, 60);
    /* O e-mail não é guardado nesta etapa (minimização de dados). */
    if (nome.length >= 2) {
      limpo.conta = { tipo, nome, faixa: limpo.faixa,
        estabelecimento: textoLimpo(bruto.conta.estabelecimento, 80),
        horarios: textoLimpo(bruto.conta.horarios, 120) };
    }
  }
  return limpo;
}
function lerEstado() {
  try { return estadoSeguro(JSON.parse(localStorage.getItem(CHAVE_ESTADO))); }
  catch (e) { return estadoSeguro(null); }
}
function salvarEstado(estado) {
  try { localStorage.setItem(CHAVE_ESTADO, JSON.stringify(estadoSeguro(estado))); }
  catch (e) { /* sem armazenamento */ }
}
let estado = lerEstado();
/* Quem declarou 18+ vê tudo; 14-17 e quem não declarou só veem Livre/14+.
   Como a faixa não distingue 14 de 17, 16+ também fica oculto por proteção. */
function maioridadeConfirmada() {
  return estado.faixa === "18+" && !!estado.idadeConfirmadaEm;
}
function podeVerIdade(idade) {
  return maioridadeConfirmada() || idadeSegura(idade) <= 14;
}

/* Filtro de palavrões e abuso básico desta etapa (a moderação de verdade,
   no servidor, entra com o backend). Compara sem acento e desfaz truques
   comuns de escrita, como trocar letra por número. */
const PALAVROES = ["merda", "porra", "caralho", "puta", "puto", "viado", "buceta",
  "cuzao", "fodase", "foda", "cacete", "desgraca", "arrombado", "corno",
  "babaca", "idiota", "otario", "lixo humano"];
function normalizar(texto) {
  return String(texto).toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    .replace(/0/g, "o").replace(/1/g, "i").replace(/3/g, "e").replace(/4/g, "a")
    .replace(/5/g, "s").replace(/7/g, "t").replace(/@/g, "a").replace(/\$/g, "s")
    .replace(/[^a-z ]/g, " ").replace(/\s+/g, " ").trim();
}
function temPalavrao(texto) {
  const t = " " + normalizar(texto) + " ";
  const colado = t.replace(/ /g, "");
  return PALAVROES.some(p => t.includes(" " + p + " ") || colado.includes(p.replace(/ /g, "")));
}
/* Anúncio público não é lugar de dado pessoal nem de link: barra endereço de
   site, e-mail, telefone e número de documento digitados nos campos. */
function temDadoPessoalOuLink(texto) {
  const t = String(texto);
  if (/(https?:\/\/|www\.|\.com\b|\.br\b|@)/i.test(t)) return true;
  const digitos = t.replace(/\D/g, "");
  return digitos.length >= 8;
}
function escapar(texto) {
  return String(texto).replace(/[&<>"']/g, c => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
  }[c]));
}
/* Só link HTTPS válido vindo do servidor; bloqueia javascript:, data: etc. */
function urlSegura(valor) {
  try {
    const u = new URL(String(valor || ""));
    return u.protocol === "https:" && !u.username && !u.password ? u.href : "";
  } catch (e) { return ""; }
}

/* Dados reais do servidor (null = ainda não carregou ou não há dado real;
   nesse caso a tela usa os exemplos rotulados). */
let dadosReais = { roles: null, estabelecimentos: null, turismo: null, arredores: null, avaliacoes: {}, minhasAvaliacoes: {}, fotos: {} };
let marcasReais = {}; /* "evento:<id>"/"lugar:<id>" -> "vou"|"interesse" (logado) */
function idRealSeguro(valor) {
  return typeof valor === "string" && /^[A-Za-z0-9_-]{1,80}$/.test(valor) ? valor : null;
}
function botoes(id, vao, interesse, real, alvo, nome = "") {
  const chave = real ? alvo + ":" + id : id;
  const marca = real ? marcasReais[chave] : estado.marcas[id];
  /* Contagem real já inclui a marca de quem está logado (vem do servidor);
     a de exemplo soma a marca local só para mostrar como funciona. */
  const totalVao = real ? vao : vao + (marca === "vou" ? 1 : 0);
  const totalInteresse = real ? interesse : interesse + (marca === "interesse" ? 1 : 0);
  const attrs = real ? ` data-real="1" data-alvo="${escapar(alvo)}"` : "";
  return `<div class="acoes">
      <button type="button" data-marcar="vou" data-id="${escapar(id)}"${attrs} aria-pressed="${marca === "vou"}" aria-label="Vou ir${nome ? " — " + escapar(nome) : ""}" class="${marca === "vou" ? "marcado-vou" : ""}">Vou ir</button>
      <button type="button" data-marcar="interesse" data-id="${escapar(id)}"${attrs} aria-pressed="${marca === "interesse"}" aria-label="Tenho interesse${nome ? " — " + escapar(nome) : ""}" class="${marca === "interesse" ? "marcado-interesse" : ""}">Tenho interesse</button>
    </div>
    <p class="contagem">${totalVao} pessoas irão · ${totalInteresse} têm interesse <span>(${real ? "contagem real" : "exemplo"})</span></p>`;
}
/* Denúncia pelo usuário: só em conteúdo real (encontro publicado, lugar real
   ou estabelecimento real) — exemplo rotulado não se denuncia. O envio
   exige login e vai para a função submit_report do servidor (SQL 08);
   denúncia envolvendo menor é prioridade máxima na moderação. */
const MOTIVOS_DENUNCIA = {
  golpe: "Golpe ou cobrança falsa",
  falso: "Encontro, lugar ou informação falsa",
  abuso_menor: "Risco ou abuso envolvendo menor de 18 anos",
  dado_pessoal: "Dado pessoal de alguém exposto",
  horario_errado: "Horário, endereço ou telefone errado",
  outro: "Outro problema"
};
function slugDenuncia(nome) {
  return String(nome).toLowerCase().normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "").slice(0, 60) || "local";
}
function botaoDenuncia(tipo, id, nome) {
  if (!idRealSeguro(String(id || ""))) return "";
  return `<div class="acoes"><button type="button" class="botao-denuncia" data-denunciar="${escapar(tipo)}" data-denuncia-id="${escapar(id)}" data-denuncia-nome="${escapar(nome)}" aria-label="Denunciar ${escapar(nome)}">Denunciar</button></div>`;
}
/* Favoritos: guardados neste aparelho e, com login, sincronizados na
   tabela favorites do servidor (só os da própria conta). */
function ehFavorito(tipo, id) {
  return estado.favoritos.some(f => f.tipo === tipo && f.id === String(id));
}
function botaoFavorito(tipo, id, nome, secao, idade) {
  if (!idRealSeguro(String(id || ""))) return "";
  const fav = ehFavorito(tipo, id);
  return `<div class="acoes"><button type="button" class="botao-favorito${fav ? " favorito-ativo" : ""}" data-favoritar="${escapar(tipo)}" data-favorito-id="${escapar(id)}" data-favorito-nome="${escapar(nome)}" data-favorito-secao="${escapar(secao)}" data-favorito-idade="${idadeSegura(idade)}" aria-pressed="${fav}" aria-label="${fav ? "Remover dos favoritos" : "Favoritar"} ${escapar(nome)}">${fav ? "★ Favoritado" : "☆ Favoritar"}</button></div>`;
}
/* Avaliações moderadas (SQL 22): média só de aprovadas; autor público
   sem nome nem contato. Empresa oculta e exemplo não têm avaliação. */
function blocoAvaliacao(tipo, id, nome) {
  if (!idRealSeguro(String(id || ""))) return "";
  const resumo = dadosReais.avaliacoes[tipo + ":" + id];
  const minha = dadosReais.minhasAvaliacoes[tipo + ":" + id];
  const media = resumo && resumo.quantidade
    ? "★ " + Number(resumo.media).toFixed(1).replace(".", ",") + " · " +
      resumo.quantidade + (resumo.quantidade === 1 ? " avaliação" : " avaliações")
    : "Sem avaliações ainda";
  const estadoMinha = minha
    ? " · Sua avaliação: " + ({ pending: "aguardando aprovação", approved: "aprovada", rejected: "não aprovada" }[minha.status] || minha.status)
    : "";
  return `<p class="meta avaliacao-media">${escapar(media + estadoMinha)}</p>
    <div class="acoes"><button type="button" class="botao-avaliar" data-avaliar="${escapar(tipo)}" data-avaliacao-id="${escapar(id)}" data-avaliacao-nome="${escapar(nome)}" aria-label="Avaliar ${escapar(nome)}">${minha ? "Editar avaliação" : "☆ Avaliar"}</button></div>`;
}
function desenharFavoritos() {
  const lista = document.getElementById("lista-favoritos");
  if (!lista) return;
  const visiveis = estado.favoritos.filter(f => podeVerIdade(f.idade) &&
    (f.tipo !== "business" || souAdmin ||
      (Array.isArray(dadosReais.estabelecimentos) &&
        dadosReais.estabelecimentos.some(e => e.visivel && e.id === f.id))));
  lista.innerHTML = visiveis.map(f => `
    <article class="cartao">
      <h3>${escapar(f.nome)} ${seloIdade(f.idade)}</h3>
      <div class="acoes">
        <a class="botao-link" href="#${escapar(f.secao)}">Ver na lista</a>
        <button type="button" class="botao-favorito favorito-ativo" data-favoritar="${escapar(f.tipo)}" data-favorito-id="${escapar(f.id)}" data-favorito-nome="${escapar(f.nome)}" data-favorito-secao="${escapar(f.secao)}" data-favorito-idade="${idadeSegura(f.idade)}" aria-pressed="true" aria-label="Remover dos favoritos ${escapar(f.nome)}">★ Remover</button>
      </div>
    </article>`).join("");
  const vazio = document.getElementById("favoritos-vazio");
  if (vazio) vazio.hidden = visiveis.length > 0;
}
/* Minha conta organizada: resumo privado, só números e atalhos.
   E-mail mascarado por padrão, sem foto de perfil pública e sem
   contato privado — menor continua protegido. */
let minhasFotosResumo = { total: 0, pendentes: 0, aprovadas: 0 };
function emailMascarado(email) {
  const texto = String(email || "");
  const arroba = texto.indexOf("@");
  if (arroba < 1) return texto ? "E-mail oculto" : "";
  const antes = texto.slice(0, arroba);
  return antes.slice(0, 1) + "•••" + texto.slice(arroba);
}
function cartaoConta(titulo, numero, detalhe, acao) {
  return `<article class="cartao"><h3>${escapar(titulo)}</h3>` +
    (numero !== null && numero !== undefined
      ? `<p class="conta-numero">${escapar(String(numero))}</p>` : "") +
    `<p class="meta">${escapar(detalhe)}</p>` +
    (acao ? `<div class="acoes">${acao}</div>` : "") + `</article>`;
}
function desenharMinhaConta() {
  const painel = document.getElementById("painel-minha-conta");
  if (!painel) return;
  const logado = !!(typeof sessaoAtual !== "undefined" && sessaoAtual);
  const nome = logado
    ? textoLimpo(String(sessaoAtual.user.nome || "").split(/\s+/)[0], 24)
    : "";
  const tipo = typeof perfilAtual !== "undefined" && perfilAtual
    ? (perfilAtual.account_type === "empresa" ? "Conta de empresa" : "Conta de pessoa física")
    : (logado ? "Conta Google conectada" : "Sem login neste aparelho");
  const faixa = estado.faixa === "18+" ? "18 anos ou mais"
    : estado.faixa === "14-17" ? "14 a 17 anos, com ciência do responsável"
    : estado.faixa === "menor14" ? "Menos de 14 anos: conta não permitida"
    : "Faixa etária ainda não declarada";
  const favoritosVisiveis = estado.favoritos.filter(f => podeVerIdade(f.idade)).length;
  const marcados = encontrosMarcados();
  const interesses = Object.values(typeof marcasReais !== "undefined" ? marcasReais : {})
    .filter(m => m === "interesse").length;
  const avaliacoes = Object.values(dadosReais.minhasAvaliacoes || {});
  const avaliacoesPendentes = avaliacoes.filter(a => a.status === "pending").length;
  const notificacoes = estado.lembretes
    ? ("Notification" in window && Notification.permission === "granted"
      ? "Ligadas neste aparelho" : "Ligadas ao abrir o aplicativo")
    : "Desligadas";
  const idioma = window.idiomaAtualApp && window.idiomaAtualApp() === "es"
    ? "Español" : "Português";
  const tema = document.documentElement.getAttribute("data-tema") === "escuro"
    ? "Escuro" : "Claro";
  painel.innerHTML =
    cartaoConta("Dados básicos", null,
      (nome ? nome + " · " : "") + tipo + ". Faixa etária: " + faixa + "." +
      (logado ? " E-mail oculto por padrão." : " Entre com Google para sincronizar."),
      logado ? "" : `<a class="botao-link" href="#conta">Entrar com Google</a>`) +
    cartaoConta("Meus favoritos", favoritosVisiveis,
      favoritosVisiveis ? "Guardados neste aparelho" + (logado ? " e na sua conta." : ".")
        : "Toque em “Favoritar” em um card.",
      `<a class="botao-link" href="#favoritos">Ver favoritos</a>`) +
    cartaoConta("Encontros marcados", marcados.length,
      marcados.length
        ? "Próximo: " + marcados[0].titulo + " (" + textoQuandoLembrete(marcados[0]) + ")." +
          (interesses ? " " + interesses + " com interesse." : "")
        : (logado ? "Marque “Vou ir” em um encontro." : "Entre para marcar “Vou ir”."),
      `<a class="botao-link" href="#agenda">Ver agenda</a>`) +
    cartaoConta("Avaliações e fotos", avaliacoes.length + minhasFotosResumo.total,
      avaliacoes.length + " avaliação(ões)" +
        (avaliacoesPendentes ? ", " + avaliacoesPendentes + " aguardando aprovação" : "") +
        " · " + minhasFotosResumo.total + " foto(s) enviada(s)" +
        (minhasFotosResumo.pendentes ? ", " + minhasFotosResumo.pendentes + " aguardando aprovação" : "") +
        ". Autor sem nome público.",
      minhasFotosResumo.total
        ? `<a class="botao-link" href="#minhas-fotos">Ver minhas fotos</a>` : "") +
    cartaoConta("Notificações", null,
      notificacoes + ". Sem spam: no máximo um aviso por encontro por dia.",
      `<a class="botao-link" href="#lembretes">Ajustar lembretes</a>`) +
    cartaoConta("Idioma e tema", null,
      "Idioma: " + idioma + " · Tema: " + tema + ". Guardados só neste aparelho.",
      `<button type="button" class="botao-secundario" data-conta-acao="tema">Alternar tema</button>` +
      `<button type="button" class="botao-secundario" data-conta-acao="idioma">PT / ES</button>`) +
    cartaoConta("Privacidade", null,
      "Baixe uma cópia dos seus dados ou apague a conta. Senha e código nunca entram no arquivo.",
      `<a class="botao-link" href="#privacidade">Baixar ou apagar dados</a>`);
}
document.addEventListener("click", evento => {
  const botao = evento.target.closest("[data-conta-acao]");
  if (!botao) return;
  if (botao.dataset.contaAcao === "tema") {
    const topo = document.getElementById("botao-tema");
    if (topo) topo.click();
  } else if (botao.dataset.contaAcao === "idioma") {
    const atual = window.idiomaAtualApp ? window.idiomaAtualApp() : "pt";
    const alvo = document.querySelector(
      '[data-idioma="' + (atual === "es" ? "pt" : "es") + '"]');
    if (alvo) alvo.click();
  }
  setTimeout(desenharMinhaConta, 60);
});
async function sincronizarFavoritoServidor(fav, adicionar) {
  if (!sessaoAtual || !sessaoAtual.user.id) return;
  try {
    await renovarSessaoSePreciso();
    if (adicionar) {
      await chamarBackend("/rest/v1/favorites?on_conflict=user_id,target_kind,target_id", {
        metodo: "POST", autenticado: true,
        prefer: "resolution=merge-duplicates,return=minimal",
        corpo: { user_id: sessaoAtual.user.id, target_kind: fav.tipo,
          target_id: fav.id, target_name: fav.nome, age_rating: fav.idade,
          place_id: fav.tipo === "place" ? fav.id : null } });
    } else {
      await chamarBackend("/rest/v1/favorites?user_id=eq." +
        encodeURIComponent(sessaoAtual.user.id) + "&target_kind=eq." + fav.tipo +
        "&target_id=eq." + encodeURIComponent(fav.id),
        { metodo: "DELETE", autenticado: true });
    }
  } catch (e) { /* favorito local continua valendo sem conexão */ }
}
async function carregarFavoritosServidor() {
  if (!sessaoAtual || !sessaoAtual.user.id) return;
  try {
    const linhas = await lerTabelaReal([
      "/rest/v1/favorites?select=target_kind,target_id,target_name,age_rating&user_id=eq." +
        encodeURIComponent(sessaoAtual.user.id) + "&limit=200"]);
    for (const l of linhas) {
      const tipo = ["event","business","place"].includes(l.target_kind) ? l.target_kind : null;
      const id = idRealSeguro(String(l.target_id || ""));
      if (!tipo || !id || ehFavorito(tipo, id)) continue;
      estado.favoritos.push({ tipo, id,
        nome: textoLimpo(String(l.target_name || "Favorito"), 80) || "Favorito",
        secao: tipo === "event" ? "roles" : tipo === "business" ? "estabelecimentos" : "turismo",
        idade: idadeSegura(l.age_rating) });
    }
    estado.favoritos = estado.favoritos.slice(0, 200);
    salvarEstado(estado);
    /* Sobe os favoritos locais que ainda não estão no servidor. */
    for (const f of estado.favoritos) await sincronizarFavoritoServidor(f, true);
    desenharTudo();
  } catch (e) { /* sem sincronizar agora; local continua */ }
}
function avisoFonte(id, texto) {
  const el = document.getElementById(id);
  if (el) el.textContent = texto;
}

/* Busca na cidade inteira + compartilhar. A busca compara sem acento e
   exige todas as palavras digitadas; ela roda depois do filtro de idade,
   então nunca revela conteúdo 16+/18+ para quem não pode ver. Compartilhar
   usa a folha do aparelho quando existe; senão copia o link da seção. */
let termoBusca = "";
let soAbertosAgora = false;
let filtroBuscaCategoria = "todos";
let filtroBuscaBairro = "";
let ordenacaoBusca = "relevancia";
const GRUPOS_BUSCA = {
  encontros: "Encontros", empresas: "Empresas",
  turismo: "Turismo", arredores: "Arredores"
};
function normalizarBusca(texto) {
  return String(texto || "").toLowerCase().normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9 ]/g, " ")
    .replace(/\s+/g, " ").trim();
}
function combinaBusca(...campos) {
  if (!termoBusca) return true;
  const texto = normalizarBusca(campos.join(" "));
  return termoBusca.split(" ").every(palavra => texto.includes(palavra));
}
function nomeBusca(item) {
  return String((item && (item.titulo || item.nome)) || "");
}
function bairroBusca(item) {
  if (!item) return "";
  if (item.bairro) return textoLimpo(String(item.bairro), 60);
  const texto = normalizarBusca([item.local, item.endereco].join(" "));
  return texto.includes("centro") ? "Centro" : "";
}
function buscaAtiva() {
  return !!(termoBusca || filtroBuscaCategoria !== "todos" ||
    filtroBuscaBairro || soAbertosAgora || ordenacaoBusca !== "relevancia");
}
function combinaFiltrosBusca(grupo, item) {
  if (filtroBuscaCategoria !== "todos" && filtroBuscaCategoria !== grupo) return false;
  if (filtroBuscaBairro &&
      normalizarBusca(bairroBusca(item)) !== normalizarBusca(filtroBuscaBairro)) return false;
  if (soAbertosAgora &&
      (grupo !== "empresas" || !estadoAberto(item).startsWith("Aberto"))) return false;
  return true;
}
function avaliacaoBusca(grupo, item) {
  const tipo = grupo === "empresas" ? "business" :
    grupo === "turismo" || grupo === "arredores" ? "place" : "";
  const resumo = tipo && item && item.id
    ? dadosReais.avaliacoes[tipo + ":" + item.id] : null;
  return resumo && resumo.quantidade
    ? { media: Number(resumo.media) || 0, quantidade: resumo.quantidade }
    : { media: 0, quantidade: 0 };
}
function relevanciaBusca(item) {
  if (!termoBusca) return 0;
  const nome = normalizarBusca(nomeBusca(item));
  if (nome === termoBusca) return 0;
  if (nome.startsWith(termoBusca)) return 1;
  if (nome.includes(termoBusca)) return 2;
  if (termoBusca.split(" ").every(p => nome.includes(p))) return 3;
  return 4;
}
function ordenarBusca(lista, grupo) {
  return lista.map((item, indice) => ({ item, indice })).sort((a, b) => {
    const nomeA = nomeBusca(a.item), nomeB = nomeBusca(b.item);
    const porNome = nomeA.localeCompare(nomeB, "pt-BR", { sensitivity: "base" });
    if (ordenacaoBusca === "nome") return porNome || a.indice - b.indice;
    if (ordenacaoBusca === "distancia" ||
        (ordenacaoBusca === "relevancia" && minhaLocalizacao)) {
      const da = distanciaKm(a.item), db = distanciaKm(b.item);
      if (da === null && db !== null) return 1;
      if (da !== null && db === null) return -1;
      if (da !== null && db !== null && da !== db) return da - db;
      if (ordenacaoBusca === "distancia") return porNome || a.indice - b.indice;
    }
    if (ordenacaoBusca === "avaliacao") {
      const avA = avaliacaoBusca(grupo, a.item);
      const avB = avaliacaoBusca(grupo, b.item);
      if (!!avA.quantidade !== !!avB.quantidade) return avA.quantidade ? -1 : 1;
      if (avA.media !== avB.media) return avB.media - avA.media;
      if (avA.quantidade !== avB.quantidade) return avB.quantidade - avA.quantidade;
      return porNome || a.indice - b.indice;
    }
    const rel = relevanciaBusca(a.item) - relevanciaBusca(b.item);
    if (rel) return rel;
    if (grupo === "encontros") {
      const data = (a.item.inicio || Infinity) - (b.item.inicio || Infinity);
      if (data) return data;
    }
    return a.indice - b.indice;
  }).map(x => x.item);
}
function botaoCompartilhar(titulo, texto, secao, statTipo, statId) {
  const stat = statTipo && statId
    ? ` data-stat-tipo="${escapar(statTipo)}" data-stat-id="${escapar(statId)}" data-stat-acao="share"` : "";
  return `<div class="acoes"><button type="button" class="botao-compartilhar" data-compartilhar${stat} data-compartilhar-titulo="${escapar(titulo)}" data-compartilhar-texto="${escapar(texto)}" data-compartilhar-secao="${escapar(secao)}" aria-label="Compartilhar ${escapar(titulo)}">Compartilhar</button></div>`;
}
/* Estatísticas anônimas: só número agregado por dia no servidor.
   Sem usuário, sem localização, sem aparelho. Deduplica nesta sessão
   para redesenhar a tela não inflar a contagem. */
const statsSessao = new Set();
function registrarEstatistica(tipo, id, metrica) {
  if (!tipo || !id || !metrica) return;
  const chave = tipo + "|" + id + "|" + metrica;
  if (statsSessao.has(chave)) return;
  statsSessao.add(chave);
  try {
    chamarBackend("/rest/v1/rpc/record_card_stat", {
      metodo: "POST", autenticado: !!sessaoAtual,
      corpo: { p_target_kind: tipo, p_target_id: String(id), p_metric: metrica }
    }).catch(() => {});
  } catch (e) { /* estatística nunca quebra o uso */ }
}
let observadorCards = null;
function observarCardsEstatistica() {
  if (!("IntersectionObserver" in window)) return;
  if (!observadorCards) {
    observadorCards = new IntersectionObserver(entradas => {
      entradas.forEach(en => {
        if (!en.isIntersecting) return;
        registrarEstatistica(en.target.dataset.statTipo,
          en.target.dataset.statId, "view");
        observadorCards.unobserve(en.target);
      });
    }, { threshold: 0.4 });
  }
  document.querySelectorAll("[data-stat-card]").forEach(el =>
    observadorCards.observe(el));
}
/* "Perto de mim": localização só após toque, só na memória da página.
   Nunca é enviada nem guardada no servidor, não vira histórico e some
   ao desligar ou fechar. Distância só com coordenada confiável do lugar;
   sem coordenada, nenhuma distância é inventada. */
let minhaLocalizacao = null; /* { lat, lng } só nesta página aberta */
function coordenadaSegura(lat, lng) {
  const a = Number(lat), o = Number(lng);
  if (!Number.isFinite(a) || !Number.isFinite(o)) return null;
  if (a < -90 || a > 90 || o < -180 || o > 180 || (a === 0 && o === 0)) return null;
  return { lat: a, lng: o };
}
function distanciaKm(item) {
  if (!minhaLocalizacao || !item || !item.coord) return null;
  const rad = g => g * Math.PI / 180;
  const dLat = rad(item.coord.lat - minhaLocalizacao.lat);
  const dLng = rad(item.coord.lng - minhaLocalizacao.lng);
  const a = Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(minhaLocalizacao.lat)) * Math.cos(rad(item.coord.lat)) *
    Math.sin(dLng / 2) ** 2;
  return 6371 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}
function textoDistancia(item) {
  const d = distanciaKm(item);
  if (d === null) return "";
  const texto = d < 1
    ? "a cerca de " + Math.max(50, Math.round(d * 1000 / 50) * 50) + " m de você"
    : "a cerca de " + d.toLocaleString("pt-BR", { maximumFractionDigits: 1 }) + " km de você";
  return `<p class="meta distancia">📍 ${escapar(texto)}</p>`;
}
function ordenarPerto(lista) {
  if (!minhaLocalizacao) return lista;
  return lista.slice().sort((a, b) => {
    const da = distanciaKm(a), db = distanciaKm(b);
    if (da === null && db === null) return 0;
    if (da === null) return 1; /* sem coordenada vai para o fim */
    if (db === null) return -1;
    return da - db;
  });
}
const botaoPerto = document.getElementById("perto-de-mim");
function atualizarBotaoPerto(mensagem) {
  for (const botao of [botaoPerto, document.getElementById("mapa-perto")]) {
    if (!botao) continue;
    botao.classList.toggle("ativo", !!minhaLocalizacao);
    botao.setAttribute("aria-pressed", String(!!minhaLocalizacao));
    botao.textContent = minhaLocalizacao ? "📍 Perto de mim: ligado" : "📍 Perto de mim";
  }
  const msg = document.getElementById("perto-msg");
  if (msg && mensagem !== undefined) msg.textContent = mensagem;
  const msgMapa = document.getElementById("mapa-msg");
  if (msgMapa && mensagem !== undefined && mapaAberto) msgMapa.textContent = mensagem;
}
function alternarPertoDeMim(botao) {
  if (minhaLocalizacao) {
    minhaLocalizacao = null;
    atualizarBotaoPerto("Desligado. Sua localização foi apagada desta página.");
    desenharTudo();
    return;
  }
  if (!("geolocation" in navigator)) {
    atualizarBotaoPerto("Este aparelho não oferece localização ao aplicativo.");
    return;
  }
  if (botao) botao.disabled = true;
  atualizarBotaoPerto("Pedindo sua localização…");
  navigator.geolocation.getCurrentPosition(
    posicao => {
      if (botao) botao.disabled = false;
      minhaLocalizacao = coordenadaSegura(posicao.coords.latitude, posicao.coords.longitude);
      atualizarBotaoPerto(minhaLocalizacao
        ? "Ligado: lugares ordenados por distância aproximada. Nada foi guardado no servidor."
        : "Não consegui ler sua localização. Tente novamente.");
      desenharTudo();
      if (minhaLocalizacao) centrarMapaNaMinhaLocalizacao();
    },
    erro => {
      if (botao) botao.disabled = false;
      minhaLocalizacao = null;
      atualizarBotaoPerto(erro && erro.code === 1
        ? "Permissão negada. Sem problema: o aplicativo funciona sem localização."
        : "Não consegui obter sua localização agora. Tente novamente.");
      desenharTudo();
    },
    { enableHighAccuracy: false, timeout: 10000, maximumAge: 300000 });
}
if (botaoPerto) botaoPerto.addEventListener("click", () => alternarPertoDeMim(botaoPerto));

async function compartilhar(botao) {
  const titulo = botao.dataset.compartilharTitulo || "Conecta Uruguaiana";
  const texto = botao.dataset.compartilharTexto || titulo;
  const secao = /^[a-z-]{1,30}$/.test(botao.dataset.compartilharSecao || "")
    ? botao.dataset.compartilharSecao : "sobre";
  const url = window.location.origin + window.location.pathname + "#" + secao;
  const msg = document.getElementById("compartilhar-msg");
  try {
    if (navigator.share) {
      await navigator.share({ title: titulo + " — Conecta Uruguaiana", text: texto, url });
      return;
    }
    throw new Error("sem folha de compartilhamento");
  } catch (e) {
    if (e && e.name === "AbortError") return; /* pessoa cancelou */
    try {
      await navigator.clipboard.writeText(texto + " " + url);
      if (msg) msg.textContent = "Link copiado! Cola onde quiser compartilhar.";
    } catch (e2) {
      if (msg) msg.textContent = "Não consegui copiar automaticamente. Copia este link: " + url;
    }
  }
}

function sincronizarFiltros(seletor, ativo) {
  document.querySelectorAll(seletor).forEach(b => {
    const ligado = b === ativo;
    b.classList.toggle("ativo", ligado);
    b.setAttribute("aria-pressed", String(ligado));
  });
}
let filtroPeriodo = "todos";
let filtroTipo = "todos";

/* Encontro passado some da tela (lista e busca), sem apagar o registro no
   servidor: o histórico continua na página do administrador. Sem data de
   término, vale o fim do dia do início; encontro de vários dias fica até
   o último dia. Sem data conhecida, continua visível. */
function encontroAtual(r, agora) {
  return !r.fim || r.fim > (agora || Date.now());
}
function partesDataUruguaiana(instante) {
  const partes = new Intl.DateTimeFormat("pt-BR", { timeZone: "America/Sao_Paulo",
    day: "2-digit", month: "2-digit", year: "numeric" }).formatToParts(new Date(instante));
  const valor = tipo => Number(partes.find(p => p.type === tipo).value);
  return { dia: valor("day"), mes: valor("month"), ano: valor("year") };
}
function numeroDoDiaUruguaiana(instante) {
  const p = partesDataUruguaiana(instante);
  return Date.UTC(p.ano, p.mes - 1, p.dia) / 86400000;
}
function seloQuando(r, agora) {
  if (!r.inicio) return "";
  const diferenca = numeroDoDiaUruguaiana(r.inicio) -
    numeroDoDiaUruguaiana(agora || Date.now());
  if (diferenca <= 0) return "Hoje";
  if (diferenca === 1) return "Amanhã";
  const p = partesDataUruguaiana(r.inicio);
  return String(p.dia).padStart(2, "0") + "/" + String(p.mes).padStart(2, "0");
}

/* Lembrete de encontro marcado: gratuito e sem spam. A preferência fica
   neste aparelho; permissão de notificação só é pedida após toque da
   pessoa. Sem servidor de push: o aviso aparece ao abrir o aplicativo e,
   com permissão, como notificação local neste aparelho. Nada é enviado
   em nome de ninguém e encontro passado ou fora da faixa etária não entra. */
function encontrosMarcados() {
  const agora = Date.now();
  const reais = Array.isArray(dadosReais.roles) ? dadosReais.roles : [];
  return reais
    .filter(r => marcasReais["evento:" + r.id] === "vou" &&
      encontroAtual(r, agora) && podeVerIdade(r.idade) && r.inicio)
    .sort((a, b) => a.inicio - b.inicio);
}
function textoQuandoLembrete(r, agora) {
  const diferenca = numeroDoDiaUruguaiana(r.inicio) -
    numeroDoDiaUruguaiana(agora || Date.now());
  if (diferenca <= 0) return "hoje";
  if (diferenca === 1) return "amanhã";
  return "em " + seloQuando(r, agora);
}
function desenharLembretes() {
  const secao = document.getElementById("lembretes");
  if (!secao) return;
  const caixa = document.getElementById("lembretes-ativar");
  const lista = document.getElementById("lista-lembretes");
  const msg = document.getElementById("lembretes-msg");
  if (caixa) caixa.checked = estado.lembretes === true;
  const marcados = estado.lembretes ? encontrosMarcados() : [];
  const proximos = marcados.filter(r =>
    numeroDoDiaUruguaiana(r.inicio) - numeroDoDiaUruguaiana(Date.now()) <= 7);
  if (lista) lista.innerHTML = proximos.map(r => `
    <article class="cartao">
      <span class="etiqueta quando">${escapar(seloQuando(r))}</span>
      <h3>Você marcou: ${escapar(r.titulo)}</h3>
      <p class="meta">${escapar(textoQuandoLembrete(r))} · ${escapar(r.local)} · ${escapar(r.horario)}</p>
      <div class="acoes"><a class="botao-link" href="#roles">Ver encontro</a></div>
    </article>`).join("");
  if (msg) {
    if (!estado.lembretes) msg.textContent =
      "Desligado. Ao ligar, o lembrete aparece aqui ao abrir o aplicativo.";
    else if (!proximos.length) msg.textContent =
      "Ligado. Nenhum encontro marcado nos próximos 7 dias.";
    else msg.textContent = "Ligado. Lembrete ao abrir o aplicativo" +
      ("Notification" in window && Notification.permission === "granted"
        ? " e notificação neste aparelho." : ".");
  }
  avisarLembreteLocal(proximos);
  desenharBoasVindasNotificacoes();
}
async function avisarLembreteLocal(proximos) {
  if (!estado.lembretes || !proximos.length) return;
  if (!("Notification" in window) || Notification.permission !== "granted") return;
  const hoje = new Date().toISOString().slice(0, 10);
  for (const r of proximos) {
    const diferenca = numeroDoDiaUruguaiana(r.inicio) - numeroDoDiaUruguaiana(Date.now());
    if (diferenca > 1 || estado.lembretesAvisados[r.id] === hoje) continue;
    estado.lembretesAvisados[r.id] = hoje;
    salvarEstado(estado);
    const titulo = "Conecta Uruguaiana";
    const corpo = "Você marcou: " + r.titulo + " — " + textoQuandoLembrete(r) + ".";
    try {
      const registro = "serviceWorker" in navigator
        ? await navigator.serviceWorker.getRegistration() : null;
      if (registro) await registro.showNotification(titulo,
        { body: corpo, icon: "icon-192.png", tag: "lembrete-" + r.id });
      else new Notification(titulo, { body: corpo, icon: "icon-192.png" });
    } catch (e) { /* sem notificação: o aviso na tela continua */ }
  }
}

/* Web Push gratuito (VAPID): assinatura só após toque e permissão,
   guardada na conta da pessoa. Desligar remove a assinatura. */
function chaveVapidBytes(base64url) {
  const resto = "=".repeat((4 - base64url.length % 4) % 4);
  const bruto = atob((base64url + resto).replace(/-/g, "+").replace(/_/g, "/"));
  return Uint8Array.from(bruto, c => c.charCodeAt(0));
}
function pushSuportado() {
  return "serviceWorker" in navigator && "PushManager" in window && "Notification" in window;
}
async function assinarPush() {
  if (!pushSuportado() || Notification.permission !== "granted") return false;
  if (!sessaoAtual || !sessaoAtual.user.id) return false;
  const cfg = window.BORA_BACKEND || {};
  if (!cfg.vapidPublicKey) return false;
  try {
    const registro = await navigator.serviceWorker.ready;
    let assinatura = await registro.pushManager.getSubscription();
    if (!assinatura) assinatura = await registro.pushManager.subscribe({
      userVisibleOnly: true,
      applicationServerKey: chaveVapidBytes(cfg.vapidPublicKey)
    });
    const dados = assinatura.toJSON();
    await renovarSessaoSePreciso();
    await chamarBackend("/rest/v1/push_subscriptions?on_conflict=endpoint", {
      metodo: "POST", autenticado: true,
      prefer: "resolution=merge-duplicates,return=minimal",
      corpo: { user_id: sessaoAtual.user.id, endpoint: dados.endpoint,
        p256dh: dados.keys.p256dh, auth: dados.keys.auth,
        updated_at: new Date().toISOString() } });
    return true;
  } catch (e) { return false; }
}
async function cancelarPush() {
  try {
    if (!("serviceWorker" in navigator)) return;
    const registro = await navigator.serviceWorker.getRegistration();
    const assinatura = registro && await registro.pushManager.getSubscription();
    if (assinatura) {
      if (sessaoAtual && sessaoAtual.user.id) {
        await chamarBackend("/rest/v1/push_subscriptions?endpoint=eq." +
          encodeURIComponent(assinatura.endpoint),
          { metodo: "DELETE", autenticado: true }).catch(() => {});
      }
      await assinatura.unsubscribe().catch(() => {});
    }
  } catch (e) { /* desligado neste aparelho de qualquer forma */ }
}
/* Cartão de boas-vindas: pede permissão logo no início, como outros
   aplicativos, mas só após toque. Quem recusar não é incomodado de novo;
   pode ligar depois em Lembretes. */
function desenharBoasVindasNotificacoes() {
  const secao = document.getElementById("boas-vindas-notificacoes");
  if (!secao) return;
  const mostrar = pushSuportado() && !estado.notificacoesEscolha &&
    Notification.permission === "default";
  secao.hidden = !mostrar;
}
const botaoAtivarNotificacoes = document.getElementById("notificacoes-ativar");
if (botaoAtivarNotificacoes) botaoAtivarNotificacoes.addEventListener("click", async () => {
  let permissao = "denied";
  try { permissao = await Notification.requestPermission(); } catch (e) { /* segue */ }
  estado.notificacoesEscolha = permissao === "granted" ? "sim" : "nao";
  if (permissao === "granted") {
    estado.lembretes = true;
    await assinarPush();
  }
  salvarEstado(estado);
  desenharBoasVindasNotificacoes();
  desenharLembretes();
});
const botaoAgoraNao = document.getElementById("notificacoes-agora-nao");
if (botaoAgoraNao) botaoAgoraNao.addEventListener("click", () => {
  estado.notificacoesEscolha = "nao";
  salvarEstado(estado);
  desenharBoasVindasNotificacoes();
});

const caixaLembretes = document.getElementById("lembretes-ativar");
if (caixaLembretes) caixaLembretes.addEventListener("change", async () => {
  estado.lembretes = caixaLembretes.checked === true;
  salvarEstado(estado);
  /* Permissão só após este toque, nunca automática. */
  if (estado.lembretes && "Notification" in window &&
      Notification.permission === "default") {
    try { await Notification.requestPermission(); } catch (e) { /* segue sem */ }
  }
  if (estado.lembretes) {
    estado.notificacoesEscolha = "sim";
    await assinarPush();
  } else {
    await cancelarPush();
  }
  salvarEstado(estado);
  desenharBoasVindasNotificacoes();
  desenharLembretes();
});



/* Destaques de hoje: resumo curto logo após o topo. Só conteúdo real:
   próximo encontro publicado, clima resumido, empresa ativada após
   contrato (oculta e exemplo nunca entram como reais), ponto turístico
   do dia em rotação diária e atalho da fronteira. Idade respeitada. */
function desenharDestaques() {
  const lista = document.getElementById("lista-destaques");
  if (!lista) return;
  const agora = Date.now();
  const dia = numeroDoDiaUruguaiana(agora);
  const cartoes = [];

  const proximo = (Array.isArray(dadosReais.roles) ? dadosReais.roles : [])
    .filter(r => r.inicio && encontroAtual(r, agora) && podeVerIdade(r.idade))
    .sort((a, b) => a.inicio - b.inicio)[0];
  cartoes.push(proximo ? `
    <article class="cartao destaque destaque-encontro">
      <span class="etiqueta quando">${escapar(seloQuando(proximo, agora))}</span>
      <span class="etiqueta cat-${escapar(proximo.tipo)}">${escapar(TIPOS[proximo.tipo] || "Encontro")}</span>
      ${seloIdade(proximo.idade)}
      <h3>${escapar(proximo.titulo)}</h3>
      <p class="meta">📍 ${escapar(proximo.local)}</p>
      <p class="meta">🕐 ${escapar(proximo.horario)} · ${(proximo.vao || 0)} ${proximo.vao === 1 ? "pessoa vai" : "pessoas vão"}</p>
      <div class="acoes"><a class="botao-link" href="#roles">Ver e marcar presença</a></div>
    </article>` : `
    <article class="cartao destaque destaque-encontro">
      <span class="etiqueta">Encontros</span>
      <h3>Sem encontro confirmado</h3>
      <p class="meta">Novos encontros reais aparecem aqui e na agenda da semana.</p>
      <div class="acoes"><a class="botao-link" href="#agenda">Ver agenda</a></div>
    </article>`);

  cartoes.push(`
    <article class="cartao destaque destaque-clima">
      <span class="etiqueta cat-natureza">Clima</span>
      <h3 id="destaque-clima-titulo">Clima em Uruguaiana</h3>
      <p class="meta" id="destaque-clima-texto">Carregando o clima…</p>
      <div class="acoes"><a class="botao-link" href="#clima">Ver próximos dias</a></div>
    </article>`);

  const empresas = (Array.isArray(dadosReais.estabelecimentos) ? dadosReais.estabelecimentos : [])
    .filter(e => e.visivel && podeVerIdade(e.idade));
  if (empresas.length) {
    const empresa = empresas[Math.abs(dia) % empresas.length];
    const aberto = estadoAberto(empresa);
    cartoes.push(`
    <article class="cartao destaque destaque-empresa">
      <span class="etiqueta cat-noite">Empresa parceira</span>
      ${seloIdade(empresa.idade)}
      <h3>${escapar(empresa.nome)}</h3>
      ${empresa.categoria ? `<p class="meta">${escapar(empresa.categoria)}</p>` : ""}
      <p class="meta">🕐 ${escapar(empresa.horario)}${aberto ? ` · <strong class="${aberto.startsWith("Aberto") ? "aberto" : "fechado"}">${escapar(aberto)}</strong>` : ""}</p>
      <div class="acoes"><a class="botao-link" href="#estabelecimentos">Ver estabelecimentos</a></div>
    </article>`);
  } else {
    cartoes.push(`
    <article class="cartao destaque destaque-empresa">
      <span class="etiqueta">Para empresas</span>
      <h3>Sua empresa em destaque</h3>
      <p class="meta">Espaço para empresas parceiras, após contrato e ativação.</p>
      <div class="acoes"><a class="botao-link" href="#contato">Falar com a administração</a></div>
    </article>`);
  }

  const pontos = (Array.isArray(dadosReais.turismo) && dadosReais.turismo.length
    ? dadosReais.turismo : TURISMO).filter(l => podeVerIdade(l.idade));
  if (pontos.length) {
    const ponto = pontos[Math.abs(dia) % pontos.length];
    cartoes.push(`
    <article class="cartao destaque destaque-turismo">
      <span class="etiqueta cat-cultura">Ponto do dia</span>
      ${seloIdade(ponto.idade)}
      <h3>${escapar(ponto.nome)}</h3>
      <p class="meta">${escapar(ponto.detalhe)}</p>
      ${ponto.local ? `<p class="meta">📍 ${escapar(ponto.local)}</p>` : ""}
      <div class="acoes"><a class="botao-link" href="#turismo">Ver pontos turísticos</a></div>
    </article>`);
  }

  cartoes.push(`
    <article class="cartao destaque destaque-fronteira">
      <span class="etiqueta cat-jovens">Fronteira</span>
      <h3>Paso de los Libres</h3>
      <p class="meta" id="destaque-fronteira-texto">Cotação do peso e documentos para atravessar.</p>
      <div class="acoes"><a class="botao-link" href="#fronteira">Ver fronteira</a></div>
    </article>`);

  /* Preserva clima/cotação já carregados ao redesenhar os destaques. */
  const climaAnterior = document.getElementById("destaque-clima-texto");
  const climaTituloAnterior = document.getElementById("destaque-clima-titulo");
  const fronteiraAnterior = document.getElementById("destaque-fronteira-texto");
  const climaTexto = climaAnterior && !climaAnterior.textContent.startsWith("Carregando")
    ? climaAnterior.textContent : "";
  const climaTitulo = climaTituloAnterior && climaTituloAnterior.textContent !== "Clima em Uruguaiana"
    ? climaTituloAnterior.textContent : "";
  const fronteiraTexto = fronteiraAnterior &&
    fronteiraAnterior.textContent !== "Cotação do peso e documentos para atravessar."
    ? fronteiraAnterior.textContent : "";
  lista.innerHTML = cartoes.join("");
  if (climaTexto) document.getElementById("destaque-clima-texto").textContent = climaTexto;
  if (climaTitulo) document.getElementById("destaque-clima-titulo").textContent = climaTitulo;
  if (fronteiraTexto) document.getElementById("destaque-fronteira-texto").textContent = fronteiraTexto;
}

/* Agenda da semana: encontros reais dos próximos 7 dias, agrupados por
   dia (Hoje, Amanhã, data). Só conteúdo real e dentro da faixa etária;
   encontro passado ou sem data não entra. Sem duplicar a lista completa:
   aqui é o resumo curto, com atalho para marcar presença abaixo. */
function desenharAgenda() {
  const lista = document.getElementById("lista-agenda");
  const vazia = document.getElementById("agenda-vazia");
  if (!lista) return;
  const agora = Date.now();
  const hoje = numeroDoDiaUruguaiana(agora);
  const daSemana = (Array.isArray(dadosReais.roles) ? dadosReais.roles : [])
    .filter(r => r.inicio && encontroAtual(r, agora) && podeVerIdade(r.idade) &&
      numeroDoDiaUruguaiana(r.inicio) - hoje <= 6)
    .sort((a, b) => a.inicio - b.inicio);
  const grupos = new Map();
  for (const r of daSemana) {
    const chave = seloQuando(r, agora);
    if (!grupos.has(chave)) grupos.set(chave, []);
    grupos.get(chave).push(r);
  }
  lista.innerHTML = [...grupos.entries()].map(([dia, itens]) => `
    <h3 class="periodo">${escapar(dia === "Hoje" || dia === "Amanhã" ? dia : "Dia " + dia)}</h3>
    <div class="grade">${itens.map(r => `
      <article class="cartao">
        <span class="etiqueta cat-${escapar(r.tipo)}">${escapar(TIPOS[r.tipo] || "")}</span>
        <span class="etiqueta periodo-${escapar(r.periodo)}">${escapar(PERIODOS[r.periodo] || "")}</span>
        ${seloIdade(r.idade)}
        <h4>${escapar(r.titulo)}</h4>
        <p class="meta">${escapar(r.local)}</p>
        <p class="meta">${escapar(r.horario)}</p>
        <p class="contagem">${(r.vao || 0)} ${r.vao === 1 ? "pessoa vai" : "pessoas vão"}</p>
        <div class="acoes"><a class="botao-link" href="#roles">Ver e marcar presença</a></div>
      </article>`).join("")}</div>`).join("");
  if (vazia) vazia.hidden = daSemana.length > 0;
}

function desenharRoles() {
  const agora = Date.now();
  const reaisAtuais = Array.isArray(dadosReais.roles)
    ? dadosReais.roles.filter(r => encontroAtual(r, agora))
        .sort((a, b) => (a.inicio || Infinity) - (b.inicio || Infinity))
    : [];
  const reais = reaisAtuais.length ? reaisAtuais : null;
  avisoFonte("roles-fonte", reais
    ? "Encontros reais, com contagem real."
    : "Sem encontro real no momento. Abaixo, exemplos rotulados.");
  const todos = (reais || ROLES_EXEMPLO)
    .concat(estado.anuncios.filter(r => encontroAtual(r, agora)));
  const visiveis = ordenarBusca(todos.filter(r => podeVerIdade(r.idade) &&
    combinaFiltrosBusca("encontros", r) &&
    (filtroPeriodo === "todos" || r.periodo === filtroPeriodo) &&
    (filtroTipo === "todos" || r.tipo === filtroTipo) &&
    combinaBusca(r.titulo, r.local, bairroBusca(r), r.horario, TIPOS[r.tipo],
      PERIODOS[r.periodo], seloQuando(r, agora))), "encontros");
  const conviteEvento = !reais && !buscaAtiva() ? `
    <article class="cartao">
      <span class="etiqueta">Exemplo</span>
      <h3>Anuncie aqui seu evento</h3>
      <p class="meta">Apareça para quem procura encontro em Uruguaiana, com data, local e contagem de quem irá. Anúncio: R$ 5 (demonstração, sem cobrança por enquanto).</p>
      <div class="acoes"><a class="botao-link" href="#anunciar">Anunciar encontro</a>
      <a class="botao-link" href="#contato">Falar com a administração</a></div>
    </article>` : "";
  document.getElementById("lista-roles").innerHTML = visiveis.map(r => `
    <article class="cartao">
      <span class="etiqueta cat-${escapar(r.tipo)}">${escapar(TIPOS[r.tipo] || "")}</span>
      <span class="etiqueta periodo-${escapar(r.periodo)}">${escapar(PERIODOS[r.periodo] || "")}</span>
      ${seloIdade(r.idade)}
      ${seloQuando(r, agora) ? `<span class="etiqueta quando">${escapar(seloQuando(r, agora))}</span>` : ""}
      ${r.real ? blocoFoto("event", r.id, r.titulo, "", "") : ""}
      <h3>${escapar(r.titulo)}</h3>
      <p class="meta">${escapar(r.local)}</p>
      <p class="meta">${escapar(r.horario)}</p>
      ${textoDistancia(r)}
      ${botoes(r.id, r.vao || 0, r.interesse || 0, !!r.real, "evento", r.titulo)}
      ${botaoCompartilhar(r.titulo, r.titulo + " — " + r.local + ", " + r.horario + (r.real ? "" : " (encontro de exemplo)") + " · Conecta Uruguaiana", "roles")}
      ${r.real ? botaoFavorito("event", r.id, r.titulo, "roles", r.idade) : ""}
      ${r.real ? botaoEnviarFoto("event", r.id, r.titulo) : ""}
      ${r.real ? botaoDenuncia("event", r.id, r.titulo) : ""}
    </article>`).join("") + conviteEvento;
  document.getElementById("roles-vazio").hidden = visiveis.length > 0 || !!conviteEvento;
  return visiveis.length;
}

function desenharEstabelecimentos() {
  const doServidor = Array.isArray(dadosReais.estabelecimentos) && dadosReais.estabelecimentos.length
    ? dadosReais.estabelecimentos : null;
  /* Contrato primeiro (decisão do Vinicius): estabelecimento só aparece
     ao público depois de ativado pelo administrador. O servidor só entrega
     ocultos ao administrador; público e conta comum veem só os ativados.
     Nenhuma empresa real fica gravada no código público. */
  const lista = souAdmin ? (doServidor || []) : (doServidor || []).filter(e => e.visivel);
  avisoFonte("estab-fonte", souAdmin
    ? "Visão do administrador: empresa oculta aparece só para você, até fechar contrato e ativar na página Administrador."
    : lista.length
      ? "Estabelecimentos parceiros de Uruguaiana."
      : "Exemplos de como sua empresa pode aparecer. Parcerias em fechamento.");
  let totalEstab = 0;
  for (const periodo of ["dia", "noite", "madrugada"]) {
    const doPeriodo = ordenarBusca(lista.filter(e => e.periodo === periodo && podeVerIdade(e.idade) &&
      combinaFiltrosBusca("empresas", e) &&
      combinaBusca(e.nome, e.categoria, bairroBusca(e), e.detalhe, e.endereco, e.horario)), "empresas");
    totalEstab += doPeriodo.length;
    const tituloPeriodo = document.getElementById("estab-titulo-" + periodo);
    if (tituloPeriodo) tituloPeriodo.hidden = doPeriodo.length === 0;
    document.getElementById("estab-" + periodo).innerHTML =
      doPeriodo.map(e => {
        const aberto = estadoAberto(e);
        const foto = blocoFoto("business", e.id, e.nome, e.foto, e.fotoCredito) ||
          `<div class="foto foto-fachada" role="img" aria-label="Foto da fachada de ${escapar(e.nome)} em breve"><span class="foto-iniciais">${escapar(iniciais(e.nome))}</span><span>Foto da fachada em breve</span></div>`;
        return `
        <article class="cartao"${e.visivel ? ` data-stat-card data-stat-tipo="business" data-stat-id="${escapar(e.id)}"` : ""}>
          ${foto}
          <h4>${escapar(e.nome)} ${seloIdade(e.idade)}${e.visivel ? "" : ' <span class="etiqueta">Oculto — aguardando contrato</span>'}</h4>
          ${e.categoria ? `<p class="meta">${escapar(e.categoria)}</p>` : ""}
          <p class="meta">${escapar(e.detalhe)}</p>
          ${e.endereco ? `<p class="meta">📍 ${escapar(e.endereco)}</p>` : ""}
          ${textoDistancia(e)}
          <p class="meta">🕐 ${escapar(e.horario)}${aberto ? ` · <strong class="${aberto.startsWith("Aberto") ? "aberto" : "fechado"}">${escapar(aberto)}</strong>` : ""}</p>
          <div class="acoes">
            ${e.endereco ? `<a class="botao-link" href="${escapar(linkMaps(e.nome, e.endereco))}" target="_blank" rel="noopener noreferrer"${e.visivel ? ` data-stat-tipo="business" data-stat-id="${escapar(e.id)}" data-stat-acao="route"` : ""} aria-label="Ver ${escapar(e.nome)} no Google Maps (abre em nova guia)">Ver no Google Maps</a>` : ""}
            ${e.telefone ? `<a class="botao-link" href="tel:+55${escapar(e.telefone.replace(/\D/g, ""))}"${e.visivel ? ` data-stat-tipo="business" data-stat-id="${escapar(e.id)}" data-stat-acao="call"` : ""} aria-label="Ligar para ${escapar(e.nome)}">Ligar</a>` : ""}
          </div>
          ${e.visivel ? botaoCompartilhar(e.nome, e.nome + (e.endereco ? " — " + e.endereco : "") + " · " + e.horario + " · Conecta Uruguaiana", "estabelecimentos", "business", e.id) : ""}
          ${e.visivel ? blocoAvaliacao("business", e.id, e.nome) : ""}
          ${e.visivel ? botaoFavorito("business", e.id || slugDenuncia(e.nome), e.nome, "estabelecimentos", e.idade) : ""}
          ${(e.visivel || souAdmin) && /^[0-9a-f-]{36}$/i.test(e.id || "") ? botaoEnviarFoto("business", e.id, e.nome) : ""}
          ${e.visivel ? botaoDenuncia("business", e.id || slugDenuncia(e.nome), e.nome) : ""}
          ${e.fonte ? `<p class="meta fonte">Fonte: <a href="${escapar(e.fonte)}" target="_blank" rel="noopener noreferrer">${escapar(FONTE_TURISMO)}</a> · conferido em ${CONFERIDO_EM}</p>` : ""}
        </article>`;
      }).join("");
  }
  const exemplos = document.getElementById("estab-exemplos");
  const mostrarExemplos = !souAdmin && !lista.length && !buscaAtiva();
  if (exemplos) {
    exemplos.hidden = !mostrarExemplos;
    exemplos.innerHTML = mostrarExemplos ? `
      <article class="cartao">
        <span class="etiqueta">Exemplo</span>
        <h4>Sua empresa no aplicativo</h4>
        <p class="meta">Seja encontrado por quem procura onde ir na cidade: nome, endereço, telefone e horário sempre atualizados.</p>
        <p class="meta">✓ Destaque de dia, à noite ou de madrugada · ✓ Botão para ligar · ✓ Rota no mapa</p>
        <div class="acoes"><a class="botao-link" href="#contato">Quero anunciar</a></div>
      </article>
      <article class="cartao">
        <span class="etiqueta">Exemplo</span>
        <h4>Anuncie aqui sua empresa</h4>
        <p class="meta">Quem está decidindo o encontro vê sua empresa no momento certo, com selo de aberto agora.</p>
        <p class="meta">Mensalidade com desconto para empresas parceiras. Fale com a administração e garanta seu lugar desde o início.</p>
        <div class="acoes"><a class="botao-link" href="#contato">Falar com a administração</a></div>
      </article>` : "";
  }
  const vazio = document.getElementById("estab-vazio");
  if (vazio) {
    vazio.hidden = totalEstab > 0 || mostrarExemplos;
    vazio.textContent = !souAdmin && !lista.length
      ? "Estabelecimentos em breve. Estamos fechando parcerias na cidade."
      : "Nenhum estabelecimento neste filtro.";
  }
  return totalEstab;
}

function desenharLugares(elementoId, lugaresExemplo, lugaresReais, fonteId, secao, vazioId) {
  const reais = Array.isArray(lugaresReais) && lugaresReais.length ? lugaresReais : null;
  if (fonteId) avisoFonte(fonteId, reais
    ? "Lugares reais publicados no servidor, com contagem real."
    : "Pontos reais da cidade; as contagens abaixo ainda são de exemplo até o servidor ter lugares publicados.");
  const grupo = secao === "arredores" ? "arredores" : "turismo";
  const lugares = ordenarBusca((reais || lugaresExemplo.map(l => ({ ...l, coord: coordLocal(l.nome) })))
    .filter(l => podeVerIdade(l.idade) && combinaFiltrosBusca(grupo, l) &&
      combinaBusca(l.nome, l.categoria, bairroBusca(l), l.detalhe, l.local)), grupo);
  document.getElementById(elementoId).innerHTML = lugares.map(l => `
    <article class="cartao"${l.real ? ` data-stat-card data-stat-tipo="place" data-stat-id="${escapar(l.id)}"` : ""}>
      ${blocoFoto("place", l.id, l.nome, l.real ? l.foto : "", l.real ? l.fotoCredito : "") || `<div class="foto" role="img" aria-label="Foto de ${escapar(l.nome)} em breve">Foto em breve</div>`}
      <h3>${escapar(l.nome)} ${seloIdade(l.idade)}</h3>
      <p class="meta">${escapar(l.detalhe)}</p>
      ${l.local ? `<p class="meta">${escapar(l.local)}</p>` : ""}
      ${textoDistancia(l)}
      ${botoes(l.id, l.vao || 0, l.interesse || 0, !!l.real, "lugar", l.nome)}
      ${botaoCompartilhar(l.nome, l.nome + " — " + l.detalhe + " · Conecta Uruguaiana", secao, l.real ? "place" : "", l.real ? l.id : "")}
      ${l.real ? blocoAvaliacao("place", l.id, l.nome) : ""}
      ${l.real ? botaoFavorito("place", l.id, l.nome, secao, l.idade) : ""}
      ${l.real ? botaoEnviarFoto("place", l.id, l.nome) : ""}
      ${botaoDenuncia("place", l.id, l.nome)}
    </article>`).join("");
  const vazio = vazioId ? document.getElementById(vazioId) : null;
  if (vazio) vazio.hidden = lugares.length > 0;
  return lugares.length;
}

/* Mapa da cidade: blocos gratuitos do OpenStreetMap, carregados só ao
   abrir o mapa. Sem biblioteca externa, sem chave e sem custo. Pinos só
   de conteúdo que a pessoa pode ver: encontro real futuro, empresa
   ativada após contrato, turismo e arredores, sempre respeitando a
   idade. A localização da pessoa nunca é enviada nem guardada. */
let mapaAberto = false;
let mapaFiltro = "todos";
let mapaCentro = { lat: -29.7555, lng: -57.0875 };
let mapaZoom = 14;
let mapaPinoSelecionado = null;
const MAPA_CATEGORIAS = {
  encontros: "Encontro", empresas: "Empresa",
  turismo: "Ponto turístico", arredores: "Arredores"
};
function pinosDoMapa() {
  const agora = Date.now();
  const pinos = [];
  for (const r of (Array.isArray(dadosReais.roles) ? dadosReais.roles : [])) {
    if (!r.coord || !encontroAtual(r, agora) || !podeVerIdade(r.idade)) continue;
    pinos.push({ chave: "encontro:" + r.id, categoria: "encontros",
      nome: r.titulo, detalhe: TIPOS[r.tipo] || "Encontro",
      local: r.local, extra: r.horario, idade: r.idade,
      coord: r.coord, secao: "roles" });
  }
  for (const e of (Array.isArray(dadosReais.estabelecimentos)
      ? dadosReais.estabelecimentos : [])) {
    /* Empresa oculta nunca entra no mapa, nem para o administrador. */
    if (!e.visivel || !e.coord || !podeVerIdade(e.idade)) continue;
    pinos.push({ chave: "empresa:" + e.id, categoria: "empresas",
      nome: e.nome, detalhe: e.categoria || "Estabelecimento",
      local: e.endereco, extra: e.horario, idade: e.idade,
      coord: e.coord, secao: "estabelecimentos" });
  }
  const turismo = Array.isArray(dadosReais.turismo) && dadosReais.turismo.length
    ? dadosReais.turismo
    : TURISMO.map(l => ({ ...l, coord: coordLocal(l.nome) }));
  const arredores = Array.isArray(dadosReais.arredores) && dadosReais.arredores.length
    ? dadosReais.arredores
    : ARREDORES.map(l => ({ ...l, coord: coordLocal(l.nome) }));
  for (const [lista, categoria, secao] of [
      [turismo, "turismo", "turismo"], [arredores, "arredores", "arredores"]]) {
    for (const l of lista) {
      if (!l.coord || !podeVerIdade(l.idade)) continue;
      pinos.push({ chave: categoria + ":" + l.id, categoria,
        nome: l.nome, detalhe: l.detalhe, local: l.local || "",
        extra: "", idade: l.idade, coord: l.coord, secao });
    }
  }
  return pinos.filter(p => mapaFiltro === "todos" || p.categoria === mapaFiltro);
}
function mapaMundoPx(lat, lng, zoom) {
  const tamanho = 256 * Math.pow(2, zoom);
  const latLimitada = Math.max(-85.0511, Math.min(85.0511, lat));
  const seno = Math.sin(latLimitada * Math.PI / 180);
  return {
    x: (lng + 180) / 360 * tamanho,
    y: (0.5 - Math.log((1 + seno) / (1 - seno)) / (4 * Math.PI)) * tamanho
  };
}
function mapaPxParaCoord(x, y, zoom) {
  const tamanho = 256 * Math.pow(2, zoom);
  const lng = x / tamanho * 360 - 180;
  const n = Math.PI - 2 * Math.PI * y / tamanho;
  const lat = 180 / Math.PI * Math.atan(0.5 * (Math.exp(n) - Math.exp(-n)));
  return { lat: Math.max(-85, Math.min(85, lat)),
    lng: ((lng + 540) % 360) - 180 };
}
function desenharMapa() {
  if (!mapaAberto) return;
  const tela = document.getElementById("mapa-tela");
  const blocos = document.getElementById("mapa-blocos");
  const camadaPinos = document.getElementById("mapa-pinos");
  if (!tela || !blocos || !camadaPinos) return;
  const largura = tela.clientWidth || 320;
  const altura = tela.clientHeight || 360;
  const centroPx = mapaMundoPx(mapaCentro.lat, mapaCentro.lng, mapaZoom);
  const esquerdo = centroPx.x - largura / 2;
  const topo = centroPx.y - altura / 2;
  /* Blocos do OpenStreetMap no zoom inteiro mais próximo; o zoom
     fracionário (pinça) só escala os blocos já pedidos. */
  const zoomBloco = Math.max(3, Math.min(18, Math.floor(mapaZoom)));
  const escala = Math.pow(2, mapaZoom - zoomBloco);
  const ladoBloco = 256 * escala;
  const centroBloco = mapaMundoPx(mapaCentro.lat, mapaCentro.lng, zoomBloco);
  const esquerdoBloco = centroBloco.x - largura / 2 / escala;
  const topoBloco = centroBloco.y - altura / 2 / escala;
  const totalBlocos = Math.pow(2, zoomBloco);
  const xIni = Math.floor(esquerdoBloco / 256);
  const xFim = Math.floor((esquerdoBloco + largura / escala) / 256);
  const yIni = Math.max(0, Math.floor(topoBloco / 256));
  const yFim = Math.min(totalBlocos - 1,
    Math.floor((topoBloco + altura / escala) / 256));
  let htmlBlocos = "";
  for (let x = xIni; x <= xFim; x++) {
    for (let y = yIni; y <= yFim; y++) {
      const xBloco = ((x % totalBlocos) + totalBlocos) % totalBlocos;
      const px = Math.round((x * 256 - esquerdoBloco) * escala);
      const py = Math.round((y * 256 - topoBloco) * escala);
      htmlBlocos += `<img src="https://tile.openstreetmap.org/${zoomBloco}/${xBloco}/${y}.png" alt="" loading="lazy" decoding="async" referrerpolicy="strict-origin-when-cross-origin" style="left:${px}px;top:${py}px;width:${Math.ceil(ladoBloco)}px;height:${Math.ceil(ladoBloco)}px">`;
    }
  }
  blocos.innerHTML = htmlBlocos;
  const pinos = pinosDoMapa();
  let htmlPinos = "";
  for (const pino of pinos) {
    const px = mapaMundoPx(pino.coord.lat, pino.coord.lng, mapaZoom);
    const x = px.x - esquerdo;
    const y = px.y - topo;
    if (x < -40 || x > largura + 40 || y < -40 || y > altura + 40) continue;
    htmlPinos += `<button type="button" class="mapa-pino pino-${pino.categoria}${mapaPinoSelecionado === pino.chave ? " selecionado" : ""}" data-mapa-pino="${escapar(pino.chave)}" style="left:${Math.round(x)}px;top:${Math.round(y)}px" aria-pressed="${mapaPinoSelecionado === pino.chave}" aria-label="${escapar(MAPA_CATEGORIAS[pino.categoria] + ": " + pino.nome)}"><span aria-hidden="true">●</span></button>`;
  }
  if (minhaLocalizacao) {
    const px = mapaMundoPx(minhaLocalizacao.lat, minhaLocalizacao.lng, mapaZoom);
    const x = px.x - esquerdo;
    const y = px.y - topo;
    if (x >= -20 && x <= largura + 20 && y >= -20 && y <= altura + 20)
      htmlPinos += `<span class="mapa-eu" style="left:${Math.round(x)}px;top:${Math.round(y)}px" role="img" aria-label="Sua localização aproximada"></span>`;
  }
  camadaPinos.innerHTML = htmlPinos;
  const msg = document.getElementById("mapa-msg");
  if (msg && !msg.dataset.fixo) {
    msg.textContent = pinos.length
      ? pinos.length + (pinos.length === 1 ? " pino neste filtro." : " pinos neste filtro.")
      : mapaFiltro === "empresas"
        ? "Nenhuma empresa ativada ainda. Empresa aparece após contrato."
        : "Nenhum pino neste filtro ainda.";
  }
  const listaMapa = document.getElementById("mapa-lista-itens");
  if (listaMapa) {
    listaMapa.innerHTML = pinos.length ? pinos.map(pino =>
      `<li><button type="button" class="mapa-lista-botao" data-mapa-pino-lista="${escapar(pino.chave)}" aria-pressed="${mapaPinoSelecionado === pino.chave}">${escapar(MAPA_CATEGORIAS[pino.categoria])}: ${escapar(pino.nome)}${pino.local ? " — " + escapar(pino.local) : ""}</button></li>`).join("")
      : "<li>Nenhum lugar neste filtro ainda.</li>";
  }
  desenharResumoMapa(pinos);
}
function desenharResumoMapa(pinos) {
  const resumo = document.getElementById("mapa-resumo");
  if (!resumo) return;
  const pino = (pinos || pinosDoMapa()).find(p => p.chave === mapaPinoSelecionado);
  if (!pino) { resumo.hidden = true; resumo.innerHTML = ""; return; }
  const rota = "https://www.google.com/maps/dir/?api=1&destination=" +
    encodeURIComponent(pino.coord.lat + "," + pino.coord.lng);
  resumo.hidden = false;
  resumo.innerHTML = `
    <span class="etiqueta">${escapar(MAPA_CATEGORIAS[pino.categoria])}</span>
    ${seloIdade(pino.idade)}
    <h3>${escapar(pino.nome)}</h3>
    ${pino.detalhe ? `<p class="meta">${escapar(pino.detalhe)}</p>` : ""}
    ${pino.local ? `<p class="meta">📍 ${escapar(pino.local)}</p>` : ""}
    ${pino.extra ? `<p class="meta">🕐 ${escapar(pino.extra)}</p>` : ""}
    ${textoDistancia(pino)}
    <div class="acoes">
      <a class="botao-link" href="${escapar(rota)}" target="_blank" rel="noopener noreferrer">Traçar rota</a>
      <a class="botao-link" href="#${escapar(pino.secao)}">Ver na lista</a>
    </div>`;
}
function enquadrarPinosMapa() {
  const pinos = pinosDoMapa();
  if (!pinos.length) return;
  if (pinos.length === 1) {
    mapaCentro = { ...pinos[0].coord };
    mapaZoom = Math.max(mapaZoom, 15);
    desenharMapa();
    return;
  }
  const tela = document.getElementById("mapa-tela");
  const largura = (tela && tela.clientWidth) || 320;
  const altura = (tela && tela.clientHeight) || 360;
  const pontos = pinos.map(p => mapaMundoPx(p.coord.lat, p.coord.lng, 0));
  const xs = pontos.map(p => p.x), ys = pontos.map(p => p.y);
  const spanX = Math.max(...xs) - Math.min(...xs);
  const spanY = Math.max(...ys) - Math.min(...ys);
  const zoomX = spanX > 0 ? Math.log2((largura - 70) / spanX) : 16;
  const zoomY = spanY > 0 ? Math.log2((altura - 90) / spanY) : 16;
  mapaZoom = Math.max(9, Math.min(16, Math.floor(Math.min(zoomX, zoomY) * 2) / 2));
  mapaCentro = mapaPxParaCoord(
    (Math.min(...xs) + Math.max(...xs)) / 2 * Math.pow(2, mapaZoom),
    (Math.min(...ys) + Math.max(...ys)) / 2 * Math.pow(2, mapaZoom), mapaZoom);
  desenharMapa();
}
function centrarMapaNaMinhaLocalizacao() {
  if (!mapaAberto || !minhaLocalizacao) return;
  mapaCentro = { ...minhaLocalizacao };
  mapaZoom = Math.max(mapaZoom, 15);
  desenharMapa();
}
(function ligarMapa() {
  const abrir = document.getElementById("mapa-abrir");
  const area = document.getElementById("mapa-area");
  const inicio = document.getElementById("mapa-inicio");
  const tela = document.getElementById("mapa-tela");
  if (!abrir || !area || !tela) return;
  abrir.addEventListener("click", () => {
    mapaAberto = true;
    area.hidden = false;
    if (inicio) inicio.hidden = true;
    atualizarBotaoPerto();
    desenharMapa();
    if (minhaLocalizacao) centrarMapaNaMinhaLocalizacao();
  });
  document.querySelectorAll(".filtro-mapa").forEach(botao => {
    botao.addEventListener("click", () => {
      mapaFiltro = botao.dataset.mapaFiltro || "todos";
      sincronizarFiltros(".filtro-mapa", botao);
      mapaPinoSelecionado = null;
      const msg = document.getElementById("mapa-msg");
      if (msg) delete msg.dataset.fixo;
      if (mapaFiltro === "arredores") enquadrarPinosMapa();
      else desenharMapa();
    });
  });
  const zoom = delta => {
    mapaZoom = Math.max(10, Math.min(17, mapaZoom + delta));
    desenharMapa();
  };
  document.getElementById("mapa-mais").addEventListener("click", () => zoom(1));
  document.getElementById("mapa-menos").addEventListener("click", () => zoom(-1));
  document.getElementById("mapa-centro").addEventListener("click", () => {
    mapaCentro = { lat: -29.7555, lng: -57.0875 };
    mapaZoom = 14;
    desenharMapa();
  });
  document.getElementById("mapa-ver-todos").addEventListener("click", enquadrarPinosMapa);
  const perto = document.getElementById("mapa-perto");
  if (perto) perto.addEventListener("click", () => alternarPertoDeMim(perto));
  const listaMapaEl = document.getElementById("mapa-lista-itens");
  if (listaMapaEl) listaMapaEl.addEventListener("click", evento => {
    const botao = evento.target.closest("[data-mapa-pino-lista]");
    if (!botao) return;
    mapaPinoSelecionado = botao.dataset.mapaPinoLista;
    desenharMapa();
    const resumo = document.getElementById("mapa-resumo");
    if (resumo) { resumo.scrollIntoView({ block: "nearest" }); }
  });
  tela.addEventListener("click", evento => {
    const botao = evento.target.closest("[data-mapa-pino]");
    if (!botao) return;
    mapaPinoSelecionado = botao.dataset.mapaPino;
    desenharMapa();
    const resumo = document.getElementById("mapa-resumo");
    if (resumo) resumo.scrollIntoView({ block: "nearest", behavior: "smooth" });
  });
  /* Arrastar com dedo ou mouse; pinça com dois dedos aproxima/afasta. */
  const ponteiros = new Map();
  let arrasto = null;
  let pincaDistancia = 0;
  tela.addEventListener("pointerdown", evento => {
    if (evento.target.closest("button, a")) return;
    ponteiros.set(evento.pointerId, { x: evento.clientX, y: evento.clientY });
    tela.setPointerCapture(evento.pointerId);
    if (ponteiros.size === 1)
      arrasto = { x: evento.clientX, y: evento.clientY, centro: { ...mapaCentro } };
    if (ponteiros.size === 2) {
      const [a, b] = [...ponteiros.values()];
      pincaDistancia = Math.hypot(a.x - b.x, a.y - b.y);
      arrasto = null;
    }
  });
  tela.addEventListener("pointermove", evento => {
    if (!ponteiros.has(evento.pointerId)) return;
    ponteiros.set(evento.pointerId, { x: evento.clientX, y: evento.clientY });
    if (ponteiros.size === 2 && pincaDistancia > 0) {
      const [a, b] = [...ponteiros.values()];
      const distancia = Math.hypot(a.x - b.x, a.y - b.y);
      if (distancia > 0) {
        mapaZoom = Math.max(10, Math.min(17,
          mapaZoom + Math.log2(distancia / pincaDistancia)));
        pincaDistancia = distancia;
        desenharMapa();
      }
      return;
    }
    if (!arrasto) return;
    const centroPx = mapaMundoPx(arrasto.centro.lat, arrasto.centro.lng, mapaZoom);
    mapaCentro = mapaPxParaCoord(
      centroPx.x - (evento.clientX - arrasto.x),
      centroPx.y - (evento.clientY - arrasto.y), mapaZoom);
    desenharMapa();
  });
  const soltar = evento => {
    ponteiros.delete(evento.pointerId);
    if (ponteiros.size < 2) pincaDistancia = 0;
    if (!ponteiros.size) arrasto = null;
  };
  tela.addEventListener("pointerup", soltar);
  tela.addEventListener("pointercancel", soltar);
  tela.addEventListener("wheel", evento => {
    if (!evento.ctrlKey && !evento.metaKey) return;
    evento.preventDefault();
    zoom(evento.deltaY < 0 ? 0.5 : -0.5);
  }, { passive: false });
  let redimensionarTimer = 0;
  window.addEventListener("resize", () => {
    clearTimeout(redimensionarTimer);
    redimensionarTimer = setTimeout(desenharMapa, 150);
  });
})();

/* Sugestões e resumo da busca: só conteúdo que a pessoa pode ver.
   Empresa oculta nunca entra, nem para o administrador; idade é aplicada
   antes de montar sugestões, bairros e resultados agrupados. */
let sugestoesBusca = [];
let sugestaoAtiva = -1;
function itensBuscaVisiveis() {
  const agora = Date.now();
  const itens = [];
  const encontrosReais = Array.isArray(dadosReais.roles)
    ? dadosReais.roles.filter(r => encontroAtual(r, agora)) : [];
  const encontros = (encontrosReais.length ? encontrosReais : ROLES_EXEMPLO)
    .concat(estado.anuncios.filter(r => encontroAtual(r, agora)));
  for (const r of encontros) {
    if (!podeVerIdade(r.idade)) continue;
    itens.push({ grupo: "encontros", item: r, nome: r.titulo,
      detalhe: [TIPOS[r.tipo], bairroBusca(r), r.local].filter(Boolean).join(" · "),
      exemplo: !r.real });
  }
  for (const e of (Array.isArray(dadosReais.estabelecimentos)
      ? dadosReais.estabelecimentos : [])) {
    if (!e.visivel || !podeVerIdade(e.idade)) continue;
    itens.push({ grupo: "empresas", item: e, nome: e.nome,
      detalhe: [e.categoria, bairroBusca(e)].filter(Boolean).join(" · ") });
  }
  const gruposLugares = [
    ["turismo", dadosReais.turismo, TURISMO],
    ["arredores", dadosReais.arredores, ARREDORES]
  ];
  for (const [grupo, reais, locais] of gruposLugares) {
    const lista = Array.isArray(reais) && reais.length ? reais
      : locais.map(l => ({ ...l, coord: coordLocal(l.nome) }));
    for (const l of lista) {
      if (!podeVerIdade(l.idade)) continue;
      itens.push({ grupo, item: l, nome: l.nome,
        detalhe: [l.categoria || GRUPOS_BUSCA[grupo], bairroBusca(l), l.local]
          .filter(Boolean).join(" · "),
        exemplo: !l.real });
    }
  }
  return itens;
}
function atualizarOpcoesBairro() {
  const seletor = document.getElementById("busca-bairro");
  if (!seletor) return;
  const bairros = [...new Map(itensBuscaVisiveis()
    .map(x => bairroBusca(x.item)).filter(Boolean)
    .map(b => [normalizarBusca(b), b])).values()]
    .sort((a, b) => a.localeCompare(b, "pt-BR", { sensitivity: "base" }));
  if (filtroBuscaBairro &&
      !bairros.some(b => normalizarBusca(b) === normalizarBusca(filtroBuscaBairro))) {
    filtroBuscaBairro = "";
  }
  const atual = [...seletor.options].slice(1).map(o => o.value).join("|");
  if (atual !== bairros.join("|")) {
    seletor.innerHTML = `<option value="">Todos os bairros</option>` +
      bairros.map(b => `<option value="${escapar(b)}">${escapar(b)}</option>`).join("");
  }
  seletor.value = filtroBuscaBairro;
}
function fecharSugestoesBusca() {
  const caixa = document.getElementById("busca-sugestoes");
  const campo = document.getElementById("campo-busca");
  sugestoesBusca = [];
  sugestaoAtiva = -1;
  if (caixa) { caixa.hidden = true; caixa.innerHTML = ""; }
  if (campo) {
    campo.setAttribute("aria-expanded", "false");
    campo.removeAttribute("aria-activedescendant");
  }
}
function desenharSugestoesBusca() {
  const caixa = document.getElementById("busca-sugestoes");
  const campo = document.getElementById("campo-busca");
  if (!caixa || !campo) return;
  const termo = normalizarBusca(campo.value).slice(0, 60);
  if (termo.length < 2) { fecharSugestoesBusca(); return; }
  const vistos = new Set();
  sugestoesBusca = itensBuscaVisiveis()
    .filter(x => combinaFiltrosBusca(x.grupo, x.item))
    .map(x => {
      const nome = normalizarBusca(x.nome);
      const texto = normalizarBusca([x.nome, x.detalhe, GRUPOS_BUSCA[x.grupo]].join(" "));
      const palavras = termo.split(" ");
      if (!palavras.every(p => texto.includes(p))) return null;
      const pontos = nome === termo ? 0 : nome.startsWith(termo) ? 1 :
        nome.includes(termo) ? 2 : palavras.every(p => nome.includes(p)) ? 3 : 4;
      return { ...x, pontos };
    })
    .filter(Boolean)
    .sort((a, b) => a.pontos - b.pontos ||
      a.nome.localeCompare(b.nome, "pt-BR", { sensitivity: "base" }))
    .filter(x => {
      const chave = x.grupo + "|" + normalizarBusca(x.nome);
      if (vistos.has(chave)) return false;
      vistos.add(chave);
      return true;
    })
    .slice(0, 6);
  sugestaoAtiva = -1;
  if (!sugestoesBusca.length) { fecharSugestoesBusca(); return; }
  caixa.innerHTML = sugestoesBusca.map((x, i) => `
    <button type="button" role="option" id="busca-sugestao-${i}" data-sugestao-busca="${i}" aria-selected="false">
      <strong>${escapar(x.nome)}</strong>
      <span><span>${escapar(GRUPOS_BUSCA[x.grupo])}</span>${x.detalhe ? " · " + escapar(x.detalhe) : ""}${x.exemplo ? " · Exemplo" : ""}</span>
    </button>`).join("");
  caixa.hidden = false;
  campo.setAttribute("aria-expanded", "true");
  campo.removeAttribute("aria-activedescendant");
}
function ativarSugestaoBusca(indice) {
  const caixa = document.getElementById("busca-sugestoes");
  const campo = document.getElementById("campo-busca");
  if (!caixa || !campo || !sugestoesBusca.length) return;
  sugestaoAtiva = (indice + sugestoesBusca.length) % sugestoesBusca.length;
  caixa.querySelectorAll("[data-sugestao-busca]").forEach((botao, i) => {
    const ativo = i === sugestaoAtiva;
    botao.classList.toggle("ativa", ativo);
    botao.setAttribute("aria-selected", String(ativo));
  });
  campo.setAttribute("aria-activedescendant", "busca-sugestao-" + sugestaoAtiva);
}
function escolherSugestaoBusca(indice) {
  const sugestao = sugestoesBusca[indice];
  const campo = document.getElementById("campo-busca");
  if (!sugestao || !campo) return;
  campo.value = sugestao.nome;
  termoBusca = normalizarBusca(sugestao.nome).slice(0, 60);
  fecharSugestoesBusca();
  desenharTudo();
  campo.focus();
}
function sincronizarBotoesAbertos() {
  for (const id of ["busca-abertos", "filtro-abertos"]) {
    const botao = document.getElementById(id);
    if (!botao) continue;
    botao.classList.toggle("ativo", soAbertosAgora);
    botao.setAttribute("aria-pressed", String(soAbertosAgora));
  }
}
function desenharResumoBusca(contagens) {
  const resumo = document.getElementById("busca-resumo");
  const msg = document.getElementById("busca-msg");
  const limpar = document.getElementById("limpar-busca");
  const ativa = buscaAtiva();
  if (limpar) limpar.hidden = !ativa;
  sincronizarBotoesAbertos();
  const total = Object.values(contagens).reduce((soma, n) => soma + n, 0);
  if (msg) {
    msg.textContent = !ativa ? "" : total === 0
      ? "Nada encontrado. Tente outra palavra ou limpe os filtros."
      : total + (total === 1 ? " resultado" : " resultados") + " nos grupos abaixo.";
  }
  if (!resumo) return;
  resumo.hidden = !ativa;
  if (!ativa) { resumo.innerHTML = ""; return; }
  const secoes = { encontros: "roles", empresas: "estabelecimentos",
    turismo: "turismo", arredores: "arredores" };
  resumo.innerHTML = Object.keys(GRUPOS_BUSCA)
    .filter(grupo => filtroBuscaCategoria === "todos" || filtroBuscaCategoria === grupo)
    .filter(grupo => !soAbertosAgora || grupo === "empresas")
    .map(grupo => `<a href="#${secoes[grupo]}"><span>${GRUPOS_BUSCA[grupo]}</span>: ${contagens[grupo] || 0}</a>`)
    .join("");
}
function aplicarVisibilidadeBusca() {
  const secoes = { encontros: "roles", empresas: "estabelecimentos",
    turismo: "turismo", arredores: "arredores" };
  for (const [grupo, id] of Object.entries(secoes)) {
    const secao = document.getElementById(id);
    if (secao) secao.hidden =
      (filtroBuscaCategoria !== "todos" && filtroBuscaCategoria !== grupo) ||
      (soAbertosAgora && grupo !== "empresas");
  }
}

function desenharTudo() {
  setTimeout(observarCardsEstatistica, 0);
  atualizarOpcoesBairro();
  aplicarVisibilidadeBusca();
  desenharDestaques();
  desenharLembretes();
  desenharAgenda();
  desenharFavoritos();
  desenharMinhaConta();
  const contagens = {
    encontros: desenharRoles(),
    empresas: desenharEstabelecimentos(),
    turismo: desenharLugares("lista-turismo", TURISMO, dadosReais.turismo, "turismo-fonte", "turismo", "turismo-vazio"),
    arredores: desenharLugares("lista-arredores", ARREDORES, dadosReais.arredores, null, "arredores", "arredores-vazio")
  };
  desenharMapa();
  desenharResumoBusca(contagens);
}

/* Busca profissional: sugestões ao digitar, categoria, bairro, aberto
   agora, perto e ordenação. Tudo redesenha na hora, sem recarregar e
   sem revelar empresa oculta ou conteúdo fora da faixa etária. */
const campoBusca = document.getElementById("campo-busca");
let buscaTimer = 0;
if (campoBusca) {
  campoBusca.addEventListener("input", () => {
    desenharSugestoesBusca();
    clearTimeout(buscaTimer);
    buscaTimer = setTimeout(() => {
      termoBusca = normalizarBusca(campoBusca.value).slice(0, 60);
      desenharTudo();
    }, 120);
  });
  campoBusca.addEventListener("focus", desenharSugestoesBusca);
  campoBusca.addEventListener("blur", () => {
    setTimeout(() => {
      if (!document.activeElement ||
          !document.activeElement.closest("#busca-sugestoes")) {
        fecharSugestoesBusca();
      }
    }, 120);
  });
  campoBusca.addEventListener("keydown", evento => {
    if (evento.key === "ArrowDown" || evento.key === "ArrowUp") {
      if (!sugestoesBusca.length) desenharSugestoesBusca();
      if (!sugestoesBusca.length) return;
      evento.preventDefault();
      ativarSugestaoBusca(sugestaoAtiva + (evento.key === "ArrowDown" ? 1 : -1));
    } else if (evento.key === "Enter" && sugestaoAtiva >= 0) {
      evento.preventDefault();
      escolherSugestaoBusca(sugestaoAtiva);
    } else if (evento.key === "Escape") {
      fecharSugestoesBusca();
    }
  });
}
const caixaSugestoesBusca = document.getElementById("busca-sugestoes");
if (caixaSugestoesBusca) caixaSugestoesBusca.addEventListener("click", evento => {
  const botao = evento.target.closest("[data-sugestao-busca]");
  if (botao) escolherSugestaoBusca(Number(botao.dataset.sugestaoBusca));
});
const seletorCategoriaBusca = document.getElementById("busca-categoria");
if (seletorCategoriaBusca) seletorCategoriaBusca.addEventListener("change", () => {
  filtroBuscaCategoria = GRUPOS_BUSCA[seletorCategoriaBusca.value]
    ? seletorCategoriaBusca.value : "todos";
  fecharSugestoesBusca();
  desenharTudo();
});
const seletorBairroBusca = document.getElementById("busca-bairro");
if (seletorBairroBusca) seletorBairroBusca.addEventListener("change", () => {
  filtroBuscaBairro = textoLimpo(seletorBairroBusca.value, 60);
  fecharSugestoesBusca();
  desenharTudo();
});
const seletorOrdemBusca = document.getElementById("busca-ordem");
if (seletorOrdemBusca) seletorOrdemBusca.addEventListener("change", () => {
  ordenacaoBusca = ["relevancia", "nome", "distancia", "avaliacao"]
    .includes(seletorOrdemBusca.value) ? seletorOrdemBusca.value : "relevancia";
  desenharTudo();
  if (ordenacaoBusca === "distancia" && !minhaLocalizacao) {
    alternarPertoDeMim(botaoPerto);
  }
});
const botaoLimparBusca = document.getElementById("limpar-busca");
if (botaoLimparBusca) botaoLimparBusca.addEventListener("click", () => {
  if (campoBusca) campoBusca.value = "";
  termoBusca = "";
  filtroBuscaCategoria = "todos";
  filtroBuscaBairro = "";
  ordenacaoBusca = "relevancia";
  soAbertosAgora = false;
  if (seletorCategoriaBusca) seletorCategoriaBusca.value = "todos";
  if (seletorBairroBusca) seletorBairroBusca.value = "";
  if (seletorOrdemBusca) seletorOrdemBusca.value = "relevancia";
  fecharSugestoesBusca();
  desenharTudo();
  if (campoBusca) campoBusca.focus();
});
for (const id of ["busca-abertos", "filtro-abertos"]) {
  const botao = document.getElementById(id);
  if (!botao) continue;
  botao.addEventListener("click", () => {
    soAbertosAgora = !soAbertosAgora;
    fecharSugestoesBusca();
    desenharTudo();
  });
}

document.addEventListener("click", evento => {
  const statEl = evento.target.closest("[data-stat-acao]");
  if (statEl) registrarEstatistica(statEl.dataset.statTipo,
    statEl.dataset.statId, statEl.dataset.statAcao);
  const botaoFav = evento.target.closest("[data-favoritar]");
  if (botaoFav) {
    const fav = { tipo: botaoFav.dataset.favoritar, id: botaoFav.dataset.favoritoId,
      nome: botaoFav.dataset.favoritoNome, secao: botaoFav.dataset.favoritoSecao,
      idade: idadeSegura(botaoFav.dataset.favoritoIdade) };
    const jaEra = ehFavorito(fav.tipo, fav.id);
    estado.favoritos = jaEra
      ? estado.favoritos.filter(f => !(f.tipo === fav.tipo && f.id === fav.id))
      : estado.favoritos.concat([fav]).slice(0, 200);
    salvarEstado(estado);
    desenharTudo();
    sincronizarFavoritoServidor(fav, !jaEra);
    return;
  }
  const botaoCompartilharEl = evento.target.closest("[data-compartilhar]");
  if (botaoCompartilharEl) { compartilhar(botaoCompartilharEl); return; }
  const botao = evento.target.closest("[data-marcar]");
  if (botao) {
    const id = botao.dataset.id;
    const marca = botao.dataset.marcar;
    if (botao.dataset.real) { marcarInteresseReal(botao.dataset.alvo, id, marca); return; }
    estado.marcas[id] = estado.marcas[id] === marca ? undefined : marca;
    if (!estado.marcas[id]) delete estado.marcas[id];
    salvarEstado(estado);
    desenharTudo();
    return;
  }
  const fp = evento.target.closest(".filtro-periodo");
  if (fp) {
    filtroPeriodo = fp.dataset.periodo;
    sincronizarFiltros(".filtro-periodo", fp);
    desenharRoles();
    return;
  }
  const ft = evento.target.closest(".filtro-tipo");
  if (ft) {
    filtroTipo = ft.dataset.tipo;
    sincronizarFiltros(".filtro-tipo", ft);
    desenharRoles();
    return;
  }
  const fc = evento.target.closest(".filtro-conta");
  if (fc) {
    sincronizarFiltros(".filtro-conta", fc);
    const empresa = fc.dataset.conta === "empresa";
    document.getElementById("campos-empresa").hidden = !empresa;
    document.getElementById("rotulo-nome").firstChild.textContent =
      empresa ? "Nome da pessoa responsável " : "Teu nome ou apelido ";
  }
});

document.getElementById("form-anuncio").addEventListener("submit", evento => {
  evento.preventDefault();
  const dados = new FormData(evento.target);
  const titulo = textoLimpo(String(dados.get("titulo") || ""), 80);
  const local = textoLimpo(String(dados.get("local") || ""), 80);
  const horario = textoLimpo(String(dados.get("horario") || ""), 30);
  const msg = document.getElementById("anuncio-msg");
  if (titulo.length < 3 || local.length < 3 || horario.length < 3) {
    msg.textContent = "Preencha nome, local e horário.";
    return;
  }
  if (temPalavrao(titulo + " " + local)) {
    msg.textContent = "O texto tem palavrão. Ajusta e tenta de novo.";
    return;
  }
  if (temDadoPessoalOuLink(titulo + " " + local + " " + horario)) {
    msg.textContent = "Não coloca telefone, documento, e-mail ou link no anúncio. Usa só o nome do lugar e o horário.";
    return;
  }
  let idadeAnuncio = idadeSegura(dados.get("idade"));
  if (dados.get("bebida")) idadeAnuncio = 18;
  if (String(dados.get("periodo")) === "madrugada") idadeAnuncio = Math.max(idadeAnuncio, 18);
  if (estado.faixa !== "18+" && idadeAnuncio > 14) {
    msg.textContent = "Encontro 16+/18+, de madrugada ou com bebida: somente 18+. Declare sua faixa etária em Conta.";
    return;
  }
  const anuncio = anuncioSeguro({
    id: "anuncio-" + Date.now(),
    titulo,
    tipo: String(dados.get("tipo")),
    periodo: String(dados.get("periodo")),
    idade: idadeAnuncio,
    local: local + " (anúncio de exemplo)",
    horario,
    vao: 0, interesse: 0
  });
  if (!anuncio) {
    msg.textContent = "Confere os campos do anúncio e tenta de novo.";
    return;
  }
  estado.anuncios = [anuncio].concat(estado.anuncios).slice(0, MAX_ANUNCIOS_LOCAIS);
  salvarEstado(estado);
  evento.target.reset();
  filtroPeriodo = "todos"; filtroTipo = "todos";
  document.querySelectorAll(".filtro-periodo,.filtro-tipo").forEach(b => {
    const ligado = b.dataset.periodo === "todos" || b.dataset.tipo === "todos";
    b.classList.toggle("ativo", ligado);
    b.setAttribute("aria-pressed", String(ligado));
  });
  desenharRoles();
  msg.textContent = "Anúncio de exemplo publicado, sem cobrança.";
  document.getElementById("roles").scrollIntoView({ behavior: "smooth" });
});

document.getElementById("form-conta").addEventListener("submit", evento => {
  evento.preventDefault();
  const dados = new FormData(evento.target);
  const tipo = document.querySelector(".filtro-conta.ativo").dataset.conta === "empresa" ? "empresa" : "pf";
  const nome = textoLimpo(String(dados.get("nome") || ""), 60);
  const email = String(dados.get("email") || "").trim();
  const msg = document.getElementById("conta-msg");
  if (nome.length < 2 || temPalavrao(nome)) {
    msg.textContent = "Confere o nome e tenta de novo.";
    return;
  }
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email) || email.length > 80) {
    msg.textContent = "Confere o e-mail e tenta de novo.";
    return;
  }
  const problemaIdade = problemaFaixaEtaria(tipo);
  if (problemaIdade) { msg.textContent = problemaIdade; return; }
  /* Minimização: o e-mail é conferido, mas não fica guardado nesta etapa. */
  estado.conta = {
    tipo,
    nome,
    estabelecimento: textoLimpo(String(dados.get("estabelecimento") || ""), 80),
    horarios: textoLimpo(String(dados.get("horarios") || ""), 120)
  };
  salvarEstado(estado);
  msg.textContent =
    "Salvo neste aparelho, sem guardar seu e-mail.";
});

document.getElementById("apagar-dados").addEventListener("click", () => {
  estado = estadoSeguro(null);
  marcasReais = {};
  if (typeof encerrarSessaoLocal === "function") encerrarSessaoLocal();
  if (typeof mostrarSessao === "function") mostrarSessao("");
  try {
    localStorage.removeItem(CHAVE_ESTADO);
    localStorage.removeItem("bora-uruguaiana-faixa-etaria");
    localStorage.removeItem("conecta-clima-cache");
    localStorage.removeItem("conecta-fronteira-cache");
    localStorage.removeItem("conecta-admin-historico");
    if (typeof window.temaVoltarAoAparelho === "function") window.temaVoltarAoAparelho();
    if (typeof window.idiomaVoltarAoAparelho === "function") window.idiomaVoltarAoAparelho();
  } catch (e) { /* sem armazenamento */ }
  document.querySelectorAll('input[name="faixa-etaria"]').forEach(r => { r.checked = false; });
  const caixaRespApagar = document.getElementById("responsavel-ciencia");
  if (caixaRespApagar) caixaRespApagar.checked = false;
  const caixa18Apagar = document.getElementById("maior18-confirmo");
  if (caixa18Apagar) caixa18Apagar.checked = false;
  const caixa18 = document.getElementById("maior18-caixa");
  if (caixa18) caixa18.hidden = true;
  desenharTudo();
  if (typeof atualizarBotaoLogin === "function") atualizarBotaoLogin();
  document.getElementById("privacidade-msg").textContent =
    "Pronto: marcações, anúncios de exemplo, nome salvo e sessão foram apagados deste aparelho.";
});

/* Baixar meus dados (acesso/portabilidade, LGPD): gera um arquivo JSON com
   o que está neste aparelho e, logado com Google, com os dados da conta no
   servidor (função export_my_data, SQL 09). Senha, código e token de sessão
   nunca entram no arquivo. Se a função do servidor ainda não estiver
   ativa, o arquivo diz isso com todas as letras — nada é inventado. */
async function baixarMeusDados() {
  const botao = document.getElementById("baixar-dados");
  const msg = document.getElementById("privacidade-msg");
  const copiaLocal = estadoSeguro(estado);
  const arquivo = {
    aplicativo: "Conecta Uruguaiana",
    gerado_em: new Date().toISOString(),
    aviso: "Arquivo com seus dados. Guarde com cuidado: pode conter nome e e-mail. Senha e código não entram aqui.",
    neste_aparelho: {
      faixa_etaria_declarada: copiaLocal.faixa,
      ciencia_do_responsavel: copiaLocal.responsavel,
      maioridade_confirmada_em: copiaLocal.idadeConfirmadaEm,
      formulario_local: copiaLocal.conta,
      marcas_em_exemplos: copiaLocal.marcas,
      anuncios_de_exemplo: copiaLocal.anuncios,
      favoritos: copiaLocal.favoritos,
      lembretes_encontros_marcados: copiaLocal.lembretes,
      tema_preferido: document.documentElement.getAttribute("data-tema") || "claro",
      idioma_preferido: typeof window.idiomaAtualApp === "function"
        ? window.idiomaAtualApp() : "pt"
    },
    conta_google: sessaoAtual && sessaoAtual.user
      ? { nome: sessaoAtual.user.nome, email: sessaoAtual.user.email }
      : null,
    servidor: null
  };
  let textoMsg;
  if (!sessaoAtual || !sessaoAtual.user.id) {
    arquivo.servidor = {
      status: "sem_login",
      explicacao: "Tu não estava logado com Google ao baixar, então este arquivo traz só os dados deste aparelho. Entra com Google e baixa de novo para incluir os dados da conta no servidor."
    };
    textoMsg = "Arquivo baixado. Para incluir dados da conta, entre com Google e baixe novamente.";
  } else {
    if (botao) botao.disabled = true;
    try {
      await renovarSessaoSePreciso();
      const dadosServidor = await chamarBackend("/rest/v1/rpc/export_my_data", {
        metodo: "POST", autenticado: true, corpo: {}
      });
      let minhasFotos = [];
      try {
        minhasFotos = await chamarBackend("/rest/v1/rpc/my_photos", {
          metodo: "POST", autenticado: true, corpo: {} });
      } catch (e2) { minhasFotos = []; }
      arquivo.servidor = { status: "incluido", dados: dadosServidor,
                           minhas_fotos_enviadas: minhasFotos };
      textoMsg = "Arquivo baixado com dados do aparelho e da conta. Guarde com cuidado.";
    } catch (e) {
      const preparando = tabelaAusente(e) || e.status === 404;
      arquivo.servidor = {
        status: preparando ? "ainda_sendo_preparado" : "nao_consegui_agora",
        explicacao: preparando
          ? "A exportação dos dados do servidor ainda está sendo ativada. Este arquivo traz os dados deste aparelho e o nome/e-mail da conta; baixa de novo em alguns dias para incluir o restante."
          : "Servidor indisponível. Arquivo apenas com dados do aparelho. Tente novamente."
      };
      textoMsg = preparando
        ? "Arquivo baixado com os dados deste aparelho. A parte do servidor ainda está sendo ativada — baixa de novo em alguns dias para incluir tudo."
        : "Arquivo baixado sem dados do servidor. Tente novamente com conexão.";
    } finally {
      if (botao) botao.disabled = false;
    }
  }
  const blob = new Blob([JSON.stringify(arquivo, null, 2)],
    { type: "application/json" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = "meus-dados-conecta-uruguaiana.json";
  document.body.appendChild(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(url), 4000);
  if (msg) msg.textContent = textoMsg;
}
const botaoBaixarDados = document.getElementById("baixar-dados");
if (botaoBaixarDados) botaoBaixarDados.addEventListener("click", baixarMeusDados);

/* Apagar minha conta (LGPD): confirmação forte digitando APAGAR, chama
   delete_my_account no servidor (SQL 14), que só apaga a própria conta
   e recusa o administrador único. Depois encerra a sessão e limpa o
   aparelho. Sem login, explica que precisa entrar com Google antes. */
(function ligarApagarConta() {
  const botao = document.getElementById("apagar-conta");
  const dialogo = document.getElementById("dialogo-apagar-conta");
  const form = document.getElementById("form-apagar-conta");
  if (!botao || !dialogo || !form) return;
  const campo = form.querySelector('input[name="confirmacao"]');
  const confirmar = document.getElementById("apagar-conta-confirmar");
  const msg = document.getElementById("apagar-conta-msg");
  botao.addEventListener("click", () => {
    const aviso = document.getElementById("privacidade-msg");
    if (!sessaoAtual || !sessaoAtual.user.id) {
      if (aviso) aviso.textContent =
        "Entre com Google para apagar a conta. Sem login, use “Apagar meus dados deste aparelho”.";
      return;
    }
    campo.value = "";
    confirmar.disabled = true;
    msg.textContent = "";
    if (typeof dialogo.showModal === "function") dialogo.showModal();
  });
  campo.addEventListener("input", () => {
    confirmar.disabled = campo.value.trim().toUpperCase() !== "APAGAR";
  });
  document.getElementById("apagar-conta-cancelar")
    .addEventListener("click", () => dialogo.close());
  form.addEventListener("submit", async evento => {
    evento.preventDefault();
    if (campo.value.trim().toUpperCase() !== "APAGAR") return;
    confirmar.disabled = true;
    msg.textContent = "Apagando sua conta…";
    try {
      await renovarSessaoSePreciso();
      await retirarMinhasFotos();
      await chamarBackend("/rest/v1/rpc/delete_my_account", {
        metodo: "POST", autenticado: true, corpo: {}
      });
    } catch (e) {
      const texto = String((e && (e.detalhe || e.message)) || "");
      msg.textContent = texto.includes("administrador_unico")
        ? "Esta é a única conta administradora do aplicativo, então ela não pode ser apagada por aqui — o app ficaria sem dono."
        : "Não consegui apagar agora. Confere a conexão, entra de novo com Google e tenta outra vez. Nada foi apagado nesta tentativa.";
      confirmar.disabled = false;
      return;
    }
    dialogo.close();
    document.getElementById("apagar-dados").click();
    const aviso = document.getElementById("privacidade-msg");
    if (aviso) aviso.textContent =
      "Conta apagada no servidor e dados limpos deste aparelho. Obrigado por ter usado o Conecta Uruguaiana.";
    if (typeof carregarDadosReais === "function") carregarDadosReais();
  });
})();

/* --- Faixa etária: idade mínima 14 anos ---
   Só a faixa é guardada neste aparelho (14-17 ou 18+), nunca a data de
   nascimento. Menor de 14 não cria conta. Adolescente (14-17) precisa da
   ciência do responsável; empresa só com 18+. A declaração é uma barreira
   inicial honesta, não uma verificação documental de idade. */
let googleLigado = false;
function faixaSelecionada() {
  const marcado = document.querySelector('input[name="faixa-etaria"]:checked');
  return marcado ? marcado.value : null;
}
function problemaFaixaEtaria(tipoConta) {
  const faixa = faixaSelecionada() || estado.faixa;
  if (!faixa) return "Declare sua faixa etária. Idade mínima: 14 anos.";
  if (faixa === "menor14") return "O Conecta Uruguaiana é para quem tem 14 anos ou mais, então não dá para criar conta agora.";
  if (tipoConta === "empresa" && faixa !== "18+")
    return "Conta de empresa só para quem tem 18 anos ou mais e pode falar pelo estabelecimento.";
  if (faixa === "18+") {
    const caixa18 = document.getElementById("maior18-confirmo");
    if (!estado.idadeConfirmadaEm && !(caixa18 && caixa18.checked))
      return "Confirme a declaração de maioridade para continuar.";
  }
  if (faixa === "14-17") {
    const caixa = document.getElementById("responsavel-ciencia");
    if (!estado.responsavel && !(caixa && caixa.checked))
      return "Confirme que seu responsável sabe e acompanha seu uso.";
  }
  return "";
}
function atualizarFaixaEtaria() {
  const faixa = faixaSelecionada();
  const caixaResp = document.getElementById("responsavel-caixa");
  const caixa18 = document.getElementById("maior18-caixa");
  const msg = document.getElementById("idade-msg");
  if (caixaResp) caixaResp.hidden = faixa !== "14-17";
  if (caixa18) caixa18.hidden = faixa !== "18+";
  if (faixa === "14-17" || faixa === "18+") {
    const anterior = estado.faixa;
    estado.faixa = faixa;
    const caixa = document.getElementById("responsavel-ciencia");
    estado.responsavel = faixa === "18+" ? false : !!(caixa && caixa.checked);
    const confirmo = document.getElementById("maior18-confirmo");
    if (faixa === "18+" && confirmo && confirmo.checked) {
      if (!estado.idadeConfirmadaEm || anterior !== "18+")
        estado.idadeConfirmadaEm = new Date().toISOString().slice(0, 10);
    } else if (faixa !== "18+" || (confirmo && !confirmo.checked)) {
      estado.idadeConfirmadaEm = null;
    }
    salvarEstado(estado);
  }
  if (msg) {
    if (faixa === "menor14") msg.textContent = "O aplicativo é para 14 anos ou mais: não dá para criar conta agora. Volta quando fizer 14 anos.";
    else if (faixa === "14-17") msg.textContent = "Conta de adolescente: conteúdo 16+/18+ (bebida, noite adulta e madrugada) fica escondido para ti, e não há contato privado com adultos no aplicativo.";
    else if (faixa === "18+") msg.textContent = estado.idadeConfirmadaEm
      ? "Maioridade declarada e confirmada. Conteúdo 18+ liberado para ti."
      : "Confirme a declaração acima para liberar o conteúdo 18+.";
    else msg.textContent = "";
  }
  desenharTudo();
  atualizarBotaoLogin();
}
function atualizarBotaoLogin() {
  const botao = document.getElementById("login-google");
  if (!botao || sessaoAtual) return;
  if (!googleLigado) return;
  const problema = problemaFaixaEtaria(tipoContaEscolhido());
  botao.disabled = !!problema;
  botao.textContent = "Continuar com Google";
  const msg = document.getElementById("login-msg");
  if (msg && !sessaoAtual) msg.textContent = problema ||
    "Login com Google ligado. Nesta etapa de teste, só contas autorizadas entram.";
}
function prepararFaixaEtaria() {
  document.querySelectorAll('input[name="faixa-etaria"]').forEach(radio => {
    if (estado.faixa && radio.value === estado.faixa) radio.checked = true;
    radio.addEventListener("change", atualizarFaixaEtaria);
  });
  const caixa = document.getElementById("responsavel-ciencia");
  if (caixa) {
    caixa.checked = estado.responsavel === true;
    caixa.addEventListener("change", atualizarFaixaEtaria);
  }
  const caixaResp = document.getElementById("responsavel-caixa");
  if (caixaResp) caixaResp.hidden = estado.faixa !== "14-17";
  const caixa18 = document.getElementById("maior18-caixa");
  if (caixa18) caixa18.hidden = estado.faixa !== "18+";
  const confirmo = document.getElementById("maior18-confirmo");
  if (confirmo) {
    confirmo.checked = !!estado.idadeConfirmadaEm;
    confirmo.addEventListener("change", atualizarFaixaEtaria);
  }
  document.querySelectorAll(".filtro-conta").forEach(botao =>
    botao.addEventListener("click", () => setTimeout(atualizarBotaoLogin, 0)));
}
prepararFaixaEtaria();

/* Backend Supabase Auth (Google) + página de administrador.
   Sem SDK externo para manter a CSP fechada: chamadas REST diretas ao
   projeto, só com URL + chave publishable. Login OAuth com PKCE (verificador
   guardado só na sessão do navegador), sessão validada antes de usar e
   renovada pelo refresh token. Nenhuma permissão é decidida no aparelho:
   perfil, am_i_admin() e ações admin_* são conferidos no servidor (RLS). */
const BACKEND = (() => {
  const c = window.BORA_BACKEND || {};
  const ok = typeof c.supabaseUrl === "string" &&
    /^https:\/\/[a-z0-9]+\.supabase\.co$/.test(c.supabaseUrl) &&
    typeof c.supabaseAnonKey === "string" && c.supabaseAnonKey.length > 20;
  return ok ? { url: c.supabaseUrl, chave: c.supabaseAnonKey } : null;
})();
const CHAVE_SESSAO = "bora-uruguaiana-sessao-v1";
const CHAVE_PKCE = "bora-uruguaiana-pkce";
const CHAVE_TIPO_CONTA = "bora-uruguaiana-tipo-conta";
const URL_RETORNO_LOGIN = "https://vm79324-glitch.github.io/Role11/";
let sessaoAtual = null;
let perfilAtual = null;
let souAdmin = false;

function sessaoSegura(bruta) {
  if (!bruta || typeof bruta !== "object") return null;
  const access = typeof bruta.access_token === "string" ? bruta.access_token : "";
  const refresh = typeof bruta.refresh_token === "string" ? bruta.refresh_token : "";
  const expira = Number(bruta.expires_at);
  if (access.length < 20 || access.length > 5000 || refresh.length < 10 || refresh.length > 5000) return null;
  if (!Number.isFinite(expira) || expira <= 0) return null;
  const usuario = bruta.user && typeof bruta.user === "object" ? bruta.user : {};
  const meta = usuario.user_metadata && typeof usuario.user_metadata === "object" ? usuario.user_metadata : {};
  return {
    access_token: access,
    refresh_token: refresh,
    expires_at: Math.floor(expira),
    user: {
      id: /^[0-9a-f-]{36}$/i.test(String(usuario.id || "")) ? String(usuario.id) : "",
      email: textoLimpo(String(usuario.email || ""), 120),
      nome: textoLimpo(String(meta.full_name || meta.name || ""), 80)
    }
  };
}
function guardarSessao(sessao) {
  sessaoAtual = sessaoSegura(sessao);
  try {
    if (sessaoAtual) localStorage.setItem(CHAVE_SESSAO, JSON.stringify(sessaoAtual));
    else localStorage.removeItem(CHAVE_SESSAO);
  } catch (e) { /* sem armazenamento */ }
  return sessaoAtual;
}
function lerSessao() {
  try { return sessaoSegura(JSON.parse(localStorage.getItem(CHAVE_SESSAO))); }
  catch (e) { return null; }
}
function encerrarSessaoLocal() {
  sessaoAtual = null; perfilAtual = null; souAdmin = false;
  minhasFotosResumo = { total: 0, pendentes: 0, aprovadas: 0 };
  try {
    localStorage.removeItem(CHAVE_SESSAO);
    sessionStorage.removeItem(CHAVE_PKCE);
  } catch (e) { /* sem armazenamento */ }
  const secaoAdmin = document.getElementById("admin");
  if (secaoAdmin) secaoAdmin.hidden = true;
  const secaoFotos = document.getElementById("minhas-fotos");
  if (secaoFotos) secaoFotos.hidden = true;
}

/* Limites anti-spam do servidor (SQL 15): mensagem clara em português. */
function mensagemLimite(e) {
  const d = (e && e.detalhe) || "";
  if (d.includes("limite_denuncias_hora")) return "Muitas denúncias em pouco tempo. Espera um pouco e tenta de novo — em risco imediato, liga 190 ou Disque 100.";
  if (d.includes("limite_denuncias_dia")) return "Limite diário de denúncias atingido. Risco imediato: 190 ou Disque 100.";
  if (d.includes("limite_interesses")) return "Muitas marcações em pouco tempo. Espera um instante e tenta de novo.";
  if (d.includes("limite_roles_dia")) return "Limite diário de anúncios atingido. Tente amanhã.";
  if (d.includes("limite_empresas_dia")) return "Limite diário de empresas atingido. Tente amanhã.";
  if (d.includes("limite_interesse_empresa")) return "Muitos cadastros de interesse em pouco tempo. Tente mais tarde.";
  if (d.includes("interesse_ja_pendente")) return "Esta empresa já tem um cadastro aguardando contato.";
  if (d.includes("somente_18")) return "Cadastro de empresa somente para responsável maior de 18 anos, com faixa etária declarada na Conta.";
  if (d.includes("login_obrigatorio")) return "Entre com Google na seção Conta para enviar o interesse.";
  if (d.includes("limite_avaliacoes")) return "Muitas avaliações em pouco tempo. Tente mais tarde.";
  if (d.includes("comentario_com_contato")) return "Retire link, e-mail ou telefone do comentário.";
  if (d.includes("idade_nao_declarada")) return "Declare sua faixa etária na seção Conta para avaliar.";
  if (d.includes("local_indisponivel")) return "Este local não está disponível para avaliação.";
  if (d.includes("conta_bloqueada")) return "Sua conta está bloqueada e não pode avaliar.";
  if (d.includes("foto_somente_18")) return "Enviar foto é somente para maiores de 18 anos.";
  if (d.includes("limite_fotos")) return "Muitas fotos em pouco tempo ou pendentes. Aguarde a revisão.";
  if (d.includes("foto_ja_pendente")) return "Você já tem uma foto deste local aguardando aprovação.";
  if (d.includes("credito_invalido")) return "Crédito inválido: sem link, e-mail ou telefone.";
  if (d.includes("local_indisponivel")) return "Este local não está disponível para foto.";
  return "";
}
async function chamarBackend(caminho, opcoes) {
  if (!BACKEND) throw new Error("backend-nao-configurado");
  const opts = opcoes || {};
  const cabecalhos = { apikey: BACKEND.chave };
  if (opts.corpo !== undefined) cabecalhos["Content-Type"] = "application/json";
  if (opts.autenticado && sessaoAtual) cabecalhos.Authorization = "Bearer " + sessaoAtual.access_token;
  if (opts.prefer) cabecalhos.Prefer = opts.prefer;
  const resposta = await fetch(BACKEND.url + caminho, {
    method: opts.metodo || "GET",
    headers: cabecalhos,
    body: opts.corpo !== undefined ? JSON.stringify(opts.corpo) : undefined,
    credentials: "omit",
    referrerPolicy: "no-referrer"
  });
  const texto = await resposta.text();
  let dados = null;
  try { dados = texto ? JSON.parse(texto) : null; } catch (e) { dados = null; }
  if (!resposta.ok) {
    const erro = new Error("backend-" + resposta.status);
    erro.status = resposta.status;
    erro.codigo = dados && (dados.code || dados.error_code || dados.error) ? String(dados.code || dados.error_code || dados.error) : "";
    erro.detalhe = dados && dados.message ? String(dados.message) : "";
    throw erro;
  }
  return dados;
}
function tabelaAusente(erro) {
  return erro && (erro.codigo === "PGRST205" || erro.codigo === "PGRST202" ||
    erro.codigo === "42P01" || erro.codigo === "42883");
}
function base64Url(bytes) {
  let binario = "";
  bytes.forEach(b => { binario += String.fromCharCode(b); });
  return btoa(binario).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
async function gerarPkce() {
  const aleatorio = new Uint8Array(48);
  crypto.getRandomValues(aleatorio);
  const verificador = base64Url(aleatorio);
  const resumo = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(verificador));
  return { verificador, desafio: base64Url(new Uint8Array(resumo)) };
}
function tipoContaEscolhido() {
  const ativo = document.querySelector(".filtro-conta.ativo");
  return ativo && ativo.dataset.conta === "empresa" ? "empresa" : "pf";
}
async function entrarComGoogle() {
  const msg = document.getElementById("login-msg");
  if (!BACKEND) return;
  const problema = problemaFaixaEtaria(tipoContaEscolhido());
  if (problema) { if (msg) msg.textContent = problema; return; }
  atualizarFaixaEtaria();
  try {
    const pkce = await gerarPkce();
    sessionStorage.setItem(CHAVE_PKCE, pkce.verificador);
    localStorage.setItem(CHAVE_TIPO_CONTA, tipoContaEscolhido());
    /* Só a faixa vai para a próxima etapa (perfil no servidor quando a
       coluna existir); data de nascimento nunca é coletada. */
    localStorage.setItem("bora-uruguaiana-faixa-etaria", estado.faixa || "");
    const parametros = new URLSearchParams({
      provider: "google",
      redirect_to: URL_RETORNO_LOGIN,
      code_challenge: pkce.desafio,
      code_challenge_method: "s256"
    });
    window.location.assign(BACKEND.url + "/auth/v1/authorize?" + parametros.toString());
  } catch (e) {
    if (msg) msg.textContent = "Não foi possível iniciar o login com Google. Tente novamente.";
  }
}
async function trocarCodigoPorSessao(codigo) {
  const verificador = sessionStorage.getItem(CHAVE_PKCE) || "";
  sessionStorage.removeItem(CHAVE_PKCE);
  if (!verificador) throw new Error("pkce-ausente");
  const dados = await chamarBackend("/auth/v1/token?grant_type=pkce", {
    metodo: "POST",
    corpo: { auth_code: codigo, code_verifier: verificador }
  });
  return guardarSessao(dados);
}
async function renovarSessaoSePreciso() {
  if (!sessaoAtual) return null;
  const agora = Math.floor(Date.now() / 1000);
  if (sessaoAtual.expires_at > agora + 60) return sessaoAtual;
  const dados = await chamarBackend("/auth/v1/token?grant_type=refresh_token", {
    metodo: "POST",
    corpo: { refresh_token: sessaoAtual.refresh_token }
  });
  return guardarSessao(dados);
}
async function carregarPerfil() {
  perfilAtual = null;
  if (!sessaoAtual || !sessaoAtual.user.id) return null;
  const linhas = await chamarBackend(
    "/rest/v1/profiles?id=eq." + encodeURIComponent(sessaoAtual.user.id) +
    "&select=id,account_type,display_name,status,age_band,age_method&limit=1",
    { autenticado: true });
  if (Array.isArray(linhas) && linhas.length) {
    perfilAtual = linhas[0];
    /* A faixa do servidor manda: se lá consta adolescente, o aparelho não
       libera 18+ só trocando o botão local. A menor idade vence. */
    if (perfilAtual.age_band === "14-17" && estado.faixa === "18+") {
      estado.faixa = "14-17";
      estado.idadeConfirmadaEm = null;
      salvarEstado(estado);
      document.querySelectorAll('input[name="faixa-etaria"]').forEach(r => {
        r.checked = r.value === "14-17";
      });
      const caixa18 = document.getElementById("maior18-caixa");
      if (caixa18) caixa18.hidden = true;
      const caixaResp = document.getElementById("responsavel-caixa");
      if (caixaResp) caixaResp.hidden = false;
      desenharTudo();
    }
    return perfilAtual;
  }
  /* Se o gatilho do servidor ainda não criou, cria o perfil mínimo com o
     tipo escolhido antes do login. O servidor continua mandando nas regras. */
  let tipo = "pf";
  try { tipo = localStorage.getItem(CHAVE_TIPO_CONTA) === "empresa" ? "empresa" : "pf"; } catch (e) { /* padrão pf */ }
  const criado = await chamarBackend("/rest/v1/profiles", {
    metodo: "POST",
    autenticado: true,
    prefer: "return=representation",
    corpo: { id: sessaoAtual.user.id, account_type: tipo, display_name: sessaoAtual.user.nome }
  });
  perfilAtual = Array.isArray(criado) && criado.length ? criado[0] : null;
  return perfilAtual;
}
function atualizarBotaoContaTopo() {
  const topo = document.getElementById("botao-conta-topo");
  if (!topo) return;
  if (sessaoAtual) {
    const primeiroNome = textoLimpo(String(sessaoAtual.user.nome || "").split(/\s+/)[0], 24);
    topo.textContent = primeiroNome || "Minha conta";
    topo.setAttribute("aria-label", "Minha conta" + (primeiroNome ? ": " + primeiroNome : ""));
  } else {
    topo.textContent = "Entrar";
    topo.setAttribute("aria-label", "Entrar ou criar conta");
  }
}
function mostrarSessao(textoPerfil) {
  const caixa = document.getElementById("sessao-google");
  const botao = document.getElementById("login-google");
  atualizarBotaoContaTopo();
  if (!caixa || !botao) return;
  if (sessaoAtual) {
    caixa.hidden = false;
    botao.hidden = true;
    document.getElementById("sessao-nome").textContent =
      sessaoAtual.user.nome || "Conta Google conectada";
    /* E-mail mascarado por padrão: só aparece após toque da pessoa. */
    const campoEmail = document.getElementById("sessao-email");
    campoEmail.textContent = emailMascarado(sessaoAtual.user.email);
    campoEmail.dataset.visivel = "";
    const alternar = document.getElementById("sessao-email-alternar");
    if (alternar) {
      alternar.textContent = "Mostrar e-mail";
      alternar.setAttribute("aria-pressed", "false");
    }
    document.getElementById("sessao-perfil").textContent = textoPerfil || "";
  } else {
    caixa.hidden = true;
    botao.hidden = false;
  }
  desenharMinhaConta();
}
const botaoAlternarEmail = document.getElementById("sessao-email-alternar");
if (botaoAlternarEmail) botaoAlternarEmail.addEventListener("click", () => {
  const campoEmail = document.getElementById("sessao-email");
  if (!campoEmail || !sessaoAtual) return;
  const mostrar = !campoEmail.dataset.visivel;
  campoEmail.dataset.visivel = mostrar ? "1" : "";
  campoEmail.textContent = mostrar
    ? sessaoAtual.user.email : emailMascarado(sessaoAtual.user.email);
  botaoAlternarEmail.textContent = mostrar ? "Ocultar e-mail" : "Mostrar e-mail";
  botaoAlternarEmail.setAttribute("aria-pressed", mostrar ? "true" : "false");
});
async function sairDaConta() {
  const msg = document.getElementById("login-msg");
  try {
    if (sessaoAtual) {
      await chamarBackend("/auth/v1/logout", { metodo: "POST", autenticado: true, corpo: {} });
    }
  } catch (e) { /* encerra local mesmo se a rede falhar */ }
  encerrarSessaoLocal();
  marcasReais = {};
  dadosReais.minhasAvaliacoes = {};
  mostrarSessao("");
  atualizarBotaoLogin();
  desenharTudo();
  carregarDadosReais();
  if (msg) msg.textContent = "Tu saiu da conta neste aparelho.";
}

/* --- Página do administrador (só com confirmação do servidor) --- */
function itemAdmin(titulo, detalhe, botoes) {
  return `<article class="cartao"><h4>${escapar(titulo)}</h4>` +
    `<p class="meta">${escapar(detalhe)}</p>` +
    (botoes ? `<div class="acoes">${botoes}</div>` : "") + `</article>`;
}
function botaoAdmin(acao, id, rotulo) {
  const classe = /aprovar|ativar|resolver|desbloquear/.test(acao) ? "admin-aprovar"
    : /recusar|descartar|desativar|remover|bloquear/.test(acao) ? "admin-recusar" : "";
  return `<button type="button" class="${classe}" data-admin-acao="${escapar(acao)}" data-admin-id="${escapar(id)}">${escapar(rotulo)}</button>`;
}
/* Fila única do administrador: reúne só o que espera decisão, na ordem
   de urgência. Os dados vêm das mesmas listas conferidas no servidor;
   aqui não entra nome de autor nem contato. O histórico curto fica só
   neste aparelho, sem título nem dado pessoal. */
let dadosAdmin = {};
let filtroFilaAdmin = "tudo";
let buscaFilaAdmin = "";
const CHAVE_HISTORICO_ADMIN = "conecta-admin-historico";
const ROTULOS_FILA_ADMIN = { denuncias: "Denúncias", eventos: "Eventos",
  avaliacoes: "Avaliações", fotos: "Fotos", empresas: "Empresas" };
function semAcentoAdmin(texto) {
  return String(texto || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
}
function historicoAdmin() {
  try {
    const lista = JSON.parse(localStorage.getItem(CHAVE_HISTORICO_ADMIN) || "[]");
    return Array.isArray(lista) ? lista.filter(i => i && i.texto && i.em).slice(0, 8) : [];
  } catch (e) { return []; }
}
function registrarDecisaoAdmin(acao) {
  const textos = {
    "denuncia-resolver": "Denúncia resolvida", "denuncia-descartar": "Denúncia descartada",
    "candidato-aprovar": "Evento oficial aprovado", "candidato-recusar": "Evento oficial recusado",
    "avaliacao-aprovar": "Avaliação aprovada", "avaliacao-recusar": "Avaliação não aprovada",
    "foto-aprovar": "Foto aprovada", "foto-recusar": "Foto não aprovada",
    "interesse-contato": { rpc: "admin_review_business_lead",
    corpo: id => ({ p_id: id, p_status: "contacted" }),
    confirmar: "Marcar contato feito? A empresa não será publicada por isso." },
  "interesse-recusar": { rpc: "admin_review_business_lead",
    corpo: id => ({ p_id: id, p_status: "rejected" }),
    confirmar: "Recusar este interesse? Use para spam ou cadastro falso." },
  "interesse-excluir": { rpc: "admin_review_business_lead",
    corpo: id => ({ p_id: id, p_status: "deleted" }),
    confirmar: "Excluir este cadastro e o contato guardado? Isso não tem volta." },
  "empresa-aprovar": "Empresa aprovada", "empresa-recusar": "Empresa recusada",
    "empresa-ativar": "Empresa ativada para o público",
    "interesse-contato": "Interesse de empresa contatado",
    "interesse-recusar": "Interesse de empresa recusado",
    "interesse-excluir": "Interesse de empresa excluído",
    "empresa-desativar": "Empresa ocultada do público",
    "bloquear": "Usuário bloqueado", "desbloquear": "Usuário desbloqueado",
    "evento-remover": "Encontro removido"
  };
  if (!textos[acao]) return;
  try {
    const lista = [{ texto: textos[acao], em: new Date().toISOString() },
      ...historicoAdmin()].slice(0, 8);
    localStorage.setItem(CHAVE_HISTORICO_ADMIN, JSON.stringify(lista));
  } catch (e) { /* sem armazenamento */ }
  desenharHistoricoAdmin();
}
function desenharHistoricoAdmin() {
  const elemento = document.getElementById("admin-historico");
  if (!elemento) return;
  const lista = historicoAdmin();
  elemento.innerHTML = lista.length ? "<ul class=\"admin-historico\">" + lista.map(i =>
    `<li>${escapar(i.texto)} <span class="meta">· ${escapar(new Date(i.em).toLocaleString("pt-BR", { day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" }))}</span></li>`
  ).join("") + "</ul>"
    : "<p class='meta'>Nenhuma decisão registrada neste aparelho ainda.</p>";
}
function itensFilaAdmin() {
  const itens = [];
  const add = (tipo, prioridade, titulo, detalhe, botoes, extra) =>
    itens.push({ tipo, prioridade, titulo, detalhe, botoes, extra: extra || "",
      busca: semAcentoAdmin([ROTULOS_FILA_ADMIN[tipo], titulo, detalhe].join(" ")) });
  (dadosAdmin["admin-denuncias"] || []).slice()
    .sort((a, b) => (b.reason === "abuso_menor") - (a.reason === "abuso_menor"))
    .forEach(d => add("denuncias", d.reason === "abuso_menor" ? 0 : 1,
      (d.reason === "abuso_menor" ? "PRIORIDADE MÁXIMA — " : "") +
        (MOTIVOS_DENUNCIA[d.reason] || "Denúncia"),
      [d.target_type, d.details || "sem detalhes"].filter(Boolean).join(" · "),
      botaoAdmin("denuncia-resolver", d.id, "Resolver") +
      botaoAdmin("denuncia-descartar", d.id, "Descartar")));
  (dadosAdmin["admin-candidatos"] || []).forEach(c => add("eventos", 2,
    c.title || "Evento sem título",
    [c.starts_at ? new Date(c.starts_at).toLocaleString("pt-BR") : "sem data",
     c.location_text, c.age_rating ? c.age_rating + "+" : "Livre",
     "Fonte: " + (c.source_name || "oficial")].filter(Boolean).join(" · "),
    botaoAdmin("candidato-aprovar", c.id, "Aprovar e publicar") +
    botaoAdmin("candidato-recusar", c.id, "Recusar"),
    urlSegura(c.source_url) ? `<p class="meta"><a href="${escapar(urlSegura(c.source_url))}" target="_blank" rel="noopener noreferrer">Conferir na fonte oficial</a></p>` : ""));
  (dadosAdmin["admin-avaliacoes"] || []).forEach(a => add("avaliacoes", 3,
    "★".repeat(Math.max(1, Math.min(5, Number(a.rating) || 0))) + " — " + (a.target_name || "Local"),
    [a.comment || "Sem comentário", a.author_age_band].filter(Boolean).join(" · "),
    botaoAdmin("avaliacao-aprovar", a.id, "Aprovar") +
    botaoAdmin("avaliacao-recusar", a.id, "Não aprovar")));
  (dadosAdmin["admin-fotos"] || []).forEach(f => add("fotos", 4,
    "Foto — " + (f.target_name || "Local"),
    "Crédito: " + (f.credit || "não informado") + " · autorização declarada",
    botaoAdmin("foto-aprovar", f.id, "Aprovar foto") +
    botaoAdmin("foto-recusar", f.id, "Não aprovar"),
    `<img class="admin-foto-img" data-foto-pendente="${escapar(f.storage_path)}" alt="Foto enviada de ${escapar(f.target_name || "local")}">`));
  (dadosAdmin["admin-interesses"] || []).forEach(e => add("empresas", 5,
    e.business_name || "Empresa sem nome",
    ["Interesse — sem cobrança", e.responsible_name, e.category, e.neighborhood,
     "Plano: " + (e.plan_interest || "ainda não sei"),
     e.contact_phone, e.contact_email].filter(Boolean).join(" · "),
    botaoAdmin("interesse-contato", e.id, "Contato feito") +
    botaoAdmin("interesse-recusar", e.id, "Recusar") +
    botaoAdmin("interesse-excluir", e.id, "Excluir dado")));
  (dadosAdmin["admin-empresas"] || []).forEach(e => add("empresas", 5,
    e.name || "Empresa sem nome",
    ["Empresa nova", e.category, e.neighborhood].filter(Boolean).join(" · "),
    botaoAdmin("empresa-aprovar", e.id, "Aprovar") +
    botaoAdmin("empresa-recusar", e.id, "Recusar")));
  (dadosAdmin["admin-contratos"] || [])
    .filter(e => e.status === "approved" && !e.public_visible)
    .forEach(e => add("empresas", 6, e.name || "Empresa sem nome",
      ["Oculta — aguardando contrato", e.category, e.neighborhood].filter(Boolean).join(" · "),
      botaoAdmin("empresa-ativar", e.id, "Ativar após contrato")));
  return itens.sort((a, b) => a.prioridade - b.prioridade);
}
function desenharFilaAdmin() {
  const elemento = document.getElementById("admin-fila");
  const resumo = document.getElementById("admin-fila-resumo");
  if (!elemento) return;
  const itens = itensFilaAdmin();
  const contagens = { tudo: itens.length };
  Object.keys(ROTULOS_FILA_ADMIN).forEach(tipo =>
    contagens[tipo] = itens.filter(i => i.tipo === tipo).length);
  document.querySelectorAll("[data-admin-filtro]").forEach(botao => {
    const tipo = botao.dataset.adminFiltro;
    const rotulo = tipo === "tudo" ? "Tudo" : ROTULOS_FILA_ADMIN[tipo];
    botao.textContent = rotulo + " (" + (contagens[tipo] || 0) + ")";
    botao.classList.toggle("ativo", filtroFilaAdmin === tipo);
    botao.setAttribute("aria-pressed", filtroFilaAdmin === tipo ? "true" : "false");
  });
  if (resumo) resumo.textContent = itens.length
    ? itens.length + (itens.length === 1 ? " item esperando" : " itens esperando") +
      " a tua decisão. Denúncia de menor vem primeiro."
    : "Nada esperando aprovação agora. 🎉";
  const termo = semAcentoAdmin(buscaFilaAdmin.trim());
  const visiveis = itens.filter(i =>
    (filtroFilaAdmin === "tudo" || i.tipo === filtroFilaAdmin) &&
    (!termo || i.busca.includes(termo)));
  elemento.innerHTML = visiveis.length ? visiveis.map(i =>
    `<article class="cartao admin-fila-item"><p class="meta admin-fila-tipo">${escapar(ROTULOS_FILA_ADMIN[i.tipo])}</p>` +
    `<h4>${escapar(i.titulo)}</h4>${i.extra}<p class="meta">${escapar(i.detalhe)}</p>` +
    `<div class="acoes">${i.botoes}</div></article>`).join("")
    : "<p class='meta'>" + (itens.length
      ? "Nada nesta busca ou filtro." : "Fila vazia. Bom trabalho!") + "</p>";
  desenharHistoricoAdmin();
  mostrarFotosPendentesAdmin();
}
document.addEventListener("click", evento => {
  const botao = evento.target.closest("[data-admin-filtro]");
  if (!botao) return;
  filtroFilaAdmin = botao.dataset.adminFiltro;
  desenharFilaAdmin();
});
document.addEventListener("input", evento => {
  if (evento.target.id !== "admin-busca") return;
  buscaFilaAdmin = evento.target.value;
  desenharFilaAdmin();
});
/* Cada lista do administrador carrega separada: se uma falhar (por exemplo,
   uma tabela ainda sendo aplicada no servidor), as outras continuam na tela
   e só a lista com problema mostra o aviso. */
const SECOES_ADMIN = [
  { id: "admin-usuarios", nome: "usuários",
    caminho: "/rest/v1/profiles?select=id,display_name,account_type,status,created_at&order=created_at.desc&limit=50",
    vazio: "Nenhum usuário ainda.",
    desenhar: usuarios => usuarios.map(u =>
      itemAdmin(u.display_name || "Sem nome",
        (u.account_type === "empresa" ? "Empresa" : "Pessoa física") + " · " +
          (u.status === "blocked" ? "bloqueado" : "ativo"),
        u.id === sessaoAtual.user.id ? "" :
          (u.status === "blocked" ? botaoAdmin("desbloquear", u.id, "Desbloquear")
                                  : botaoAdmin("bloquear", u.id, "Bloquear")))
    ).join("") },
  { id: "admin-denuncias", nome: "denúncias",
    caminho: "/rest/v1/reports?select=id,target_type,target_id,reason,details,status,created_at&status=in.(open,reviewing)&order=created_at.desc&limit=50",
    vazio: "Nenhuma denúncia aberta.",
    desenhar: denuncias => denuncias.slice()
      .sort((a, b) => (b.reason === "abuso_menor") - (a.reason === "abuso_menor"))
      .map(d =>
      itemAdmin("Denúncia: " + (MOTIVOS_DENUNCIA[d.reason] || d.reason || "sem motivo") +
          (d.reason === "abuso_menor" ? " — PRIORIDADE MÁXIMA" : ""),
        [d.target_type, d.target_id, d.details || "sem detalhes", d.status].filter(Boolean).join(" · "),
        botaoAdmin("denuncia-resolver", d.id, "Resolver") +
        botaoAdmin("denuncia-descartar", d.id, "Descartar"))
    ).join("") },
  { id: "admin-interesses", nome: "interesse de empresas", rpc: "admin_pending_business_leads",
    vazio: "Nenhum interesse de empresa aguardando contato.",
    desenhar: interesses => interesses.map(e =>
      itemAdmin(e.business_name || "Empresa sem nome",
        [e.responsible_name, e.category, e.neighborhood,
         "Plano: " + (e.plan_interest || "ainda não sei"),
         e.contact_phone, e.contact_email,
         e.created_at ? new Date(e.created_at).toLocaleString("pt-BR") : ""]
          .filter(Boolean).join(" · "),
        botaoAdmin("interesse-contato", e.id, "Contato feito") +
        botaoAdmin("interesse-recusar", e.id, "Recusar") +
        botaoAdmin("interesse-excluir", e.id, "Excluir dado"))
    ).join("") },
  { id: "admin-empresas", nome: "empresas pendentes",
    caminho: "/rest/v1/businesses?select=id,name,category,neighborhood,status,created_at&status=eq.pending&order=created_at.desc&limit=50",
    vazio: "Nenhuma empresa pendente.",
    desenhar: empresas => empresas.map(e =>
      itemAdmin(e.name || "Empresa sem nome",
        [e.category, e.neighborhood].filter(Boolean).join(" · ") || "aguardando revisão",
        botaoAdmin("empresa-aprovar", e.id, "Aprovar") +
        botaoAdmin("empresa-recusar", e.id, "Recusar"))
    ).join("") },
  { id: "admin-contratos", nome: "empresas e contratos",
    caminho: "/rest/v1/businesses?select=id,name,category,neighborhood,status,public_visible&order=name.asc&limit=100",
    vazio: "Nenhuma empresa cadastrada.",
    desenhar: empresas => empresas.map(e =>
      itemAdmin(e.name || "Empresa sem nome",
        [e.category, e.neighborhood, e.status,
         e.public_visible ? "visível ao público" : "Oculto — aguardando contrato"]
          .filter(Boolean).join(" · "),
        e.public_visible
          ? botaoAdmin("empresa-desativar", e.id, "Desativar")
          : botaoAdmin("empresa-ativar", e.id, "Ativar para o público"))
    ).join("") },
  { id: "admin-avaliacoes", nome: "avaliações pendentes", rpc: "admin_pending_reviews",
    vazio: "Nenhuma avaliação aguardando aprovação.",
    desenhar: avaliacoes => avaliacoes.map(a =>
      itemAdmin("★".repeat(Math.max(1, Math.min(5, Number(a.rating) || 0))) + " — " + (a.target_name || "Local"),
        [a.comment || "Sem comentário", a.author_name, a.author_age_band].filter(Boolean).join(" · "),
        botaoAdmin("avaliacao-aprovar", a.id, "Aprovar") +
        botaoAdmin("avaliacao-recusar", a.id, "Não aprovar"))
    ).join("") },
  { id: "admin-fotos", nome: "fotos pendentes", rpc: "admin_pending_photos",
    vazio: "Nenhuma foto aguardando aprovação.",
    desenhar: fotos => fotos.map(f =>
      `<article class="cartao"><h4>${escapar(f.target_name || "Local")}</h4>` +
      `<img class="admin-foto-img" data-foto-pendente="${escapar(f.storage_path)}" alt="Foto enviada de ${escapar(f.target_name || "local")}">` +
      `<p class="meta">Crédito: ${escapar(f.credit || "")} · ${escapar(f.author_name || "")} · ${escapar(f.author_age_band || "")}</p>` +
      `<p class="meta">Autorização e ausência de menor declaradas por quem enviou.</p>` +
      `<div class="acoes">${botaoAdmin("foto-aprovar", f.id, "Aprovar foto")}` +
      `${botaoAdmin("foto-recusar", f.id, "Não aprovar")}</div></article>`
    ).join("") },
  { id: "admin-candidatos", nome: "eventos de fontes oficiais", rpc: "admin_pending_event_candidates",
    vazio: "Nenhum candidato aguardando aprovação.",
    desenhar: candidatos => candidatos.map(c =>
      `<article class="cartao"><h4>${escapar(c.title || "Evento sem título")}</h4>` +
      `<p class="meta">${escapar([c.starts_at ? new Date(c.starts_at).toLocaleString("pt-BR") : "sem data", c.location_text, (c.age_rating ? c.age_rating + "+" : "Livre")].filter(Boolean).join(" · "))}</p>` +
      `<p class="meta">${escapar(c.summary || "")}</p>` +
      `<p class="meta">Fonte: <a href="${escapar(urlSegura(c.source_url) || "#")}" target="_blank" rel="noopener noreferrer">${escapar(c.source_name || "fonte oficial")}</a></p>` +
      `<div class="acoes">${botaoAdmin("candidato-aprovar", c.id, "Aprovar e publicar")}` +
      `${botaoAdmin("candidato-recusar", c.id, "Recusar")}</div></article>`
    ).join("") },
  { id: "admin-estatisticas", nome: "estatísticas", rpc: "admin_card_stats",
    vazio: "Sem estatísticas ainda. Elas começam quando as pessoas virem os cards.",
    desenhar: linhas => linhas.slice(0, 40).map(l =>
      itemAdmin(l.name || "Local",
        [(l.target_kind === "business" ? "Empresa" : "Lugar") +
          (l.public_visible ? "" : " · oculto"),
         "👁 " + Number(l.views || 0) + " visualizações (30 dias)",
         "📞 " + Number(l.calls || 0) + " ligações",
         "🧭 " + Number(l.routes || 0) + " rotas",
         "↗ " + Number(l.shares || 0) + " compartilhamentos",
         "★ " + Number(l.favorites || 0) + " favoritos",
         Number(l.reviews || 0) + " avaliações" +
           (l.rating ? " · nota " + l.rating : "")].join(" · "), "")
    ).join("") },
  { id: "admin-conteudo", nome: "conteúdo",
    caminho: "/rest/v1/events?select=id,title,category,period,location_text,status,starts_at&order=created_at.desc&limit=50",
    vazio: "Nenhum encontro ou evento no servidor ainda.",
    desenhar: eventos => eventos.map(ev =>
      itemAdmin(ev.title || "Encontro sem título",
        [TIPOS[ev.category] || ev.category, PERIODOS[ev.period] || ev.period,
         ev.location_text, ev.status].filter(Boolean).join(" · "),
        ev.status === "removed" ? "" : botaoAdmin("evento-remover", ev.id, "Remover"))
    ).join("") }
];
const RESUMO_ADMIN = [
  ["usuarios", "Usuários"], ["usuarios_bloqueados", "Usuários bloqueados"],
  ["candidatos_pendentes", "Eventos oficiais pendentes"], ["encontros_publicados", "Encontros publicados"],
  ["empresas_ocultas", "Empresas ocultas"], ["empresas_ativas", "Empresas ativas"],
  ["empresas_pendentes", "Empresas pendentes"],
  ["denuncias_abertas", "Denúncias abertas"],
  ["denuncias_prioritarias", "Denúncias prioritárias"],
  ["avaliacoes_pendentes", "Avaliações pendentes"],
  ["avaliacoes_aprovadas", "Avaliações aprovadas"],
  ["fotos_pendentes", "Fotos pendentes"], ["fotos_aprovadas", "Fotos aprovadas"],
  ["favoritos", "Favoritos"], ["interesses", "Interesses marcados"],
  ["banco_mb", "Banco de dados (MB)"]
];
function desenharResumoAdmin(resumo) {
  const elemento = document.getElementById("admin-resumo");
  if (!elemento) return;
  if (!resumo || typeof resumo !== "object") {
    elemento.innerHTML = "<p class='meta'>Resumo indisponível. Tente atualizar.</p>";
    return;
  }
  resumo.banco_mb = Math.round(Number(resumo.banco_bytes || 0) / 1048576);
  elemento.innerHTML = RESUMO_ADMIN.map(([chave, rotulo]) =>
    `<article class="cartao"><h3>${Number(resumo[chave] || 0)}</h3>` +
    `<p class="meta">${escapar(rotulo)}</p></article>`).join("");
}
let carregandoAdmin = false;
async function carregarAdmin() {
  if (!souAdmin || carregandoAdmin) return;
  carregandoAdmin = true;
  const msg = document.getElementById("admin-msg");
  const atualizar = document.getElementById("admin-atualizar");
  if (atualizar) atualizar.disabled = true;
  if (msg) msg.textContent = "Atualizando as listas…";
  try {
    const [resumo, ...resultados] = await Promise.allSettled([
      chamarBackend("/rest/v1/rpc/admin_dashboard_summary",
        { metodo: "POST", autenticado: true, corpo: {} }),
      ...SECOES_ADMIN.map(secao => secao.rpc
        ? chamarBackend("/rest/v1/rpc/" + secao.rpc, { metodo: "POST", autenticado: true, corpo: {} })
        : chamarBackend(secao.caminho, { autenticado: true }))]);
    desenharResumoAdmin(resumo.status === "fulfilled" ? resumo.value : null);
    const falhas = [];
    resultados.forEach((resultado, indice) => {
      const secao = SECOES_ADMIN[indice];
      const elemento = document.getElementById(secao.id);
      if (!elemento) return;
      if (resultado.status === "fulfilled" && Array.isArray(resultado.value)) {
        dadosAdmin[secao.id] = resultado.value;
        elemento.innerHTML = resultado.value.length
          ? secao.desenhar(resultado.value)
          : "<p class='meta'>" + escapar(secao.vazio) + "</p>";
      } else {
        falhas.push(secao.nome);
        elemento.innerHTML = "<p class='meta'>" + escapar(
          resultado.status === "rejected" && tabelaAusente(resultado.reason)
            ? "Lista em preparação. Tente em alguns minutos."
            : "Não foi possível carregar esta lista. Tente atualizar."
        ) + "</p>";
      }
    });
    desenharFilaAdmin();
    mostrarFotosPendentesAdmin();
    if (msg) {
      if (!falhas.length) msg.textContent = "Listas atualizadas do servidor.";
      else if (falhas.length === SECOES_ADMIN.length)
        msg.textContent = "Não foi possível carregar as listas. Verifique sua conexão.";
      else
        msg.textContent = "Atualizei o que deu certo, mas a lista de " +
          falhas.join(", ") + " não carregou. Tente novamente.";
    }
  } finally {
    carregandoAdmin = false;
    if (atualizar) atualizar.disabled = false;
  }
}
const ACOES_ADMIN = {
  "bloquear": { rpc: "admin_block_user", corpo: id => ({ p_user: id, p_reason: null }),
    confirmar: "Bloquear este usuário? Ele não vai poder publicar nem marcar interesse." },
  "desbloquear": { rpc: "admin_unblock_user", corpo: id => ({ p_user: id }),
    confirmar: "Desbloquear este usuário?" },
  "interesse-contato": { rpc: "admin_review_business_lead",
    corpo: id => ({ p_id: id, p_status: "contacted" }),
    confirmar: "Marcar contato feito? A empresa não será publicada por isso." },
  "interesse-recusar": { rpc: "admin_review_business_lead",
    corpo: id => ({ p_id: id, p_status: "rejected" }),
    confirmar: "Recusar este interesse? Use para spam ou cadastro falso." },
  "interesse-excluir": { rpc: "admin_review_business_lead",
    corpo: id => ({ p_id: id, p_status: "deleted" }),
    confirmar: "Excluir este cadastro e o contato guardado? Isso não tem volta." },
  "empresa-aprovar": { rpc: "admin_review_business", corpo: id => ({ p_business: id, p_status: "approved" }),
    confirmar: "Aprovar esta empresa para aparecer no aplicativo?" },
  "empresa-recusar": { rpc: "admin_review_business", corpo: id => ({ p_business: id, p_status: "rejected" }),
    confirmar: "Recusar esta empresa?" },
  "empresa-ativar": { rpc: "admin_set_business_visibility",
    corpo: id => ({ p_business: id, p_visible: true }),
    confirmar: "Ativar esta empresa para o público? Faça isso só depois do contrato fechado." },
  "empresa-desativar": { rpc: "admin_set_business_visibility",
    corpo: id => ({ p_business: id, p_visible: false }),
    confirmar: "Ocultar esta empresa do público? Os dados ficam guardados." },
  "evento-remover": { rpc: "admin_remove_event", corpo: id => ({ p_event: id, p_reason: null }),
    confirmar: "Remover este encontro/evento do aplicativo?" },
  "denuncia-resolver": { rpc: "admin_review_report", corpo: id => ({ p_report: id, p_status: "resolved" }),
    confirmar: "Marcar esta denúncia como resolvida?" },
  "denuncia-descartar": { rpc: "admin_review_report", corpo: id => ({ p_report: id, p_status: "dismissed" }),
    confirmar: "Descartar esta denúncia?" },
  "avaliacao-aprovar": { rpc: "admin_moderate_review", corpo: id => ({ p_review: id, p_status: "approved" }),
    confirmar: "Aprovar esta avaliação? Ela passa a contar na média e o comentário aparece." },
  "avaliacao-recusar": { rpc: "admin_moderate_review", corpo: id => ({ p_review: id, p_status: "rejected" }),
    confirmar: "Não aprovar esta avaliação? Ela não aparece nem conta na média." },
  "candidato-aprovar": { rpc: "admin_review_event_candidate", corpo: id => ({ p_id: id, p_status: "approved" }),
    confirmar: "Publicar este evento? Confira antes data, local e classificação na fonte oficial." },
  "candidato-recusar": { rpc: "admin_review_event_candidate", corpo: id => ({ p_id: id, p_status: "rejected" }),
    confirmar: "Recusar este candidato? Ele não será publicado." }
};
document.addEventListener("click", async evento => {
  const botao = evento.target.closest("[data-admin-acao]");
  if (!botao || !souAdmin) return;
  const id = botao.dataset.adminId;
  if ((botao.dataset.adminAcao === "foto-aprovar" ||
       botao.dataset.adminAcao === "foto-recusar") &&
      /^[0-9a-f-]{36}$/i.test(id || "")) {
    await moderarFotoAdmin(botao, id, botao.dataset.adminAcao === "foto-aprovar");
    return;
  }
  const acao = ACOES_ADMIN[botao.dataset.adminAcao];
  if (!acao || !/^[0-9a-f-]{36}$/i.test(id || "")) return;
  if (!window.confirm(acao.confirmar)) return;
  const msg = document.getElementById("admin-msg");
  botao.disabled = true;
  try {
    await renovarSessaoSePreciso();
    await chamarBackend("/rest/v1/rpc/" + acao.rpc, {
      metodo: "POST", autenticado: true, corpo: acao.corpo(id)
    });
    registrarDecisaoAdmin(botao.dataset.adminAcao);
    if (msg) msg.textContent = "Feito. A ação ficou registrada no servidor.";
    await carregarAdmin();
    carregarDadosReais();
    carregarMinhasAvaliacoes();
  } catch (e) {
    if (msg) msg.textContent = "Ação não aceita pelo servidor. Verifique sua conta de administrador.";
    botao.disabled = false;
  }
});


/* --- Dados reais do servidor (leitura pública + interesse de logado) ---
   Encontros publicados, estabelecimentos aprovados e lugares publicados são
   lidos com a chave pública; as regras do servidor (RLS) decidem o que
   aparece. Sem dado real ou sem conexão, a tela mantém os exemplos
   rotulados — nunca finge que exemplo é real. Classificação etária: usa
   age_rating quando o servidor tiver (SQL 05); antes disso, madrugada e
   bar são tratados como 18+ por proteção. */
function idadeDoServidor(linha, padrao) {
  if (linha && linha.has_alcohol) return 18;
  if (linha && linha.age_rating !== undefined && linha.age_rating !== null)
    return idadeSegura(linha.age_rating);
  return padrao;
}
function instanteDoServidor(valor, fimDoDia) {
  if (!valor) return null;
  const texto = String(valor).trim();
  /* Data sem hora vale no fuso de Uruguaiana: início ao meio-dia (só para
     ordenar e selar) e término no fim daquele dia. */
  const instante = /^\d{4}-\d{2}-\d{2}$/.test(texto)
    ? Date.parse(texto + (fimDoDia ? "T23:59:59-03:00" : "T12:00:00-03:00"))
    : Date.parse(texto);
  return Number.isFinite(instante) ? instante : null;
}
function fimDoDiaUruguaiana(instante) {
  const p = partesDataUruguaiana(instante);
  const data = p.ano + "-" + String(p.mes).padStart(2, "0") + "-" +
    String(p.dia).padStart(2, "0");
  return instanteDoServidor(data, true);
}
function datasDoEncontro(linha) {
  const inicio = instanteDoServidor(linha.starts_at) ||
    instanteDoServidor(linha.date);
  const fim = instanteDoServidor(linha.ends_at, true) ||
    (inicio ? fimDoDiaUruguaiana(inicio) : null);
  return { inicio, fim };
}
function horarioDoServidor(linha) {
  const quando = instanteDoServidor(linha.starts_at);
  if (quando) {
    return new Date(quando).toLocaleString("pt-BR", { weekday: "short", day: "2-digit", month: "2-digit",
      hour: "2-digit", minute: "2-digit", timeZone: "America/Sao_Paulo" });
  }
  if (linha.time) return textoLimpo(String(linha.time), 40);
  const data = instanteDoServidor(linha.date);
  if (data) {
    return new Date(data).toLocaleDateString("pt-BR", { weekday: "short",
      day: "2-digit", month: "2-digit", timeZone: "America/Sao_Paulo" });
  }
  return "Horário a confirmar";
}
async function lerTabelaReal(caminhos) {
  let ultimoErro = null;
  for (const caminho of caminhos) {
    try {
      const dados = await chamarBackend(caminho, { autenticado: !!sessaoAtual });
      if (Array.isArray(dados)) return dados;
    } catch (e) { ultimoErro = e; }
  }
  throw ultimoErro || new Error("sem-dados");
}
function contagensPorId(linhas, campoId) {
  const mapa = {};
  if (!Array.isArray(linhas)) return mapa;
  for (const linha of linhas) {
    const id = idRealSeguro(String(linha[campoId] || ""));
    if (!id) continue;
    mapa[id] = {
      vao: contagemSegura(linha.vou ?? linha.going ?? linha.vao),
      interesse: contagemSegura(linha.interesse ?? linha.interested ?? linha.interests ??
        (linha.vou === undefined && linha.going === undefined
          ? (linha.total ?? linha.count ?? linha.quantidade) : 0))
    };
  }
  return mapa;
}
let carregandoDados = false;
let dadosComErro = false;
function estadoCarregamento(carregando, mensagem, mostrarTentar) {
  ["lista-roles", "estab-dia", "estab-noite", "estab-madrugada",
   "lista-turismo", "lista-arredores"].forEach(id => {
    const el = document.getElementById(id);
    if (el) el.setAttribute("aria-busy", String(carregando));
  });
  const msg = document.getElementById("dados-msg");
  if (msg) msg.textContent = mensagem || "";
  const tentar = document.getElementById("tentar-novamente");
  if (tentar) { tentar.hidden = !mostrarTentar; tentar.disabled = carregando; }
}
async function carregarDadosReais() {
  if (!BACKEND) { estadoCarregamento(false, "", false); return; }
  if (carregandoDados) return;
  carregandoDados = true;
  estadoCarregamento(true, "Carregando conteúdo…", dadosComErro);
  const [eventos, empresas, lugares, contEventos, contLugares, resumosAvaliacoes, fotosPublicas] = await Promise.allSettled([
    lerTabelaReal([
      "/rest/v1/events?select=id,title,category,period,location_text,place,description,note,starts_at,ends_at,date,time,status,age_rating,has_alcohol,latitude,longitude&status=eq.published&order=starts_at.asc.nullslast&limit=100",
      "/rest/v1/events?select=id,title,category,period,location_text,place,description,note,starts_at,ends_at,date,time,status&status=eq.published&order=starts_at.asc.nullslast&limit=100"
    ]),
    lerTabelaReal([
      "/rest/v1/businesses?select=id,name,category,categoria_rotulo,neighborhood,description,address_text,status,age_rating,has_alcohol,phone,hours_text,periodo,horarios,photo_url,photo_credit,photo_status,source_url,verified_at,public_visible,latitude,longitude&status=eq.approved&order=name.asc&limit=100",
      "/rest/v1/businesses?select=id,name,category,neighborhood,description,address_text,status,age_rating,has_alcohol,phone,hours_text,photo_url,photo_credit,photo_status,source_url,verified_at&status=eq.approved&order=name.asc&limit=100",
      "/rest/v1/businesses?select=id,name,category,neighborhood,description,address_text,status&status=eq.approved&order=name.asc&limit=100"
    ]),
    lerTabelaReal([
      "/rest/v1/places?select=id,name,cat,area,note,tag,address,detail,location_text,kind,status,age_rating,has_alcohol,lat,lng,photo_url,photo_credit,photo_status&status=in.(published,approved)&order=name.asc&limit=100",
      "/rest/v1/places?select=id,name,cat,area,note,tag,address,status&status=in.(published,approved)&order=name.asc&limit=100"
    ]),
    lerTabelaReal(["/rest/v1/event_interest_counts?select=*&limit=500"]),
    lerTabelaReal(["/rest/v1/place_interest_counts?select=*&limit=500"]),
    chamarBackend("/rest/v1/rpc/public_review_summary", {
      metodo: "POST", autenticado: !!sessaoAtual, corpo: {} }),
    chamarBackend("/rest/v1/rpc/public_photos", {
      metodo: "POST", autenticado: !!sessaoAtual, corpo: {} })
  ]);
  if (fotosPublicas.status === "fulfilled" && Array.isArray(fotosPublicas.value)) {
    dadosReais.fotos = {};
    for (const linha of fotosPublicas.value) {
      const tipo = ["business", "place", "event"].includes(linha.target_kind) ? linha.target_kind : null;
      const id = idRealSeguro(String(linha.target_id || ""));
      if (tipo && id && /^https:\/\//.test(String(linha.public_url || "")))
        dadosReais.fotos[tipo + ":" + id] = {
          id: String(linha.id || ""), url: String(linha.public_url),
          credito: textoLimpo(String(linha.credit || ""), 100) };
    }
  }
  if (resumosAvaliacoes.status === "fulfilled" && Array.isArray(resumosAvaliacoes.value)) {
    dadosReais.avaliacoes = {};
    for (const linha of resumosAvaliacoes.value) {
      const tipo = ["business", "place"].includes(linha.target_kind) ? linha.target_kind : null;
      const id = idRealSeguro(String(linha.target_id || ""));
      if (tipo && id) dadosReais.avaliacoes[tipo + ":" + id] = {
        media: Number(linha.media) || 0,
        quantidade: contagemSegura(linha.quantidade) };
    }
  }
  const mapaEventos = contEventos.status === "fulfilled"
    ? contagensPorId(contEventos.value, "event_id") : {};
  const mapaLugares = contLugares.status === "fulfilled"
    ? contagensPorId(contLugares.value, "place_id") : {};
  if (eventos.status === "fulfilled") {
    dadosReais.roles = eventos.value.map(linha => {
      const id = idRealSeguro(String(linha.id || ""));
      const titulo = textoLimpo(String(linha.title || ""), 80);
      if (!id || titulo.length < 2) return null;
      const periodo = PERIODOS[linha.period] ? linha.period : "dia";
      const contagem = mapaEventos[id] || { vao: 0, interesse: 0 };
      return { id, real: true, titulo,
        tipo: TIPOS[linha.category] ? linha.category : "cultura",
        periodo,
        local: textoLimpo(String(linha.location_text || linha.place || "Uruguaiana"), 110),
        bairro: textoLimpo(String(linha.neighborhood || linha.bairro || ""), 60),
        horario: horarioDoServidor(linha),
        ...datasDoEncontro(linha),
        idade: idadeDoServidor(linha, periodo === "madrugada" ? 18 : 14),
        coord: coordenadaSegura(linha.latitude, linha.longitude),
        vao: contagem.vao, interesse: contagem.interesse };
    }).filter(Boolean);
  }
  if (empresas.status === "fulfilled") {
    const rotulos = { comercio: "Comércio", alimentacao: "Alimentação", bar_noite: "Bar e noite",
      gastronomia: "Gastronomia", lazer: "Bar e noite", servicos: "Serviços",
      cultura: "Cultura", turismo: "Turismo", outro: "Estabelecimento" };
    dadosReais.estabelecimentos = empresas.value.map(linha => {
      const nome = textoLimpo(String(linha.name || ""), 80);
      if (nome.length < 2) return null;
      const bar = linha.category === "bar_noite" || linha.category === "lazer";
      const horarios = Array.isArray(linha.horarios)
        ? linha.horarios.filter(h => Array.isArray(h) && h.length === 3 &&
            Number.isInteger(h[0]) && h[0] >= 0 && h[0] <= 6 &&
            Number.isFinite(h[1]) && (h[2] === null || Number.isFinite(h[2])))
        : [];
      return { id: idRealSeguro(String(linha.id || "")) || slugDenuncia(nome),
        visivel: linha.public_visible === true,
        nome, periodo: PERIODOS[linha.periodo] ? linha.periodo : (bar ? "noite" : "dia"),
        horarios,
        idade: idadeDoServidor(linha, bar ? 18 : 0),
        categoria: textoLimpo(String(linha.categoria_rotulo || ""), 60) ||
          rotulos[linha.category] || "Estabelecimento",
        bairro: textoLimpo(String(linha.neighborhood || ""), 60),
        detalhe: textoLimpo(String(linha.description || rotulos[linha.category] || "Estabelecimento"), 160),
        endereco: textoLimpo(String(linha.address_text || ""), 140) +
          (linha.neighborhood ? " — " + textoLimpo(String(linha.neighborhood), 60) : ""),
        telefone: textoLimpo(String(linha.phone || ""), 30),
        foto: linha.photo_status === "approved" ? urlSegura(linha.photo_url) : "",
        fotoCredito: textoLimpo(String(linha.photo_credit || ""), 100),
        fonte: urlSegura(linha.source_url),
        coord: coordenadaSegura(linha.latitude, linha.longitude),
        horario: textoLimpo(String(linha.hours_text || ""), 160) ||
          "Horário a confirmar com o estabelecimento" };
    }).filter(Boolean);
  }
  if (lugares.status === "fulfilled") {
    const convertidos = lugares.value.map(linha => {
      const id = idRealSeguro(String(linha.id || ""));
      const nome = textoLimpo(String(linha.name || ""), 80);
      if (!id || nome.length < 2) return null;
      const contagem = mapaLugares[id] || { vao: 0, interesse: 0 };
      return { id, real: true, nome,
        arredores: linha.kind === "arredores" || linha.cat === "arredores",
        idade: idadeDoServidor(linha, 0),
        categoria: textoLimpo(String(linha.tag || linha.cat || ""), 60),
        bairro: textoLimpo(String(linha.area || linha.neighborhood || linha.bairro || ""), 60),
        detalhe: textoLimpo(String(linha.detail || linha.note || linha.tag || "Ponto de Uruguaiana"), 180),
        local: textoLimpo(String(linha.location_text || linha.address || linha.area || ""), 110),
        coord: coordenadaSegura(linha.lat, linha.lng),
        foto: linha.photo_status === "approved" ? urlSegura(linha.photo_url) : "",
        fotoCredito: textoLimpo(String(linha.photo_credit || ""), 100),
        vao: contagem.vao, interesse: contagem.interesse };
    }).filter(Boolean);
    dadosReais.turismo = convertidos.filter(l => !l.arredores);
    dadosReais.arredores = convertidos.filter(l => l.arredores);
  }
  const principais = [eventos, empresas, lugares];
  const falhas = principais.filter(r => r.status === "rejected").length;
  dadosComErro = falhas > 0;
  carregandoDados = false;
  estadoCarregamento(false,
    falhas === principais.length
      ? "Sem conexão com o servidor. O conteúdo guardado continua visível."
      : falhas ? "Parte do conteúdo não carregou. Tente novamente." : "",
    dadosComErro);
  desenharTudo();
}
async function carregarMinhasAvaliacoes() {
  if (!sessaoAtual || !sessaoAtual.user.id) { dadosReais.minhasAvaliacoes = {}; return; }
  try {
    const linhas = await chamarBackend("/rest/v1/rpc/my_reviews", {
      metodo: "POST", autenticado: true, corpo: {} });
    dadosReais.minhasAvaliacoes = {};
    if (Array.isArray(linhas)) for (const linha of linhas) {
      const tipo = ["business", "place"].includes(linha.target_kind) ? linha.target_kind : null;
      const id = idRealSeguro(String(linha.target_id || ""));
      if (tipo && id) dadosReais.minhasAvaliacoes[tipo + ":" + id] = {
        rating: Math.max(1, Math.min(5, Number(linha.rating) || 0)),
        comment: textoLimpo(String(linha.comment || ""), 280),
        status: ["pending", "approved", "rejected"].includes(linha.status) ? linha.status : "pending" };
    }
    desenharTudo();
  } catch (e) { /* sem avaliações carregadas, o card segue sem o estado próprio */ }
}
async function carregarMinhasMarcasReais() {
  carregarFavoritosServidor();
  carregarMinhasAvaliacoes();
  carregarMinhasFotos();
  marcasReais = {};
  if (!sessaoAtual || !sessaoAtual.user.id) return;
  const meuId = encodeURIComponent(sessaoAtual.user.id);
  const [eventos, lugares] = await Promise.allSettled([
    lerTabelaReal([
      "/rest/v1/event_interests?select=event_id,kind&user_id=eq." + meuId + "&limit=500",
      "/rest/v1/event_interests?select=event_id&user_id=eq." + meuId + "&limit=500"
    ]),
    lerTabelaReal([
      "/rest/v1/place_interests?select=place_id,kind&user_id=eq." + meuId + "&limit=500"
    ])
  ]);
  if (eventos.status === "fulfilled") {
    for (const linha of eventos.value) {
      const id = idRealSeguro(String(linha.event_id || ""));
      if (id) marcasReais["evento:" + id] = linha.kind === "vou" ? "vou" : "interesse";
    }
  }
  if (lugares.status === "fulfilled") {
    for (const linha of lugares.value) {
      const id = idRealSeguro(String(linha.place_id || ""));
      if (id) marcasReais["lugar:" + id] = linha.kind === "vou" ? "vou" : "interesse";
    }
  }
  desenharTudo();
}
async function marcarInteresseReal(alvo, id, marca) {
  const msg = document.getElementById("login-msg");
  if (!sessaoAtual || !sessaoAtual.user.id) {
    if (msg) msg.textContent = "Entre com Google em Conta para marcar presença.";
    document.getElementById("conta").scrollIntoView({ behavior: "smooth" });
    return;
  }
  if (perfilAtual && perfilAtual.status === "blocked") {
    if (msg) msg.textContent = "Tua conta está bloqueada pelo administrador e não pode marcar interesse.";
    return;
  }
  const chave = alvo + ":" + id;
  const anterior = marcasReais[chave];
  const tabela = alvo === "lugar" ? "place_interests" : "event_interests";
  const campo = alvo === "lugar" ? "place_id" : "event_id";
  try {
    await renovarSessaoSePreciso();
    if (anterior === marca) {
      await chamarBackend("/rest/v1/" + tabela + "?user_id=eq." +
        encodeURIComponent(sessaoAtual.user.id) + "&" + campo + "=eq." + encodeURIComponent(id),
        { metodo: "DELETE", autenticado: true });
      delete marcasReais[chave];
    } else {
      const corpo = { user_id: sessaoAtual.user.id, kind: marca };
      corpo[campo] = id;
      try {
        await chamarBackend("/rest/v1/" + tabela + "?on_conflict=user_id," + campo, {
          metodo: "POST", autenticado: true,
          prefer: "resolution=merge-duplicates,return=minimal", corpo });
      } catch (e) {
        /* Antes do SQL 06, event_interests ainda não tem a coluna kind:
           grava o interesse sem distinguir vou/interesse no servidor. */
        if (!(e.codigo === "42703" && tabela === "event_interests")) throw e;
        const semKind = { user_id: sessaoAtual.user.id };
        semKind[campo] = id;
        await chamarBackend("/rest/v1/" + tabela + "?on_conflict=user_id," + campo, {
          metodo: "POST", autenticado: true,
          prefer: "resolution=merge-duplicates,return=minimal", corpo: semKind });
      }
      marcasReais[chave] = marca;
    }
    await carregarDadosReais();
    desenharTudo();
  } catch (e) {
    if (msg) msg.textContent = mensagemLimite(e) ||
      "Marcação não aceita. Verifique sua conexão.";
  }
}
async function sincronizarFaixaNoPerfil() {
  if (!sessaoAtual || !sessaoAtual.user.id || !estado.faixa) return;
  /* Adolescente no servidor não se promove a 18+ pelo aparelho. */
  if (perfilAtual && perfilAtual.age_band === "14-17" && estado.faixa === "18+") return;
  const corpo = { age_band: estado.faixa };
  if (estado.faixa === "14-17" && estado.responsavel)
    corpo.guardian_ack_at = new Date().toISOString();
  try {
    await chamarBackend("/rest/v1/profiles?id=eq." + encodeURIComponent(sessaoAtual.user.id), {
      metodo: "PATCH", autenticado: true, prefer: "return=minimal", corpo });
  } catch (e) {
    /* Antes do SQL 05 as colunas ainda não existem: a faixa continua só
       neste aparelho, sem quebrar o login. */
  }
}

/* Interesse de empresa: sem cobrança, sem publicar. Só administrador vê. */
const ROTULOS_PLANO_INTERESSE = { presenca: "Presença", essencial: "Essencial",
  plus: "Plus", destaque: "Destaque", ainda_nao_sei: "Ainda não sei" };
async function carregarMinhasEstatisticas() {
  const caixa = document.getElementById("minhas-estatisticas");
  if (!caixa) return;
  if (!sessaoAtual) { caixa.innerHTML = ""; return; }
  try {
    await renovarSessaoSePreciso();
    const lista = await chamarBackend("/rest/v1/rpc/my_business_stats",
      { metodo: "POST", autenticado: true, corpo: { p_days: 30 } });
    if (!Array.isArray(lista) || !lista.length) { caixa.innerHTML = ""; return; }
    caixa.innerHTML = "<h4>Estatísticas da minha empresa</h4>" +
      "<p class=\"meta\">Só números dos últimos 30 dias. Nenhuma pessoa é identificada.</p>" +
      lista.map(l =>
      `<article class="cartao"><h4>${escapar(l.name || "Empresa")}</h4>` +
      `<p class="meta">${escapar(["👁 " + Number(l.views || 0) + " visualizações",
        "📞 " + Number(l.calls || 0) + " ligações",
        "🧭 " + Number(l.routes || 0) + " rotas",
        "↗ " + Number(l.shares || 0) + " compartilhamentos",
        "★ " + Number(l.favorites || 0) + " favoritos",
        Number(l.reviews || 0) + " avaliações" +
          (l.rating ? " · nota " + l.rating : "")].join(" · "))}</p></article>`
    ).join("");
  } catch (e) { caixa.innerHTML = ""; }
}
async function carregarMeusInteresses() {
  const caixa = document.getElementById("meus-interesses");
  if (!caixa) return;
  if (!sessaoAtual) { caixa.innerHTML = ""; return; }
  try {
    await renovarSessaoSePreciso();
    const lista = await chamarBackend("/rest/v1/rpc/my_business_leads",
      { metodo: "POST", autenticado: true, corpo: {} });
    if (!Array.isArray(lista) || !lista.length) { caixa.innerHTML = ""; return; }
    caixa.innerHTML = "<h4>Meus cadastros de interesse</h4>" + lista.map(e =>
      `<article class="cartao"><h4>${escapar(e.business_name || "Empresa")}</h4>` +
      `<p class="meta">${escapar([ROTULOS_PLANO_INTERESSE[e.plan_interest] || e.plan_interest,
        e.status === "pending" ? "aguardando contato" :
        e.status === "contacted" ? "contato feito" : "recusado"].filter(Boolean).join(" · "))}</p>` +
      `<div class="acoes"><button type="button" class="botao-secundario botao-perigo" data-apagar-interesse="${escapar(e.id)}">Apagar este cadastro</button></div></article>`
    ).join("");
  } catch (e) { caixa.innerHTML = ""; }
}
document.addEventListener("click", async evento => {
  const plano = evento.target.closest("[data-plano-interesse]");
  if (plano) {
    const select = document.getElementById("interesse-plano");
    if (select) select.value = plano.dataset.planoInteresse;
    return;
  }
  const apagar = evento.target.closest("[data-apagar-interesse]");
  if (!apagar || !sessaoAtual) return;
  if (!window.confirm("Apagar este cadastro de interesse e o contato guardado?")) return;
  apagar.disabled = true;
  try {
    await renovarSessaoSePreciso();
    await chamarBackend("/rest/v1/rpc/delete_my_business_lead",
      { metodo: "POST", autenticado: true, corpo: { p_id: apagar.dataset.apagarInteresse } });
    await carregarMeusInteresses();
  } catch (e) { apagar.disabled = false; }
});
const formInteresse = document.getElementById("form-interesse-empresa");
if (formInteresse) formInteresse.addEventListener("submit", async evento => {
  evento.preventDefault();
  const msg = document.getElementById("interesse-msg");
  const botao = document.getElementById("interesse-enviar");
  const dados = new FormData(formInteresse);
  if (!sessaoAtual) {
    if (msg) msg.textContent = "Entre com Google na seção Conta (responsável 18+) e envie de novo.";
    const conta = document.getElementById("conta");
    if (conta) conta.scrollIntoView({ behavior: "smooth", block: "start" });
    return;
  }
  if (!String(dados.get("telefone") || "").trim() && !String(dados.get("email") || "").trim()) {
    if (msg) msg.textContent = "Informe telefone/WhatsApp ou e-mail para contato.";
    return;
  }
  botao.disabled = true;
  if (msg) msg.textContent = "Enviando…";
  try {
    await renovarSessaoSePreciso();
    await chamarBackend("/rest/v1/rpc/submit_business_lead", {
      metodo: "POST", autenticado: true,
      corpo: {
        p_business_name: String(dados.get("empresa") || "").trim(),
        p_responsible_name: String(dados.get("responsavel") || "").trim(),
        p_category: String(dados.get("categoria") || "outro"),
        p_neighborhood: String(dados.get("bairro") || "").trim(),
        p_contact_phone: String(dados.get("telefone") || "").trim(),
        p_contact_email: String(dados.get("email") || "").trim(),
        p_plan_interest: String(dados.get("plano") || "ainda_nao_sei"),
        p_contact_authorized: dados.get("autoriza") === "on",
        p_adult_declared: dados.get("maior18") === "on"
      } });
    formInteresse.reset();
    if (msg) msg.textContent = "Interesse recebido. Sem cobrança e sem compromisso; a empresa não aparece no aplicativo por este cadastro.";
    await carregarMeusInteresses();
    if (souAdmin) carregarAdmin();
  } catch (e) {
    if (msg) msg.textContent = mensagemLimite(e) ||
      "Não foi possível enviar. Confira os dados e tente de novo.";
  } finally { botao.disabled = false; }
});

async function prepararConta() {
  const botao = document.getElementById("login-google");
  const msg = document.getElementById("login-msg");
  if (!botao) return;
  botao.addEventListener("click", entrarComGoogle);
  const topo = document.getElementById("botao-conta-topo");
  if (topo) topo.addEventListener("click", evento => {
    evento.preventDefault();
    history.replaceState({}, document.title, "#conta");
    const secao = document.getElementById("conta");
    if (!secao) return;
    const reduzir = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    secao.scrollIntoView({ behavior: reduzir ? "auto" : "smooth", block: "start" });
    window.setTimeout(() => secao.focus({ preventScroll: true }), reduzir ? 0 : 450);
  });
  const sair = document.getElementById("logout-google");
  if (sair) sair.addEventListener("click", sairDaConta);
  const atualizar = document.getElementById("admin-atualizar");
  if (atualizar) atualizar.addEventListener("click", carregarAdmin);
  if (!BACKEND) {
    botao.disabled = true;
    botao.textContent = "Continuar com Google — em preparação";
    if (msg) msg.textContent = "Estamos preparando o servidor. Por enquanto, usa a demonstração abaixo.";
    return;
  }
  /* Retorno do Google: troca o código temporário pela sessão (PKCE) e limpa
     o endereço para o código não ficar no histórico. */
  const parametros = new URLSearchParams(window.location.search);
  const codigo = parametros.get("code");
  const erroLogin = parametros.get("error_description") || parametros.get("error");
  if (codigo || erroLogin) {
    window.history.replaceState({}, document.title, window.location.pathname);
  }
  sessaoAtual = lerSessao();
  try {
    if (codigo) sessaoAtual = await trocarCodigoPorSessao(codigo);
    else if (erroLogin) throw new Error("login-cancelado");
    if (sessaoAtual) await renovarSessaoSePreciso();
  } catch (e) {
    encerrarSessaoLocal();
    if (msg) msg.textContent = "O login com Google não foi concluído. Tenta de novo quando quiser.";
  }
  if (sessaoAtual) {
    mostrarSessao("Conferindo teu perfil no servidor…");
    try {
      const usuario = await chamarBackend("/auth/v1/user", { autenticado: true });
      const meta = usuario.user_metadata || {};
      sessaoAtual.user = {
        id: String(usuario.id || sessaoAtual.user.id),
        email: textoLimpo(String(usuario.email || sessaoAtual.user.email), 120),
        nome: textoLimpo(String(meta.full_name || meta.name || sessaoAtual.user.nome), 80)
      };
      guardarSessao(sessaoAtual);
    } catch (e) {
      if (e.status === 401 || e.status === 403) {
        encerrarSessaoLocal();
        mostrarSessao("");
        googleLigado = true;
        atualizarBotaoLogin();
        if (msg) msg.textContent = "Tua sessão venceu. Entra com Google de novo.";
        return;
      }
    }
    let textoPerfil = "Conta Google conectada.";
    try {
      await carregarPerfil();
      if (perfilAtual) {
        textoPerfil = (perfilAtual.account_type === "empresa" ? "Conta de empresa" : "Conta de pessoa física") +
          (perfilAtual.status === "blocked" ? " · bloqueada pelo administrador" : " · ativa");
      }
    } catch (e) {
      textoPerfil = tabelaAusente(e)
        ? "Conta Google conectada. O perfil no servidor ainda está sendo aplicado; tenta de novo em alguns minutos."
        : "Conta Google conectada, mas não consegui ler teu perfil agora.";
    }
    mostrarSessao(textoPerfil);
    sincronizarFaixaNoPerfil();
    carregarMinhasMarcasReais();
    carregarMeusInteresses();
    carregarMinhasEstatisticas();
    carregarDadosReais();
    /* Administrador: quem decide é o servidor. */
    try {
      souAdmin = (await chamarBackend("/rest/v1/rpc/am_i_admin", {
        metodo: "POST", autenticado: true, corpo: {}
      })) === true;
    } catch (e) { souAdmin = false; }
    const secaoAdmin = document.getElementById("admin");
    if (secaoAdmin) secaoAdmin.hidden = !souAdmin;
    desenharTudo();
    carregarDadosReais();
    if (souAdmin) {
      if (msg) msg.textContent = "O servidor reconheceu tua conta como administrador. Tua página está no fim desta tela.";
      carregarAdmin();
    }
    return;
  }
  /* Deslogado: só libera o botão se o servidor confirmar o Google ligado. */
  botao.disabled = true;
  botao.textContent = "Continuar com Google — conferindo o servidor…";
  try {
    const estadoServidor = await chamarBackend("/auth/v1/settings");
    googleLigado = !!(estadoServidor && estadoServidor.external &&
      estadoServidor.external.google === true);
    if (googleLigado) {
      atualizarBotaoLogin();
    } else {
      botao.textContent = "Continuar com Google — em configuração";
      if (msg) msg.textContent = "Falta ligar o login com Google no servidor; por enquanto, usa a demonstração abaixo.";
    }
  } catch (e) {
    botao.textContent = "Continuar com Google — sem conexão com o servidor";
    if (msg) msg.textContent = "Não consegui falar com o servidor agora. A demonstração abaixo continua funcionando neste aparelho.";
  }
}
/* --- Avaliações moderadas (SQL 22) --- */
let alvoAvaliacao = null;
async function abrirAvaliacao(botao) {
  alvoAvaliacao = { tipo: botao.dataset.avaliar, id: botao.dataset.avaliacaoId,
                    nome: botao.dataset.avaliacaoNome };
  const dialogo = document.getElementById("dialogo-avaliacao");
  const lista = document.getElementById("avaliacao-comentarios");
  const msg = document.getElementById("avaliacao-msg");
  document.getElementById("avaliacao-alvo").textContent = alvoAvaliacao.nome;
  const minha = dadosReais.minhasAvaliacoes[alvoAvaliacao.tipo + ":" + alvoAvaliacao.id];
  document.querySelectorAll('input[name="nota-avaliacao"]').forEach(campo => {
    campo.checked = minha && Number(campo.value) === minha.rating;
  });
  document.getElementById("avaliacao-comentario").value = minha ? minha.comment : "";
  document.getElementById("avaliacao-apagar").hidden = !minha;
  msg.textContent = !sessaoAtual
    ? "Entre com Google na seção Conta para avaliar."
    : perfilAtual && perfilAtual.status === "blocked"
      ? "Sua conta está bloqueada e não pode avaliar."
      : minha ? "Sua avaliação está " + ({ pending: "aguardando aprovação", approved: "aprovada", rejected: "não aprovada" }[minha.status] || minha.status) + ". Editar volta para aprovação."
      : "A nota e o comentário aparecem após aprovação da administração.";
  lista.innerHTML = "<p class='meta'>Carregando avaliações aprovadas…</p>";
  if (dialogo && typeof dialogo.showModal === "function" && !dialogo.open) dialogo.showModal();
  try {
    const linhas = await chamarBackend("/rest/v1/rpc/public_reviews", {
      metodo: "POST", autenticado: !!sessaoAtual,
      corpo: { p_target_kind: alvoAvaliacao.tipo, p_target_id: alvoAvaliacao.id } });
    const aprovadas = Array.isArray(linhas) ? linhas : [];
    lista.innerHTML = aprovadas.length ? aprovadas.map(a => `
      <article class="comentario-avaliacao">
        <p class="meta"><strong>${"★".repeat(Math.max(1, Math.min(5, Number(a.rating) || 0)))}</strong> · Usuário do aplicativo</p>
        ${a.comment ? `<p>${escapar(textoLimpo(String(a.comment), 280))}</p>` : ""}
        <div class="acoes"><button type="button" class="botao-denuncia" data-denunciar="review" data-denuncia-id="${escapar(String(a.id || ""))}" data-denuncia-nome="comentário em ${escapar(alvoAvaliacao.nome)}">Denunciar comentário</button></div>
      </article>`).join("")
      : "<p class='meta'>Nenhuma avaliação aprovada ainda.</p>";
  } catch (e) {
    lista.innerHTML = "<p class='meta'>Não foi possível carregar as avaliações agora.</p>";
  }
}
document.addEventListener("click", evento => {
  const botao = evento.target.closest("[data-avaliar]");
  if (botao) abrirAvaliacao(botao);
});
const formAvaliacao = document.getElementById("form-avaliacao");
if (formAvaliacao) {
  document.getElementById("avaliacao-cancelar").addEventListener("click", () =>
    document.getElementById("dialogo-avaliacao").close());
  document.getElementById("avaliacao-apagar").addEventListener("click", async () => {
    const msg = document.getElementById("avaliacao-msg");
    if (!alvoAvaliacao || !sessaoAtual) return;
    if (!window.confirm("Apagar sua avaliação deste local?")) return;
    try {
      await renovarSessaoSePreciso();
      await chamarBackend("/rest/v1/rpc/delete_my_review", {
        metodo: "POST", autenticado: true,
        corpo: { p_target_kind: alvoAvaliacao.tipo, p_target_id: alvoAvaliacao.id } });
      delete dadosReais.minhasAvaliacoes[alvoAvaliacao.tipo + ":" + alvoAvaliacao.id];
      msg.textContent = "Avaliação apagada.";
      await carregarDadosReais(); desenharTudo();
      setTimeout(() => document.getElementById("dialogo-avaliacao").close(), 900);
    } catch (e) { msg.textContent = "Não foi possível apagar agora. Tente novamente."; }
  });
  formAvaliacao.addEventListener("submit", async evento => {
    evento.preventDefault();
    const msg = document.getElementById("avaliacao-msg");
    if (!alvoAvaliacao) return;
    if (!sessaoAtual || !sessaoAtual.user.id) {
      msg.textContent = "Entre com Google na seção Conta para avaliar.";
      return;
    }
    if (perfilAtual && perfilAtual.status === "blocked") {
      msg.textContent = "Sua conta está bloqueada e não pode avaliar.";
      return;
    }
    const nota = Number((new FormData(evento.target)).get("nota-avaliacao"));
    const comentario = textoLimpo(document.getElementById("avaliacao-comentario").value, 280);
    if (!(nota >= 1 && nota <= 5)) { msg.textContent = "Escolha de 1 a 5 estrelas."; return; }
    if (temPalavrao(comentario) || temDadoPessoalOuLink(comentario)) {
      msg.textContent = "Retire palavrão, link, e-mail ou telefone do comentário.";
      return;
    }
    const enviar = document.getElementById("avaliacao-enviar");
    enviar.disabled = true;
    try {
      await renovarSessaoSePreciso();
      await chamarBackend("/rest/v1/rpc/submit_review", {
        metodo: "POST", autenticado: true,
        corpo: { p_target_kind: alvoAvaliacao.tipo, p_target_id: alvoAvaliacao.id,
                 p_rating: nota, p_comment: comentario } });
      msg.textContent = "Avaliação enviada. Ela aparece após aprovação da administração.";
      await carregarMinhasAvaliacoes();
      await carregarDadosReais(); desenharTudo();
      setTimeout(() => document.getElementById("dialogo-avaliacao").close(), 1400);
    } catch (e) {
      msg.textContent = mensagemLimite(e) ||
        "O servidor não aceitou a avaliação agora. Verifique sua conexão.";
    } finally { enviar.disabled = false; }
  });
}

/* --- Denúncia pelo usuário (envio ao servidor, SQL 08) --- */
let alvoDenuncia = null;
document.addEventListener("click", evento => {
  const botao = evento.target.closest("[data-denunciar]");
  if (!botao) return;
  const msg = document.getElementById("login-msg");
  if (!sessaoAtual || !sessaoAtual.user.id) {
    if (msg) msg.textContent = "Para denunciar, entra com Google na seção Conta. A denúncia vai só para a administração, sem teu nome para a pessoa denunciada.";
    document.getElementById("conta").scrollIntoView({ behavior: "smooth" });
    return;
  }
  if (perfilAtual && perfilAtual.status === "blocked") {
    if (msg) msg.textContent = "Tua conta está bloqueada pelo administrador e não pode denunciar.";
    document.getElementById("conta").scrollIntoView({ behavior: "smooth" });
    return;
  }
  const dialogoAvaliacao = document.getElementById("dialogo-avaliacao");
  if (dialogoAvaliacao && dialogoAvaliacao.open) dialogoAvaliacao.close();
  alvoDenuncia = { tipo: botao.dataset.denunciar, id: botao.dataset.denunciaId,
                   nome: botao.dataset.denunciaNome };
  const dialogo = document.getElementById("dialogo-denuncia");
  document.getElementById("denuncia-alvo").textContent =
    "Denunciando: " + alvoDenuncia.nome;
  document.getElementById("denuncia-msg").textContent = "";
  document.getElementById("form-denuncia").reset();
  if (dialogo && typeof dialogo.showModal === "function") dialogo.showModal();
});
const formDenuncia = document.getElementById("form-denuncia");
if (formDenuncia) {
  document.getElementById("denuncia-cancelar").addEventListener("click", () => {
    document.getElementById("dialogo-denuncia").close();
  });
  formDenuncia.addEventListener("submit", async evento => {
    evento.preventDefault();
    const msg = document.getElementById("denuncia-msg");
    if (!alvoDenuncia || !sessaoAtual) return;
    const dados = new FormData(evento.target);
    const motivo = String(dados.get("motivo") || "");
    const detalhes = textoLimpo(String(dados.get("detalhes") || ""), 500);
    if (!Object.prototype.hasOwnProperty.call(MOTIVOS_DENUNCIA, motivo)) {
      msg.textContent = "Escolhe o motivo da denúncia.";
      return;
    }
    const enviar = document.getElementById("denuncia-enviar");
    enviar.disabled = true;
    try {
      await renovarSessaoSePreciso();
      await chamarBackend("/rest/v1/rpc/submit_report", {
        metodo: "POST", autenticado: true,
        corpo: { p_target_type: alvoDenuncia.tipo, p_target_id: alvoDenuncia.id,
                 p_reason: motivo, p_details: detalhes }
      });
      msg.textContent = motivo === "abuso_menor"
        ? "Denúncia enviada com prioridade máxima. Obrigado por proteger os adolescentes da cidade."
        : "Denúncia enviada para a administração. Obrigado por ajudar a manter o aplicativo seguro.";
      setTimeout(() => document.getElementById("dialogo-denuncia").close(), 1800);
    } catch (e) {
      msg.textContent = mensagemLimite(e) ? mensagemLimite(e)
        : tabelaAusente(e) || e.status === 404
        ? "A denúncia ainda está sendo preparada no servidor. Tenta de novo em alguns dias; em risco imediato, liga 190 ou Disque 100."
        : "O servidor não aceitou a denúncia agora. Confere tua conexão e tenta de novo.";
    } finally {
      enviar.disabled = false;
    }
  });
}

const botaoTentarNovamente = document.getElementById("tentar-novamente");
if (botaoTentarNovamente) botaoTentarNovamente.addEventListener("click", carregarDadosReais);
window.addEventListener("online", () => { if (dadosComErro) carregarDadosReais(); });

/* --- Fotos reais com autorização (SQL 23) ---
   Envio só 18+, com declaração de autorização e de ausência de menor
   identificável. A foto é reduzida no aparelho (sem dados de localização
   da câmera) e fica oculta num espaço privado até o administrador
   aprovar. Aprovada, aparece no card com crédito e pode ser denunciada. */
function fotoAprovada(tipo, id, fotoReserva, creditoReserva) {
  const doServidor = dadosReais.fotos[tipo + ":" + id];
  if (doServidor) return doServidor;
  if (urlSegura(fotoReserva))
    return { id: "", url: urlSegura(fotoReserva), credito: creditoReserva || "" };
  return null;
}
/* Fotos reais com licença livre (Wikimedia Commons), conferidas em
   2027-01-02. Só entra foto do lugar exato, com autor, licença e link
   para a página do arquivo. Foto enviada e aprovada tem prioridade. */
const FOTOS_LIVRES = {
  "orla do rio uruguai": {
    url: "https://thumb.wikimedia.org/wikipedia/commons/thumb/1/1a/Sunset_at_Uruguaiana.jpg/960px-Sunset_at_Uruguaiana.jpg?utm_source=en.wikivoyage.org&utm_campaign=index&utm_content=thumbnail",
    credito: "Finoqueto, CC BY-SA 3.0, Wikimedia Commons",
    fonte: "https://en.wikivoyage.org/wiki/File:Sunset_at_Uruguaiana.jpg" },
  "esplanada da estacao ferrea": {
    url: "https://thumb.wikimedia.org/wikipedia/commons/thumb/0/01/Antiga_Esta%C3%A7%C3%A3o_ferrovi%C3%A1ria_de_Uruguaiana_%E2%80%A2_1.jpg/500px-Antiga_Esta%C3%A7%C3%A3o_ferrovi%C3%A1ria_de_Uruguaiana_%E2%80%A2_1.jpg?utm_source=commons.wikimedia.org&utm_campaign=index&utm_content=thumbnail&_=20200707015322",
    credito: "Geogast, CC BY, Wikimedia Commons",
    fonte: "https://commons.wikimedia.org/wiki/File:Antiga_Esta%C3%A7%C3%A3o_ferrovi%C3%A1ria_de_Uruguaiana_%E2%80%A2_1.jpg",
    posicao: "center 30%" },
  "paso de los libres": {
    url: "https://thumb.wikimedia.org/wikipedia/commons/thumb/f/ff/Monumento_al_General_Madariaga%2C_Paso_de_los_Libres.jpg/960px-Monumento_al_General_Madariaga%2C_Paso_de_los_Libres.jpg?utm_source=commons.wikimedia.org&utm_campaign=index&utm_content=thumbnail&_=20071022015738",
    credito: "Dario Alpern, CC BY-SA 3.0, Wikimedia Commons",
    fonte: "https://commons.wikimedia.org/wiki/File:Monumento_al_General_Madariaga,_Paso_de_los_Libres.jpg" },
  "paso de los libres (argentina)": null
};
FOTOS_LIVRES["paso de los libres (argentina)"] = FOTOS_LIVRES["paso de los libres"];
function fotoLivre(nome) {
  const chave = String(nome || "").toLowerCase().normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "").trim();
  return FOTOS_LIVRES[chave] || null;
}
function blocoFoto(tipo, id, nome, fotoReserva, creditoReserva) {
  const foto = fotoAprovada(tipo, id, fotoReserva, creditoReserva) ||
    (tipo === "place" ? fotoLivre(nome) : null);
  if (!foto || !urlSegura(foto.url)) return "";
  const credito = foto.credito
    ? (foto.fonte && urlSegura(foto.fonte)
      ? `<p class="meta foto-credito">Foto: <a href="${escapar(foto.fonte)}" target="_blank" rel="noopener">${escapar(foto.credito)}</a></p>`
      : `<p class="meta foto-credito">Foto: ${escapar(foto.credito)}</p>`)
    : "";
  return `<div class="foto foto-real"><img src="${escapar(foto.url)}" alt="Foto de ${escapar(nome)}" loading="lazy" decoding="async" width="640" height="360"${foto.posicao ? ` style="object-position:${escapar(foto.posicao)}"` : ""}></div>` +
    credito +
    (foto.id ? `<div class="acoes"><button type="button" class="botao-denuncia" data-denunciar="photo" data-denuncia-id="${escapar(foto.id)}" data-denuncia-nome="foto de ${escapar(nome)}">Denunciar foto</button></div>` : "");
}
function botaoEnviarFoto(tipo, id, nome) {
  if (!idRealSeguro(String(id || ""))) return "";
  return `<div class="acoes"><button type="button" class="botao-foto" data-enviar-foto="${escapar(tipo)}" data-foto-id="${escapar(id)}" data-foto-nome="${escapar(nome)}" aria-label="Enviar foto de ${escapar(nome)}">📷 Enviar foto</button></div>`;
}
async function chamarStorage(caminho, opcoes) {
  const opts = opcoes || {};
  const cabecalhos = { apikey: BACKEND.chave };
  if (sessaoAtual) cabecalhos.Authorization = "Bearer " + sessaoAtual.access_token;
  if (opts.tipo) cabecalhos["Content-Type"] = opts.tipo;
  if (opts.upsert) cabecalhos["x-upsert"] = "true";
  const resposta = await fetch(BACKEND.url + caminho, {
    method: opts.metodo || "GET", headers: cabecalhos, body: opts.corpo,
    credentials: "omit", referrerPolicy: "no-referrer" });
  if (!resposta.ok) {
    const erro = new Error("storage-" + resposta.status);
    erro.status = resposta.status;
    try { erro.detalhe = String((await resposta.json()).message || ""); }
    catch (e) { erro.detalhe = ""; }
    throw erro;
  }
  return resposta;
}
async function apagarObjetoFoto(bucket, caminho) {
  if (!caminho) return;
  try {
    await chamarStorage("/storage/v1/object/" + bucket + "/" +
      caminho.split("/").map(encodeURIComponent).join("/"),
      { metodo: "DELETE" });
  } catch (e) { /* limpeza posterior pelo administrador */ }
}
function reduzirFoto(arquivo) {
  return new Promise((resolve, reject) => {
    const url = URL.createObjectURL(arquivo);
    const imagem = new Image();
    imagem.onload = () => {
      URL.revokeObjectURL(url);
      let largura = imagem.naturalWidth, altura = imagem.naturalHeight;
      const maior = Math.max(largura, altura);
      if (maior > 1280) {
        largura = Math.round(largura * 1280 / maior);
        altura = Math.round(altura * 1280 / maior);
      }
      const tentar = (l, a, qualidade) => {
        const tela = document.createElement("canvas");
        tela.width = l; tela.height = a;
        tela.getContext("2d").drawImage(imagem, 0, 0, l, a);
        tela.toBlob(blob => {
          if (!blob) { reject(new Error("foto-invalida")); return; }
          if (blob.size <= 550000) { resolve(blob); return; }
          if (qualidade > 0.5) tentar(l, a, qualidade - 0.12);
          else if (l > 640) tentar(Math.round(l * 0.75), Math.round(a * 0.75), 0.7);
          else resolve(blob);
        }, "image/jpeg", qualidade);
      };
      tentar(largura, altura, 0.82);
    };
    imagem.onerror = () => { URL.revokeObjectURL(url); reject(new Error("foto-invalida")); };
    imagem.src = url;
  });
}
let alvoFoto = null;
document.addEventListener("click", evento => {
  const botao = evento.target.closest("[data-enviar-foto]");
  if (!botao) return;
  const msgConta = document.getElementById("login-msg");
  if (!sessaoAtual || !sessaoAtual.user.id) {
    if (msgConta) msgConta.textContent = "Entre com Google para enviar foto. Envio somente para maiores de 18 anos.";
    document.getElementById("conta").scrollIntoView({ behavior: "smooth" });
    return;
  }
  alvoFoto = { tipo: botao.dataset.enviarFoto, id: botao.dataset.fotoId,
               nome: botao.dataset.fotoNome };
  document.getElementById("foto-alvo").textContent = alvoFoto.nome;
  document.getElementById("foto-msg").textContent =
    estado.faixa && estado.faixa !== "18+" && !souAdmin
      ? "Enviar foto é somente para maiores de 18 anos." : "";
  const dialogo = document.getElementById("dialogo-foto");
  if (dialogo && typeof dialogo.showModal === "function" && !dialogo.open)
    dialogo.showModal();
});
const formFoto = document.getElementById("form-foto");
if (formFoto) {
  const campoArquivo = document.getElementById("foto-arquivo");
  campoArquivo.addEventListener("change", () => {
    const previa = document.getElementById("foto-previa");
    const arquivo = campoArquivo.files && campoArquivo.files[0];
    if (arquivo) { previa.src = URL.createObjectURL(arquivo); previa.hidden = false; }
    else previa.hidden = true;
  });
  document.getElementById("foto-cancelar").addEventListener("click", () =>
    document.getElementById("dialogo-foto").close());
  formFoto.addEventListener("submit", async evento => {
    evento.preventDefault();
    const msg = document.getElementById("foto-msg");
    if (!alvoFoto || !sessaoAtual) return;
    const arquivo = campoArquivo.files && campoArquivo.files[0];
    const credito = textoLimpo(document.getElementById("foto-credito").value, 100);
    if (!arquivo || !/^image\/(jpeg|png|webp)$/.test(arquivo.type)) {
      msg.textContent = "Escolha uma foto JPG, PNG ou WebP."; return;
    }
    if (credito.length < 2 || temDadoPessoalOuLink(credito)) {
      msg.textContent = "Informe o crédito, sem link, e-mail ou telefone."; return;
    }
    if (!document.getElementById("foto-autorizacao").checked ||
        !document.getElementById("foto-sem-menor").checked) {
      msg.textContent = "Confirme a autorização e a ausência de menor identificável.";
      return;
    }
    const enviar = document.getElementById("foto-enviar");
    enviar.disabled = true;
    msg.textContent = "Reduzindo e enviando a foto…";
    let caminho = "";
    try {
      const reduzida = await reduzirFoto(arquivo);
      if (reduzida.size > 614400) throw new Error("foto-grande");
      await renovarSessaoSePreciso();
      caminho = sessaoAtual.user.id + "/" +
        (crypto.randomUUID ? crypto.randomUUID() : Date.now() + "-foto") + ".jpg";
      await chamarStorage("/storage/v1/object/fotos-pendentes/" + caminho,
        { metodo: "POST", corpo: reduzida, tipo: "image/jpeg" });
      await chamarBackend("/rest/v1/rpc/submit_photo", {
        metodo: "POST", autenticado: true,
        corpo: { p_target_kind: alvoFoto.tipo, p_target_id: alvoFoto.id,
                 p_storage_path: caminho, p_credit: credito } });
      msg.textContent = "Foto enviada. Ela fica oculta até a aprovação e depois aparece com crédito.";
      formFoto.reset();
      document.getElementById("foto-previa").hidden = true;
      carregarMinhasFotos();
      setTimeout(() => document.getElementById("dialogo-foto").close(), 1600);
    } catch (e) {
      if (caminho) await apagarObjetoFoto("fotos-pendentes", caminho);
      msg.textContent = mensagemLimite(e) ||
        (e.message === "foto-grande" || e.message === "foto-invalida"
          ? "Não foi possível preparar esta foto. Tente outra imagem."
          : "O servidor não aceitou a foto agora. Verifique sua conexão.");
    } finally { enviar.disabled = false; }
  });
}
async function carregarMinhasFotos() {
  const secao = document.getElementById("minhas-fotos");
  const lista = document.getElementById("lista-minhas-fotos");
  if (!secao || !lista) return;
  if (!sessaoAtual || !sessaoAtual.user.id) {
    secao.hidden = true;
    minhasFotosResumo = { total: 0, pendentes: 0, aprovadas: 0 };
    desenharMinhaConta();
    return;
  }
  try {
    const linhas = await chamarBackend("/rest/v1/rpc/my_photos", {
      metodo: "POST", autenticado: true, corpo: {} });
    const fotos = Array.isArray(linhas) ? linhas : [];
    minhasFotosResumo = {
      total: fotos.length,
      pendentes: fotos.filter(f => f.status === "pending").length,
      aprovadas: fotos.filter(f => f.status === "approved").length
    };
    desenharMinhaConta();
    secao.hidden = fotos.length === 0;
    const rotulos = { pending: "Aguardando aprovação", approved: "Aprovada e no card",
                      rejected: "Não aprovada", removed: "Removida" };
    lista.innerHTML = fotos.map(f => `
      <article class="cartao">
        <h3>${escapar(f.target_name || "Local")}</h3>
        <p class="meta">${escapar(rotulos[f.status] || f.status)} · Crédito: ${escapar(f.credit || "")}</p>
        <div class="acoes"><button type="button" class="botao-secundario" data-apagar-minha-foto="${escapar(f.id)}">Retirar foto</button></div>
      </article>`).join("");
  } catch (e) { secao.hidden = true; }
}
document.addEventListener("click", async evento => {
  const botao = evento.target.closest("[data-apagar-minha-foto]");
  if (!botao) return;
  if (!window.confirm("Retirar esta foto? Se estiver no card, ela sai do aplicativo.")) return;
  const msg = document.getElementById("minhas-fotos-msg");
  botao.disabled = true;
  try {
    await renovarSessaoSePreciso();
    const resultado = await chamarBackend("/rest/v1/rpc/delete_my_photo", {
      metodo: "POST", autenticado: true, corpo: { p_photo: botao.dataset.apagarMinhaFoto } });
    if (resultado && resultado.storage_path)
      await apagarObjetoFoto("fotos-pendentes", resultado.storage_path);
    if (msg) msg.textContent = "Foto retirada.";
    carregarMinhasFotos();
    await carregarDadosReais(); desenharTudo();
  } catch (e) {
    if (msg) msg.textContent = "Não foi possível retirar agora. Tente novamente.";
    botao.disabled = false;
  }
});
async function retirarMinhasFotos() {
  try {
    const linhas = await chamarBackend("/rest/v1/rpc/my_photos", {
      metodo: "POST", autenticado: true, corpo: {} });
    for (const f of (Array.isArray(linhas) ? linhas : [])) {
      try {
        const resultado = await chamarBackend("/rest/v1/rpc/delete_my_photo", {
          metodo: "POST", autenticado: true, corpo: { p_photo: f.id } });
        if (resultado && resultado.storage_path)
          await apagarObjetoFoto("fotos-pendentes", resultado.storage_path);
      } catch (e) { /* a conta segue para apagar; foto cai junto no servidor */ }
    }
  } catch (e) { /* sem fotos carregadas */ }
}
/* Administrador: ver a foto pendente (endereço temporário), aprovar
   copiando para o espaço público ou recusar apagando o arquivo. */
async function mostrarFotosPendentesAdmin() {
  const imagens = document.querySelectorAll("[data-foto-pendente]");
  for (const img of imagens) {
    try {
      const dados = await chamarBackend(
        "/storage/v1/object/sign/fotos-pendentes/" +
        img.dataset.fotoPendente.split("/").map(encodeURIComponent).join("/"),
        { metodo: "POST", autenticado: true, corpo: { expiresIn: 600 } });
      if (dados && dados.signedURL) img.src = BACKEND.url + "/storage/v1" + dados.signedURL;
    } catch (e) { img.alt = "Não foi possível mostrar a foto agora."; }
  }
}
async function moderarFotoAdmin(botao, id, aprovar) {
  const msg = document.getElementById("admin-msg");
  if (!window.confirm(aprovar
    ? "Aprovar esta foto? Ela passa a aparecer no card, com crédito."
    : "Não aprovar esta foto? O arquivo enviado será apagado.")) return;
  botao.disabled = true;
  try {
    await renovarSessaoSePreciso();
    const pendentes = await chamarBackend("/rest/v1/rpc/admin_pending_photos", {
      metodo: "POST", autenticado: true, corpo: {} });
    const foto = (Array.isArray(pendentes) ? pendentes : []).find(f => f.id === id);
    if (!foto) throw new Error("foto-nao-pendente");
    let urlPublica = null;
    if (aprovar) {
      const assinatura = await chamarBackend(
        "/storage/v1/object/sign/fotos-pendentes/" +
        foto.storage_path.split("/").map(encodeURIComponent).join("/"),
        { metodo: "POST", autenticado: true, corpo: { expiresIn: 600 } });
      const resposta = await fetch(BACKEND.url + "/storage/v1" + assinatura.signedURL,
        { credentials: "omit", referrerPolicy: "no-referrer" });
      if (!resposta.ok) throw new Error("foto-download");
      const arquivo = await resposta.blob();
      const caminhoPublico = "aprovadas/" + foto.target_kind + "-" +
        foto.target_id + "-" + foto.id + ".jpg";
      await chamarStorage("/storage/v1/object/app-images/" + caminhoPublico,
        { metodo: "POST", corpo: arquivo, tipo: "image/jpeg", upsert: true });
      urlPublica = BACKEND.url + "/storage/v1/object/public/app-images/" + caminhoPublico;
    }
    const resultado = await chamarBackend("/rest/v1/rpc/admin_moderate_photo", {
      metodo: "POST", autenticado: true,
      corpo: { p_photo: id, p_status: aprovar ? "approved" : "rejected",
               p_public_url: urlPublica } });
    await apagarObjetoFoto("fotos-pendentes", foto.storage_path);
    if (resultado && resultado.url_anterior) {
      const antigo = String(resultado.url_anterior).split("/app-images/")[1];
      if (antigo) await apagarObjetoFoto("app-images", antigo);
    }
    registrarDecisaoAdmin(aprovar ? "foto-aprovar" : "foto-recusar");
    if (msg) msg.textContent = aprovar ? "Foto aprovada e publicada no card." : "Foto não aprovada e arquivo apagado.";
    await carregarAdmin();
    await carregarDadosReais(); desenharTudo();
  } catch (e) {
    if (msg) msg.textContent = "Não foi possível concluir agora. Verifique sua conta de administrador.";
    botao.disabled = false;
  }
}

prepararConta();
desenharTudo();
carregarDadosReais();


/* Clima em Uruguaiana (Open-Meteo, gratuito e sem chave).
   Coordenadas fixas da cidade: nenhuma localização é pedida.
   Cache curto no aparelho; se a fonte falhar, mostra a última
   leitura guardada com aviso, ou mensagem honesta — nunca inventa. */
(function climaCidade() {
  const msg = document.getElementById("clima-msg");
  const agora = document.getElementById("clima-agora");
  const dias = document.getElementById("clima-dias");
  const tentar = document.getElementById("clima-tentar");
  if (!msg || !agora || !dias || !tentar) return;
  const CHAVE = "conecta-clima-cache";
  const VALIDADE_MS = 30 * 60 * 1000;
  const URL_CLIMA = "https://api.open-meteo.com/v1/forecast?latitude=-29.76&longitude=-57.09"
    + "&current=temperature_2m,apparent_temperature,weather_code,wind_speed_10m"
    + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
    + "&timezone=America%2FSao_Paulo&forecast_days=5";

  function condicao(codigo) {
    const mapa = {
      0: ["☀️", "Céu limpo"], 1: ["🌤️", "Quase limpo"], 2: ["⛅", "Parcialmente nublado"],
      3: ["☁️", "Nublado"], 45: ["🌫️", "Neblina"], 48: ["🌫️", "Neblina"],
      51: ["🌦️", "Garoa leve"], 53: ["🌦️", "Garoa"], 55: ["🌦️", "Garoa forte"],
      56: ["🌦️", "Garoa gelada"], 57: ["🌦️", "Garoa gelada"],
      61: ["🌧️", "Chuva leve"], 63: ["🌧️", "Chuva"], 65: ["🌧️", "Chuva forte"],
      66: ["🌧️", "Chuva gelada"], 67: ["🌧️", "Chuva gelada"],
      71: ["❄️", "Neve leve"], 73: ["❄️", "Neve"], 75: ["❄️", "Neve forte"], 77: ["❄️", "Neve"],
      80: ["🌦️", "Pancadas leves"], 81: ["🌧️", "Pancadas de chuva"], 82: ["⛈️", "Pancadas fortes"],
      85: ["❄️", "Neve"], 86: ["❄️", "Neve"],
      95: ["⛈️", "Trovoada"], 96: ["⛈️", "Trovoada com granizo"], 99: ["⛈️", "Trovoada com granizo"]
    };
    return mapa[codigo] || ["🌡️", "Tempo variável"];
  }
  function numero(valor) { return typeof valor === "number" && isFinite(valor) ? Math.round(valor) : null; }
  function dica(dados) {
    const codigo = dados.current.weather_code;
    const temp = dados.current.temperature_2m;
    const chuvaHoje = dados.daily.precipitation_probability_max
      ? dados.daily.precipitation_probability_max[0] : null;
    if (codigo >= 95) return "Trovoada: melhor encontro em lugar coberto.";
    if ((codigo >= 51 && codigo <= 67) || (codigo >= 80 && codigo <= 82) || (chuvaHoje !== null && chuvaHoje >= 60))
      return "Chance de chuva: leve guarda-chuva ou prefira lugar coberto.";
    if (temp >= 32) return "Calor forte: água, sombra e protetor solar.";
    if (temp <= 12) return "Frio: leve agasalho para encontro ao ar livre.";
    return "Tempo bom para encontro ao ar livre.";
  }
  function nomeDia(dataISO, indice) {
    if (indice === 0) return "Hoje";
    if (indice === 1) return "Amanhã";
    const data = new Date(dataISO + "T12:00:00");
    return data.toLocaleDateString("pt-BR", { weekday: "short" }).replace(".", "");
  }
  function desenhar(dados, guardadoEm) {
    const atual = dados.current, diario = dados.daily;
    const [icone, texto] = condicao(atual.weather_code);
    document.getElementById("clima-icone").textContent = icone;
    document.getElementById("clima-temp").textContent = numero(atual.temperature_2m) + "°C";
    document.getElementById("clima-condicao").textContent = texto + " agora";
    const partes = [];
    if (numero(atual.apparent_temperature) !== null)
      partes.push("Sensação de " + numero(atual.apparent_temperature) + "°C");
    if (numero(diario.temperature_2m_min[0]) !== null && numero(diario.temperature_2m_max[0]) !== null)
      partes.push("hoje entre " + numero(diario.temperature_2m_min[0]) + "°C e " + numero(diario.temperature_2m_max[0]) + "°C");
    if (numero(atual.wind_speed_10m) !== null)
      partes.push("vento de " + numero(atual.wind_speed_10m) + " km/h");
    document.getElementById("clima-detalhes").textContent = partes.join(" · ") + ".";
    document.getElementById("clima-dica").textContent = dica(dados);
    const destaqueClima = document.getElementById("destaque-clima-texto");
    const destaqueClimaTitulo = document.getElementById("destaque-clima-titulo");
    if (destaqueClimaTitulo) destaqueClimaTitulo.textContent =
      icone + " " + numero(atual.temperature_2m) + "°C · " + texto;
    if (destaqueClima) destaqueClima.textContent = dica(dados);
    dias.textContent = "";
    diario.time.slice(0, 5).forEach((dataISO, i) => {
      const [iconeDia, textoDia] = condicao(diario.weather_code[i]);
      const li = document.createElement("li");
      const nome = document.createElement("span"); nome.className = "clima-dia-nome";
      nome.textContent = nomeDia(dataISO, i);
      const temp = document.createElement("span"); temp.className = "clima-dia-temp";
      temp.textContent = iconeDia + " " + numero(diario.temperature_2m_min[i]) + "°–"
        + numero(diario.temperature_2m_max[i]) + "°C";
      const chuva = document.createElement("span"); chuva.className = "clima-dia-chuva";
      const chance = diario.precipitation_probability_max
        ? numero(diario.precipitation_probability_max[i]) : null;
      chuva.textContent = textoDia + (chance !== null ? " · chuva " + chance + "%" : "");
      li.append(nome, temp, chuva);
      dias.appendChild(li);
    });
    agora.hidden = false;
    dias.hidden = false;
    tentar.hidden = true;
    if (guardadoEm) {
      const minutos = Math.max(1, Math.round((Date.now() - guardadoEm) / 60000));
      msg.textContent = "Última leitura guardada há " + minutos + " min. A fonte não respondeu agora.";
    } else {
      msg.textContent = "";
    }
  }
  function valido(dados) {
    return dados && dados.current && numero(dados.current.temperature_2m) !== null
      && dados.daily && Array.isArray(dados.daily.time) && dados.daily.time.length > 0
      && Array.isArray(dados.daily.temperature_2m_max);
  }
  function lerCache() {
    try {
      const guardado = JSON.parse(localStorage.getItem(CHAVE));
      if (guardado && valido(guardado.dados) && typeof guardado.em === "number") return guardado;
    } catch (e) { /* sem cache */ }
    return null;
  }
  async function carregar() {
    const cache = lerCache();
    if (cache && Date.now() - cache.em < VALIDADE_MS) { desenhar(cache.dados, 0); return; }
    try {
      const resposta = await fetch(URL_CLIMA, { headers: { "Accept": "application/json" } });
      if (!resposta.ok) throw new Error("fonte");
      const dados = await resposta.json();
      if (!valido(dados)) throw new Error("fonte");
      try { localStorage.setItem(CHAVE, JSON.stringify({ em: Date.now(), dados })); } catch (e) { /* sem armazenamento */ }
      desenhar(dados, 0);
    } catch (e) {
      if (cache) { desenhar(cache.dados, cache.em); return; }
      agora.hidden = true;
      dias.hidden = true;
      msg.textContent = "Clima indisponível agora. O restante do aplicativo funciona normalmente.";
      const destaqueClima = document.getElementById("destaque-clima-texto");
      if (destaqueClima) destaqueClima.textContent = "Clima indisponível agora.";
      tentar.hidden = false;
    }
  }
  tentar.addEventListener("click", () => {
    tentar.hidden = true;
    msg.textContent = "Carregando o clima…";
    carregar();
  });
  /* Internet lenta: cache aparece na hora; rede espera a tela respirar.
     No modo economia de dados, só busca se a pessoa tocar. */
  const cacheClima = lerCache();
  if (cacheClima && Date.now() - cacheClima.em < VALIDADE_MS) carregar();
  else if (navigator.connection && navigator.connection.saveData) {
    if (cacheClima) desenhar(cacheClima.dados, cacheClima.em);
    else { msg.textContent = "Modo economia de dados: toque para carregar o clima."; tentar.hidden = false; }
  } else if ("requestIdleCallback" in window) requestIdleCallback(carregar, { timeout: 2500 });
  else setTimeout(carregar, 1200);
})();

/* Fronteira: cotação peso/real (AwesomeAPI, gratuita e sem chave).
   Referência apenas, com data/hora da fonte; falha mostra última
   leitura guardada com aviso ou mensagem honesta — nunca inventa. */
(function fronteiraCotacao() {
  const msg = document.getElementById("fronteira-msg");
  const caixa = document.getElementById("fronteira-cotacao");
  const tentar = document.getElementById("fronteira-tentar");
  if (!msg || !caixa || !tentar) return;
  const CHAVE = "conecta-fronteira-cache";
  const VALIDADE_MS = 30 * 60 * 1000;
  const URL_COTACAO = "https://economia.awesomeapi.com.br/json/last/ARS-BRL";
  const fmt = (v, casas) => v.toLocaleString("pt-BR", { minimumFractionDigits: casas, maximumFractionDigits: casas });
  function valido(d) {
    const c = d && d.ARSBRL;
    return c && isFinite(parseFloat(c.bid)) && parseFloat(c.bid) > 0 && typeof c.create_date === "string";
  }
  function desenhar(dados, guardadoEm) {
    const bid = parseFloat(dados.ARSBRL.bid);
    document.getElementById("fronteira-valor").textContent = "R$ 1 = " + fmt(1 / bid, 2) + " pesos";
    document.getElementById("fronteira-equivalencia").textContent =
      "1.000 pesos ≈ R$ " + fmt(1000 * bid, 2) + " · R$ 100 ≈ " + fmt(100 / bid, 0) + " pesos";
    const quando = new Date(dados.ARSBRL.create_date.replace(" ", "T"));
    document.getElementById("fronteira-data").textContent = isNaN(quando)
      ? "Cotação de referência da fonte."
      : "Cotação de " + quando.toLocaleDateString("pt-BR") + " às "
        + quando.toLocaleTimeString("pt-BR", { hour: "2-digit", minute: "2-digit" }) + ".";
    const destaqueFronteira = document.getElementById("destaque-fronteira-texto");
    if (destaqueFronteira) destaqueFronteira.textContent =
      "R$ 1 = " + fmt(1 / bid, 2) + " pesos (referência). Documentos para atravessar.";
    caixa.hidden = false;
    tentar.hidden = true;
    msg.textContent = guardadoEm
      ? "Última leitura guardada há " + Math.max(1, Math.round((Date.now() - guardadoEm) / 60000)) + " min. A fonte não respondeu agora."
      : "";
  }
  function lerCache() {
    try {
      const g = JSON.parse(localStorage.getItem(CHAVE));
      if (g && valido(g.dados) && typeof g.em === "number") return g;
    } catch (e) { /* sem cache */ }
    return null;
  }
  async function carregar() {
    const cache = lerCache();
    if (cache && Date.now() - cache.em < VALIDADE_MS) { desenhar(cache.dados, 0); return; }
    try {
      const resposta = await fetch(URL_COTACAO, { headers: { "Accept": "application/json" } });
      if (!resposta.ok) throw new Error("fonte");
      const dados = await resposta.json();
      if (!valido(dados)) throw new Error("fonte");
      try { localStorage.setItem(CHAVE, JSON.stringify({ em: Date.now(), dados })); } catch (e) { /* sem armazenamento */ }
      desenhar(dados, 0);
    } catch (e) {
      if (cache) { desenhar(cache.dados, cache.em); return; }
      caixa.hidden = true;
      msg.textContent = "Cotação indisponível agora. Documentos e horário abaixo seguem valendo.";
      tentar.hidden = false;
    }
  }
  tentar.addEventListener("click", () => {
    tentar.hidden = true;
    msg.textContent = "Carregando a cotação…";
    carregar();
  });
  const cacheFronteira = lerCache();
  if (cacheFronteira && Date.now() - cacheFronteira.em < VALIDADE_MS) carregar();
  else if (navigator.connection && navigator.connection.saveData) {
    if (cacheFronteira) desenhar(cacheFronteira.dados, cacheFronteira.em);
    else { msg.textContent = "Modo economia de dados: toque para carregar a cotação."; tentar.hidden = false; }
  } else if ("requestIdleCallback" in window) requestIdleCallback(carregar, { timeout: 3000 });
  else setTimeout(carregar, 1600);
})();

/* Ajuda de instalação (iPhone, Android e computador) */
(function ajudaInstalar() {
  const secao = document.getElementById("instalar");
  if (!secao) return;
  const texto = document.getElementById("instalar-texto");
  const botao = document.getElementById("instalar-botao");
  const fechar = document.getElementById("instalar-fechar");
  const jaInstalado = window.matchMedia("(display-mode: standalone)").matches || window.navigator.standalone === true;
  let dispensado = false;
  try { dispensado = localStorage.getItem("bora-instalar-dispensado") === "1"; } catch (e) { /* sem armazenamento */ }
  if (jaInstalado || dispensado) return;
  const ua = navigator.userAgent || "";
  const iOS = /iPhone|iPad|iPod/.test(ua) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
  const android = /Android/.test(ua);
  if (iOS) {
    texto.innerHTML = "No <strong>iPhone ou iPad</strong>: abre este endereço no <strong>Safari</strong>, toca em <strong>Compartilhar</strong> (o quadrado com a seta para cima) e depois em <strong>Adicionar à Tela de Início</strong>. Confirma em <strong>Adicionar</strong> e pronto.";
  } else if (android) {
    texto.innerHTML = "No <strong>Android</strong>: toca no botão abaixo ou abre o menu do navegador (três pontinhos) e escolhe <strong>Instalar aplicativo</strong> ou <strong>Adicionar à tela inicial</strong>.";
  } else {
    texto.innerHTML = "No <strong>computador</strong>: usa o ícone de instalar na barra de endereço do navegador ou o menu do navegador e escolhe <strong>Instalar Conecta Uruguaiana</strong>. Também dá para usar direto aqui no navegador, sem instalar.";
  }
  secao.hidden = false;
  let convite = null;
  window.addEventListener("beforeinstallprompt", (evento) => {
    evento.preventDefault();
    convite = evento;
    botao.hidden = false;
  });
  botao.addEventListener("click", async () => {
    if (!convite) return;
    convite.prompt();
    try { await convite.userChoice; } catch (e) { /* pessoa decidiu */ }
    convite = null;
    botao.hidden = true;
  });
  window.addEventListener("appinstalled", () => { secao.hidden = true; });
  fechar.addEventListener("click", () => {
    secao.hidden = true;
    try { localStorage.setItem("bora-instalar-dispensado", "1"); } catch (e) { /* sem armazenamento */ }
  });
})();

/* Telefones úteis verificados em fontes oficiais (02/01/2027). */
(function telefonesUteis(){
  const lista=document.getElementById("lista-telefones"); if(!lista) return;
  const campo=document.getElementById("campo-telefones");
  const vazio=document.getElementById("telefones-vazio");
  const itens=[
    ["Brigada Militar","190","Emergência policial"],
    ["SAMU","192","Urgência de saúde"],
    ["Bombeiros","193","Incêndio e resgate"],
    ["Disque 100","100","Criança ou adolescente em risco"],
    ["Atendimento à Mulher","180","Violência contra a mulher"],
    ["Centro de Valorização da Vida","188","Apoio emocional, 24 horas"],
    ["Defesa Civil","199","Enchente e desastre"],
    ["Guarda Civil Municipal","153","Segurança municipal"],
    ["Prefeitura de Uruguaiana","(55) 3911-3018","Atendimento das 8h às 14h"],
    ["Hospital Santa Casa","(55) 3414-5500","Hospital da cidade"],
    ["UPA 24 horas","(55) 3911-3031","Pronto atendimento"],
    ["Estação Rodoviária","(55) 3412-4859","Ônibus e passagens"],
    ["Aeroporto Rubem Berta","(55) 3413-1314","Voos e informações"],
    ["Secretaria de Turismo","(55) 3911-3072","Informações ao visitante"],
    ["Conselho Tutelar","(55) 3912-6099","Proteção de crianças e adolescentes"]
  ];
  function desenhar(){
    const termo=normalizarBusca(campo?campo.value:"");
    lista.innerHTML=""; let achou=0;
    itens.forEach(([nome,numero,descricao])=>{
      if(termo && !normalizarBusca(nome+" "+numero+" "+descricao).includes(termo)) return;
      achou++;
      const card=document.createElement("article"); card.className="cartao telefone-cartao";
      const h=document.createElement("h3"); h.textContent=nome;
      const d=document.createElement("p"); d.className="meta"; d.textContent=descricao;
      const n=document.createElement("p"); n.className="telefone-numero"; n.textContent=numero;
      const a=document.createElement("a"); a.className="botao-link"; a.href="tel:"+numero.replace(/[^0-9]/g,""); a.textContent="📞 Ligar"; a.setAttribute("aria-label","Ligar para "+nome+", "+numero);
      card.append(h,d,n,a); lista.appendChild(card);
    });
    if(vazio) vazio.hidden=achou>0;
  }
  if(campo) campo.addEventListener("input",desenhar);
  desenhar();
})();

if ("serviceWorker" in navigator) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("sw.js").then(r=>r.update()).catch(() => { /* offline é bônus nesta etapa */ });
  });
}

/* Menu inferior: destaca a seção visível e foca a busca ao tocar. */
(function menuInferior(){
  const links=[...document.querySelectorAll(".menu-inferior a[data-menu]")];
  if(!links.length) return;
  const alvos={inicio:"inicio",encontros:"roles",mapa:"mapa",buscar:"buscar",conta:"conta"};
  function ativar(chave){
    links.forEach(a=>{
      const ativo=a.dataset.menu===chave;
      a.classList.toggle("ativo",ativo);
      if(ativo) a.setAttribute("aria-current","true"); else a.removeAttribute("aria-current");
    });
  }
  ativar("inicio");
  links.forEach(a=>a.addEventListener("click",()=>{
    ativar(a.dataset.menu);
    if(a.dataset.menu==="buscar"){
      setTimeout(()=>{const c=document.getElementById("campo-busca"); if(c) c.focus({preventScroll:true});},450);
    }
  }));
  if("IntersectionObserver" in window){
    const obs=new IntersectionObserver(entradas=>{
      entradas.filter(e=>e.isIntersecting)
        .sort((a,b)=>b.intersectionRatio-a.intersectionRatio)
        .slice(0,1)
        .forEach(e=>{
          const chave=Object.keys(alvos).find(k=>alvos[k]===e.target.id);
          if(chave) ativar(chave);
        });
    },{rootMargin:"-25% 0px -55% 0px",threshold:[0,.1,.35]});
    Object.values(alvos).forEach(id=>{const el=document.getElementById(id); if(el) obs.observe(el);});
  }
})();

/* Acessibilidade: campo inválido marcado para leitor de tela;
   ao corrigir, a marca sai. */
document.addEventListener("invalid", evento => {
  if (evento.target && evento.target.setAttribute)
    evento.target.setAttribute("aria-invalid", "true");
}, true);
document.addEventListener("input", evento => {
  if (evento.target && evento.target.removeAttribute)
    evento.target.removeAttribute("aria-invalid");
}, true);
