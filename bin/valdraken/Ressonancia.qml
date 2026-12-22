import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Ressonancia no client Global (02/12/2026, test server). Mesmo arranjo do mod game_ressonancia do OTC.
// Carregado pelo PovTimer.qml. Um botao azul fica logo ACIMA do "B" das outfits (BonusAtivo.qml), ao lado do "E"
// do painel de combate; sem o painel de combate, fica no canto do minimapa ao lado do B.
// O servidor e quem decide (data-otservbr-global/scripts/custom/ressonancia/ressonancia_modulo.lua):
//   leitura: <loginWebService>?ressonancia=<nome> devolve o JSON v2 da tabela valdraken_ressonancia (o mesmo do opcode
//            249 do OTC; ver R.dados em data/libs/systems/ressonancia.lua)
//   escrita: "!ressonancia ver" / "!ressonancia aprender <no>" / "!ressonancia desfazer <no>" / "!ressonancia resetar" /
//            "!ressonancia selo2 <f|b|e|limpar>", pelo chatController.sendKeyword do proprio client.
//   22/12/2026: arvore "Trilha" (21 nos, 12 pontos). nosGeo, linhasGeo e ressonancia/trilha/*.png saem de
//            _ferramentas/ressonancia-arvore/arte_trilha.py; este arquivo, de fazer_qml.py.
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
  property var conf: null       // confirmacao aberta: {tipo: "desfazer", id} | {tipo: "resetar"}
  property string sel: ""       // no escolhido
  readonly property color dourado: "#f2d38a"
  readonly property color cinza: "#c0c0c0"
  readonly property color cinzaEsc: "#a8a8a8"
  readonly property var nomes: ({ F: "Fúria", B: "Bastião", E: "Eco", P: "Ponte" })
  readonly property var coresSeg: ({ F: "#9c3434", B: "#4a7f32", E: "#76398a", P: "#2f6288" })
  readonly property var cores: ({ F: "#ff6a6a", B: "#8fd16a", E: "#c86bd8", P: "#6fb7e8" })
  readonly property var icones: ({ F: "furia", B: "bastiao", E: "eco", P: "ressonancia" })
  readonly property var selos: ({ F: "selo_furia", B: "selo_bastiao", E: "selo_eco" })
  readonly property var tipos: ({ p: "Nó pequeno", g: "Nó grande", k: "Pedra-chave" })
  // nosGeo: [id, x, y, forma, raio, cor] | linhasGeo: [de, para, x, y, largura, altura]
  readonly property var nosGeo: [["F1",170,78,"p",17,"F"], ["F2",290,78,"g",23,"F"], ["F3",415,112,"p",17,"F"], ["F4",415,44,"p",17,"F"], ["F5",540,78,"g",23,"F"], ["F6",670,78,"k",28,"F"], ["B1",170,226,"p",17,"B"], ["B2",290,226,"g",23,"B"], ["B3",415,260,"p",17,"B"], ["B4",415,192,"p",17,"B"], ["B5",540,226,"g",23,"B"], ["B6",670,226,"k",28,"B"], ["E1",170,374,"p",17,"E"], ["E2",290,374,"g",23,"E"], ["E3",415,408,"p",17,"E"], ["E4",415,340,"p",17,"E"], ["E5",540,374,"g",23,"E"], ["E6",670,374,"k",28,"E"], ["EF",800,226,"p",17,"P"], ["BE",300,300,"p",17,"P"], ["FB",300,152,"p",17,"P"]]
  readonly property var linhasGeo: [["C","F1",73,73,102,129], ["F1","F2",165,73,130,10], ["F2","F3",285,73,135,44], ["F2","F4",285,39,135,44], ["F3","F5",410,73,135,44], ["F4","F5",410,39,135,44], ["F5","F6",535,73,140,10], ["C","B1",90,221,85,10], ["B1","B2",165,221,130,10], ["B2","B3",285,221,135,44], ["B2","B4",285,187,135,44], ["B3","B5",410,221,135,44], ["B4","B5",410,187,135,44], ["B5","B6",535,221,140,10], ["C","E1",73,250,102,129], ["E1","E2",165,369,130,10], ["E2","E3",285,369,135,44], ["E2","E4",285,335,135,44], ["E3","E5",410,369,135,44], ["E4","E5",410,335,135,44], ["E5","E6",535,369,140,10], ["F4","EF",410,3,395,228], ["EF","E3",410,221,395,236], ["E4","BE",295,295,125,50], ["BE","B3",295,255,125,50], ["B4","FB",295,147,125,50], ["FB","F3",295,107,125,50]]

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
        if (!d || d.v !== 2 || !d.nos) { raiz.aviso = "Ainda sem dados: entre no jogo de novo."; return; }
        raiz.dados = d;
        if (!raiz.geo(raiz.sel)) raiz.sel = raiz.selecaoInicial();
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
  function num(v) { var n = Number(v); return isNaN(n) ? 0 : n }
  function campo(k) { return dados ? num(dados[k]) : 0 }
  function despertou() { return campo("d") === 1 }
  function ecos() { return campo("ec") }
  function noDe(id) { return dados && dados.nos && dados.nos[id] ? dados.nos[id] : ({}) }
  function geo(id) { for (var i = 0; i < nosGeo.length; i++) if (nosGeo[i][0] === id) return nosGeo[i]; return null }
  function selecaoInicial() {
    for (var i = 0; i < nosGeo.length; i++) if (num(noDe(nosGeo[i][0]).s) === 1) return nosGeo[i][0];
    return "F1";
  }
  function tem(id) { return id === "C" || num(noDe(id).s) === 2 }
  // 2a pedra-chave: nao gasta ponto e so age com peca Stellar
  function segunda(g) { return !!(dados && g && g[3] === "k" && dados.s2 === g[5] && dados.pk !== g[0]) }
  function pct2() { var s = campo("st"); return s >= 2 ? 75 : (s === 1 ? 50 : 0) }
  function usados() {
    var l = [];
    for (var i = 0; i < nosGeo.length; i++) if (num(noDe(nosGeo[i][0]).s) === 2) l.push(nosGeo[i]);
    return l;
  }
  // o que o botao do no escolhido faz agora: {rotulo, texto, cor, pode, cmd | conf}
  function agir() {
    var g = geo(sel), n = noDe(sel), s = num(n.s), e = ecos();
    var a = { rotulo: "Aprender", texto: "", cor: "#a8a8a8", pode: false };
    if (!g || !dados) return a;
    if (!despertou()) { a.texto = "Abre no 5º reset, quando a spell desperta."; return a; }
    if (g[3] === "k" && dados.pk && dados.pk !== sel) {
      var ja = dados.s2 === g[5], p = pct2();
      a.rotulo = ja ? "Tirar 2ª" : "Usar como 2ª"; a.pode = true;
      a.texto = p > 0 ? "2ª pedra-chave: vale " + p + "% com o seu Stellar." : "2ª pedra-chave: 50% com 1 peça Stellar, 75% com 2.";
      a.cor = (ja && p === 0) ? "#ff6a6a" : "#f2d38a";
      a.cmd = "!ressonancia selo2 " + (ja ? "limpar" : g[5].toLowerCase());
    } else if (s === 2) {
      a.rotulo = "Desfazer";
      if (n.m) { a.texto = n.m; return a; }
      var df = campo("df");
      a.pode = e >= df;
      a.texto = a.pode ? "Custa " + df + " Ecos. O ponto fica livre." : "Custa " + df + " Ecos. Faltam " + (df - e) + ".";
      if (!a.pode) a.cor = "#ff6a6a";
      a.conf = { tipo: "desfazer", id: sel };
    } else if (s === 1) {
      var cu = campo("cu");
      a.pode = e >= cu;
      a.texto = cu <= 0 ? "Usa o seu ponto livre." : (a.pode ? "Custa " + cu + " Ecos." : "Custa " + cu + " Ecos. Faltam " + (cu - e) + ".");
      a.cor = a.pode ? "#8fd16a" : "#ff6a6a";
      a.cmd = "!ressonancia aprender " + sel.toLowerCase();
    } else a.texto = n.m || "";
    return a;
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

  // no da trilha: a imagem ja traz a borda e o brilho; so o miolo recebe o clique
  component No: Item {
    id: no
    property var g: ["F1", 0, 0, "p", 17, "F"]
    // componente inline nao enxerga os ids do arquivo: quem cria passa a raiz
    property var r: null
    readonly property var d: r ? r.noDe(g[0]) : ({})
    readonly property int s: r ? r.num(d.s) : 0
    readonly property bool seg2: r ? r.segunda(g) : false
    readonly property bool aceso: s === 2 || seg2
    readonly property int lado: g[3] === "k" ? 88 : (g[3] === "g" ? 68 : 56)
    readonly property int ico: g[3] === "k" ? 34 : (g[3] === "g" ? 30 : 22)
    x: g[1] - lado / 2; y: g[2] - lado / 2
    width: lado; height: lado
    Image { anchors.fill: parent; source: no.r ? no.r.img("trilha/no-" + no.g[3] + "-" + (no.aceso ? no.g[5] : (no.s === 1 ? "ok" : "off"))) : "" }
    Image { anchors.fill: parent; visible: !!no.r && (no.r.sel === no.g[0] || ma.containsMouse); opacity: no.r && no.r.sel === no.g[0] ? 1 : 0.4; source: no.r ? no.r.img("trilha/sel-" + no.g[3]) : "" }
    Image {
      anchors.centerIn: parent
      width: no.ico; height: no.ico
      opacity: no.aceso ? 1 : (no.s === 1 ? 0.7 : 0.32)
      source: no.r ? no.r.img(no.g[3] === "k" ? no.r.selos[no.g[5]] : no.r.icones[no.g[5]]) : ""
      smooth: true; mipmap: true
    }
    TibiaText {
      anchors.horizontalCenter: parent.horizontalCenter
      // F1: a linha que sai do centro cortaria o nome embaixo do no, entao ele vai em cima
      y: no.g[0] === "F1" ? no.lado / 2 - no.g[4] - 17 : no.lado / 2 + (no.g[3] === "k" ? 34 : no.g[4] + 2)
      text: (no.seg2 ? "2ª: " : "") + (no.d.n || "")
      color: no.aceso && no.r ? no.r.cores[no.g[5]] : (no.s === 1 ? "#e2dbe8" : "#8d8397")
      // a linha da ponte Furia-Eco passa atras destes nomes
      Rectangle { visible: no.g[0] === "EF" || no.g[0] === "E3"; anchors.fill: parent; z: -1; color: no.g[0] === "EF" ? "#17111d" : "#25182c" }
    }
    MouseArea {
      id: ma
      anchors.centerIn: parent
      width: 2 * no.g[4] + 6; height: width
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: if (no.r) { no.r.sel = no.g[0]; if (no.r.dados) { var c = Object.assign({}, no.r.dados); c.r = undefined; no.r.dados = c } }
    }
    Dica {
      r: no.r
      alvo: no
      ativo: ma.containsMouse
      text: (no.d.n || "") + "\n" + (no.d.e || "") + (no.d.x ? "\nEm troca: " + no.d.x : "")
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
      text: ld.l.texto || ""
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
    width: 1130 + 2 * marginsToContent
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
      width: 566; height: captionHeight + 54
      caption: "Spell despertada"
      source: "qrc:/images/2pixel-up-frame-borderimage.png"
      Fundo {
        id: icSpell
        x: 8; y: secSpell.captionHeight + 5; width: 42; height: 42
        Image { anchors.centerIn: parent; width: 38; height: 38; source: raiz.dados && raiz.dados.ic ? raiz.img("trilha/icone-" + raiz.dados.ic) : ""; smooth: true; mipmap: true }
      }
      TibiaText {
        id: tSpell
        anchors { left: icSpell.right; top: icSpell.top; leftMargin: 10 }
        text: raiz.dados ? (raiz.dados.sp || "") : "Carregando..."
        color: raiz.dourado
        font.bold: true
        font.pixelSize: 13
      }
      TibiaText {
        anchors { right: parent.right; rightMargin: 10; top: tSpell.top; topMargin: 1 }
        color: raiz.cinzaEsc
        text: {
          if (!raiz.dados) return "";
          if (!raiz.despertou()) return "Abre no 5º reset";
          var livres = raiz.campo("pt") - raiz.campo("us");
          return raiz.campo("us") + " de " + raiz.campo("mx") + " pontos" + (livres > 0 ? "  -  " + livres + (livres > 1 ? " livres" : " livre") : "")
            + (raiz.dados.pk ? "  -  " + (raiz.noDe(raiz.dados.pk).n || "") : "");
        }
      }
      // 12 segmentos: a cor diz o caminho; o ponto livre fica dourado
      Fundo {
        anchors { left: tSpell.left; right: parent.right; rightMargin: 10; bottom: icSpell.bottom }
        height: 20
        Row {
          id: segs
          anchors.fill: parent; anchors.margins: 4
          spacing: 4
          readonly property var lista: raiz.usados()
          Repeater {
            model: 12
            delegate: Rectangle {
              required property int index
              readonly property var g: index < segs.lista.length ? segs.lista[index] : null
              width: (segs.width - 44) / 12; height: segs.height
              color: g ? raiz.coresSeg[g[5]] : (index < raiz.campo("pt") ? "#a88a3a" : "#3a3a3a")
            }
          }
        }
      }
    }

    // ------------------------------------------------ secao: Ecos
    TibiaFrame2PixelUpFilledWithCaption {
      id: secEcos
      anchors { left: secSpell.right; leftMargin: 6 }
      y: secSpell.y
      width: 296; height: secSpell.height
      caption: "Ecos Corrompidos"
      source: "qrc:/images/2pixel-up-frame-borderimage.png"
      Fundo {
        id: icEco
        x: 8; y: secEcos.captionHeight + 5; width: 42; height: 42
        Image { anchors.fill: parent; anchors.margins: 3; source: raiz.img("eco_corrompido"); smooth: true; mipmap: true }
      }
      TibiaText {
        id: tTem
        anchors { left: icEco.right; top: icEco.top; leftMargin: 10; topMargin: 1 }
        text: raiz.despertou() && raiz.campo("cu") > 0 ? "Próximo ponto" : (raiz.despertou() && raiz.campo("cu") === 0 ? "Você tem um ponto livre" : "Você tem")
        color: raiz.cinzaEsc
      }
      Fundo {
        id: ecosCampo
        readonly property int custo: raiz.despertou() ? Math.max(0, raiz.campo("cu")) : 0
        anchors { left: tTem.left; right: parent.right; bottom: icEco.bottom; rightMargin: 10 }
        height: 22
        Rectangle {
          visible: ecosCampo.custo > 0
          x: 3; y: 3
          height: parent.height - 6
          width: ecosCampo.custo > 0 ? Math.floor((parent.width - 6) * Math.min(1, raiz.ecos() / ecosCampo.custo)) : 0
          color: "#55c86bd8"
        }
        TibiaText {
          anchors.centerIn: parent
          text: ecosCampo.custo > 0 ? raiz.ecos() + " / " + ecosCampo.custo : String(raiz.ecos())
          color: "#f0d6f6"
          font.bold: true
        }
        MouseArea { id: maEcos; anchors.fill: parent; hoverEnabled: true }
        Dica {
          r: raiz
          alvo: ecosCampo
          ativo: maEcos.containsMouse
          text: "Os Ecos Corrompidos caem das criaturas do mapa corrompido do Path of Valdraken\n(expedição, Rush e a Fenda de Ônix de gold), e o fim da corrida dá um bônus.\nSão presos ao personagem. Para gastar, leve-os na mochila: os do depot não contam."
        }
      }
    }

    // ------------------------------------------------ a trilha
    Fundo {
      id: moldura
      anchors { left: secSpell.left; right: secEcos.right; top: secSpell.bottom; topMargin: 6 }
      height: 464
      Item {
        id: tela
        anchors.centerIn: parent
        width: 860; height: 460
        Image { anchors.fill: parent; source: raiz.img("trilha/fundo") }
        Repeater {
          model: raiz.linhasGeo
          delegate: Image {
            required property var modelData
            x: modelData[2]; y: modelData[3]; width: modelData[4]; height: modelData[5]
            visible: raiz.dados !== null && raiz.tem(modelData[0]) && raiz.tem(modelData[1])
            source: raiz.img("trilha/on-" + modelData[0] + "-" + modelData[1])
          }
        }
        Image { x: 26; y: 196; width: 60; height: 60; source: raiz.dados && raiz.dados.ic ? raiz.img("trilha/sp-" + raiz.dados.ic) : "" }
        Repeater {
          model: [["F", 25], ["B", 173], ["E", 321]]
          delegate: TibiaText {
            required property var modelData
            anchors { right: tela.right; rightMargin: 138 }
            y: modelData[1]
            text: raiz.nomes[modelData[0]]
            color: raiz.cores[modelData[0]]
            font.bold: true
          }
        }
        Repeater {
          model: raiz.nosGeo
          delegate: No { required property var modelData; r: raiz; g: modelData }
        }
      }
    }

    // ------------------------------------------------ o no escolhido
    TibiaFrame2PixelUpFilledWithCaption {
      id: secNo
      anchors { left: secSpell.left; right: secEcos.right; top: moldura.bottom; topMargin: 6 }
      height: captionHeight + 78
      caption: "Nó escolhido"
      source: "qrc:/images/2pixel-up-frame-borderimage.png"
      readonly property var g: raiz.geo(raiz.sel) || raiz.nosGeo[0]
      readonly property var d: raiz.noDe(raiz.sel)
      readonly property var ag: raiz.agir()
      Fundo {
        id: icNo
        x: 8; y: secNo.captionHeight + 5; width: 42; height: 42
        Image { anchors.fill: parent; anchors.margins: 4; source: raiz.img(secNo.g[3] === "k" ? raiz.selos[secNo.g[5]] : raiz.icones[secNo.g[5]]); smooth: true; mipmap: true }
      }
      TibiaText {
        id: noNome
        anchors { left: icNo.right; top: icNo.top; leftMargin: 10 }
        text: secNo.d.n || ""
        color: raiz.cores[secNo.g[5]]
        font.bold: true
      }
      TibiaText {
        anchors { right: noTexto.right; top: noNome.top }
        text: secNo.g[5] === "P" ? "Ponte entre caminhos" : raiz.tipos[secNo.g[3]] + "  -  " + raiz.nomes[secNo.g[5]]
        color: "#8a8a8a"
      }
      TibiaText {
        id: noTexto
        anchors { left: noNome.left; top: noNome.bottom; topMargin: 4 }
        width: 632
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
        text: secNo.d.e || ""
        color: "#e0e0e0"
      }
      TibiaText {
        anchors { left: noNome.left; top: noTexto.bottom; topMargin: 3 }
        width: 632
        elide: Text.ElideRight
        text: secNo.d.x ? "Em troca: " + secNo.d.x : ""
        color: "#ff8a8a"
      }
      TibiaButton {
        id: btAgir
        anchors { right: parent.right; rightMargin: 10; top: icNo.top }
        width: 150
        enabled: secNo.ag.pode
        text: secNo.ag.rotulo
        onClicked: {
          var a = secNo.ag;
          if (!a.pode) return;
          if (a.conf) raiz.conf = a.conf;
          else if (a.cmd) raiz.acao(a.cmd);
        }
      }
      TibiaText {
        anchors { left: btAgir.left; right: btAgir.right; top: btAgir.bottom; topMargin: 5 }
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        maximumLineCount: 3
        elide: Text.ElideRight
        text: secNo.ag.texto
        color: secNo.ag.cor
      }
    }

    // ------------------------------------------------ coluna "Ativo agora": um efeito por linha, em grupos (R.resumo no servidor)
    TibiaFrame2PixelUpFilledWithCaption {
      id: secAtivo
      anchors { left: secEcos.right; leftMargin: 6; right: parent.right; rightMargin: painel.marginsToContent }
      y: secSpell.y  // por y, nao por ancora: a Central desce 30 px quem esta preso por ancora (vigiarJanelas) e somaria duas vezes
      height: secNo.y + secNo.height - y
      caption: "Ativo agora"
      source: "qrc:/images/2pixel-up-frame-borderimage.png"
      Column {
        id: colAtivo
        readonly property var grupos: ({ d: ["Dano", "#ff6a6a"], p: ["Defesa", "#8fd16a"], c: ["Controle e recursos", "#c86bd8"], e: ["Efeitos especiais", "#f2d38a"], s: ["Seu equipamento", "#6fb7e8"] })
        // d.at = [{g: grupo, r: rotulo, v: valor, n: 1 se for perda}]; entra um titulo a cada troca de grupo
        readonly property var itens: {
          var at = raiz.dados && Array.isArray(raiz.dados.at) ? raiz.dados.at.slice() : [], saida = [], g = "";
          if (at.length && raiz.campo("si") > 0) at.push({ g: "s", r: "Sintonia", v: "+" + raiz.campo("si") + "%" });
          for (var i = 0; i < at.length; i++) {
            if (at[i].g !== g) { g = at[i].g; saida.push({ t: grupos[g] || grupos.e }); }
            saida.push(at[i]);
          }
          if (!saida.length) saida.push({ r: "Nenhum nó aprendido. Cada nó que você aprender aparece aqui.", vazio: 1 });
          return saida;
        }
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 8; rightMargin: 8; topMargin: secAtivo.captionHeight + 4 }
        spacing: 2
        Repeater {
          model: colAtivo.itens
          delegate: Item {
            id: li
            required property var modelData
            readonly property bool titulo: modelData.t !== undefined
            readonly property bool temValor: modelData.v !== undefined
            width: colAtivo.width
            height: titulo ? 24 : (temValor ? 20 : tEsp.implicitHeight + 6)
            TibiaText { visible: li.titulo; x: 0; anchors { bottom: parent.bottom; bottomMargin: 4 } text: li.titulo ? li.modelData.t[0] : ""; color: li.titulo ? li.modelData.t[1] : "#ffffff"; font.bold: true }
            Rectangle { visible: li.titulo; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; opacity: 0.4; color: li.titulo ? li.modelData.t[1] : "#ffffff" }
            Fundo {
              visible: li.temValor
              anchors.fill: parent
              TibiaText { anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter } text: li.temValor ? li.modelData.r : ""; color: "#c8c8c8" }
              TibiaText { anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter } text: li.temValor ? li.modelData.v : ""; color: li.modelData.n === 1 ? "#ff8a8a" : "#ffffff"; font.bold: true }
            }
            TibiaText { id: tEsp; visible: !li.titulo && !li.temValor; x: 6; y: 3; width: parent.width - 12; wrapMode: Text.WordWrap; text: visible ? li.modelData.r : ""; color: li.modelData.vazio ? "#8a8a8a" : "#d8d8d8" }
            MouseArea { id: maLi; anchors.fill: parent; hoverEnabled: li.modelData.g === "s"; enabled: li.modelData.g === "s" }
            Dica { r: raiz; alvo: li; ativo: maLi.containsMouse; text: li.modelData.g === "s" ? "A Sintonia aumenta a força dos nós.\nOs valores da lista estão sem ela." : "" }
          }
        }
      }
    }

    // brasao com a logo no meio do titulo e o nome a esquerda, como nas janelas do OTC (a caption fica atras dele: a
    // Central reconhece a janela por ela)
    TibiaText { x: painel.marginsToContent; y: Math.round((painel.captionHeight - height) / 2) + 1; text: "Ressonância"; color: "#909090"; font.bold: true; z: 5 }
    Image {
      anchors.horizontalCenter: parent.horizontalCenter
      y: Math.round(painel.captionHeight / 2 - height / 2) + 1
      width: 145; height: 56
      source: raiz.img("trilha/brasao")
      z: 5
    }

    // ------------------------------------------------ rodape: Resetar | mensagem afundada | Fechar
    Item {
      id: rodape
      anchors { left: secSpell.left; right: secAtivo.right; top: secNo.bottom; topMargin: 6 }
      height: 22
      TibiaButton {
        id: btResetar
        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
        width: 86
        // so aparece quando ha o que resetar, em tom de perigo (texto proprio para poder ter cor)
        text: ""
        visible: raiz.despertou() && raiz.campo("pt") > 0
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
            : (raiz.dados && raiz.dados.r ? raiz.dados.r.t : (raiz.despertou() ? "Clique num nó para ver o efeito." : ""))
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
      readonly property int custo: raiz.campo("df")
      readonly property bool ok: reset ? raiz.campo("rgk") === 1 : raiz.ecos() >= custo
      readonly property bool livre: raiz.campo("rl") === 1
      readonly property int ri: raiz.campo("ri")
      readonly property int ia: raiz.campo("ia")
      readonly property int perde: Math.max(0, ia - ri)
      readonly property var no: raiz.noDe(cf.id || "")

      // teclado: Esc = Cancelar; Enter tambem cancela (as duas acoes perdem Ecos)
      onVisibleChanged: { if (visible) caixa.forceActiveFocus(); else if (painel.visible) painel.forceActiveFocus() }
      Keys.onEscapePressed: (e) => { e.accepted = true; raiz.conf = null }
      Keys.onReturnPressed: (e) => { e.accepted = true; caixa.teclaEnter() }
      Keys.onEnterPressed: (e) => { e.accepted = true; caixa.teclaEnter() }
      function confirmar() {
        if (!caixa.ok) return;
        if (caixa.reset) raiz.acao("!ressonancia resetar");
        else raiz.acao("!ressonancia desfazer " + String(caixa.cf.id).toLowerCase());
      }
      function teclaEnter() { raiz.conf = null }

      readonly property var ladoA: {
        if (reset) return { cab: "Agora", nome: raiz.campo("pt") + " de " + raiz.campo("mx") + " pontos", cor: raiz.dourado, texto: ia + " Ecos investidos" };
        var g = raiz.geo(cf.id || "");
        return { cab: "Agora", nome: no.n || "", cor: g ? raiz.cores[g[5]] : raiz.dourado, texto: no.e || "" };
      }
      readonly property var ladoB: reset ? { cab: "Depois", nome: "Árvore vazia", cor: "#ff6a6a", texto: "Voltam " + ri + " Ecos para você" }
        : { cab: "Depois", nome: "1 ponto livre", cor: raiz.dourado, texto: "Use em outro nó sem gastar Ecos." }
      readonly property string previsao: !reset ? "" : (livre ? "O primeiro reset é grátis e devolve todos os Ecos."
        : "Você perde " + perde + " Ecos (" + (ia > 0 ? Math.round(perde * 100 / ia) : 0) + "% do investido).")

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
          text: caixa.reset ? "Resetar a Ressonância" : "Desfazer " + (caixa.no.n || "")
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
          color: caixa.livre ? "#8fd16a" : "#ff6a6a"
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
            text: caixa.reset ? (caixa.livre ? "Grátis" : (raiz.dados ? raiz.dados.rg : "") + " de gold") : (caixa.custo + " Ecos")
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
          width: col.width
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          color: "#a8a8a8"
          text: !caixa.reset ? "Os Ecos do desfazer não voltam."
            : (caixa.livre ? "Depois deste, o reset custa gold e devolve 25% dos Ecos."
              : "O preço dobra a cada reset no mesmo mês (resets neste mês: " + raiz.campo("rn") + ").")
        }
        TibiaHorizontalSeparator { width: col.width }
        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: 6
          TibiaButton {
            width: 86
            enabled: caixa.ok
            text: caixa.reset ? "Resetar" : "Desfazer"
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
