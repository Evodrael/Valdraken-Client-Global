import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Craft em janela no client Global (03/12/2026, test server). Mesmo arranjo "B" (bancada) do mod game_craft do OTC.
// Carregado pelo PovTimer.qml. Bigorna azul logo ABAIXO do "B" das outfits (BonusAtivo.qml), ao lado do "E";
// sem o painel de combate, fica no canto do minimapa ao lado do R.
// O servidor e quem decide (data-otservbr-global/scripts/custom/craft_modulo.lua):
//   leitura: <loginWebService>?craft=<nome> devolve o JSON da tabela valdraken_craft (o mesmo do opcode 252 do OTC):
//            {v=2, a, tt, f (levels), fs, est, p (pecas do level), ps, r (com k t i), pin, h, gd, res}
//   escrita: "!craft modulo" | "!craft cat <level>" | "!craft sel <k> <t> <i>" | "!craft forjar <k> <t> <i> <q>" | "!craft seguir <k> <t> <i>" |
//            "!craft seguir -" | "!craft voc <b>" (fileira de vocacoes, 05/12/2026: vs, vc e r.ov no JSON), pelo chatController.sendKeyword do proprio client (o Chat tem objectName "chat").
//   alavanca e "!craft": a ModalWindow nativa continua vindo (fallback). Este arquivo reconhece pelo titulo (tt),
//            le o JSON (gravado logo antes), fecha a nativa pelo botao de saida e abre a janela.
// Forjar so na forja de onde o jogador usou a alavanca: o servidor confere; aqui o botao so reflete r.aqui.
Item {
  id: raiz
  width: 18; height: 18

  property var win: Window.window
  property string base: ""
  property var dados: null
  property var chatCtl: null
  property bool aberto: false
  property bool histAberto: false
  property string aviso: ""
  property var conf: null          // confirmacao aberta: {q}
  property int qIdx: 0
  property bool forjando: false     // barra correndo
  property bool barraFim: false
  property var resultado: null      // {ok, t, n, q} mostrado na barra
  property var placeholder: null
  readonly property color dourado: "#f2d38a"
  readonly property color verde: "#8fd16a"
  readonly property color verm: "#ff6a6a"
  readonly property color cinza: "#c0c0c0"
  readonly property color cinzaEsc: "#a8a8a8"
  readonly property color branco: "#dfdfdf"
  // titulos que valem antes do primeiro JSON (o servidor manda a lista certa em tt)
  readonly property var titulosPadrao: ["Craft Tracker", "Forja do Sorcerer", "Forja do Druid", "Forja do Knight",
    "Forja do Paladin", "Forja do Monk", "Forja Shadow Ascension", "Forja Grand Sanguine", "Forja de Armas Valkir",
    "Forja Drogon Legs", "Forja Meraxes Armor", "Forja Rhaegal Helmet", "Forja Syrax Backpack", "Forja Vaghar Relic",
    "Forja Viserion Boots", "Forja das Dolls", "Tutorial Craft", "Forja da Irmã Lysandra"]

  onVisibleChanged: if (!visible) { aberto = false; conf = null; histAberto = false }

  function img(k) { return Qt.resolvedUrl("craft/" + k + ".png") }

  // ---------------------------------------------------------------- bigorna abaixo do "B" (que fica ao lado do "E")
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

  Item {
    id: botao
    // 10/12/2026: o botao saiu do painel; o modulo abre pela Central Valdraken (V e favoritos)
    visible: false
    parent: raiz.noCombate ? raiz.casa : raiz
    width: raiz.noCombate ? raiz.alvo.width : 18
    height: raiz.noCombate ? raiz.alvo.height : 18
    // Na coluna do B (a direita do E). Abaixo do B o Global tem o botao largo do PvP, entao a bigorna vai na
    // casa livre do topo da mesma coluna (2 casas acima do B, em cima do botao da Ressonancia).
    // Fora do combate, a direita do R no canto do minimapa.
    x: raiz.noCombate ? raiz.posicao(raiz.alvo, raiz.casa).x + raiz.alvo.width + 2 : 40
    y: raiz.noCombate ? raiz.posicao(raiz.alvo, raiz.casa).y - 2 * (raiz.alvo.height + 3) : 0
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
      text: "Craft (forjas)"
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

  function acharPorNome(item, nomeObj, fundo) {
    if (!item || fundo > 40) return null;
    if (item.objectName === nomeObj) return item;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = acharPorNome(filhos[i], nomeObj, fundo + 1);
      if (r) return r;
    }
    return null;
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

  // depois(d) recebe o JSON valido (ou null)
  function ler(depois) {
    var n = nome();
    if (base.length === 0 || n.length === 0) { depois(null); return; }
    var x = new XMLHttpRequest;
    x.onreadystatechange = function() {
      if (x.readyState !== 4) return;
      var d = null;
      if (x.status === 200) { try { d = JSON.parse(x.responseText); } catch (e) { d = null; } }
      if (d && (d.v !== 2 || !d.f)) d = null;
      depois(d);
    };
    x.open("GET", base + "?craft=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }

  function carregar() {
    ler(function(d) {
      if (!d) { raiz.aviso = "Sem resposta do servidor. Use o !craft no chat."; return; }
      var mudou = !raiz.dados || raiz.chave(raiz.dados) !== raiz.chave(d);
      raiz.dados = d;
      raiz.aviso = "";
      if (mudou) raiz.qIdx = 0;
      if (raiz.forjando) {
        if (d.res) { raiz.resultado = d.res; raiz.talvezConcluir(); }
        else if (raiz.tentativas++ < 3) recarga.restart();
        else { raiz.resultado = { ok: false, t: "Sem resposta do servidor." }; raiz.talvezConcluir(); }
      } else if (d.res && !d.res.ok && raiz.aberto) {
        raiz.resultado = d.res; raiz.barraFim = true; limparBarra.restart();
      }
    });
  }
  property int tentativas: 0

  function alternar() {
    if (aberto) { aberto = false; conf = null; histAberto = false; return; }
    aviso = "";
    resultado = null;
    aberto = true;
    if (!comando("!craft modulo")) aviso = "Não achei o chat do client.";
    recarga.restart();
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

  // ---------------------------------------------------------------- a ModalWindow nativa (alavanca e !craft)
  Timer {
    interval: 1500; repeat: true; triggeredOnStart: true
    running: raiz.placeholder === null
    onTriggered: if (raiz.win && raiz.win.contentItem) raiz.placeholder = raiz.acharPorNome(raiz.win.contentItem, "dialogPlaceholder", 0)
  }
  Connections {
    target: raiz.placeholder
    ignoreUnknownSignals: true
    function onChildrenChanged() { vigia.restart() }
  }
  Timer {
    interval: 200; repeat: true
    running: raiz.placeholder !== null
    onTriggered: vigia.restart()
  }

  function ehTituloCraft(t) {
    var l = dados && dados.tt ? dados.tt : titulosPadrao;
    for (var i = 0; i < l.length; i++) if (l[i] === t) return true;
    // 04/12: forja nova antes do primeiro JSON (a Moonsilver da Lysandra ficava na nativa). So a principal
    // (Select/Exit, conferido em saidaDa) chega aqui com titulo "Forja ..."
    return String(t || "").indexOf("Forja ") === 0;
  }

  // so a janela PRINCIPAL de cada forja (botoes Select/Exit) e a principal do !craft (Selecionar/Sair)
  function saidaDa(c) {
    var bs = c && c.answerButtons ? c.answerButtons : [];
    var tem = function(r) { for (var i = 0; i < bs.length; i++) if (String(bs[i]) === r) return i; return -1; };
    if (tem("Select") >= 0 && tem("Exit") >= 0) return tem("Exit");
    if (c.dialogTitle === "Craft Tracker" && tem("Sair") >= 0) return tem("Sair");
    return -1;
  }

  function janelaCraft(item, fundo) {
    if (!item || fundo > 4) return null;
    var c = item.controller;
    if (c && item.visible !== false && item.opacity > 0 && ehTituloCraft(c.dialogTitle) && saidaDa(c) >= 0) return item;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = janelaCraft(filhos[i], fundo + 1);
      if (r) return r;
    }
    return null;
  }

  property var lidando: null
  Timer {
    id: vigia
    interval: 40
    onTriggered: {
      if (raiz.lidando) return;
      var item = raiz.janelaCraft(raiz.placeholder, 0);
      if (!item) return;
      var c = item.controller;
      raiz.lidando = item;
      item.opacity = 0;
      item.enabled = false;
      raiz.ler(function(d) {
        var it = raiz.lidando;
        raiz.lidando = null;
        if (!d) { try { it.opacity = 1; it.enabled = true; } catch (e) {} return; }   // sem JSON: fica a nativa
        try { c.answerButtonClicked(raiz.saidaDa(c), -1); } catch (e) {}
        // o client reaproveita o Item: devolver, senao a proxima janela nasce invisivel
        try { it.opacity = 1; it.enabled = true; } catch (e) {}
        raiz.dados = d;
        raiz.qIdx = 0;
        raiz.resultado = null;
        raiz.conf = null;
        raiz.aberto = true;
      });
    }
  }

  // ---------------------------------------------------------------- estado (tudo vem pronto do servidor)
  function r() { return dados && dados.r ? dados.r : null }
  function qs() { var x = r(); return x && x.qs && x.qs.length ? x.qs : [1] }
  function qAtual() { var l = qs(); return Number(l[Math.min(qIdx, l.length - 1)]) || 1 }
  // a peca da receita aberta: "k t i"
  function chave(d) { var x = d && d.r ? d.r : null; return x ? x.k + " " + x.t + " " + x.i : "" }
  function seguindo() {
    var p = dados ? dados.pin : null, x = r();
    return !!(p && x && p.k === x.k && Number(p.t) === Number(x.t) && Number(p.i) === Number(x.i));
  }
  function nomeCat() {
    var l = dados && dados.f ? dados.f : [];
    for (var i = 0; i < l.length; i++) if (l[i].k === dados.fs) return l[i].n || "";
    return "";
  }
  function textoRodape() {
    if (!dados) return "";
    var p = dados.pin;
    if (p) {
      var fl = Number(p.fl) || 0;
      return "Seguindo " + (p.n || "") + ": " + (fl === 0 ? "pronta para forjar!" : (fl === 1 ? "falta 1 material" : "faltam " + fl + " materiais"))
        + "  -  avisos de drop no chat Loot";
    }
    if (dados.est) return "Você está na " + dados.est + ".";
    return "Aberto pelo !craft: só consulta. Forjar é na alavanca da forja.";
  }
  function podeForjar() { var x = r(); return !!(x && x.ok && x.aqui) && !forjando }
  function textoOnde() {
    var x = r();
    if (!x) return "";
    if (!x.aqui) return x.lg || "";
    if (!x.ok) return "Falta material (blocos em vermelho).";
    return "Pronto para forjar.";
  }
  function corSt(c) { return c === "o" ? cinzaEsc : (c === "p" ? verde : dourado) }

  function pedirForja() {
    if (!podeForjar()) return;
    conf = { q: qAtual() };
  }
  function confirmarForja() {
    var q = conf ? conf.q : 1;
    conf = null;
    resultado = null;
    barraFim = false;
    tentativas = 0;
    forjando = true;
    enche.restart();
    if (!comando("!craft forjar " + chave(dados) + " " + q)) {
      resultado = { ok: false, t: "Não achei o chat do client." };
    }
    recarga.interval = 1000;
    recarga.restart();
  }
  function talvezConcluir() {
    if (!forjando || !barraFim || !resultado) return;
    forjando = false;
    limparBarra.restart();
  }
  Timer { id: limparBarra; interval: 2400; onTriggered: { raiz.resultado = null; raiz.barraFim = false } }

  // ---------------------------------------------------------------- componentes
  component Fundo: Rectangle {
    color: "#1b1b1b"
    border.width: 1
    border.color: "#080808"
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: "#4c4c4c" }
    Rectangle { anchors { top: parent.top; bottom: parent.bottom; right: parent.right } width: 1; color: "#4c4c4c" }
  }

  component Dica: TibiaText {
    property var r: null
    property Item alvo: null
    property bool ativo: false
    visible: ativo && text.length > 0
    parent: r && r.win ? r.win.contentItem : alvo
    z: 20000
    color: "#c0c0c0"
    width: Math.min(implicitWidth, 320)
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

  // bloco escuro do padrao (moldura 2px + fundo), com borda dourada quando selecionado
  component Bloco: Item {
    id: bl
    property bool sel: false
    property bool falta: false
    property bool hover: false
    TibiaFrame2PixelUpFilled { anchors.fill: parent; source: "qrc:/images/2pixel-up-frame-borderimage.png"; opacity: bl.hover ? 1 : 0.8 }
    Rectangle { anchors.fill: parent; anchors.margins: 2; color: "#70000000" }
    Rectangle {
      anchors.fill: parent; color: "transparent"; border.width: 1
      border.color: bl.sel ? "#d0f2d38a" : (bl.falta ? "#a0ff6a6a" : "transparent")
    }
  }

  component Slot: Fundo {
    property int ic: 0
    width: 36; height: 36
    ScalableObjectDisplay {
      anchors.centerIn: parent
      width: 32; height: 32
      showBackground: false; scaleFactor: 1; animated: true
      typeid: parent.ic
    }
  }

  // ---------------------------------------------------------------- janela
  property bool movido: false
  function centralizar(p) {
    if (!p.parent || movido) return;
    p.x = Math.max(0, Math.round((p.parent.width - p.width) / 2));
    p.y = Math.max(0, Math.round((p.parent.height - p.height) / 2));
  }

  TibiaDialogFrameWithCaption {
    id: painel
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.aberto && raiz.visible
    onVisibleChanged: if (visible) { raiz.movido = false; raiz.centralizar(painel); painel.forceActiveFocus() }
    focus: visible
    Keys.onEscapePressed: (e) => { e.accepted = true; if (raiz.conf !== null) raiz.conf = null; else if (raiz.histAberto) raiz.histAberto = false; else raiz.aberto = false }
    z: 10000
    caption: "Forja - Craft do Personagem"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 856 + 2 * marginsToContent
    height: topMarginToContent + 590 + marginsToContent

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
      id: conteudo
      x: painel.marginsToContent; y: painel.topMarginToContent
      width: 856; height: 590

      // ------------------------------------------------ vocacoes (05/12/2026: craft de outra vocacao liberado)
      TibiaText { x: 4; y: 5; visible: !!(raiz.dados && raiz.dados.vs && raiz.dados.vs.length); text: "Peças de:"; color: raiz.cinzaEsc; font.bold: true }
      Row {
        x: 96; y: 0
        spacing: 4
        Repeater {
          model: raiz.dados && raiz.dados.vs ? raiz.dados.vs : []
          delegate: Bloco {
            id: bv
            required property var modelData
            readonly property bool atual: Number(modelData.b) === Number(raiz.dados.vc)
            width: 112; height: 24
            sel: atual
            hover: maV.containsMouse
            TibiaText {
              anchors.centerIn: parent
              text: (bv.modelData.n || "") + (bv.modelData.eu ? " (você)" : "")
              color: bv.atual ? raiz.dourado : raiz.branco; font.bold: true
            }
            MouseArea {
              id: maV; anchors.fill: parent; hoverEnabled: true
              onClicked: if (!bv.atual) raiz.acao("!craft voc " + bv.modelData.b)
            }
            Dica {
              r: raiz; alvo: bv; ativo: maV.containsMouse
              text: bv.modelData.eu ? "As peças da sua vocação."
                : "Ver e forjar as peças de " + (bv.modelData.n || "") + ".\nSó essa vocação equipa: serve para outro char, para presente ou para o Market.\nPeça de forja de vocação forja em qualquer forja de vocação."
            }
          }
        }
      }

      // ------------------------------------------------ levels (pedido do Felipe 03/12: por level, icone = armadura do level)
      TibiaFrame2PixelUpFilledWithCaption {
        id: secNiveis
        x: 0; y: 30; width: 196; height: 524
        caption: "Levels"
        source: "qrc:/images/2pixel-up-frame-borderimage.png"
        Flickable {
          id: flNiveis
          x: 5; y: secNiveis.captionHeight + 4
          width: parent.width - 10; height: parent.height - y - 5
          clip: true
          contentHeight: colNiveis.height
          boundsBehavior: Flickable.StopAtBounds
          Column {
            id: colNiveis
            width: flNiveis.width
            spacing: 3
            Repeater {
              model: raiz.dados && raiz.dados.f ? raiz.dados.f : []
              delegate: Bloco {
                id: bn
                required property var modelData
                readonly property int ok: Number(modelData.ok) || 0
                readonly property int tot: Number(modelData.t) || 0
                readonly property bool atual: modelData.k === raiz.dados.fs
                width: colNiveis.width; height: 46
                sel: atual
                hover: maN.containsMouse
                ScalableObjectDisplay {
                  x: 5; anchors.verticalCenter: parent.verticalCenter
                  width: 32; height: 32
                  showBackground: false; scaleFactor: 1; animated: true
                  typeid: Number(bn.modelData.ic) || 0
                }
                TibiaText {
                  id: tNome
                  x: 45; y: 5
                  text: bn.modelData.n || ""; color: bn.atual ? raiz.dourado : raiz.branco; font.bold: true
                }
                Image {
                  visible: !!bn.modelData.pin
                  anchors.left: tNome.right; anchors.leftMargin: 5; anchors.verticalCenter: tNome.verticalCenter
                  source: raiz.img("estrela")
                }
                TibiaText {
                  x: 45; y: 20; width: parent.width - 51; elide: Text.ElideRight
                  text: bn.modelData.aq ? "você está nesta forja"
                    : (bn.modelData.lk ? "trancada: " + String(bn.modelData.lk).replace(/^level /, "lv ") : (bn.modelData.s || ""))
                  color: bn.modelData.aq ? raiz.verde : (bn.modelData.lk ? raiz.verm : ((bn.tot > 0 && bn.ok >= bn.tot) ? raiz.verde : raiz.cinzaEsc))
                }
                Rectangle {
                  id: trilhoN
                  x: 45; y: parent.height - 9; width: parent.width - 53; height: 4
                  color: "#0c0c0c"
                  Rectangle { height: parent.height; width: bn.tot > 0 ? Math.floor(trilhoN.width * bn.ok / bn.tot) : 0; color: "#5aaa46" }
                }
                MouseArea {
                  id: maN; anchors.fill: parent; hoverEnabled: true
                  onClicked: if (!bn.atual) raiz.acao("!craft cat " + bn.modelData.k)
                }
                Dica {
                  r: raiz; alvo: bn; ativo: maN.containsMouse
                  text: (bn.modelData.n || "") + ": " + bn.ok + " de " + bn.tot + " peças feitas"
                    + (bn.modelData.lk ? "\nForja trancada: " + bn.modelData.lk : "")
                    + (bn.modelData.pin ? "\nA peça que você segue está aqui." : "")
                }
              }
            }
          }
        }
      }

      // ------------------------------------------------ pecas do level (grade; o nome quebra em 2 linhas)
      TibiaFrame2PixelUpFilledWithCaption {
        id: secPecas
        x: 202; y: 30; width: 654; height: 218
        caption: "Peças  -  " + raiz.nomeCat().toUpperCase()
        source: "qrc:/images/2pixel-up-frame-borderimage.png"
        Flickable {
          id: flPecas
          x: 7; y: secPecas.captionHeight + 4
          width: parent.width - 14; height: parent.height - y - 5
          clip: true
          contentHeight: flowPecas.height
          boundsBehavior: Flickable.StopAtBounds
          Flow {
            id: flowPecas
            width: flPecas.width
            spacing: 4
            Repeater {
              model: raiz.dados && raiz.dados.p ? raiz.dados.p : []
              delegate: Bloco {
                id: bp
                required property var modelData
                required property int index
                width: 122; height: 88
                sel: index + 1 === Number(raiz.dados.ps)
                hover: maP.containsMouse
                Slot { anchors.horizontalCenter: parent.horizontalCenter; y: 5; ic: Number(bp.modelData.ic) || 0 }
                Image {
                  visible: !!bp.modelData.pin
                  anchors.right: parent.right; anchors.rightMargin: 6; y: 5
                  source: raiz.img("estrela")
                }
                TibiaText {
                  x: 4; y: 44; width: parent.width - 8; height: 26
                  horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                  wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                  text: bp.modelData.n || ""; color: raiz.branco
                }
                TibiaText {
                  anchors.horizontalCenter: parent.horizontalCenter; y: 70
                  text: bp.modelData.st || ""; color: raiz.corSt(bp.modelData.c); font.bold: true
                }
                Rectangle { anchors.fill: parent; anchors.margins: 2; color: bp.modelData.c === "o" ? "#58000000" : "transparent" }
                MouseArea {
                  id: maP; anchors.fill: parent; hoverEnabled: true
                  onClicked: if (!bp.sel) raiz.acao("!craft sel " + bp.modelData.k + " " + bp.modelData.t + " " + bp.modelData.i)
                }
                Dica {
                  r: raiz; alvo: bp; ativo: maP.containsMouse
                  text: (bp.modelData.n || "") + "\n" + (bp.modelData.fz || "") + "\n" + (bp.modelData.c === "o" ? "Você já tem esta peça (ou a que vem dela)."
                    : (bp.modelData.c === "p" ? "Você tem tudo para forjar." : "Clique para ver o que falta."))
                    + (bp.modelData.pin ? "\nVocê segue esta peça." : "")
                }
              }
            }
          }
        }
      }

      // ------------------------------------------------ receita / custo
      TibiaFrame2PixelUpFilledWithCaption {
        id: secCusto
        x: 202; y: 254; width: 654; height: 300
        caption: (raiz.r() ? String(raiz.r().n || "").toUpperCase() : "") + "  -  CUSTO"
        source: "qrc:/images/2pixel-up-frame-borderimage.png"
        TibiaText {
          id: tDe
          x: 12; y: secCusto.captionHeight + 6; width: parent.width - 24; elide: Text.ElideRight
          text: raiz.r() ? (raiz.r().de || raiz.r().n || "") : (raiz.aviso.length ? raiz.aviso : "Carregando...")
          color: raiz.dourado; font.bold: true; font.pixelSize: 13
        }
        TibiaText { id: tTx; x: 12; anchors.top: tDe.bottom; anchors.topMargin: 3; width: parent.width - 24; elide: Text.ElideRight; text: raiz.r() ? (raiz.r().tx || "") : ""; color: raiz.cinzaEsc }
        TibiaText { id: tAv; x: 12; anchors.top: tTx.bottom; anchors.topMargin: 2; width: parent.width - 24; elide: Text.ElideRight; text: raiz.r() ? ((raiz.r().ov ? raiz.r().ov + (raiz.r().av ? "  " : "") : "") + (raiz.r().av || "")) : ""; color: raiz.r() && raiz.r().ov ? "#c86bd8" : "#ff8a6a" }
        Flickable {
          id: flCusto
          x: 10; anchors.top: tAv.bottom; anchors.topMargin: 6
          width: parent.width - 20; height: bForjar.y - y - 8
          clip: true
          contentHeight: flowCusto.height
          boundsBehavior: Flickable.StopAtBounds
          Flow {
            id: flowCusto
            width: flCusto.width
            spacing: 6
            Repeater {
              model: raiz.r() && raiz.r().cc ? raiz.r().cc : []
              delegate: Bloco {
                id: bc
                required property var modelData
                width: Math.floor((flowCusto.width - 6) / 2); height: 44
                falta: !modelData.ok
                hover: maC.containsMouse
                Slot { x: 4; anchors.verticalCenter: parent.verticalCenter; ic: Number(bc.modelData.ic) || 0 }
                TibiaText { x: 46; y: 8; width: parent.width - 50; elide: Text.ElideRight; text: (bc.modelData.q || "") + " " + String(bc.modelData.n || "").toLowerCase(); color: raiz.dourado; font.bold: true }
                TibiaText { x: 46; y: 24; width: parent.width - 50; elide: Text.ElideRight; text: bc.modelData.ok ? "tem " + (bc.modelData.t || "") : "falta - tem " + (bc.modelData.t || ""); color: bc.modelData.ok ? raiz.verde : raiz.verm }
                MouseArea { id: maC; anchors.fill: parent; hoverEnabled: true }
                Dica { r: raiz; alvo: bc; ativo: maC.containsMouse; text: (bc.modelData.n || "") + "\n" + (bc.modelData.dr || "") }
              }
            }
          }
        }
        TibiaButton {
          id: bSeguir
          x: 10; y: parent.height - height - 10
          width: 120; height: 30
          text: raiz.seguindo() ? "Deixar de seguir" : "Seguir peça"
          enabled: !!raiz.r() && !raiz.forjando
          onClicked: raiz.seguindo() ? raiz.acao("!craft seguir -") : raiz.acao("!craft seguir " + raiz.chave(raiz.dados))
          HoverHandler { id: hvSeguir }
        }
        Dica {
          r: raiz; alvo: bSeguir; ativo: hvSeguir.hovered
          text: raiz.seguindo() ? "Você segue esta peça. Clique para parar os avisos."
            : "Seguir esta peça:
- avisa no chat Loot quando cair material dela
- avisa quando ela ficar pronta para forjar
- o !craft e a bigorna abrem nela
(só uma peça por vez)"
        }
        TibiaButton {
          id: bQtd
          anchors.left: bSeguir.right; anchors.leftMargin: 6; y: bSeguir.y
          width: 120; height: 30
          visible: raiz.qs().length > 1
          text: "Quantidade: " + raiz.qAtual() + "x"
          onClicked: raiz.qIdx = (raiz.qIdx + 1) % raiz.qs().length
        }
        TibiaButton {
          id: bForjar
          x: parent.width - width - 10; y: bSeguir.y
          width: 110; height: 30
          text: "Forjar"
          enabled: raiz.podeForjar()
          onClicked: raiz.pedirForja()
        }
        TibiaText {
          anchors.right: bForjar.left; anchors.rightMargin: 10; anchors.verticalCenter: bForjar.verticalCenter
          text: raiz.textoOnde()
          color: raiz.r() && raiz.r().ok && raiz.r().aqui ? raiz.verde : raiz.verm
        }
        // barra de forja por cima dos botoes (o resultado vem do servidor; a barra so da o ritmo)
        Fundo {
          id: barra
          x: 10; y: bSeguir.y; width: parent.width - 20; height: 30
          visible: raiz.forjando || raiz.resultado !== null
          Rectangle {
            id: fill
            x: 3; y: 3; height: parent.height - 6
            width: 0
            color: raiz.resultado ? (raiz.resultado.ok ? "#3f7a2c" : "#7a2c2c") : raiz.dourado
            NumberAnimation on width { id: enche; running: false; from: 0; to: barra.width - 6; duration: 1500
              onStopped: { raiz.barraFim = true; raiz.talvezConcluir() } }
          }
          TibiaText {
            anchors.centerIn: parent
            font.bold: true
            color: raiz.resultado ? "#ffffff" : "#101010"
            text: !raiz.resultado || raiz.forjando ? "Forjando..."
              : (raiz.resultado.ok ? "Forjado!  " + (raiz.resultado.q || 1) + "x " + (raiz.resultado.n || "") : (raiz.resultado.t || "Falhou."))
          }
        }
      }

      // ------------------------------------------------ rodape
      TibiaText {
        x: 4; y: 568; width: 560; elide: Text.ElideRight
        text: raiz.textoRodape()
        color: !raiz.dados ? raiz.cinzaEsc : (raiz.dados.pin ? (Number(raiz.dados.pin.fl) === 0 ? raiz.verde : raiz.dourado) : (raiz.dados.est ? raiz.verde : raiz.cinzaEsc))
      }
      TibiaButton {
        id: bHist
        x: 856 - 64 - 8 - 120 - 6 - 90; y: 562; width: 90; height: 24
        text: "Histórico"
        onClicked: raiz.histAberto = !raiz.histAberto
      }
      Bloco {
        x: 856 - 64 - 8 - 120; y: 562; width: 120; height: 24
        ScalableObjectDisplay { x: -4; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; showBackground: false; scaleFactor: 1; animated: false; typeid: 3031 }
        TibiaText { anchors.centerIn: parent; anchors.horizontalCenterOffset: 12; text: raiz.dados ? (raiz.dados.gd || "0") : ""; color: raiz.dourado; font.bold: true }
      }
      TibiaButton {
        x: 856 - 64; y: 562; width: 64; height: 24
        text: "Fechar"
        onClicked: { raiz.aberto = false; raiz.conf = null; raiz.histAberto = false }
      }
    }
  }

  // ---------------------------------------------------------------- confirmacao
  TibiaDialogFrameWithCaption {
    id: caixaConf
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.conf !== null && painel.visible
    z: 10010
    caption: "Forjar"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 380 + 2 * marginsToContent
    height: topMarginToContent + colConf.height + 44 + marginsToContent
    x: painel.x + (painel.width - width) / 2
    y: painel.y + (painel.height - height) / 2
    focus: visible
    onVisibleChanged: if (visible) forceActiveFocus()
    // com aviso de nivel ou peca de outra vocacao, Enter = Cancelar (confirmar exige clicar em Forjar de proposito)
    Keys.onReturnPressed: (e) => { e.accepted = true; if (raiz.r() && (raiz.r().av || raiz.r().ov)) raiz.conf = null; else raiz.confirmarForja() }
    Keys.onEscapePressed: (e) => { e.accepted = true; raiz.conf = null }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    Column {
      id: colConf
      x: caixaConf.marginsToContent; y: caixaConf.topMarginToContent
      width: 380
      spacing: 6
      TibiaText { text: raiz.conf ? "Forjar " + raiz.conf.q + "x " + (raiz.r() ? raiz.r().n : "") + "?" : ""; color: raiz.dourado; font.bold: true; font.pixelSize: 13 }
      TibiaText { text: "Custo"; color: raiz.cinza; font.bold: true }
      Flow {
        width: parent.width
        spacing: 4
        Repeater {
          model: raiz.r() && raiz.r().cc ? raiz.r().cc : []
          delegate: Bloco {
            id: cb
            required property var modelData
            width: 186; height: 40
            Slot { x: 2; anchors.verticalCenter: parent.verticalCenter; ic: Number(cb.modelData.ic) || 0 }
            TibiaText {
              x: 44; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 48; elide: Text.ElideRight
              text: (cb.modelData.q || "") + ((raiz.conf && raiz.conf.q > 1) ? " x" + raiz.conf.q : "") + " " + String(cb.modelData.n || "").toLowerCase()
              color: raiz.dourado; font.bold: true
            }
          }
        }
      }
      TibiaText {
        visible: !!(raiz.r() && raiz.r().ov)
        width: parent.width; wrapMode: Text.WordWrap
        text: raiz.r() && raiz.r().ov ? "Atenção: " + raiz.r().ov : ""
        color: "#c86bd8"
      }
      TibiaText {
        visible: !!(raiz.r() && raiz.r().av)
        width: parent.width; wrapMode: Text.WordWrap
        text: raiz.r() && raiz.r().av ? "Atenção: " + raiz.r().av : ""
        color: "#ff8a6a"
      }
    }
    TibiaButton {
      x: caixaConf.width - caixaConf.marginsToContent - width; y: caixaConf.height - caixaConf.marginsToContent - height
      width: 80; text: "Cancelar"
      onClicked: raiz.conf = null
    }
    TibiaButton {
      x: caixaConf.width - caixaConf.marginsToContent - 80 - 6 - width; y: caixaConf.height - caixaConf.marginsToContent - height
      width: 80; text: "Forjar"
      onClicked: raiz.confirmarForja()
    }
  }

  // ---------------------------------------------------------------- historico
  TibiaDialogFrameWithCaption {
    id: caixaHist
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.histAberto && painel.visible
    z: 10005
    caption: "Histórico de craft"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 340 + 2 * marginsToContent
    height: topMarginToContent + 400 + marginsToContent
    x: painel.x + painel.width - width - 20
    y: painel.y + 40
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: (w) => w.accepted = true }
    Flickable {
      id: flHist
      x: caixaHist.marginsToContent; y: caixaHist.topMarginToContent
      width: 340; height: 360
      clip: true
      contentHeight: colHist.height
      boundsBehavior: Flickable.StopAtBounds
      Column {
        id: colHist
        width: flHist.width
        spacing: 3
        TibiaText {
          visible: !raiz.dados || !raiz.dados.h || raiz.dados.h.length === 0
          width: parent.width; topPadding: 40
          horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
          text: "Nada forjado ainda.\nO histórico começa a contar a partir de hoje."
          color: raiz.cinzaEsc
        }
        Repeater {
          model: raiz.dados && raiz.dados.h ? raiz.dados.h : []
          delegate: Bloco {
            id: hl
            required property var modelData
            width: colHist.width; height: 40
            ScalableObjectDisplay { x: 4; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; showBackground: false; scaleFactor: 1; animated: true; typeid: Number(hl.modelData.ic) || 0 }
            TibiaText { x: 42; y: 5; width: parent.width - 46; elide: Text.ElideRight; text: (hl.modelData.q || 1) + "x " + (hl.modelData.n || ""); color: raiz.branco; font.bold: true }
            TibiaText { x: 42; y: 21; width: parent.width - 46; elide: Text.ElideRight; text: (hl.modelData.d || "") + "  -  " + (hl.modelData.f || ""); color: raiz.cinzaEsc }
          }
        }
      }
    }
    TibiaButton {
      x: caixaHist.width - caixaHist.marginsToContent - width; y: caixaHist.height - caixaHist.marginsToContent - height
      width: 64; text: "Fechar"
      onClicked: raiz.histAberto = false
    }
  }
}
