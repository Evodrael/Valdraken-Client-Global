import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Ressonancia no client Global (02/12/2026, test server). Mesmo arranjo do mod game_ressonancia do OTC.
// Carregado pelo PovTimer.qml. Um botao azul fica logo ACIMA do "B" das outfits (BonusAtivo.qml), ao lado do "E"
// do painel de combate; sem o painel de combate, fica no canto do minimapa ao lado do B.
// O servidor e quem decide (data-otservbr-global/scripts/custom/ressonancia/ressonancia_modulo.lua):
//   leitura: <loginWebService>?ressonancia=<nome> devolve o JSON da tabela valdraken_ressonancia (o mesmo do opcode
//            249 do OTC): {v=1, sp, ec, d, es, sl, cu, tr, n, s, rg, rgk, ri, rn, r}
//            opcionais (03/12, servidor antigo nao manda): at (Ativo agora), nd/sd (descricoes longas), ia (investido),
//            rgt (gold do jogador formatado). Critica de design 03/12: espelha o game_ressonancia do OTC.
//   escrita: "!ressonancia ver" / "!ressonancia comprar <n> <F|B|E>" / "!ressonancia trocar <n> <F|B|E>" /
//            "!ressonancia resetar", pelo chatController.sendKeyword do proprio client (o Chat tem objectName "chat").
//   21/12/2026: 2o Selo na linha dos Selos. JSON s2 ("F"|"B"|"E"|"", servidor antigo nao manda) e st/ms (pecas
//            Stellar/Moonsilver). Com o Selo ativo, clicar num Selo apagado manda "!ressonancia selo2 <f|b|e>";
//            clicar no 2o Selo manda "!ressonancia selo2 limpar".
// Sem este arquivo, o "!ressonancia" continua abrindo as ModalWindows de sempre.
Item {
  id: raiz
  width: 18; height: 18

  property var win: Window.window
  property string base: ""
  property var dados: null
  property var chatCtl: null
  property bool aberto: false
  property string aviso: ""
  property var conf: null       // confirmacao aberta: {tipo, nivel, c}
  readonly property color dourado: "#f2d38a"
  readonly property color cinza: "#c0c0c0"
  readonly property color cinzaEsc: "#a8a8a8"
  readonly property var caminhos: ["F", "B", "E"]
  readonly property var nomes: ({ F: "Fúria", B: "Bastião", E: "Eco" })
  readonly property var coresSeg: ({ F: "#9c3434", B: "#4a7f32", E: "#76398a" })   // 10/12: fundo escuro + texto claro nos segmentos
  readonly property var cores: ({ F: "#ff6a6a", B: "#8fd16a", E: "#c86bd8" })
  readonly property var icones: ({ F: "furia", B: "bastiao", E: "eco" })
  readonly property var selos: ({ F: "selo_furia", B: "selo_bastiao", E: "selo_eco" })

  onVisibleChanged: if (!visible) { aberto = false; conf = null }

  function img(k) { return Qt.resolvedUrl("ressonancia/" + k + ".png") }

  // ---------------------------------------------------------------- botao azul acima do "B" (que fica ao lado do "E")
  property Item alvo: null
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

  // o mesmo sprite 20x40 da grade do OTC: em cima solto, embaixo afundado
  Item {
    id: botao
    // 10/12/2026: o botao saiu do painel; o modulo abre pela Central Valdraken (V e favoritos)
    visible: false
    parent: raiz.noCombate ? raiz.casa : raiz
    width: raiz.noCombate ? raiz.alvo.width : 18
    height: raiz.noCombate ? raiz.alvo.height : 18
    // acima do B (que fica a direita do E); fora do combate, a direita do B no canto do minimapa
    x: raiz.noCombate ? raiz.posicao(raiz.alvo, raiz.casa).x + raiz.alvo.width + 2 : 20
    y: raiz.noCombate ? raiz.posicao(raiz.alvo, raiz.casa).y - height - 2 : 0
    z: 50
    Image {
      anchors.fill: parent
      source: raiz.img("botao")
      sourceClipRect: (area.pressed || raiz.aberto) ? Qt.rect(0, 20, 20, 20) : Qt.rect(0, 0, 20, 20)
      smooth: false
    }
    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      onClicked: raiz.alternar()
    }
    TibiaText {
      visible: area.containsMouse
      parent: raiz.win ? raiz.win.contentItem : botao
      z: 20000
      text: "Ressonância (aprimorar a spell despertada)"
      color: raiz.cinza
      Rectangle { anchors.fill: parent; anchors.margins: -3; color: "#e0101010"; z: -1; border.color: "#606060" }
      x: { var p = botao.mapToItem(parent, 0, 0); return p.x - width - 8 }
      y: { var p = botao.mapToItem(parent, 0, 0); return p.y + 2 }
    }
  }

  // ---------------------------------------------------------------- ligacao com o client e o servidor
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

  function comando(txt) {
    if (!chatCtl && win) chatCtl = acharChat(win.contentItem, 0);
    if (chatCtl && typeof chatCtl.sendKeyword === "function") {
      chatCtl.sendKeyword(txt);
      return true;
    }
    return false;
  }

  function carregar() {
    var n = nome();
    if (base.length === 0 || n.length === 0) { aviso = "Não achei o personagem ou o endereço do servidor."; return; }
    var x = new XMLHttpRequest;
    x.onreadystatechange = function() {
      if (x.readyState !== 4) return;
      if (x.status !== 200) { raiz.aviso = "Servidor não respondeu (" + x.status + ")."; return; }
      try {
        var d = JSON.parse(x.responseText);
        if (!d || d.v !== 1 || !d.n) { raiz.aviso = "Ainda sem dados: entre no jogo de novo."; return; }
        raiz.dados = d;
        raiz.aviso = "";
      } catch (e) {
        raiz.aviso = "Resposta inválida do servidor.";
      }
    };
    x.open("GET", base + "?ressonancia=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }

  function alternar() {
    aberto = !aberto;
    conf = null;
    if (aberto) {
      aviso = "";
      if (dados) dados.r = undefined;
      if (!comando("!ressonancia ver")) aviso = "Não achei o chat do client.";
      recarga.restart();
    }
  }

  function acao(txt) {
    conf = null;
    if (comando(txt)) aviso = "";
    else aviso = "Mande no chat: " + txt;
    recarga.restart();
  }

  Timer { id: recarga; interval: 900; onTriggered: raiz.carregar() }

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

  // ---------------------------------------------------------------- estado (tudo vem pronto do servidor)
  function es() { return dados && dados.es ? dados.es : "" }
  function despertou() { return dados && dados.d === 1 }
  function texto(nivel, c) { return dados && dados.n && dados.n[nivel - 1] ? (dados.n[nivel - 1][c] || "") : "" }
  function custoNivel(nivel) { return dados && dados.cu ? (dados.cu[nivel - 1] || 0) : 0 }
  function custoTroca(nivel) { return dados && dados.tr ? (dados.tr[nivel - 1] || 0) : 0 }
  function ecos() { return dados ? (dados.ec || 0) : 0 }
  // "escolhido" | "outro" (comprado, outro no) | "proximo" | "bloqueado"
  function estado(nivel, c) {
    if (!despertou()) return "bloqueado";
    var e = es();
    if (nivel <= e.length) return e.charAt(nivel - 1) === c ? "escolhido" : "outro";
    if (nivel === e.length + 1) return "proximo";
    return "bloqueado";
  }
  function clicar(nivel, c) {
    var st = estado(nivel, c);
    if (st === "outro" || st === "proximo") conf = { tipo: st === "outro" ? "trocar" : "comprar", nivel: nivel, c: c };
  }
  function seloDe(s) { return (s.length === 5 && s === s.charAt(0).repeat(5)) ? s.charAt(0) : "" }
  // descricao longa do no (nd, 03/12) com volta para o texto curto
  function descNo(nivel, c) {
    var nd = dados && dados.nd ? dados.nd[nivel - 1] : null;
    return (nd && nd[c]) ? nd[c] : texto(nivel, c);
  }
  function descSelo(c) {
    if (dados && dados.sd && dados.sd[c]) return dados.sd[c];
    return dados && dados.s ? (dados.s[c] || "") : "";
  }
  // investido: o servidor manda em "ia"; servidor antigo: soma os custos dos niveis comprados
  function investido() {
    if (dados && typeof dados.ia === "number") return dados.ia;
    var t = 0, n = es().length;
    for (var i = 1; i <= n; i++) t += custoNivel(i);
    return t;
  }
  // custo do proximo nivel (0 = nada a comprar)
  function proximoCusto() { return (despertou() && es().length < 5) ? custoNivel(es().length + 1) : 0 }
  // dica do card: "Furia: <descricao>\n<o que o clique faz>"
  function dicaNo(nivel, c) {
    var st = estado(nivel, c), d = nomes[c] + ": " + descNo(nivel, c) + "\n", e = ecos();
    function custoDica(verbo, custo) {
      if (e >= custo) return "Clique para " + verbo + " (" + custo + " Ecos).";
      return "Clique para ver. Custa " + custo + " Ecos: faltam " + (custo - e) + ".";
    }
    if (!despertou()) return d + "Desperte a spell no 5º reset para abrir a Ressonância.";
    if (st === "escolhido") return d + "Escolhido.";
    if (st === "outro") return d + custoDica("trocar para " + nomes[c], custoTroca(nivel));
    if (st === "proximo") return d + custoDica("comprar", custoNivel(nivel));
    return d + "Compre o nível anterior primeiro.";
  }
  // 2o Selo (21/12): so com o Selo ativo e servidor que manda "s2"
  function com2() { return !!(dados && typeof dados.s2 === "string" && dados.sl) }
  function selo2() { return dados && typeof dados.s2 === "string" ? dados.s2 : "" }
  function pct2() { var s = dados ? (dados.st || 0) : 0; return s >= 2 ? 75 : (s === 1 ? 50 : 0) }
  readonly property string regra2: "2º Selo: com peça Stellar equipada ele também age, a 50% (1 peça) ou 75% (2 peças).\nEfeitos de ligar/desligar só com as 2 peças."
  function clicarSelo2(c) {
    if (!com2() || dados.sl === c) return;
    var cmd = { F: "f", B: "b", E: "e" };
    acao("!ressonancia selo2 " + (selo2() === c ? "limpar" : cmd[c]));
  }
  function dicaSelo(c) {
    var ativo = dados && dados.sl === c, d = "Selo de " + nomes[c] + ": " + descSelo(c) + "\n";
    if (ativo) return d + "Ativo.";
    if (com2() && selo2() === c)
      return d + "Escolhido como 2º Selo: vale " + pct2() + "% agora" + (pct2() === 0 ? " (falta peça Stellar equipada)" : "") + ".\n" + regra2 + "\nClique para tirar.";
    if (com2()) return d + "Clique para escolher como 2º Selo.\n" + regra2;
    return d + "Acende sozinho quando os 5 níveis estiverem em " + nomes[c] + ".";
  }
  readonly property string guiaUrl: "https://valdraken.com.br/?guia-ressonancia"

  // ---------------------------------------------------------------- painel (mesmo arranjo da janela do OTC)
  // Profundidade no estilo da Task Board: secoes com faixa de titulo (frame 2px para cima), quadros afundados
  // (Fundo) para icones, numeros e mensagens; cards com faixa propria, borda + check no escolhido e veu nos trancados.
  property bool movido: false
  function centralizar(p) {
    if (!p.parent || (p === painel && movido)) return;
    p.x = Math.max(0, Math.round((p.parent.width - p.width) / 2));
    p.y = Math.max(0, Math.round((p.parent.height - p.height) / 2));
  }

  // "Rotulo antes -> depois" | "+N% resto" | "Rotulo -N%" -> {rot, antes, depois}; texto corrido -> null
  function partes(t) {
    t = t || "";
    var m = t.match(/^(.*?)\s*->\s*(.+)$/);
    if (m && m[1].length) {
      var mm = m[1].match(/^(.*?)\s*(\S+)$/);
      if (mm) {
        var rot = mm[1].replace(/[:\s]+$/, "");
        return { rot: rot.length ? rot : "Efeito", antes: mm[2], depois: m[2] };
      }
    }
    m = t.match(/^([+-]\d[\d,]*%?)\s+(.+)$/);
    if (m && m[2].length <= 24 && m[2].indexOf(" e ") < 0) {
      var r2 = m[2].replace(/^de /, "");
      return { rot: r2.charAt(0).toUpperCase() + r2.substring(1), antes: "", depois: m[1] };
    }
    m = t.match(/^(.*?)\s+([+-]\d[\d,]*%?)$/);
    if (m && m[1].length && m[1].length <= 24 && !/[;,]/.test(m[1]) && m[1].indexOf(" e ") < 0)
      return { rot: m[1], antes: "", depois: m[2] };
    return null;
  }
  function plano(t) {
    var p = partes(t);
    if (!p) return t || "";
    return p.rot + "\n" + (p.antes.length ? p.antes + "  >  " : "") + p.depois;
  }

  // quadro afundado (escuro, sombra em cima/esquerda, luz embaixo/direita)
  component Fundo: Rectangle {
    color: "#1b1b1b"
    border.width: 1
    border.color: "#080808"
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: "#4c4c4c" }
    Rectangle { anchors { top: parent.top; bottom: parent.bottom; right: parent.right } width: 1; color: "#4c4c4c" }
  }

  // dica flutuante (tooltip) no mesmo estilo da do botao azul: aparece a direita do alvo, presa dentro da janela
  component Dica: TibiaText {
    id: dc
    property var r: null
    property Item alvo: null
    property bool ativo: false
    visible: ativo && text.length > 0
    parent: r && r.win ? r.win.contentItem : alvo
    z: 20000
    color: "#c0c0c0"
    width: Math.min(implicitWidth, 340)
    wrapMode: Text.WordWrap
    Rectangle { anchors.fill: parent; anchors.margins: -3; color: "#e0101010"; z: -1; border.color: "#606060" }
    x: {
      if (!visible || !alvo || !parent) return 0;
      var p = alvo.mapToItem(parent, 0, 0);
      var px = p.x + alvo.width + 8;
      if (px + width + 4 > parent.width) px = p.x - width - 8;
      return Math.max(4, px);
    }
    y: {
      if (!visible || !alvo || !parent) return 0;
      var p = alvo.mapToItem(parent, 0, 0);
      return Math.max(4, Math.min(p.y + 2, parent.height - height - 4));
    }
  }

  component No: Item {
    id: no
    property int nivel: 1
    property string c: "F"
    property bool ehSelo: false
    // componente inline nao enxerga os ids do arquivo: quem cria passa a raiz
    property var r: null
    // Selo: "escolhido" (o Selo ativo) | "segundo" (o 2o Selo, 21/12) | "outro"
    readonly property string st: !r ? "bloqueado" : ehSelo ? (no.r.dados && no.r.dados.sl === c ? "escolhido" : (no.r.com2() && no.r.selo2() === c ? "segundo" : "outro")) : no.r.estado(nivel, c)
    readonly property string txt: !r ? "" : ehSelo ? (r.dados && r.dados.s ? (r.dados.s[c] || "") : "") : r.texto(nivel, c)
    // o Selo mostra o texto inteiro no corpo (nome sempre na faixa); os niveis separam rotulo e numeros
    readonly property var pt: r && !ehSelo ? r.partes(txt) : null
    readonly property bool clicavel: ehSelo ? (!!r && r.com2() && st !== "escolhido") : (st === "outro" || st === "proximo")
    width: 206; height: 66

    TibiaFrame2PixelUpFilled { anchors.fill: parent; source: "qrc:/images/2pixel-up-frame-borderimage.png"; opacity: ma.containsMouse && no.clicavel ? 1 : 0.8 }
    Rectangle { x: 2; y: 2; width: parent.width - 4; height: 17; color: "#60000000" }
    // faixa: o rotulo do efeito (o nome do caminho ja esta no cabecalho da coluna); texto livre e Selo mantem o nome
    TibiaText {
      anchors { left: parent.left; right: parent.right; leftMargin: 18; rightMargin: 18 }
      y: 3
      horizontalAlignment: Text.AlignHCenter
      elide: Text.ElideRight
      text: !no.r ? "" : (no.ehSelo ? (no.st === "segundo" ? "2º " : "") + "Selo de " + no.r.nomes[no.c] : (no.pt ? no.pt.rot : no.r.nomes[no.c]))
      color: no.r ? no.r.cores[no.c] : "#ffffff"
      font.bold: true
    }
    TibiaText { visible: no.st === "escolhido"; anchors.right: parent.right; anchors.rightMargin: 5; y: 2; text: "✔"; color: "#6ad16a"; font.bold: true }
    // cadeado no trancado: o card continua legivel para planejar
    Image {
      visible: no.st === "bloqueado"
      anchors.right: parent.right; anchors.rightMargin: 5; y: 3
      width: 13; height: 13
      source: no.r ? no.r.img("bloqueado") : ""
      smooth: true; mipmap: true
    }
    Fundo {
      id: ic
      x: 6; y: 22; width: 38; height: 38
      Image {
        anchors.fill: parent; anchors.margins: 3
        source: no.r ? no.r.img(no.ehSelo ? no.r.selos[no.c] : no.r.icones[no.c]) : ""
        smooth: true; mipmap: true
      }
    }
    // texto corrido (efeito sem antes/depois)
    TibiaText {
      visible: !no.pt
      anchors { left: ic.right; right: parent.right; top: ic.top; leftMargin: 7; rightMargin: 6 }
      text: no.txt
      color: "#d8d8d8"
      font.bold: true
      wrapMode: Text.WordWrap
      maximumLineCount: 3
      elide: Text.ElideRight
    }
    // antes > depois no meio, na altura do icone (o rotulo foi para a faixa)
    TibiaText {
      id: tAntes
      visible: !!no.pt
      anchors { left: ic.right; verticalCenter: ic.verticalCenter; leftMargin: 7 }
      width: 70
      horizontalAlignment: Text.AlignRight
      text: no.pt ? no.pt.antes : ""
      color: "#9a9a9a"
      font.bold: true
    }
    TibiaText {
      id: tSeta
      visible: !!(no.pt && no.pt.antes.length)
      anchors { left: tAntes.right; top: tAntes.top }
      width: 18
      horizontalAlignment: Text.AlignHCenter
      text: ">"
      color: "#f2d38a"
      font.bold: true
    }
    TibiaText {
      visible: !!no.pt
      anchors { left: tSeta.right; right: parent.right; top: tAntes.top; rightMargin: 6 }
      text: no.pt ? no.pt.depois : ""
      color: no.r ? no.r.cores[no.c] : "#ffffff"
      font.bold: true
      elide: Text.ElideRight
    }
    Rectangle {
      anchors.fill: parent
      color: "transparent"
      border.width: 1
      border.color: (no.st === "escolhido" || no.st === "segundo") && no.r ? no.r.cores[no.c] : "transparent"
    }
    Rectangle {
      anchors.fill: parent; anchors.margins: 1
      // veus leves (critica 03/12): trancado ainda legivel; Selo apagado neutro, sem cara de "trocavel"
      // 2o Selo: aceso se ja vale algo (peca Stellar), meio apagado se ainda vale 0%
      color: no.ehSelo ? (no.st === "escolhido" ? "transparent" : (no.st === "segundo" ? (no.r && no.r.pct2() > 0 ? "transparent" : "#30000000") : "#40000000"))
        : (no.st === "bloqueado" ? "#48000000" : (no.st === "outro" ? "#30000000" : "transparent"))
    }
    MouseArea {
      id: ma
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: no.clicavel ? Qt.PointingHandCursor : Qt.ArrowCursor
      // o Selo nao se compra (acende sozinho); com o Selo ativo, os outros dois escolhem o 2o Selo (21/12)
      onClicked: if (no.r) { if (no.ehSelo) no.r.clicarSelo2(no.c); else no.r.clicar(no.nivel, no.c) }
    }
    Dica {
      r: no.r
      alvo: no
      ativo: ma.containsMouse
      text: !no.r ? "" : (no.ehSelo ? no.r.dicaSelo(no.c) : no.r.dicaNo(no.nivel, no.c))
    }
  }

  // placa do nivel: afundada, "Nivel N" / acao / icone + custo
  component Placa: Fundo {
    id: pl
    property string rot: ""
    property string acao: ""
    property string custo: ""
    property color corRot: "#f2d38a"
    property color corCusto: "#a8a8a8"
    property var r: null
    property string dica: ""
    width: 76; height: 66
    MouseArea { id: plMa; anchors.fill: parent; hoverEnabled: pl.dica.length > 0 }
    Dica { r: pl.r; alvo: pl; ativo: plMa.containsMouse; text: pl.dica }
    TibiaText { id: pRot; anchors.horizontalCenter: parent.horizontalCenter; y: 8; text: pl.rot; color: pl.corRot; font.bold: true }
    TibiaText { id: pAcao; anchors.horizontalCenter: parent.horizontalCenter; anchors.top: pRot.bottom; anchors.topMargin: 2; text: pl.acao; color: "#8a8a8a" }
    Row {
      visible: pl.custo.length > 0
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.top: pAcao.bottom; anchors.topMargin: 3
      spacing: 4
      Image { width: 14; height: 14; source: pl.r ? pl.r.img("eco_corrompido") : ""; smooth: true; mipmap: true }
      TibiaText { text: pl.custo; color: pl.corCusto; font.bold: true }
    }
  }

  // lado da confirmacao (Agora | Depois)
  component Lado: Fundo {
    id: ld
    property var l: ({})
    property var r: null
    width: 214; height: 92
    TibiaText { id: lCab; anchors.horizontalCenter: parent.horizontalCenter; y: 6; text: ld.l.cab || ""; color: "#8a8a8a" }
    TibiaText { id: lNome; anchors.horizontalCenter: parent.horizontalCenter; anchors.top: lCab.bottom; anchors.topMargin: 3; text: ld.l.nome || ""; color: ld.l.cor || "#d0d0d0"; font.bold: true }
    TibiaText {
      anchors { left: parent.left; right: parent.right; top: lNome.bottom; leftMargin: 8; rightMargin: 8; topMargin: 5 }
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      maximumLineCount: 3
      elide: Text.ElideRight
      text: ld.r ? ld.r.plano(ld.l.texto || "") : ""
      color: "#d0d0d0"
    }
  }

  TibiaDialogFrameWithCaption {
    id: painel
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.aberto && raiz.visible
    onVisibleChanged: if (visible) { raiz.movido = false; raiz.centralizar(painel); painel.forceActiveFocus() }
    // Esc fecha a janela (com a confirmacao aberta, quem trata e a caixa)
    focus: visible
    Keys.onEscapePressed: (e) => { e.accepted = true; if (raiz.conf !== null) raiz.conf = null; else { raiz.aberto = false; raiz.conf = null } }
    onHeightChanged: raiz.centralizar(painel)
    z: 10000
    caption: "Ressonância"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 734 + 2 * marginsToContent
    height: rodape.y + rodape.height + marginsToContent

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

    // ------------------------------------------------ secao: spell despertada
    TibiaFrame2PixelUpFilledWithCaption {
      id: secSpell
      anchors { left: parent.left; top: parent.top; leftMargin: painel.marginsToContent; topMargin: painel.topMarginToContent }
      width: 482; height: 126
      caption: "Spell despertada"
      source: "qrc:/images/2pixel-up-frame-borderimage.png"
      Fundo {
        id: icSpell
        x: 8; y: secSpell.captionHeight + 4; width: 62; height: 62
        Image { anchors.fill: parent; anchors.margins: 4; source: raiz.img("despertar"); smooth: true; mipmap: true }
      }
      TibiaText {
        id: tSpell
        anchors { left: icSpell.right; top: icSpell.top; leftMargin: 10; topMargin: 4 }
        text: raiz.dados ? (raiz.dados.sp || "") : "Carregando..."
        color: raiz.dourado
        font.bold: true
        font.pixelSize: 13
      }
      TibiaText {
        id: tSub
        anchors { left: tSpell.left; top: tSpell.bottom; topMargin: 2 }
        color: raiz.cinzaEsc
        text: {
          if (!raiz.dados) return "";
          if (!raiz.despertou()) return "Abre no 5º reset, quando a spell desperta.";
          var n = raiz.es().length;
          if (raiz.dados.sl) return "Selo de " + raiz.nomes[raiz.dados.sl] + " ativo  -  " + n + " de 5 níveis";
          return n + " de 5 níveis  -  5 no mesmo caminho abrem o Selo";
        }
      }
      // segmentos com o nome do caminho (nao depende so da cor: vermelho x verde)
      Fundo {
        id: barraSpell
        anchors { left: tSpell.left; top: tSub.bottom; topMargin: 4 }
        width: 392; height: 22
        Row {
          anchors.fill: parent; anchors.margins: 3
          spacing: 3
          Repeater {
            model: 5
            delegate: Rectangle {
              id: seg
              required property int index
              readonly property string cam: index < raiz.es().length ? raiz.es().charAt(index) : ""
              width: 74; height: 16
              color: cam.length ? raiz.coresSeg[cam] : "#3a3a3a"
              TibiaText {
                anchors.centerIn: parent
                visible: seg.cam.length > 0
                text: seg.cam.length ? raiz.nomes[seg.cam] : ""
                color: "#f4f4f4"
                font.bold: true
              }
            }
          }
        }
      }
      // o que a arvore da hoje, somado pelo servidor ("at", 03/12)
      TibiaText {
        id: tAtivo
        readonly property var itens: raiz.dados && Array.isArray(raiz.dados.at) ? raiz.dados.at : []
        anchors { left: icSpell.left; right: parent.right; top: barraSpell.bottom; topMargin: 4; rightMargin: 10 }
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
        text: itens.length ? "Ativo agora: " + itens.join(", ") : (raiz.despertou() ? "Nenhum nível comprado ainda." : "")
        color: itens.length ? "#d0d0d0" : "#8a8a8a"
        MouseArea { id: maAtivo; anchors.fill: parent; hoverEnabled: tAtivo.itens.length > 0 }
        Dica { r: raiz; alvo: tAtivo; ativo: maAtivo.containsMouse; text: tAtivo.itens.length ? "Ativo agora:\n" + tAtivo.itens.join("\n") : "" }
      }
    }

    // ------------------------------------------------ secao: Ecos
    TibiaFrame2PixelUpFilledWithCaption {
      id: secEcos
      anchors { left: secSpell.right; leftMargin: 8; right: parent.right; rightMargin: painel.marginsToContent; top: secSpell.top }
      height: secSpell.height
      caption: "Ecos Corrompidos"
      source: "qrc:/images/2pixel-up-frame-borderimage.png"
      Fundo {
        id: icEco
        x: 8; y: secEcos.captionHeight + 4; width: 62; height: 62
        Image { anchors.fill: parent; anchors.margins: 4; source: raiz.img("eco_corrompido"); smooth: true; mipmap: true }
      }
      // progresso ate a proxima compra ("37 / 100" com preenchimento roxo); sem nada a comprar, so o numero
      TibiaText {
        id: tTem
        anchors { left: icEco.right; top: icEco.top; leftMargin: 10; topMargin: 6 }
        text: raiz.proximoCusto() > 0 ? "Para o Nível " + (raiz.es().length + 1) : "Você tem"
        color: raiz.cinzaEsc
      }
      Fundo {
        id: ecosCampo
        anchors { left: tTem.left; right: parent.right; top: tTem.bottom; topMargin: 6; rightMargin: 8 }
        height: 24
        Rectangle {
          visible: raiz.proximoCusto() > 0
          x: 3; y: 3
          height: parent.height - 6
          width: raiz.proximoCusto() > 0 ? Math.floor((parent.width - 6) * Math.min(1, raiz.ecos() / raiz.proximoCusto())) : 0
          color: "#55c86bd8"
        }
        TibiaText {
          anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
          text: raiz.proximoCusto() > 0 ? raiz.ecos() + " / " + raiz.proximoCusto() : String(raiz.ecos())
          color: "#d79ae6"
          font.bold: true
          font.pixelSize: 13
        }
        MouseArea { id: maEcos; anchors.fill: parent; hoverEnabled: true }
        Dica {
          r: raiz
          alvo: ecosCampo
          ativo: maEcos.containsMouse
          text: "Os Ecos Corrompidos caem das criaturas do mapa corrompido do Path of Valdraken\n(expedição, Rush e a Fenda de Ônix de gold), e o fim da corrida dá um bônus.\nSão presos ao personagem. Para gastar, leve-os na mochila: os do depot não contam."
        }
      }
      TibiaText {
        anchors { left: ecosCampo.left; right: parent.right; top: ecosCampo.bottom; topMargin: 5; rightMargin: 8 }
        wrapMode: Text.WordWrap
        text: "Contam só os Ecos da mochila (o depot não conta)."
        color: "#8a8a8a"
      }
    }

    // ------------------------------------------------ secao: caminhos
    TibiaFrame2PixelUpFilledWithCaption {
      id: secCaminhos
      anchors { left: secSpell.left; right: secEcos.right; top: secSpell.bottom; topMargin: 8 }
      height: linhaSelo.y + linhaSelo.height + 10
      caption: "Caminhos"
      source: "qrc:/images/2pixel-up-frame-borderimage.png"

      Row {
        id: cab
        x: 8 + 76 + 6
        y: secCaminhos.captionHeight + 6
        spacing: 6
        Repeater {
          model: [["F", "Fúria - dano"], ["B", "Bastião - defesa"], ["E", "Eco - efeito"]]
          delegate: TibiaText {
            required property var modelData
            width: 206
            horizontalAlignment: Text.AlignHCenter
            text: modelData[1]
            color: raiz.cores[modelData[0]]
            font.bold: true
          }
        }
      }

      Column {
        id: niveis
        x: 8
        anchors.top: cab.bottom; anchors.topMargin: 5
        spacing: 5
        Repeater {
          model: [1, 2, 3, 4, 5]
          delegate: Row {
            id: linha
            required property int modelData
            spacing: 6
            readonly property bool comprado: modelData <= raiz.es().length
            readonly property bool proximo: raiz.despertou() && modelData === raiz.es().length + 1
            Placa {
              r: raiz
              rot: "Nível " + linha.modelData
              acao: linha.comprado ? "troca" : "compra"
              custo: String(linha.comprado ? raiz.custoTroca(linha.modelData) : raiz.custoNivel(linha.modelData))
              corRot: linha.comprado ? "#8fd16a" : (linha.proximo ? raiz.dourado : "#8a8a8a")
              // proximo nivel: custo em vermelho enquanto nao da para pagar
              readonly property bool falta: linha.proximo && raiz.ecos() < raiz.custoNivel(linha.modelData)
              corCusto: linha.comprado ? raiz.cinzaEsc : (linha.proximo ? (falta ? "#ff6a6a" : raiz.dourado) : "#6a6a6a")
              dica: falta ? "Faltam " + (raiz.custoNivel(linha.modelData) - raiz.ecos()) + " Ecos." : ""
            }
            Repeater {
              model: raiz.caminhos
              delegate: No { required property string modelData; r: raiz; nivel: linha.modelData; c: modelData }
            }
          }
        }
      }

      TibiaHorizontalSeparator {
        id: sepSelo
        anchors { left: parent.left; right: parent.right; top: niveis.bottom; leftMargin: 8; rightMargin: 8; topMargin: 8 }
      }

      Row {
        id: linhaSelo
        x: 8
        anchors.top: sepSelo.bottom; anchors.topMargin: 8
        spacing: 6
        Placa {
          r: raiz
          rot: "Selo"
          acao: !raiz.com2() ? "5 iguais" : (raiz.selo2().length ? "2º: " + raiz.pct2() + "%" : "2º: livre")
          corRot: raiz.dados && raiz.dados.sl ? raiz.cores[raiz.dados.sl] : raiz.dourado
          dica: !raiz.com2() ? "" : (raiz.selo2().length
            ? "2º Selo: " + raiz.nomes[raiz.selo2()] + ", vale " + raiz.pct2() + "% agora.\nClique nele para tirar."
            : "Clique num Selo apagado para escolher o 2º Selo.\n" + raiz.regra2)
        }
        Repeater {
          model: raiz.caminhos
          delegate: No { required property string modelData; r: raiz; c: modelData; ehSelo: true }
        }
      }
    }

    // ------------------------------------------------ rodape: Resetar | mensagem afundada | Fechar
    Item {
      id: rodape
      anchors { left: secCaminhos.left; right: secCaminhos.right; top: secCaminhos.bottom; topMargin: 10 }
      height: 22
      TibiaButton {
        id: btResetar
        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
        width: 86
        // so aparece quando ha o que resetar, em tom de perigo (texto proprio para poder ter cor)
        text: ""
        visible: raiz.despertou() && raiz.es().length > 0
        onClicked: raiz.conf = { tipo: "resetar" }
        TibiaText { anchors.centerIn: parent; text: "Resetar"; color: "#ff9c8a" }
      }
      TibiaButton {
        id: fechar
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: 86
        text: "Fechar"
        onClicked: { raiz.aberto = false; raiz.conf = null }
      }
      // abre o ?guia-ressonancia do site
      TibiaButton {
        id: btGuia
        anchors { right: fechar.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
        width: 60
        text: "Guia"
        onClicked: Qt.openUrlExternally(raiz.guiaUrl)
      }
      Fundo {
        anchors { left: btResetar.visible ? btResetar.right : parent.left; right: btGuia.left; leftMargin: btResetar.visible ? 8 : 0; rightMargin: 8; top: parent.top; bottom: parent.bottom }
        TibiaText {
          anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 6; rightMargin: 6 }
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
          font.bold: true
          text: raiz.aviso.length ? raiz.aviso
            : (raiz.dados && raiz.dados.r ? raiz.dados.r.t : (raiz.despertou() ? "Clique num card para comprar ou trocar." : ""))
          color: raiz.aviso.length ? "#ff8a6a" : (raiz.dados && raiz.dados.r ? (raiz.dados.r.ok ? "#8fd16a" : "#ff6a6a") : "#d0d0d0")
        }
      }
    }

    // ---------------------------------------------------------------- confirmacao (Agora >> Depois, simetrica)
    Rectangle {
      anchors.fill: parent
      visible: raiz.conf !== null
      color: "#80000000"
      MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    }

    TibiaDialogFrameWithCaption {
      id: caixa
      visible: raiz.conf !== null
      z: 10
      caption: "Ressonância"
      source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
      width: 520
      height: topMarginToContent + col.implicitHeight + marginsToContent
      x: Math.round((painel.width - width) / 2)
      y: Math.max(0, Math.round((painel.height - height) / 2))

      readonly property var cf: raiz.conf || ({})
      readonly property bool reset: cf.tipo === "resetar"
      readonly property bool trocar: cf.tipo === "trocar"
      readonly property string atual: trocar ? raiz.es().charAt(cf.nivel - 1) : ""
      readonly property int custo: reset ? 0 : (trocar ? raiz.custoTroca(cf.nivel) : raiz.custoNivel(cf.nivel))
      readonly property bool ok: reset ? (raiz.dados && raiz.dados.rgk === 1) : raiz.ecos() >= custo
      readonly property string novo: {
        if (reset || !cf.c) return "";
        var e = raiz.es();
        return trocar ? e.substring(0, cf.nivel - 1) + cf.c + e.substring(cf.nivel) : e + cf.c;
      }
      readonly property int ri: raiz.dados ? (raiz.dados.ri || 0) : 0
      readonly property int ia: raiz.investido()
      readonly property int perde: Math.max(0, ia - ri)

      // teclado: Esc = Cancelar; Enter = confirmar (no reset, acao perigosa, Enter = Cancelar)
      onVisibleChanged: { if (visible) caixa.forceActiveFocus(); else if (painel.visible) painel.forceActiveFocus() }
      Keys.onEscapePressed: (e) => { e.accepted = true; raiz.conf = null }
      Keys.onReturnPressed: (e) => { e.accepted = true; caixa.teclaEnter() }
      Keys.onEnterPressed: (e) => { e.accepted = true; caixa.teclaEnter() }
      function confirmar() {
        if (!caixa.ok) return;
        var cf = caixa.cf;
        if (cf.tipo === "resetar") raiz.acao("!ressonancia resetar");
        else raiz.acao("!ressonancia " + cf.tipo + " " + cf.nivel + " " + cf.c);
      }
      function teclaEnter() { if (caixa.reset) raiz.conf = null; else caixa.confirmar() }

      readonly property var ladoA: {
        if (reset) return { cab: "Agora", nome: raiz.es().length + " de 5 níveis", cor: raiz.dourado, texto: ia + " Ecos investidos" };
        if (trocar) return { cab: "Agora", nome: raiz.nomes[atual], cor: raiz.cores[atual], texto: raiz.texto(cf.nivel, atual) };
        return { cab: "Agora", nome: "Nenhum", cor: "#8a8a8a", texto: "" };
      }
      readonly property var ladoB: {
        if (reset) return { cab: "Depois", nome: "0 de 5 níveis", cor: "#ff6a6a", texto: "Volta " + ri + " Ecos para você" };
        if (!cf.c) return {};
        return { cab: trocar ? "Troca para" : "Compra", nome: raiz.nomes[cf.c], cor: raiz.cores[cf.c], texto: raiz.texto(cf.nivel, cf.c) };
      }
      readonly property string previsao: {
        // a perda em vermelho (antes parecia ganho)
        if (reset) return "Você perde " + perde + " Ecos (" + (ia > 0 ? Math.round(perde * 100 / ia) : 0) + "% do investido) e todos os níveis.";
        var sd = raiz.seloDe(novo), sa = raiz.dados ? (raiz.dados.sl || "") : "";
        return (sd && sd !== sa) ? "Selo de " + raiz.nomes[sd] + " desbloqueado!" : "";
      }

      Column {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top }
        anchors.leftMargin: caixa.marginsToContent; anchors.rightMargin: caixa.marginsToContent
        anchors.topMargin: caixa.topMarginToContent
        spacing: 8

        TibiaText {
          width: col.width
          horizontalAlignment: Text.AlignHCenter
          font.bold: true
          color: raiz.dourado
          text: caixa.reset ? "Resetar a Ressonância" : ((raiz.dados ? raiz.dados.sp : "") + "  -  nível " + (caixa.cf.nivel || ""))
        }
        Item {
          width: col.width; height: 92
          Lado { id: lA; r: raiz; l: caixa.ladoA; anchors.right: seta.left }
          TibiaText {
            id: seta
            anchors.centerIn: parent
            width: 50
            horizontalAlignment: Text.AlignHCenter
            text: ">>"
            color: raiz.dourado
            font.bold: true
            font.pixelSize: 13
          }
          Lado { r: raiz; l: caixa.ladoB; anchors.left: seta.right }
        }
        TibiaText {
          visible: caixa.previsao.length > 0
          width: col.width
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          font.bold: true
          color: caixa.reset ? "#ff6a6a" : (caixa.cf.c ? raiz.cores[caixa.cf.c] : "#8fd16a")
          text: caixa.previsao
        }
        TibiaText { width: col.width; horizontalAlignment: Text.AlignHCenter; color: raiz.cinzaEsc; text: "Custo" }
        Fundo {
          anchors.horizontalCenter: parent.horizontalCenter
          width: 190; height: 44
          border.color: caixa.ok ? "#080808" : "#a04040"
          Fundo {
            id: bIc
            x: 4; width: 36; height: 36
            anchors.verticalCenter: parent.verticalCenter
            Image { anchors.fill: parent; anchors.margins: 2; visible: !caixa.reset; source: raiz.img("eco_corrompido"); smooth: true; mipmap: true }
            ScalableObjectDisplay { anchors.fill: parent; anchors.margins: 2; visible: caixa.reset; typeid: 9058; showBackground: false; scaleFactor: 1 }
          }
          TibiaText {
            id: bQ
            anchors { left: bIc.right; right: parent.right; top: parent.top; leftMargin: 6; rightMargin: 4; topMargin: 6 }
            color: raiz.dourado
            font.bold: true
            text: caixa.reset ? ((raiz.dados ? raiz.dados.rg : "") + " de gold") : (caixa.custo + " Ecos")
          }
          TibiaText {
            anchors { left: bQ.left; right: parent.right; bottom: parent.bottom; rightMargin: 4; bottomMargin: 6 }
            color: caixa.ok ? "#8fd16a" : "#ff6a6a"
            text: {
              if (caixa.reset) {
                var rgt = raiz.dados && raiz.dados.rgt ? String(raiz.dados.rgt) : "";
                if (!rgt.length) return caixa.ok ? "tem o suficiente" : "falta gold";
                return (caixa.ok ? "tem " : "falta  -  tem ") + rgt;
              }
              if (caixa.ok) return "tem " + raiz.ecos();
              return "faltam " + (caixa.custo - raiz.ecos()) + "  -  tem " + raiz.ecos();
            }
          }
        }
        TibiaText {
          id: cAviso
          // vermelho so para perda de verdade; informacao vai em cinza
          readonly property string sa: raiz.dados ? (raiz.dados.sl || "") : ""
          readonly property bool perdeSelo: !caixa.reset && sa.length > 0 && raiz.seloDe(caixa.novo) !== sa
          visible: text.length > 0
          width: col.width
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          color: perdeSelo ? "#ff6a6a" : "#a8a8a8"
          text: {
            if (caixa.reset) return "O preço dobra a cada reset no mesmo mês (resets neste mês: " + (raiz.dados ? (raiz.dados.rn || 0) : 0) + ").";
            if (perdeSelo) return "Você perde o Selo de " + raiz.nomes[sa] + ".";
            return caixa.trocar ? "Trocar custa 30% do nível. Os outros níveis ficam como estão." : "";
          }
        }
        TibiaHorizontalSeparator { width: col.width }
        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: 6
          TibiaButton {
            width: 86
            enabled: caixa.ok
            text: caixa.reset ? "Resetar" : (caixa.trocar ? "Trocar" : "Comprar")
            onClicked: caixa.confirmar()
          }
          TibiaButton {
            width: 86
            text: "Cancelar"
            onClicked: raiz.conf = null
          }
        }
      }
    }
  }
}
