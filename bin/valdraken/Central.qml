import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Central Valdraken no client Global - 10/12/2026 (o mesmo desenho do mod game_central do OTC).
// Carregado por um Loader no PovTimer.qml (bin/valdraken/), que entrega em "mods" os Loaders dos outros modulos.
//
// Painel de combate: o "V" fica a direita do Stand (onde ficava a bigorna do craft); os 6 favoritos ocupam o lugar
// do R e do B (a direita de Chase e do E) e uma grade 2x2 abaixo do PvP. Os botoes R / B / craft sairam.
// Leitura: <loginWebService>?central=<nome> devolve o JSON da tabela valdraken_central (o mesmo do opcode 229 do OTC):
//   { v=1, sq, fav=[ids], pg, t, ab=[{k,n}], at, hd, bl=[blocos], rd, r={ok,t} }
//   blocos: lista {h, r=[{ic,n,v,c,d,a,an}]} | texto {h, tx} | chaves {h, r=[{k,n,d,on,a}]} | botoes {h, r=[{n,a,c}]}
//     | placar {h, r=[{n,v,c,d}]} (colunas) | entrada {h, ph, a, an} (10/12/2026, Arena PvP)
//     | faixa {ic,n,d,dc, r=[{n,v,c}]} | cartoes {h, r=[{ic,n,v,c,d,st,px,pm,a,an}]} 2 por linha (12/12/2026, Guild layout A)
// Entrada no Global: o client manda TODO o teclado para a caixa do chat (testado no Meus bonus), entao o campo da
// pagina so ESPELHA o que esta escrito na caixa do chat (Chat.currentChatInput); o botao le, limpa a caixa e envia.
// Escrita (chat, pelo chatController.sendKeyword): "!central q ola" | "!central q fav a,b,c" | "!central q pg <pg> <aba>"
//   | "!central q ac <pg> <aba> <acao> <arg>". Depois de cada pedido le o JSON ate o "sq" subir.
// Abas Bonus (Bonus ativo + Meus bonus) e Forja (Craft + Legendary Tier + Imbue): uma fileira presa em cima da janela
// aberta; clicar noutra aba fecha esta e abre a irma (igual ao OTC).
Item {
  id: raiz
  width: 0; height: 0

  property var win: Window.window
  property var mods: ({})          // { bonus, mybonus, resso, craft, legendary, imbue } = Loaders do PovTimer
  property string base: ""
  property var chatCtl: null
  property QtObject chatItem: null   // o Chat do jogo (objectName "chat"): currentChatInput = texto da caixa
  property var fav: []
  property var dados: null         // ultima pagina recebida
  property int sq: 0
  property bool aberto: false
  property bool naCapa: true
  property string aviso: ""
  property string carregando: ""   // pagina pedida e ainda nao chegou
  readonly property int maxFav: 6
  readonly property color dourado: "#f2d38a"
  readonly property color verde: "#8fd16a"
  readonly property color vermelho: "#ff6a6a"
  readonly property color laranja: "#ff9c6b"
  readonly property color cinza: "#a8a8a8"
  readonly property color branco: "#dfdfdf"
  readonly property color cinzaCap: "#c0c0c0"
  readonly property var cores: ({ ok: "#8fd16a", falta: "#ff6a6a", ouro: "#f2d38a", lar: "#ff9c6b", cinza: "#a8a8a8" })

  function img(k) { return Qt.resolvedUrl("central/" + k + ".png") }
  function lista(v) { return Array.isArray(v) ? v : []; }

  // ---------------------------------------------------------------- catalogo (o mesmo do OTC; so = "otc": so no OTC)
  readonly property var categorias: ["Personagem", "Equipamento", "Mundo", "Social e eventos"]
  readonly property var modulos: [
    { id: "ofertas", n: "Ofertas exclusivas", d: "3 ofertas da Store só para você, das 18h às 6h", cat: 3, pg: "ofertas" },
    { id: "reset", n: "Reset", d: "Requisitos do próximo reset e resetar", cat: 0, cmd: "!reset", limpo: "reset" },
    { id: "bonus", n: "Bônus", d: "Bônus ativo e bônus das coleções", cat: 0, mod: "bonus" },
    { id: "resso", n: "Ressonância", d: "Aprimorar a spell despertada", cat: 0, mod: "resso" },
    { id: "covenant", n: "Covenant", d: "Trocar o nível do Valkir Covenant", cat: 0, mod: "covenant" },
    { id: "prefs", n: "Preferências", d: "Auto Loot, Auto Bank e outras opções", cat: 0, pg: "prefs" },
    { id: "bot", n: "Bot", d: "O assistente do client OTC", cat: 0, so: "otc" },
    { id: "forja", n: "Forja", d: "Craft, Legendary Tier e Imbue", cat: 1, mod: "craft" },
    { id: "exercise", n: "Recompensa de exercise", d: "Escolher a arma de exercise", cat: 1, pg: "exercise" },
    { id: "mountdoll", n: "Dolls", d: "Mount doll e addon doll, com imagem", cat: 1, pg: "dolls" },
    { id: "tiers", n: "Meu Legendary Tier", d: "Total e bônus de cada peça equipada", cat: 1, pg: "tiers" },
    { id: "mapfinder", n: "Map Finder", d: "Hunts por level (no client OTC)", cat: 2, so: "otc" },
    { id: "npcs", n: "Achar NPC", d: "Seta e marca no minimapa até o NPC", cat: 2, pg: "npcs" },
    { id: "agenda", n: "Cooldowns e timers", d: "Bosses, raids, baús, cavernas e eventos", cat: 2, pg: "agenda" },
    { id: "mare", n: "Maré Infernal", d: "Marés do dia, afixos, Ameaça e troca de Cinzas", cat: 2, mod: "mare" },
    { id: "raids", n: "Raids", d: "Use o Raid Teleport Scroll ou as estátuas", cat: 2, so: "otc" },
    { id: "task", n: "Task Board", d: "Bounty e Weekly (no client OTC)", cat: 2, so: "otc" },
    { id: "tasks", n: "Tasks de kill", d: "Progresso, recompensas e aceitar as tasks de kill", cat: 2, cmd: "!task", limpo: "tasks" },
    { id: "guild", n: "Guild", d: "Glória, domínio, selos e facção", cat: 3, pg: "guild" },
    { id: "desafios", n: "Desafios", d: "Tower e escada dos dragões", cat: 3, pg: "desafios" },
    { id: "arena", n: "Arena PvP", d: "Desafiar pelo nome, fila e ranking", cat: 3, pg: "arena" },
    { id: "passe", n: "Battle Pass", d: "Desafios da season (no client OTC)", cat: 3, so: "otc" },
    { id: "livecoins", n: "Live Coins", d: "Moedas da Twitch", cat: 3, cmd: "!livecoins" }
  ]
  // 21/12/2026, layout C (pedido do Felipe): coluna "Informações" fixa à direita da capa, no lugar dos comandos
  // rápidos; cada carta abre Informações já na aba. "Servidor" embaixo com Rates e Todos os comandos.
  readonly property var infos: [
    { n: "Conta", d: "VIP, bless, reconectar", ic: "info-conta", aba: "conta" },
    { n: "Casa", d: "Comprar e vender", ic: "info-casa", aba: "casa" },
    { n: "Cast", d: "Senha e espectadores", ic: "cast", aba: "cast" },
    { n: "Quem está online", d: "Ativos e treinando", ic: "info-online", aba: "online" },
    { n: "Minha posição", d: "Suas coordenadas", ic: "info-posicao", aba: "posicao" },
    { n: "Ao vivo", d: "Lives e Live Coins", ic: "twitch", aba: "aovivo" }
  ]
  readonly property var servidor: [{ n: "Rates e regras", c: "!serverinfo" }, { n: "Todos os comandos", c: "!commands" }]

  function modulo(id) {
    for (var i = 0; i < modulos.length; i++) if (modulos[i].id === id) return modulos[i];
    return null;
  }
  function daCategoria(c) {
    var r = [];
    for (var i = 0; i < modulos.length; i++) if (modulos[i].cat === c) r.push(modulos[i]);
    return r;
  }
  function ehFav(id) { return fav.indexOf(id) >= 0 }

  // ---------------------------------------------------------------- endereco, nome e chat
  Component.onCompleted: {
    var exe = Qt.application.arguments[0].split(String.fromCharCode(92)).join("/");
    var dir = exe.substring(0, exe.lastIndexOf("/"));
    var x = new XMLHttpRequest;
    x.onreadystatechange = function() {
      if (x.readyState !== 4) return;
      var m = String(x.responseText).match(/loginWebService=(\S+)/);
      if (m) raiz.base = m[1];
    };
    x.open("GET", "file:///" + dir.substring(0, dir.lastIndexOf("/") + 1) + "conf/config.ini");
    x.send();
  }

  function nome() {
    var t = win ? win.title : "", i = t.lastIndexOf(" - ");
    return i < 0 ? "" : t.substring(i + 3);
  }

  function acharChat(item, fundo) {
    if (!item || fundo > 60) return null;
    if (item.objectName === "chat" && item.chatController) return item.chatController;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = acharChat(filhos[i], fundo + 1);
      if (r) return r;
    }
    return null;
  }

  function acharChatItem(item, fundo) {
    if (!item || fundo > 60) return null;
    if (item.objectName === "chat") return item;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = acharChatItem(filhos[i], fundo + 1);
      if (r) return r;
    }
    return null;
  }
  // texto que esta na caixa do chat agora (espelhado no campo "entrada")
  readonly property string textoChat: chatItem ? String(chatItem.currentChatInput || "") : ""
  function enviarEntrada(a) {
    if (!chatItem && win) chatItem = acharChatItem(win.contentItem, 0);
    var t = chatItem ? String(chatItem.currentChatInput || "") : "";
    t = t.replace(/[:|]/g, "").replace(/^\s+|\s+$/g, "");
    if (t.length === 0) { aviso = "Escreva na caixa do chat (sem apertar Enter) e clique de novo."; return; }
    chatItem.currentChatInput = "";
    agir(a + "|" + t);
  }

  function comando(txt) {
    if (!chatCtl && win) chatCtl = acharChat(win.contentItem, 0);
    if (!chatItem && win) chatItem = acharChatItem(win.contentItem, 0);
    if (chatCtl && typeof chatCtl.sendKeyword === "function") {
      chatCtl.sendKeyword(txt);
      return true;
    }
    return false;
  }

  // entrou no jogo (o titulo ganhou " - nome"): pede os favoritos
  property string logado: ""
  Timer {
    interval: 1000; repeat: true; running: true
    onTriggered: {
      var n = raiz.nome();
      if (n === raiz.logado) return;
      raiz.logado = n;
      raiz.aberto = false;
      raiz.dados = null;
      raiz.sq = 0;             // 13/12: o sq e por personagem no servidor; sem zerar, o 2o char do mesmo client nunca era aceito
      raiz.carregando = ""; raiz.aviso = "";
      if (n.length > 0 && raiz.base.length > 0) { raiz.comando("!central q ola"); raiz.pedirLeitura(); }
    }
  }

  // ---------------------------------------------------------------- leitura do JSON (ate o sq subir)
  property int tentativas: 0
  function pedirLeitura() { tentativas = 0; leitura.restart() }
  Timer {
    id: leitura
    interval: 350
    onTriggered: raiz.ler()
  }
  function ler() {
    var n = nome();
    if (base.length === 0 || n.length === 0) return;
    var x = new XMLHttpRequest;
    x.onreadystatechange = function() {
      if (x.readyState !== 4) return;
      var d = null;
      if (x.status === 200) { try { d = JSON.parse(x.responseText); } catch (e) { d = null; } }
      if (d && d.v === 1 && Number(d.sq) > raiz.sq) { raiz.receber(d); return; }
      if (++raiz.tentativas < 12) leitura.restart();
      else if (raiz.carregando.length > 0) { raiz.carregando = ""; raiz.aviso = "O servidor não respondeu. Tente de novo."; }
    };
    x.open("GET", base + "?central=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }
  function receber(d) {
    sq = Number(d.sq);
    if (Array.isArray(d.fav)) {
      var f = [];
      for (var i = 0; i < d.fav.length && f.length < maxFav; i++) if (modulo(d.fav[i])) f.push(d.fav[i]);
      fav = f;
    }
    if (d.pg && carregando.length > 0) {
      dados = d;
      carregando = "";
      aviso = "";
      naCapa = false;
    }
  }

  // ---------------------------------------------------------------- abrir modulos e paginas
  function abrirPagina(pg, aba) {
    if (!comando("!central q pg " + pg + (aba ? " " + aba : ""))) { aviso = "Não achei o chat do client."; return; }
    carregando = pg;
    aberto = true;
    pedirLeitura();
  }
  function agir(a) {
    if (!dados) return;
    var p = String(a || "").split("|");
    if (!comando("!central q ac " + dados.pg + " " + (dados.at || "-") + " " + p[0] + (p.length > 1 && p[1].length > 0 ? " " + p[1] : ""))) return;
    carregando = dados.pg;
    aviso = "...";
    pedirLeitura();
  }
  function trocarAba(k) { if (dados && k !== dados.at) abrirPagina(dados.pg, k) }

  function carregador(k) { return mods && mods[k] ? mods[k].item : null }

  function abrirModulo(id) {
    var m = modulo(id);
    if (!m) return;
    if (m.pg) { abrirPagina(m.pg, ""); return; }
    if (m.so === "otc") { aberto = true; naCapa = true; aviso = m.n + ": só no client OTC."; return; }
    aberto = false;
    if (m.mod) {
      var it = carregador(m.mod);
      if (it && !it.aberto && typeof it.alternar === "function") it.alternar();
      return;
    }
    if (m.limpo) { abrirLimpo(m.limpo, m.cmd, m.n); return; }
    if (m.cmd) comando(m.cmd);
  }

  function trocarFavorito(id) {
    var f = fav.slice(), i = f.indexOf(id);
    if (i >= 0) f.splice(i, 1);
    else {
      if (f.length >= maxFav) { aviso = "Já são 6 favoritos: tire a estrela de um antes."; return; }
      f.push(id);
    }
    fav = f;
    aviso = "";
    comando("!central q fav " + (f.length > 0 ? f.join(",") : "-"));
    pedirLeitura();
  }

  function fechar() { aberto = false; carregando = ""; aviso = "" }
  function alternar() {
    if (aberto) { fechar(); return; }
    naCapa = true; aviso = ""; aberto = true;
  }

  // ---------------------------------------------------------------- botoes do painel de combate
  property Item alvo: null   // o "E"
  property Item casa: null
  readonly property bool noCombate: alvo !== null && casa !== null && alvo.visible

  function acharExpert(item, fundo) {
    if (!item || fundo > 80) return null;
    var s = item.sourceUp;
    if (typeof s === "string" && s.indexOf("/button-expert-") >= 0) return item;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = acharExpert(filhos[i], fundo + 1);
      if (r) return r;
    }
    return null;
  }
  function procurarExpert() {
    if (!win || !win.contentItem) return;
    var e = acharExpert(win.contentItem, 0);
    if (!e) return;
    var c = e.parent;
    while (c && c.parent && c.columns !== undefined) c = c.parent;
    if (!c) return;
    casa = c;
    alvo = e;
  }
  function posicao(it, ate) {
    var x = 0, y = 0, n = 0;
    while (it && it !== ate && n++ < 20) { x += it.x; y += it.y; it = it.parent; }
    return Qt.point(x, y);
  }
  Timer {
    interval: 1500; repeat: true; triggeredOnStart: true
    running: raiz.alvo === null || raiz.casa === null
    onTriggered: raiz.procurarExpert()
  }

  // casa (coluna, linha) relativa ao E: col 1 = a direita do E; linha -2 = Stand, -1 = Chase, 0 = E,
  // 1 = PvP (largo), 2 e 3 = o espaco livre abaixo do PvP
  readonly property var lugares: [[1, -2], [1, -1], [1, 0], [0, 2], [1, 2], [0, 3], [1, 3]]

  component BotaoAzul: Item {
    id: ba
    property int lugar: 0
    property string icone: ""
    property string dica: ""
    property bool ligado: false
    property bool apagado: false
    signal clicado()
    parent: raiz.noCombate ? raiz.casa : raiz
    visible: raiz.noCombate && raiz.nome().length > 0
    width: raiz.noCombate ? raiz.alvo.width : 18
    height: raiz.noCombate ? raiz.alvo.height : 18
    readonly property point pe: raiz.noCombate ? raiz.posicao(raiz.alvo, raiz.casa) : Qt.point(0, 0)
    readonly property int passo: height + 3
    x: pe.x + raiz.lugares[lugar][0] * (width + 2)
    y: pe.y + raiz.lugares[lugar][1] * passo + (raiz.lugares[lugar][1] >= 2 ? 3 : 0)
    z: 50
    Image {
      anchors.fill: parent
      source: ba.icone.length > 0 ? raiz.img(ba.icone) : raiz.img("vazio")
      sourceClipRect: (ma.pressed || ba.ligado) ? Qt.rect(0, 20, 20, 20) : Qt.rect(0, 0, 20, 20)
      opacity: ba.apagado ? 0.35 : 1
      smooth: false
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: ba.clicado() }
    TibiaText {
      visible: ma.containsMouse && ba.dica.length > 0
      parent: raiz.win ? raiz.win.contentItem : ba
      z: 20000
      text: ba.dica
      color: raiz.cinzaCap
      Rectangle { anchors.fill: parent; anchors.margins: -3; color: "#e0101010"; z: -1; border.color: "#606060" }
      x: { var p = ba.mapToItem(parent, 0, 0); return p.x - width - 8 }
      y: { var p = ba.mapToItem(parent, 0, 0); return p.y + 2 }
    }
  }

  BotaoAzul {
    lugar: 0
    icone: "central"
    ligado: raiz.aberto
    dica: "Central Valdraken: todos os módulos do servidor"
    onClicado: raiz.alternar()
  }
  Repeater {
    model: raiz.maxFav
    delegate: BotaoAzul {
      required property int index
      readonly property var m: raiz.fav.length > index ? raiz.modulo(raiz.fav[index]) : null
      lugar: index + 1
      icone: m ? m.id : ""
      apagado: !!m && m.so === "otc"
      dica: !m ? "Favorito livre: abra a Central (V) e marque a estrela de um módulo" : (m.so === "otc" ? m.n + " (só no client OTC)" : m.n)
      onClicado: m ? raiz.abrirModulo(m.id) : raiz.alternar()
    }
  }

  // ---------------------------------------------------------------- componentes (pecas do client)
  component Moldura: BorderImage {
    border { left: 2; top: 2; right: 2; bottom: 2 }
    horizontalTileMode: BorderImage.Repeat; verticalTileMode: BorderImage.Repeat
  }
  component Caixa: Item {
    id: cx
    property string titulo: ""
    Moldura { anchors.fill: parent; source: raiz.img("frame") }
    BorderImage {
      x: 2; y: 2; width: parent.width - 4; height: 17
      source: raiz.img("header"); border { left: 2; right: 2; top: 0; bottom: 0 }
    }
    TibiaText { x: 0; y: 3; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: cx.titulo; color: raiz.cinzaCap; font.bold: true }
  }
  component Cinza: BorderImage {
    id: bt
    property bool ativo: true
    property string icone: ""      // polish 12/12: icone proprio (central/guild/<nome>.png) a esquerda do texto
    property bool ligado: false
    property string texto: ""
    property color cor: raiz.cinzaCap
    property color corLigado: raiz.dourado
    signal clicado()
    source: raiz.img((ma2.pressed || bt.ligado) ? "button-grey-down" : "button-grey-up")
    border { left: 1; top: 1; right: 1; bottom: 1 }
    TibiaText {
      anchors.centerIn: parent; anchors.horizontalCenterOffset: (ma2.pressed ? 1 : 0) + (bt.icone.length > 0 ? 10 : 0); anchors.verticalCenterOffset: ma2.pressed ? 1 : 0
      text: bt.texto; font.bold: true; color: !bt.ativo ? "#727272" : (bt.ligado ? bt.corLigado : bt.cor)
    }
    Image {
      visible: bt.icone.length > 0 && status === Image.Ready
      x: 4; width: 18; height: 18; anchors.verticalCenter: parent.verticalCenter
      source: bt.icone.length > 0 ? raiz.img("guild/" + bt.icone) : ""; smooth: true; mipmap: true
    }
    MouseArea { id: ma2; anchors.fill: parent; enabled: bt.ativo; onClicked: bt.clicado() }
  }

  property bool movido: false
  function centralizar(p) {
    if (!p.parent || movido) return;
    p.x = Math.round((p.parent.width - p.width) / 2);
    p.y = Math.round((p.parent.height - p.height) / 2);
  }

  // blocos da pagina em linhas soltas (o Repeater desenha uma por vez)
  function linhas() {
    var out = [], bl = dados ? lista(dados.bl) : [];
    for (var i = 0; i < bl.length; i++) {
      var b = bl[i];
      if (b.h) out.push({ t: "titulo", tx: b.h });
      if (b.ty === "texto") out.push({ t: "texto", tx: b.tx || "" });
      else if (b.ty === "lista") { var r = lista(b.r); for (var j = 0; j < r.length; j++) out.push({ t: "lista", e: r[j] }); }
      else if (b.ty === "chaves") { var k = lista(b.r); for (var j2 = 0; j2 < k.length; j2++) out.push({ t: "chave", e: k[j2] }); }
      else if (b.ty === "botoes") out.push({ t: "botoes", r: lista(b.r) });
      else if (b.ty === "placar") out.push({ t: "placar", r: lista(b.r) });
      else if (b.ty === "entrada") out.push({ t: "entrada", e: b });
      else if (b.ty === "ofertas") out.push({ t: "ofertas", r: lista(b.r), tr: b.tr, tt: b.tt, tp: b.tp });
      else if (b.ty === "faixa") out.push({ t: "faixa", e: b, r: lista(b.r) });
      else if (b.ty === "cartoes") { var cs = lista(b.r); for (var j3 = 0; j3 < cs.length; j3 += 2) out.push({ t: "cartoes", r: cs.slice(j3, j3 + 2) }); }
    }
    return out;
  }

  // ---------------------------------------------------------------- ofertas exclusivas (11/12/2026)
  // bloco { ty:"ofertas", s:<segundos ate fechar>, r:[{n,lk,la,ic,p0,p,pc,a,an,st,d}] }: faixa com a contagem + 3 cartas
  property real fimOfertas: 0      // em segundos (Date.now()/1000) quando a janela das ofertas fecha
  property real agoraS: Date.now() / 1000
  property real saldoOfertas: -1   // "sd" do bloco (Layout A); -1 = servidor antigo, sem saldo na faixa
  property bool modoOfertas: false // pagina com bloco de ofertas: esconde cabecalho/rodape e o bloco ocupa a moldura
  onDadosChanged: {
    var bl = dados ? lista(dados.bl) : [];
    for (var i = 0; i < bl.length; i++)
      if (bl[i].ty === "ofertas") {
        fimOfertas = Date.now() / 1000 + Number(bl[i].s || 0); agoraS = Date.now() / 1000;
        saldoOfertas = bl[i].sd === undefined ? -1 : Number(bl[i].sd);
        modoOfertas = true;
        return;
      }
    fimOfertas = 0; saldoOfertas = -1; modoOfertas = false;
  }
  // cor da roupa (indice 0..132 da paleta HSI do Tibia) -> "#rrggbb" (copiada do Tasks.qml)
  function corRoupa(c) {
    c = Number(c) || 0;
    if (c >= 133) c = 0;
    var l1 = 0, l2 = 0, l3 = 0;
    if (c % 19 !== 0) {
      l1 = (c % 19) / 18.0;
      var g = Math.floor(c / 19);
      var t2 = [0.25, 0.25, 0.5, 0.667, 1, 1, 1], t3 = [1, 0.75, 0.75, 0.75, 1, 0.75, 0.5];
      l2 = t2[g]; l3 = t3[g];
    } else {
      l3 = 1 - Math.floor(c / 19) / 7;
    }
    var r = 0, gr = 0, b = 0;
    if (l3 === 0) return "#000000";
    if (l2 === 0) { r = gr = b = l3; }
    else if (l1 < 1 / 6) { r = l3; b = l3 * (1 - l2); gr = b + (l3 - b) * 6 * l1; }
    else if (l1 < 2 / 6) { gr = l3; b = l3 * (1 - l2); r = gr - (l3 - b) * (6 * l1 - 1); }
    else if (l1 < 3 / 6) { gr = l3; r = l3 * (1 - l2); b = r + (l3 - r) * (6 * l1 - 2); }
    else if (l1 < 4 / 6) { b = l3; r = l3 * (1 - l2); gr = b - (l3 - r) * (6 * l1 - 3); }
    else if (l1 < 5 / 6) { b = l3; gr = l3 * (1 - l2); r = gr + (l3 - gr) * (6 * l1 - 4); }
    else { r = l3; gr = l3 * (1 - l2); b = r - (l3 - gr) * (6 * l1 - 5); }
    var h = function(v) { var s = Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16); return s.length < 2 ? "0" + s : s; };
    return "#" + h(r) + h(gr) + h(b);
  }
  function milhar(v) {
    var s = String(Math.floor(Number(v) || 0)), out = "";
    while (s.length > 3) { out = "." + s.slice(-3) + out; s = s.slice(0, -3); }
    return s + out;
  }
  Timer {
    interval: 1000; repeat: true
    running: raiz.aberto && raiz.fimOfertas > 0
    onTriggered: raiz.agoraS = Date.now() / 1000
  }
  function hms(s) {
    s = Math.max(0, Math.floor(s));
    function d2(n) { return (n < 10 ? "0" : "") + n }
    return d2(Math.floor(s / 3600)) + ":" + d2(Math.floor(s % 3600 / 60)) + ":" + d2(s % 60);
  }
  readonly property bool ofertasEncerradas: fimOfertas > 0 && agoraS >= fimOfertas

  // ---------------------------------------------------------------- abertura limpa (10/12/2026)
  // No Global os modulos so falam com o servidor pelo chat, e alguns respondem por uma ModalWindow nativa que o
  // modulo esconde (ela piscava). Agora: antes do comando a camada das janelas nativas fica invisivel e aparece a
  // janelinha "Abrindo ..."; a camada volta quando o modulo abriu (a nativa dele ja esta escondida) ou em 3 s
  // (sem modulo: a nativa aparece, como no client sem estes arquivos).
  property var camada: null
  property var esperaIt: null
  property string abrindo: ""
  property int esperaN: 0
  function acharCamada(item, fundo) {
    if (!item || fundo > 60) return null;
    if (item.objectName === "dialogPlaceholder") return item;
    var f = item.children || [];
    for (var i = 0; i < f.length; i++) { var r = acharCamada(f[i], fundo + 1); if (r) return r; }
    return null;
  }
  function abrirLimpo(k, cmd, rotulo, depois) {
    var it = carregador(k);
    if (!it) { comando(cmd); return; }
    if (typeof it.novoPedido === "function") it.novoPedido();
    if (!camada && win) camada = acharCamada(win.contentItem, 0);
    if (camada) camada.opacity = 0;
    esperaIt = it; abrindo = rotulo; esperaN = 0;
    cortina.restart();
    comando(cmd);
    if (typeof depois === "function") depois();
  }
  function soltarCamada() { cortina.stop(); if (camada) camada.opacity = 1; abrindo = ""; esperaIt = null; }
  Timer {
    id: cortina
    interval: 50; repeat: true
    onTriggered: {
      raiz.esperaN++;
      if ((raiz.esperaIt && raiz.esperaIt.aberto) || raiz.esperaN >= 60) raiz.soltarCamada();
    }
  }
  Item {
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.abrindo.length > 0
    z: 10001
    width: 260; height: 46
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? Math.round((parent.height - height) / 2) : 0
    Rectangle { anchors.fill: parent; color: "#e8161616"; border.color: "#6a6a6a" }
    TibiaText { anchors.centerIn: parent; text: "Abrindo " + raiz.abrindo + "..."; color: raiz.dourado; font.bold: true }
  }

  // ---------------------------------------------------------------- janela
  // a capa tem a coluna Informações (200 + vão 6) ao lado da grade de 800; as páginas continuam com 800
  readonly property int larguraGrade: 800
  readonly property int larguraInfo: 200
  readonly property int largura: naCapa ? larguraGrade + 6 + larguraInfo : larguraGrade
  // capa: dica (18) + grade + vão + rodapé do Fechar (24); páginas: 560 como antes
  readonly property int altura: naCapa ? Math.max(400, 18 + grade.height + 8 + 24) : 560

  TibiaDialogFrameWithCaption {
    id: painel
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.aberto
    onVisibleChanged: if (visible) { raiz.movido = false; raiz.centralizar(painel); painel.forceActiveFocus() }
    // capa (com a coluna) e página têm larguras diferentes: mantém o centro onde estava
    property real larguraAntes: width
    onWidthChanged: {
      // a escala é pelo centro do item: basta deslocar meia diferença
      if (visible) x = Math.round(x - (width - larguraAntes) / 2);
      larguraAntes = width;
    }
    property real alturaAntes: height
    onHeightChanged: {
      if (visible) y = Math.round(y - (height - alturaAntes) / 2);
      alturaAntes = height;
    }
    focus: visible
    Keys.onEscapePressed: (e) => { e.accepted = true; raiz.fechar() }
    z: 10000
    caption: raiz.naCapa || !raiz.dados ? "Central Valdraken" : "Central Valdraken - " + (raiz.dados.t || "")
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: raiz.largura + 2 * marginsToContent
    height: topMarginToContent + raiz.altura + marginsToContent
    scale: parent ? Math.min(1, (parent.height - 8) / height, (parent.width - 8) / width) : 1

    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: (w) => w.accepted = true }
    MouseArea {
      anchors { left: parent.left; right: parent.right; top: parent.top }
      height: painel.captionHeight
      drag.target: painel
      onPressed: raiz.movido = true
      drag.minimumX: 0; drag.minimumY: 0
      drag.maximumX: painel.parent ? painel.parent.width - painel.width : 0
      drag.maximumY: painel.parent ? painel.parent.height - painel.height : 0
    }

    Item {
      id: corpo
      x: painel.marginsToContent; y: painel.topMarginToContent
      width: raiz.largura; height: raiz.altura

      // ------------------------------------------------ capa
      Item {
        anchors.fill: parent
        visible: raiz.naCapa
        TibiaText {
          y: 0; width: parent.width; horizontalAlignment: Text.AlignHCenter
          text: "Clique num módulo para abrir. A estrela fixa o módulo entre os 6 favoritos do painel."
          color: raiz.cinza
        }
        Grid {
          id: grade
          y: 18; columns: 2; columnSpacing: 6; rowSpacing: 6
          Repeater {
            model: 4
            delegate: Caixa {
              id: cat
              required property int index
              readonly property var itens: raiz.daCategoria(index)
              readonly property int outra: index % 2 === 0 ? index + 1 : index - 1
              width: (raiz.larguraGrade - 6) / 2
              height: 26 + Math.max(itens.length, raiz.daCategoria(outra).length) * 35
              titulo: raiz.categorias[index]
              Column {
                x: 5; y: 22; width: parent.width - 10; spacing: 3
                Repeater {
                  model: cat.itens.length
                  delegate: Item {
                    id: carta
                    required property int index
                    readonly property var m: cat.itens[index]
                    width: parent ? parent.width : 0; height: 32
                    Moldura { anchors.fill: parent; source: raiz.img("frame-dark"); opacity: maC.containsMouse ? 1 : 0.85 }
                    Image {
                      x: 6; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20
                      source: raiz.img(carta.m.id); sourceClipRect: Qt.rect(0, 0, 20, 20); smooth: false
                      opacity: carta.m.so === "otc" ? 0.4 : 1
                    }
                    TibiaText { x: 32; y: 3; text: carta.m.n; color: carta.m.so === "otc" ? raiz.cinza : raiz.dourado; font.bold: true }
                    TibiaText { x: 32; y: 17; width: parent.width - 60; elide: Text.ElideRight; text: carta.m.d; color: raiz.cinza }
                    MouseArea { id: maC; anchors.fill: parent; hoverEnabled: true; onClicked: raiz.abrirModulo(carta.m.id) }
                    Image {
                      anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                      width: 12; height: 12
                      source: raiz.img(raiz.ehFav(carta.m.id) ? "estrela-on" : "estrela-off")
                      MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: raiz.trocarFavorito(carta.m.id) }
                    }
                  }
                }
              }
            }
          }
        }
        // coluna Informações: começa junto com a grade e o "Servidor" termina na linha de baixo dela
        Caixa {
          id: caixaServidor
          x: raiz.larguraGrade + 6; y: grade.y + grade.height - height; width: raiz.larguraInfo; height: 75
          titulo: "Servidor"
          Column {
            x: 5; y: 22; width: parent.width - 10; spacing: 4
            Repeater {
              model: raiz.servidor
              delegate: Cinza {
                required property var modelData
                width: parent ? parent.width : 0; height: 22
                texto: modelData.n
                onClicado: { raiz.aberto = false; raiz.comando(modelData.c); } // 30/12: a janela nativa abria por baixo da Central
              }
            }
          }
        }
        Caixa {
          x: raiz.larguraGrade + 6; y: grade.y; width: raiz.larguraInfo; height: caixaServidor.y - 6 - grade.y
          titulo: "Informações"
          Column {
            x: 5; y: 22; width: parent.width - 10; spacing: 3
            Repeater {
              model: raiz.infos
              delegate: Item {
                id: info
                required property var modelData
                width: parent ? parent.width : 0; height: 32
                Moldura { anchors.fill: parent; source: raiz.img("frame-dark"); opacity: maI.containsMouse ? 1 : 0.85 }
                Image {
                  x: 6; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20
                  source: raiz.img(info.modelData.ic); sourceClipRect: Qt.rect(0, 0, 20, 20); smooth: false
                }
                TibiaText { x: 32; y: 3; text: info.modelData.n; color: raiz.dourado; font.bold: true }
                TibiaText { x: 32; y: 17; width: parent.width - 40; elide: Text.ElideRight; text: info.modelData.d; color: raiz.cinza }
                MouseArea { id: maI; anchors.fill: parent; hoverEnabled: true; onClicked: raiz.abrirPagina("info", info.modelData.aba) }
              }
            }
          }
        }
      }

      // ------------------------------------------------ pagina
      Item {
        anchors.fill: parent
        visible: !raiz.naCapa
        readonly property var d: raiz.dados
        Cinza { id: voltar; x: 0; y: 0; width: 76; height: 22; texto: "< Central"; onClicado: { raiz.naCapa = true; raiz.aviso = "" } }
        TibiaText { x: 84; y: 4; text: parent.d ? parent.d.t || "" : ""; color: raiz.dourado; font.bold: true }
        Row {
          id: abas
          x: 0; y: 28; spacing: 6
          visible: !!parent.d && raiz.lista(parent.d.ab).length > 1
          Repeater {
            model: raiz.dados ? raiz.lista(raiz.dados.ab) : []
            delegate: Cinza {
              required property var modelData
              width: Math.max(70, String(modelData.n || "").length * 7 + 18); height: 22
              texto: modelData.n || modelData.k
              ligado: raiz.dados && modelData.k === raiz.dados.at
              onClicado: raiz.trocarAba(modelData.k)
            }
          }
        }
        TibiaText {
          y: 54; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
          visible: !raiz.modoOfertas
          text: parent.d ? parent.d.hd || "" : ""; color: raiz.cinza
        }
        Item {
          id: moldura
          x: 0; y: raiz.modoOfertas ? 54 : 72; width: parent.width; height: parent.height - y - 52
          Moldura { anchors.fill: parent; source: raiz.img("frame") }
          Flickable {
            id: fl
            x: 5; y: 5; width: parent.width - 10; height: parent.height - 10
            clip: true
            contentHeight: coluna.height
            boundsBehavior: Flickable.StopAtBounds
            Column {
              id: coluna
              width: fl.width - 4; spacing: 3
              Repeater {
                model: raiz.linhas()
                delegate: Item {
                  id: ln
                  required property var modelData
                  readonly property var e: modelData.e || ({})
                  readonly property string tipo: modelData.t
                  width: coluna.width
                  height: tipo === "titulo" ? 18 : tipo === "texto" ? tx.implicitHeight + 4 : tipo === "botoes" ? 26
                        : tipo === "faixa" ? 52 : tipo === "cartoes" ? 54
                        : tipo === "placar" ? 54 : tipo === "entrada" ? 26 : tipo === "ofertas" ? Math.max(380, fl.height - 2)
                        : tipo === "chave" ? 34 : Math.max(Number(ln.e.lk) > 0 ? 40 : 0, ln.e.d ? 22 + dsc.implicitHeight + 2 : 24)
                  // titulo de bloco
                  TibiaText { visible: ln.tipo === "titulo"; x: 2; y: 3; text: ln.modelData.tx || ""; color: raiz.cinza; font.bold: true }
                  // texto corrido
                  TibiaText {
                    id: tx
                    visible: ln.tipo === "texto"
                    x: 4; y: 2; width: parent.width - 8
                    wrapMode: Text.WordWrap
                    text: ln.tipo === "texto" ? (ln.modelData.tx || "") : ""
                    color: raiz.cinzaCap
                  }
                  // linha de lista
                  Item {
                    anchors.fill: parent
                    visible: ln.tipo === "lista"
                    Moldura { anchors.fill: parent; source: raiz.img("frame-dark") }
                    ScalableObjectDisplay {
                      x: 4; y: 2; width: 20; height: 20
                      visible: Number(ln.e.ic) > 0
                      showBackground: false; scaleFactor: 20 / 32; animated: true
                      typeid: Number(ln.e.ic) > 0 ? Number(ln.e.ic) : 0
                    }
                    OutfitAppearanceInstanceRenderer {
                      x: 2; width: 36; height: 36; anchors.verticalCenter: parent.verticalCenter
                      visible: Number(ln.e.lk) > 0
                      outfitId: visible ? Number(ln.e.lk) : 0
                      showNoOutfitImage: false; shrinkToFit: true
                      headColor: "#ffffff"; torsoColor: "#ffffff"; legsColor: "#ffffff"; detailColor: "#ffffff"
                    }
                    TibiaText { id: nm; x: Number(ln.e.lk) > 0 ? 44 : (Number(ln.e.ic) > 0 ? 30 : 8); y: 5; text: ln.e.n || ""; color: raiz.branco }
                    TibiaText {
                      id: dsc
                      visible: !!ln.e.d
                      x: nm.x; y: 20; width: parent.width - nm.x - 8 - (ln.e.a ? 80 : 0)
                      wrapMode: Text.WordWrap
                      text: ln.e.d || ""; color: "#8f8f8f"
                    }
                    TibiaText {
                      anchors { right: parent.right; rightMargin: ln.e.a ? 84 : 8 }
                      y: 5; text: ln.e.v || ""; font.bold: true
                      color: raiz.cores[ln.e.c] || "#f4f4f4"
                    }
                    Cinza {
                      visible: !!ln.e.a
                      anchors { right: parent.right; rightMargin: 4 }
                      y: 3; width: 74; height: 18
                      texto: ln.e.an || "Ok"
                      onClicado: raiz.agir(ln.e.a)
                    }
                  }
                  // chave liga/desliga
                  Item {
                    anchors.fill: parent
                    visible: ln.tipo === "chave"
                    Moldura { anchors.fill: parent; source: raiz.img("frame-dark") }
                    Image { x: 8; y: 6; width: 12; height: 12; source: raiz.img("checkbox"); sourceClipRect: ln.e.on ? Qt.rect(0, 12, 12, 12) : Qt.rect(0, 0, 12, 12) }
                    TibiaText { x: 28; y: 4; text: ln.e.n || ""; color: ln.e.on ? raiz.verde : raiz.branco; font.bold: true }
                    TibiaText { x: 28; y: 18; width: parent.width - 36; elide: Text.ElideRight; text: ln.e.d || ""; color: "#8f8f8f" }
                    MouseArea { anchors.fill: parent; enabled: !!ln.e.a; onClicked: raiz.agir(ln.e.a) }
                  }
                  // placar em colunas (Arena PvP)
                  Row {
                    visible: ln.tipo === "placar"
                    y: 2; spacing: 4
                    Repeater {
                      model: ln.tipo === "placar" ? ln.modelData.r : []
                      delegate: Item {
                        required property var modelData
                        readonly property int n: Math.max(1, ln.tipo === "placar" ? ln.modelData.r.length : 1)
                        width: Math.floor((ln.width - 4 * (n - 1)) / n); height: 50
                        Moldura { anchors.fill: parent; source: raiz.img("frame-dark") }
                        TibiaText { y: 4; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: modelData.n || ""; color: raiz.cinza }
                        TibiaText {
                          y: 17; width: parent.width; horizontalAlignment: Text.AlignHCenter
                          text: modelData.v || ""; font.bold: true; font.pixelSize: 15
                          color: raiz.cores[modelData.c] || "#f4f4f4"
                        }
                        TibiaText { y: 35; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: modelData.d || ""; color: "#8f8f8f" }
                      }
                    }
                  }
                  // Guild layout A (12/12/2026): faixa com a guild em numeros
                  Item {
                    anchors.fill: parent
                    visible: ln.tipo === "faixa"
                    Moldura { anchors.fill: parent; source: raiz.img("frame-dark") }
                    Image {
                      id: imFaixa
                      x: 6; width: 36; height: 36; anchors.verticalCenter: parent.verticalCenter
                      source: ln.tipo === "faixa" && ln.e.im ? raiz.img("guild/" + ln.e.im) : ""
                      visible: status === Image.Ready; smooth: true; mipmap: true
                    }
                    ScalableObjectDisplay {
                      x: 8; width: 32; height: 32; anchors.verticalCenter: parent.verticalCenter
                      visible: Number(ln.e.ic) > 0 && imFaixa.status !== Image.Ready
                      showBackground: false; scaleFactor: 1; animated: true
                      typeid: Number(ln.e.ic) > 0 ? Number(ln.e.ic) : 0
                    }
                    TibiaText { x: 48; y: 9; text: ln.e.n || ""; color: raiz.dourado; font.bold: true }
                    TibiaText { x: 48; y: 27; width: Math.max(120, parent.width - 48 - rowFaixa.width - 16); elide: Text.ElideRight; text: ln.e.d || ""; color: raiz.cores[ln.e.dc] || raiz.cinza }
                    Row {
                      id: rowFaixa
                      anchors { right: parent.right; rightMargin: 6; top: parent.top; bottom: parent.bottom }
                      spacing: 4
                      Repeater {
                        model: ln.tipo === "faixa" ? ln.modelData.r : []
                        delegate: Item {
                          required property var modelData
                          width: 92; height: 50
                          TibiaText {
                            y: 6; width: parent.width; horizontalAlignment: Text.AlignHCenter
                            text: modelData.v || ""; font.bold: true; font.pixelSize: 15
                            color: raiz.cores[modelData.c] || raiz.dourado
                          }
                          TibiaText { y: 27; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: modelData.n || ""; color: raiz.cinza }
                        }
                      }
                    }
                  }
                  // cartoes 2 por linha: fundo pelo estado, barra (px/pm), botao (a/an), regra no balao (d)
                  Row {
                    visible: ln.tipo === "cartoes"
                    y: 1; spacing: 4
                    Repeater {
                      model: ln.tipo === "cartoes" ? ln.modelData.r : []
                      delegate: Item {
                        id: cart
                        required property var modelData
                        readonly property var o: modelData
                        // polish 12/12: cartao sozinho na linha (quantidade impar) ocupa a linha inteira
                        width: ln.modelData.r.length === 1 ? ln.width : Math.floor((ln.width - 4) / 2); height: 52
                        readonly property bool semIcone: !cart.o.im && !(Number(cart.o.ic) > 0)
                        Rectangle {
                          anchors.fill: parent
                          color: cart.o.st === "ok" ? "#402f4a22" : cart.o.st === "lar" ? "#405a3a1a" : cart.o.st === "falta" ? "#404a1a1a" : "transparent"
                        }
                        Moldura { anchors.fill: parent; source: raiz.img("frame-dark") }
                        Image {
                          id: imCart
                          x: 6; width: 36; height: 36; anchors.verticalCenter: parent.verticalCenter
                          source: cart.o.im ? raiz.img("guild/" + cart.o.im) : ""
                          visible: status === Image.Ready; smooth: true; mipmap: true
                        }
                        ScalableObjectDisplay {
                          x: 7; width: 32; height: 32; anchors.verticalCenter: parent.verticalCenter
                          visible: Number(cart.o.ic) > 0 && imCart.status !== Image.Ready
                          showBackground: false; scaleFactor: 1; animated: true
                          typeid: Number(cart.o.ic) > 0 ? Number(cart.o.ic) : 0
                        }
                        MouseArea { id: maCart; anchors.fill: parent; hoverEnabled: true }
                        TibiaText {
                          x: cart.semIcone ? 10 : 48; y: 7; width: parent.width - x - 8 - (cart.o.a ? btCart.width + 6 : 0); elide: Text.ElideRight
                          text: cart.o.n || ""; color: raiz.dourado; font.bold: true
                        }
                        TibiaText {
                          x: cart.semIcone ? 10 : 48; y: 23; width: parent.width - x - 8 - (cart.o.a ? btCart.width + 6 : 0); elide: Text.ElideRight
                          text: cart.o.v || ""; color: raiz.cores[cart.o.c] || raiz.cinza
                        }
                        Rectangle {
                          visible: Number(cart.o.pm) > 0
                          x: cart.semIcone ? 10 : 48; y: 39; width: parent.width - x - 8 - (cart.o.a ? btCart.width + 6 : 0); height: 6
                          color: "#111111"; border.color: "#444444"; border.width: 1
                          Rectangle {
                            x: 1; y: 1; height: 4; color: "#c9a24a"
                            width: Math.floor((parent.width - 2) * Math.max(0, Math.min(1, Number(cart.o.px || 0) / Math.max(1, Number(cart.o.pm || 1)))))
                          }
                        }
                        Cinza {
                          id: btCart
                          visible: !!cart.o.a
                          anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                          width: Math.max(74, String(cart.o.an || "").length * 7 + 14); height: 18
                          texto: cart.o.an || "Ok"
                          cor: cart.o.an === "Confirmar" ? "#ff9c6b" : raiz.cinzaCap
                          onClicado: raiz.agir(cart.o.a)
                        }
                        TibiaText {
                          visible: maCart.containsMouse && !!cart.o.d
                          parent: raiz.win ? raiz.win.contentItem : cart
                          z: 20000
                          width: 300; wrapMode: Text.WordWrap
                          text: cart.o.d || ""
                          color: raiz.cinzaCap
                          Rectangle { anchors.fill: parent; anchors.margins: -4; color: "#e0101010"; z: -1; border.color: "#606060" }
                          x: { var p = cart.mapToItem(parent, 0, 0); return p.x + 8 }
                          y: { var p = cart.mapToItem(parent, 0, 0); return p.y + cart.height + 6 }
                        }
                      }
                    }
                  }
                  // campo (espelho da caixa do chat) + botao (Arena PvP: nome do rival)
                  Item {
                    anchors.fill: parent
                    visible: ln.tipo === "entrada"
                    Item {
                      id: campoEnt
                      x: 0; y: 2; width: parent.width - btEnt.width - 10; height: 22
                      Moldura { anchors.fill: parent; source: raiz.img("frame-dark") }
                      TibiaText {
                        x: 6; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 12; elide: Text.ElideRight
                        text: raiz.textoChat.length > 0 ? raiz.textoChat : (ln.e.ph ? ln.e.ph + ": " : "") + "escreva na caixa do chat (sem Enter)"
                        color: raiz.textoChat.length > 0 ? raiz.branco : "#707070"
                      }
                    }
                    Cinza {
                      id: btEnt
                      anchors { right: parent.right; rightMargin: 4 }
                      y: 2; height: 22
                      width: Math.max(90, String(ln.e.an || "").length * 7 + 18)
                      texto: ln.e.an || "Ok"
                      cor: raiz.dourado
                      onClicado: raiz.enviarEntrada(ln.e.a || "")
                    }
                  }
                  // ofertas exclusivas, Layout A (aprovado 11/12/2026): faixa com relogio + saldo, 3 vitrines altas
                  // que dividem a largura e esticam na altura da moldura, e a nota no fim
                  Item {
                    anchors.fill: parent
                    visible: ln.tipo === "ofertas"
                    Rectangle {
                      id: faixaOf
                      x: 0; y: 0; width: parent.width; height: 34
                      color: "#608a5a14"
                      Moldura { anchors.fill: parent; source: raiz.img("frame-dark") }
                      Row {
                        x: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                        TibiaText {
                          anchors.verticalCenter: parent.verticalCenter
                          text: raiz.ofertasEncerradas ? "Ofertas encerradas." : "Terminam em"; color: raiz.cinza
                        }
                        TibiaText {
                          anchors.verticalCenter: parent.verticalCenter
                          text: raiz.ofertasEncerradas ? "Novas às 18h" : raiz.hms(raiz.fimOfertas - raiz.agoraS)
                          color: raiz.ofertasEncerradas ? raiz.cinza : raiz.dourado; font.bold: true; font.pixelSize: 13
                        }
                      }
                      Row {
                        visible: raiz.saldoOfertas >= 0
                        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        spacing: 5
                        TibiaText { anchors.verticalCenter: parent.verticalCenter; text: "Saldo"; color: raiz.cinza }
                        TibiaText { anchors.verticalCenter: parent.verticalCenter; text: raiz.milhar(raiz.saldoOfertas); color: raiz.branco; font.bold: true }
                        Image { anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; source: raiz.img("coin"); smooth: false }
                      }
                      // 13/12/2026: trocas do dia (tr = restam, tt = total, tp = gold da proxima), no meio da faixa
                      TibiaText {
                        readonly property var bo: ln.tipo === "ofertas" ? ln.modelData : null
                        visible: !!bo && bo.tr !== undefined
                        anchors.centerIn: parent
                        text: !visible ? "" : (Number(bo.tr) > 0
                          ? "Trocas: " + bo.tr + " de " + (bo.tt || 3) + "  ·  próxima " + raiz.milhar(bo.tp) + " gold"
                          : "Sem trocas hoje")
                        color: visible && Number(bo.tr) > 0 ? "#c0c0c0" : "#8f8f8f"
                      }
                    }
                    TibiaText {
                      id: notaOf
                      x: 0; y: parent.height - 14; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                      text: raiz.dados ? raiz.dados.hd || "" : ""; color: "#8f8f8f"
                    }
                    Row {
                      y: faixaOf.height + 8; spacing: 8
                      Repeater {
                        model: ln.tipo === "ofertas" ? ln.modelData.r : []
                        delegate: Item {
                          id: carta
                          required property var modelData
                          readonly property var o: modelData
                          readonly property int n: Math.max(1, ln.tipo === "ofertas" ? ln.modelData.r.length : 1)
                          readonly property bool vendida: !carta.o.a
                          // altura que sobra para a vitrine: topo 52 + bonus 50 + preco/economia/botao 83 + folga 8
                          readonly property int hv: Math.max(110, Math.min(230, height - 52 - 50 - 83 - 8))
                          readonly property int lado: Math.min(192, hv - 8, width - 28)
                          width: Math.floor((ln.width - 8 * (n - 1)) / n)
                          height: ln.height - faixaOf.height - 8 - 6 - 14
                          Moldura { anchors.fill: parent; source: raiz.img("frame-dark") }
                          TibiaText {
                            x: 6; y: 10; width: parent.width - 12; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                            text: carta.o.n || ""; color: raiz.dourado; font.bold: true; font.pixelSize: 13
                          }
                          TibiaText {
                            x: 6; y: 30; width: parent.width - 12; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                            text: carta.o.d || ""; color: raiz.cinza
                          }
                          // vitrine: o item em tamanho dobrado e o selo do desconto no canto
                          Rectangle {
                            id: vit
                            width: Math.min(216, carta.width - 20); height: carta.hv
                            x: Math.round((carta.width - width) / 2); y: 52
                            color: "#70000000"
                            opacity: carta.vendida ? 0.5 : 1
                            Moldura { anchors.fill: parent; source: raiz.img("frame") }
                            // o desenhista do client nao amplia sozinho: desenha em 96 (centralizado pelo shrinkToFit) e aumenta por scale
                            OutfitAppearanceInstanceRenderer {
                              anchors.centerIn: parent; width: 96; height: 96
                              // o client ancora a figura no canto de baixo a direita (como no mapa): puxa para o centro
                              anchors.horizontalCenterOffset: -38 * scale; anchors.verticalCenterOffset: -32 * scale
                              scale: carta.lado / 80; smooth: false
                              visible: Number(carta.o.lk) > 0
                              outfitId: visible ? Number(carta.o.lk) : 0
                              showNoOutfitImage: false; shrinkToFit: true
                              headColor: raiz.corRoupa(78); torsoColor: raiz.corRoupa(69); legsColor: raiz.corRoupa(58); detailColor: raiz.corRoupa(76)
                            }
                            ScalableObjectDisplay {
                              readonly property real esc: Math.min(4, carta.lado / 32)
                              anchors.centerIn: parent; width: 32 * esc; height: 32 * esc
                              visible: !(Number(carta.o.lk) > 0) && Number(carta.o.ic) > 0
                              showBackground: false; scaleFactor: esc; animated: true
                              typeid: visible ? Number(carta.o.ic) : 0
                            }
                          }
                          // 13/12/2026: trocar esta carta por gold (2 cliques: Trocar -> Confirmar dourado)
                          BorderImage {
                            id: btTr
                            visible: !!carta.o.t
                            readonly property bool armado: carta.o.tn === "Confirmar"
                            readonly property bool ativo: !raiz.ofertasEncerradas
                            x: vit.x + vit.width - width - 6; y: vit.y + 6; width: 72; height: 20; z: 2
                            source: raiz.img(armado ? "button-gold" : (maTr.pressed ? "button-grey-down" : "button-grey-up"))
                            border { left: 1; top: 1; right: 1; bottom: 1 }
                            opacity: ativo ? 1 : 0.45
                            TibiaText {
                              anchors.centerIn: parent
                              anchors.horizontalCenterOffset: maTr.pressed ? 1 : 0; anchors.verticalCenterOffset: maTr.pressed ? 1 : 0
                              text: carta.o.tn || "Trocar"; font.bold: true
                              color: btTr.armado ? "#2a1d00" : (maTr.containsMouse ? "#f4f4f4" : "#c0c0c0")
                            }
                            MouseArea { id: maTr; anchors.fill: parent; hoverEnabled: true; enabled: btTr.ativo && btTr.visible; onClicked: raiz.agir(carta.o.t) }
                          }
                          Rectangle {
                            x: vit.x + 6; y: vit.y + 6; width: 46; height: 20; color: "#1e4a14"
                            TibiaText { anchors.centerIn: parent; text: "-" + (carta.o.pc || 0) + "%"; color: raiz.verde; font.bold: true; font.pixelSize: 13 }
                          }
                          TibiaText {
                            x: 10; y: vit.y + vit.height + 8; width: parent.width - 20; height: 42
                            horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight
                            text: carta.o.b || ""; color: raiz.verde
                          }
                          // preco: cheio riscado, com desconto grande em dourado, e a economia
                          Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: parent.height - 83; height: 20; spacing: 10
                            TibiaText {
                              anchors.bottom: parent.bottom; anchors.bottomMargin: 1
                              text: raiz.milhar(carta.o.p0); color: "#c07070"
                              Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 1; color: raiz.vermelho }
                            }
                            Row {
                              anchors.bottom: parent.bottom; spacing: 5
                              TibiaText { text: raiz.milhar(carta.o.p); color: raiz.dourado; font.bold: true; font.pixelSize: 16 }
                              Image { anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; source: raiz.img("coin"); smooth: false }
                            }
                          }
                          TibiaText {
                            x: 6; y: parent.height - 60; width: parent.width - 12; horizontalAlignment: Text.AlignHCenter
                            visible: Number(carta.o.p0) > Number(carta.o.p)
                            text: "economia de " + raiz.milhar(Number(carta.o.p0) - Number(carta.o.p)) + " coins"
                            color: raiz.cinza; font.pixelSize: 10
                          }
                          // comprar: botao verde da Store; armado (esperando Confirmar) fica dourado
                          BorderImage {
                            id: btOf
                            visible: !carta.vendida
                            readonly property bool armado: carta.o.st === "arm"
                            readonly property bool ativo: !raiz.ofertasEncerradas
                            x: 10; y: parent.height - 40; width: parent.width - 20; height: 30
                            source: raiz.img(armado ? "button-gold" : "button-green-up")
                            border { left: 2; top: 2; right: 2; bottom: 2 }
                            opacity: ativo ? (maOf.pressed ? 0.8 : 1) : 0.45
                            TibiaText {
                              anchors.centerIn: parent
                              anchors.horizontalCenterOffset: maOf.pressed ? 1 : 0; anchors.verticalCenterOffset: maOf.pressed ? 1 : 0
                              text: carta.o.an || "Comprar"; font.bold: true; font.pixelSize: 13
                              color: btOf.armado ? "#2a1d00" : "#e8f5dc"
                            }
                            MouseArea { id: maOf; anchors.fill: parent; enabled: btOf.ativo && btOf.visible; onClicked: raiz.agir(carta.o.a) }
                          }
                          TibiaText {
                            visible: carta.vendida
                            x: 0; y: parent.height - 40; width: parent.width; height: 30
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            font.bold: true; font.pixelSize: 13
                            text: carta.o.st === "ok" ? "Comprada!" : (carta.o.st === "tem" ? "Você já tem" : "Indisponível")
                            color: carta.o.st === "ok" ? raiz.verde : raiz.cinza
                          }
                        }
                      }
                    }
                  }
                  // fileira de botoes
                  Row {
                    visible: ln.tipo === "botoes"
                    y: 2; spacing: 6
                    Repeater {
                      model: ln.tipo === "botoes" ? ln.modelData.r : []
                      delegate: Cinza {
                        required property var modelData
                        width: Math.max(80, String(modelData.n || "").length * 7 + 16) + (modelData.im ? 20 : 0); height: 22
                        icone: modelData.im || ""
                        texto: modelData.n || ""
                        cor: raiz.cores[modelData.c] || raiz.cinzaCap
                        onClicado: raiz.agir(modelData.a)
                      }
                    }
                  }
                }
              }
            }
          }
          // roda do mouse rola a pagina
          MouseArea {
            anchors.fill: fl; acceptedButtons: Qt.NoButton
            onWheel: (w) => { w.accepted = true; fl.contentY = Math.max(0, Math.min(fl.contentHeight - fl.height, fl.contentY - w.angleDelta.y / 2)) }
          }
        }
        TibiaText {
          y: parent.height - 48; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
          text: raiz.aviso.length > 0 ? raiz.aviso : (parent.d && parent.d.r && parent.d.r.t ? parent.d.r.t : "")
          color: raiz.aviso.length > 0 ? raiz.cinza : (parent.d && parent.d.r && parent.d.r.ok ? raiz.verde : raiz.vermelho)
        }
        TibiaText {
          y: parent.height - 32; width: parent.width - 80; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
          horizontalAlignment: Text.AlignHCenter
          visible: !raiz.modoOfertas
          text: parent.d ? parent.d.rd || "" : ""; color: "#7f7f7f"
        }
      }

      // ------------------------------------------------ rodape
      TibiaText {
        visible: raiz.naCapa
        // 21/12/2026: sem os comandos rápidos, o aviso fica no rodapé, ao lado do Fechar
        x: 0; y: raiz.altura - 19; width: raiz.largura - 72
        horizontalAlignment: Text.AlignHCenter
        text: raiz.aviso.length > 0 ? raiz.aviso : (raiz.carregando.length > 0 ? "Carregando..." : "")
        color: raiz.laranja
      }
      Cinza {
        x: raiz.largura - 64; y: raiz.altura - 24; width: 64; height: 24
        texto: "Fechar"
        onClicado: raiz.fechar()
      }
    }
  }

  // ---------------------------------------------------------------- barra "< Central" + abas DENTRO das janelas
  // Pedido do Felipe (10/12/2026): todo modulo tem "< Central" (volta para a capa) e os modulos parecidos viram um
  // so com abas (Bonus = Bonus ativo + Meus bonus; Forja = Craft + Legendary Tier + Imbue). As janelas dos nossos
  // modulos poem o conteudo em y = topMarginToContent; descemos 30 px o que fica abaixo dela (a margem e so
  // leitura), a janela cresce 30 px e a barra ocupa o espaco. So os quadros dos nossos modulos (z >= 10000), nunca a
  // ModalWindow nativa escondida que tem o mesmo titulo.
  readonly property var grupos: [
    [{ k: "bonus", cap: "Bônus ativo", n: "Bônus ativo" }, { k: "mybonus", cap: "Meus bônus", n: "Meus bônus" }],
    [{ k: "craft", cap: "Forja - Craft do Personagem", n: "Craft" }, { k: "legendary", cap: "Legendary Tier", n: "Legendary Tier" },
     { k: "imbue", cap: "Pergaminhos de Imbuement", n: "Imbue" }]
  ]
  readonly property var sozinhas: [{ k: "resso", cap: "Ressonância" }, { k: "reset", cap: "Reset de Personagem" }, { k: "raids", cap: "Raids" }, { k: "mare", cap: "Maré Infernal" }, { k: "covenant", cap: "Covenant" }]
  property var decoradas: []

  function alvoDe(cap) {
    for (var g = 0; g < grupos.length; g++)
      for (var a = 0; a < grupos[g].length; a++)
        if (grupos[g][a].cap === cap) return { k: grupos[g][a].k, grupo: grupos[g] };
    for (var s = 0; s < sozinhas.length; s++)
      if (sozinhas[s].cap === cap) return { k: sozinhas[s].k, grupo: null };
    return null;
  }
  Timer {
    interval: 400; repeat: true; running: raiz.win !== null && raiz.nome().length > 0
    onTriggered: raiz.vigiarJanelas()
  }
  function vigiarJanelas() {
    var filhos = win && win.contentItem ? win.contentItem.children : [];
    for (var i = 0; i < filhos.length; i++) {
      var f = filhos[i];
      if (!f || f.z < 10000 || typeof f.caption !== "string" || f.topMarginToContent === undefined) continue;
      if (decoradas.indexOf(f) >= 0) continue;
      var alvo = alvoDe(f.caption);
      if (!alvo) continue;
      var d = decoradas.slice(); d.push(f); decoradas = d;
      // topMarginToContent e so leitura: desce os filhos que ficam abaixo dela e aumenta a altura
      // de cima para baixo; quem ja desceu sozinho (y ligado a um irmao que desceu) fica como esta, senao a ligacao
      // quebra (o Fechar do Bonus ativo parava de acompanhar a lista)
      var topo = f.topMarginToContent, h0 = f.height, kids = [], antes = [];
      for (var c = 0; c < f.children.length; c++) if (f.children[c] && f.children[c].y >= topo - 2) kids.push(f.children[c]);
      kids.sort(function(a, b) { return a.y - b.y; });
      for (var c2 = 0; c2 < kids.length; c2++) antes.push(kids[c2].y);
      for (var c3 = 0; c3 < kids.length; c3++) {
        if (kids[c3].y !== antes[c3]) continue;
        kids[c3].y = antes[c3] + 30;
        // preso por ancora (anchors.top): o y nao muda; desce pela margem da ancora
        if (kids[c3].y === antes[c3] && kids[c3].anchors) kids[c3].anchors.topMargin = kids[c3].anchors.topMargin + 30;
      }
      if (f.height < h0 + 30) f.height = h0 + 30;
      barraComp.createObject(f, { quadro: f, chave: alvo.k, grupo: alvo.grupo });
    }
  }
  function fecharModulo(k) {
    var it = carregador(k);
    if (!it) return;
    if (typeof it.fechar === "function") it.fechar();
    else it.aberto = false;
  }
  function abrirAba(atual, k) {
    fecharModulo(atual);
    if (k === "bonus" || k === "craft") {
      var it = carregador(k);
      if (it && typeof it.alternar === "function" && !it.aberto) it.alternar();
    } else if (k === "mybonus") {
      var mb = carregador("mybonus");
      if (mb && typeof mb.abrirDireto === "function") abrirLimpo("mybonus", "!mybonus modulo", "Meus bônus", function() { mb.abrirDireto(); });
      else comando("!mybonus");
    }
    else if (k === "legendary") abrirLimpo("legendary", "!tier", "Legendary Tier");
    else if (k === "imbue") abrirLimpo("imbue", "!imbue", "Imbue");
  }
  function voltarDe(k) {
    fecharModulo(k);
    naCapa = true; aviso = ""; aberto = true;
  }

  Component {
    id: barraComp
    Item {
      id: br
      property Item quadro: null
      property string chave: ""
      property var grupo: null
      x: quadro ? quadro.marginsToContent : 0
      y: quadro ? quadro.topMarginToContent : 0
      width: quadro ? quadro.width - 2 * quadro.marginsToContent : 0
      height: 28
      z: 5
      // 10/12/2026: padrao das abas da CipSoft (Wheel of Destiny, Task Board): botoes cinza do mesmo tamanho
      // dividindo a largura, a aba ativa afundada, texto claro, sem cor por cima; linha dupla embaixo
      readonly property int nAbas: br.grupo ? br.grupo.length : 0
      readonly property int volta: 92
      readonly property int vao: 4
      readonly property int larg: nAbas > 0 ? Math.floor((width - volta - vao * nAbas) / nAbas) : 0
      Cinza { x: 0; y: 0; width: br.volta; height: 22; texto: "< Central"; onClicado: raiz.voltarDe(br.chave) }
      Repeater {
        model: br.grupo ? br.grupo : []
        delegate: Cinza {
          required property var modelData
          required property int index
          readonly property bool on: modelData.k === br.chave
          x: br.volta + br.vao + index * (br.larg + br.vao)
          y: 0; height: 22
          width: index === br.nAbas - 1 ? br.width - x : br.larg
          ligado: on; texto: modelData.n; corLigado: "#f4f4f4"
          onClicado: if (!on) raiz.abrirAba(br.chave, modelData.k)
        }
      }
      Rectangle { x: 0; y: 25; width: br.width; height: 1; color: "#1c1c1c" }
      Rectangle { x: 0; y: 26; width: br.width; height: 1; color: "#707070" }
    }
  }
}
