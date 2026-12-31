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
function lerEstado() {
  try { return JSON.parse(localStorage.getItem(CHAVE_ESTADO)) || {}; }
  catch (e) { return {}; }
}
function salvarEstado(estado) {
  try { localStorage.setItem(CHAVE_ESTADO, JSON.stringify(estado)); } catch (e) { /* sem armazenamento */ }
}
let estado = lerEstado();
estado.marcas = estado.marcas || {};       // id -> "vou" | "interesse"
estado.anuncios = estado.anuncios || [];   // anúncios de exemplo criados neste aparelho
estado.conta = estado.conta || null;

const PALAVROES = ["palavrao1", "palavrao2"]; // lista real entra com a moderação do servidor
function temPalavrao(texto) {
  const t = " " + texto.toLowerCase() + " ";
  return PALAVROES.some(p => t.includes(p));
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
      <button type="button" data-marcar="vou" data-id="${id}" class="${marca === "vou" ? "marcado-vou" : ""}">Vou ir</button>
      <button type="button" data-marcar="interesse" data-id="${id}" class="${marca === "interesse" ? "marcado-interesse" : ""}">Tenho interesse</button>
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
      <span class="etiqueta cat-${r.tipo}">${TIPOS[r.tipo] || r.tipo}</span>
      <span class="etiqueta periodo-${r.periodo}">${PERIODOS[r.periodo] || r.periodo}</span>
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
  const titulo = String(dados.get("titulo") || "").trim();
  const msg = document.getElementById("anuncio-msg");
  if (temPalavrao(titulo)) {
    msg.textContent = "O título tem palavrão. Ajusta o texto e tenta de novo.";
    return;
  }
  estado.anuncios.unshift({
    id: "anuncio-" + Date.now(),
    titulo,
    tipo: String(dados.get("tipo")),
    periodo: String(dados.get("periodo")),
    local: String(dados.get("local") || "").trim() + " (anúncio de exemplo)",
    horario: String(dados.get("horario") || "").trim(),
    vao: 0, interesse: 0
  });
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
  const tipo = document.querySelector(".filtro-conta.ativo").dataset.conta;
  estado.conta = {
    tipo,
    nome: String(dados.get("nome") || "").trim(),
    email: String(dados.get("email") || "").trim(),
    estabelecimento: String(dados.get("estabelecimento") || "").trim(),
    horarios: String(dados.get("horarios") || "").trim()
  };
  salvarEstado(estado);
  document.getElementById("conta-msg").textContent =
    "Salvo neste aparelho. O cadastro com login seguro entra na próxima etapa.";
});

desenharTudo();

if ("serviceWorker" in navigator) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("sw.js").catch(() => { /* offline é bônus nesta etapa */ });
  });
}
