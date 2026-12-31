"use strict";

/* Bora, Uruguaiana! — versão inicial instalável (PWA).
   Demonstração local: dados de exemplo rotulados, estado guardado só neste
   aparelho (localStorage). Sem login, sem senha e sem cobrança nesta etapa. */

const TIPOS = {
  esporte: "Esporte", jovens: "Jovens", rimas: "Rimas e música",
  cursos: "Estudo e trabalho", cultura: "Cultura", natureza: "Natureza",
  noite: "Comida e noite"
};
const PERIODOS = { dia: "Dia", noite: "Noite", madrugada: "Madrugada" };

/* Rolês de EXEMPLO (contagens também são exemplos). */
const ROLES_EXEMPLO = [
  { id: "bike", titulo: "Passeio de bicicleta", tipo: "esporte", periodo: "dia",
    local: "Saída da Praça Barão do Rio Branco (exemplo)", horario: "domingo, 8h",
    vao: 18, interesse: 26 },
  { id: "jovens", titulo: "Encontro de jovens", tipo: "jovens", periodo: "noite",
    local: "Parcão (exemplo)", horario: "sexta, 19h", vao: 32, interesse: 41 },
  { id: "rimas", titulo: "Encontro de rimas", tipo: "rimas", periodo: "noite",
    local: "Praça Barão do Rio Branco (exemplo)", horario: "sábado, 20h",
    vao: 23, interesse: 35 },
  { id: "curso", titulo: "Curso de qualificação", tipo: "cursos", periodo: "dia",
    local: "Centro (exemplo)", horario: "segunda a sexta, 14h", vao: 12, interesse: 30 },
  { id: "teatro", titulo: "Palestra no Teatro Rosalina", tipo: "cultura", periodo: "noite",
    local: "Teatro Municipal Rosalina Pandolfo Lisboa (exemplo)", horario: "quinta, 19h30",
    vao: 45, interesse: 58 },
  { id: "caminhada", titulo: "Caminhada no Parcão", tipo: "natureza", periodo: "dia",
    local: "Parcão (exemplo)", horario: "sábado, 7h30", vao: 9, interesse: 14 },
  { id: "violao", titulo: "Roda de violão e mate", tipo: "rimas", periodo: "madrugada",
    local: "Orla do Rio Uruguai (exemplo)", horario: "sábado, 0h30", vao: 7, interesse: 11 },
  { id: "feira", titulo: "Feira de artesanato", tipo: "cultura", periodo: "dia",
    local: "Praça Barão do Rio Branco (exemplo)", horario: "domingo, 10h",
    vao: 27, interesse: 39 }
];

/* Estabelecimentos de EXEMPLO, sem nome real, endereço ou horário real. */
const ESTABELECIMENTOS_EXEMPLO = [
  { nome: "Cafeteria (exemplo)", periodo: "dia", detalhe: "Café e lanches durante o dia.",
    horario: "Horário de exemplo: 8h às 18h" },
  { nome: "Loja do Centro (exemplo)", periodo: "dia", detalhe: "Comércio em horário comercial.",
    horario: "Horário de exemplo: 9h às 18h" },
  { nome: "Restaurante (exemplo)", periodo: "noite", detalhe: "Jantar e encontro com a galera.",
    horario: "Horário de exemplo: 18h às 23h" },
  { nome: "Bar com música (exemplo)", periodo: "noite", detalhe: "Música ao vivo à noite.",
    horario: "Horário de exemplo: 19h à 0h" },
  { nome: "Lanchonete da madrugada (exemplo)", periodo: "madrugada",
    detalhe: "Lanche depois do rolê.", horario: "Horário de exemplo: 0h às 5h" }
];

/* Pontos turísticos reais da cidade (sem foto até confirmar uma foto do
   lugar exato com uso liberado). Contagens de exemplo. */
const TURISMO = [
  { id: "praca", nome: "Praça Barão do Rio Branco", detalhe: "O coração do Centro, ponto de encontro da cidade.", vao: 54, interesse: 80 },
  { id: "parcao", nome: "Parcão", detalhe: "Parque para caminhada, esporte e mate com a galera.", vao: 38, interesse: 52 },
  { id: "ponte", nome: "Ponte Internacional", detalhe: "A ponte sobre o Rio Uruguai, ligando Uruguaiana a Paso de los Libres.", vao: 61, interesse: 90 },
  { id: "orla", nome: "Orla do Rio Uruguai", detalhe: "Pôr do sol na beira do rio.", vao: 47, interesse: 73 },
  { id: "teatro-rosalina", nome: "Teatro Municipal Rosalina Pandolfo Lisboa", detalhe: "Palco de peças, palestras e formaturas da cidade.", vao: 22, interesse: 34 },
  { id: "catedral", nome: "Catedral Sant'Ana", detalhe: "Marco histórico e religioso no Centro.", vao: 15, interesse: 21 }
];
const ARREDORES = [
  { id: "sossego", nome: "Bodega Sossego", detalhe: "Vinícola nos arredores de Uruguaiana; visita e degustação com agendamento.", vao: 13, interesse: 29 },
  { id: "libres", nome: "Paso de los Libres", detalhe: "A cidade argentina do outro lado da ponte.", vao: 44, interesse: 66 },
  { id: "sanchuri", nome: "Barragem Sanchuri", detalhe: "Passeio de natureza nos arredores da cidade.", vao: 10, interesse: 18 },
  { id: "formosa", nome: "Praia da Formosa", detalhe: "Banho de rio nos dias de calor.", vao: 19, interesse: 31 }
];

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
           vao: contagemSegura(bruto.vao), interesse: contagemSegura(bruto.interesse) };
}
function estadoSeguro(bruto) {
  const limpo = { marcas: {}, anuncios: [], conta: null };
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
  if (bruto.conta && typeof bruto.conta === "object") {
    const tipo = bruto.conta.tipo === "empresa" ? "empresa" : "pf";
    const nome = textoLimpo(bruto.conta.nome, 60);
    /* O e-mail não é guardado nesta etapa (minimização de dados). */
    if (nome.length >= 2) {
      limpo.conta = { tipo, nome,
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

function botoes(id, vao, interesse) {
  const marca = estado.marcas[id];
  const totalVao = vao + (marca === "vou" ? 1 : 0);
  const totalInteresse = interesse + (marca === "interesse" ? 1 : 0);
  return `<div class="acoes">
      <button type="button" data-marcar="vou" data-id="${escapar(id)}" aria-pressed="${marca === "vou"}" class="${marca === "vou" ? "marcado-vou" : ""}">Vou ir</button>
      <button type="button" data-marcar="interesse" data-id="${escapar(id)}" aria-pressed="${marca === "interesse"}" class="${marca === "interesse" ? "marcado-interesse" : ""}">Tenho interesse</button>
    </div>
    <p class="contagem">${totalVao} pessoas irão · ${totalInteresse} têm interesse <span>(exemplo)</span></p>`;
}

let filtroPeriodo = "todos";
let filtroTipo = "todos";

function desenharRoles() {
  const todos = ROLES_EXEMPLO.concat(estado.anuncios);
  const visiveis = todos.filter(r =>
    (filtroPeriodo === "todos" || r.periodo === filtroPeriodo) &&
    (filtroTipo === "todos" || r.tipo === filtroTipo));
  document.getElementById("lista-roles").innerHTML = visiveis.map(r => `
    <article class="cartao">
      <span class="etiqueta cat-${escapar(r.tipo)}">${escapar(TIPOS[r.tipo] || "")}</span>
      <span class="etiqueta periodo-${escapar(r.periodo)}">${escapar(PERIODOS[r.periodo] || "")}</span>
      <h3>${escapar(r.titulo)}</h3>
      <p class="meta">${escapar(r.local)}</p>
      <p class="meta">${escapar(r.horario)}</p>
      ${botoes(r.id, r.vao || 0, r.interesse || 0)}
    </article>`).join("");
  document.getElementById("roles-vazio").hidden = visiveis.length > 0;
}

function desenharEstabelecimentos() {
  for (const periodo of ["dia", "noite", "madrugada"]) {
    document.getElementById("estab-" + periodo).innerHTML =
      ESTABELECIMENTOS_EXEMPLO.filter(e => e.periodo === periodo).map(e => `
        <article class="cartao">
          <h4>${escapar(e.nome)}</h4>
          <p class="meta">${escapar(e.detalhe)}</p>
          <p class="meta">${escapar(e.horario)}</p>
        </article>`).join("");
  }
}

function desenharLugares(elementoId, lugares) {
  document.getElementById(elementoId).innerHTML = lugares.map(l => `
    <article class="cartao">
      <div class="foto" role="img" aria-label="Foto de ${escapar(l.nome)} em breve">Foto em breve</div>
      <h3>${escapar(l.nome)}</h3>
      <p class="meta">${escapar(l.detalhe)}</p>
      ${botoes(l.id, l.vao, l.interesse)}
    </article>`).join("");
}

function desenharTudo() {
  desenharRoles();
  desenharEstabelecimentos();
  desenharLugares("lista-turismo", TURISMO);
  desenharLugares("lista-arredores", ARREDORES);
}

document.addEventListener("click", evento => {
  const botao = evento.target.closest("[data-marcar]");
  if (botao) {
    const id = botao.dataset.id;
    const marca = botao.dataset.marcar;
    estado.marcas[id] = estado.marcas[id] === marca ? undefined : marca;
    if (!estado.marcas[id]) delete estado.marcas[id];
    salvarEstado(estado);
    desenharTudo();
    return;
  }
  const fp = evento.target.closest(".filtro-periodo");
  if (fp) {
    filtroPeriodo = fp.dataset.periodo;
    document.querySelectorAll(".filtro-periodo").forEach(b => b.classList.toggle("ativo", b === fp));
    desenharRoles();
    return;
  }
  const ft = evento.target.closest(".filtro-tipo");
  if (ft) {
    filtroTipo = ft.dataset.tipo;
    document.querySelectorAll(".filtro-tipo").forEach(b => b.classList.toggle("ativo", b === ft));
    desenharRoles();
    return;
  }
  const fc = evento.target.closest(".filtro-conta");
  if (fc) {
    document.querySelectorAll(".filtro-conta").forEach(b => b.classList.toggle("ativo", b === fc));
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
    msg.textContent = "Preenche nome, local e horário do rolê para continuar.";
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
  const anuncio = anuncioSeguro({
    id: "anuncio-" + Date.now(),
    titulo,
    tipo: String(dados.get("tipo")),
    periodo: String(dados.get("periodo")),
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
  document.querySelectorAll(".filtro-periodo,.filtro-tipo").forEach(b =>
    b.classList.toggle("ativo", b.dataset.periodo === "todos" || b.dataset.tipo === "todos"));
  desenharRoles();
  msg.textContent = "Anúncio de exemplo publicado na lista de rolês (sem cobrança nesta versão).";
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
  /* Minimização: o e-mail é conferido, mas não fica guardado nesta etapa. */
  estado.conta = {
    tipo,
    nome,
    estabelecimento: textoLimpo(String(dados.get("estabelecimento") || ""), 80),
    horarios: textoLimpo(String(dados.get("horarios") || ""), 120)
  };
  salvarEstado(estado);
  msg.textContent =
    "Salvo neste aparelho, sem guardar teu e-mail. O cadastro com login seguro entra na próxima etapa.";
});

document.getElementById("apagar-dados").addEventListener("click", () => {
  estado = estadoSeguro(null);
  try { localStorage.removeItem(CHAVE_ESTADO); } catch (e) { /* sem armazenamento */ }
  desenharTudo();
  document.getElementById("privacidade-msg").textContent =
    "Pronto: marcações, anúncios de exemplo e nome salvo foram apagados deste aparelho.";
});

/* Backend: o projeto no servidor já existe, mas o login com Google só é
   liberado quando o próprio servidor confirmar que o provedor Google está
   configurado. Enquanto isso, o botão fica desativado e honesto, e a página
   de administrador continua oculta. Quando o login abrir, o fluxo será:
   entrar com Google, perguntar ao servidor se esta conta é a do
   administrador (função am_i_admin) e só então mostrar a área de ADM.
   Nenhuma decisão de permissão é tomada no aparelho: bloquear usuário,
   aprovar empresa e remover conteúdo são ações conferidas no servidor. */
(function prepararBackend() {
  const config = window.BORA_BACKEND || {};
  const configurado =
    typeof config.supabaseUrl === "string" && /^https:\/\/[a-z0-9]+\.supabase\.co$/.test(config.supabaseUrl) &&
    typeof config.supabaseAnonKey === "string" && config.supabaseAnonKey.length > 20;
  const botao = document.getElementById("login-google");
  const msg = document.getElementById("login-msg");
  if (!botao) return;
  botao.disabled = true;
  if (!configurado) {
    botao.textContent = "Continuar com Google — em preparação";
    if (msg) msg.textContent =
      "Ainda não é o login de verdade: estamos preparando o servidor. Por enquanto, usa a demonstração abaixo.";
    return;
  }
  botao.textContent = "Continuar com Google — conferindo o servidor…";
  /* Consulta pública de estado: não envia nenhum dado da pessoa, só pergunta
     ao servidor quais formas de login já estão ligadas. */
  fetch(config.supabaseUrl + "/auth/v1/settings", {
    headers: { apikey: config.supabaseAnonKey },
    credentials: "omit",
    referrerPolicy: "no-referrer"
  }).then(resposta => resposta.ok ? resposta.json() : Promise.reject(new Error("estado")))
    .then(estadoServidor => {
      const googleLigado = !!(estadoServidor && estadoServidor.external &&
        estadoServidor.external.google === true);
      if (googleLigado) {
        botao.textContent = "Continuar com Google — quase lá";
        if (msg) msg.textContent =
          "O servidor já reconhece o login com Google. Estamos ligando a entrada no aplicativo.";
      } else {
        botao.textContent = "Continuar com Google — em configuração";
        if (msg) msg.textContent =
          "Servidor criado e respondendo. Falta ligar o login com Google nele; por enquanto, usa a demonstração abaixo.";
      }
    })
    .catch(() => {
      botao.textContent = "Continuar com Google — em configuração";
      if (msg) msg.textContent =
        "Não consegui falar com o servidor agora. A demonstração abaixo continua funcionando neste aparelho.";
    });
})();

desenharTudo();

if ("serviceWorker" in navigator) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("sw.js").catch(() => { /* offline é bônus nesta etapa */ });
  });
}
