import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Pergaminhos de imbuement em janela no client Global - 08/12/2026.
// Carregado por um Loader no PovTimer.qml (bin/valdraken/).
//
// O servidor (data/scripts/talkactions/player/imbue.lua) manda a ModalWindow "Pergaminhos de Imbuement"
// (linhas = os 22 pergaminhos, na ordem de d.s; botoes Comprar / Comprar 5 / Fechar) e grava o JSON em
// valdraken_imbue logo antes. Este modulo vigia o dialogPlaceholder, pede <loginWebService>?imbue=<nome>,
// esconde a nativa e mostra a dele. Comprar = answerButtonClicked("Comprar"|"Comprar 5", linha); o servidor
// manda a ModalWindow de novo (com r = resultado) e este modulo rele o JSON.
// Sem resposta (ou numero de linhas diferente de s) a nativa fica, como no client sem o modulo.
//
// JSON v1: p pn bk bn c=[{n,d,s=[indices 1-based]}] s=[{i,n,e,k,m}] md=[{n,p}] r={ok,t,i,q}
// 10/12/2026: seletor "20 horas | 7 dias" (md). Cada pergaminho tem modo m (1 = Powerful, 2 = Valkir) e a
// categoria mostra so os do modo escolhido. Sem md (servidor antigo): mostra tudo e esconde o seletor.
Item {
  id: raiz
  width: 0; height: 0

  property var win: Window.window
  property string base: ""
  property var dados: null
  property bool aberto: false
  property int cat: 0                   // categoria (0-based)
  property int sel: -1                  // pergaminho (0-based em d.s = linha da nativa)
  property int modo: 1                  // 1 = 20 horas (Powerful), 2 = 7 dias (Valkir)
  property var nativo: null
  property var ctrl: null
  property Item placeholder: null
  property var jaVisto: null
  property string jaVistoTexto: ""
  property bool esperando: false        // apertou Comprar: espera a ModalWindow nova
  readonly property string titulo: "Pergaminhos de Imbuement"
  readonly property color dourado: "#f2d38a"
  readonly property color verde: "#8fd16a"
  readonly property color vermelho: "#ff6a6a"
  readonly property color cinza: "#a8a8a8"
  readonly property color branco: "#dfdfdf"
  readonly property color cinzaCap: "#c0c0c0"

  // ---------------------------------------------------------------- endereco (conf/config.ini) e nome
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

  function lista(v) { return Array.isArray(v) ? v : []; }

  // leitura direta do JSON (modelData do Repeater converte as listas internas)
  function categorias() { return dados ? lista(dados.c) : []; }
  function scrolls() { return dados ? lista(dados.s) : []; }
  function modos() { return dados ? lista(dados.md) : []; }
  function temModos() { return modos().length >= 2; }
  function daCategoria(ci) {
    var c = categorias()[ci];
    var out = [];
    if (!c || !c.s) return out;
    var s = scrolls(), m = raiz.modo, filtra = temModos();
    for (var i = 0; i < c.s.length; i++) {
      var k = Number(c.s[i]) - 1;
      if (!filtra || (Number(s[k] ? s[k].m : 1) || 1) === m) out.push(k);
    }
    return out;
  }
  function scroll(i) { var s = scrolls(); return (i >= 0 && i < s.length) ? s[i] : null; }
  function banco() { return dados ? Number(dados.bn) || 0 : 0; }
  function preco() { return dados ? Number(dados.pn) || 0 : 0; }

  function curto(n) {
    n = Math.floor(Number(n) || 0);
    function f(x, suf) { var t = Math.floor(x * 10) / 10; return (t === Math.floor(t) ? String(t) : t.toFixed(1)) + suf; }
    if (n >= 1000000000) return f(n / 1000000000, " bi");
    if (n >= 1000000) return f(n / 1000000, "M");
    if (n >= 10000) return f(n / 1000, "k");
    return String(n);
  }

  // ---------------------------------------------------------------- achar e vigiar a ModalWindow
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

  Timer {
    interval: 1500; repeat: true; triggeredOnStart: true
    running: raiz.placeholder === null
    onTriggered: if (raiz.win && raiz.win.contentItem) raiz.placeholder = raiz.acharPorNome(raiz.win.contentItem, "dialogPlaceholder", 0)
  }

  Connections {
    target: raiz.placeholder
    ignoreUnknownSignals: true
    function onChildrenChanged() { raiz.ligarNativas(); vigia.restart() }
  }

  // 10/12/2026: a nativa some no MESMO quadro em que aparece (antes so a vigia, 40-240 ms depois: ela piscava).
  // Cada Item de janela do placeholder ganha uma ligacao no visibleChanged (o client reaproveita o Item).
  property var ligados: []
  function ligarNativas() {
    var novos = [];
    ligarEm(raiz.placeholder, 0, novos);
    for (var i = 0; i < novos.length; i++) novaNativa(novos[i]);
  }
  function ligarEm(item, fundo, novos) {
    if (!item || fundo > 4) return;
    if (item.controller !== undefined && item.controller !== null && ligados.indexOf(item) < 0) {
      var l = ligados.slice(); l.push(item); ligados = l;
      var este = item;
      este.visibleChanged.connect(function() { if (este.visible) raiz.novaNativa(este); });
      if (este.visible) novos.push(este);
    }
    var filhos = item.children || [];
    for (var j = 0; j < filhos.length; j++) ligarEm(filhos[j], fundo + 1, novos);
  }
  function novaNativa(item) {
    if (!item || item.visible === false) return;
    if (!(raiz.janela(item, 4) !== null)) return;
    if (raiz.recemFechada(item)) return;
    item.opacity = 0; item.enabled = false;
    raiz.jaVisto = null;
    vigia.restart();
  }

  // o client REAPROVEITA o Item e o controller: a janela fechada so fica invisivel
  function janela(item, fundo) {
    if (!item || fundo > 4) return null;
    var c = item.controller;
    if (c && item.visible !== false && c.dialogTitle === titulo && typeof c.dialogText === "string")
      return item;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = janela(filhos[i], fundo + 1);
      if (r) return r;
    }
    return null;
  }

  Timer {
    interval: 200; repeat: true
    running: raiz.placeholder !== null
    onTriggered: vigia.restart()
  }

  Timer {
    id: vigia
    interval: 40
    onTriggered: {
      var item = raiz.janela(raiz.placeholder, 0);
      if (!item) {
        if (raiz.aberto && raiz.nativo && !raiz.esperando) { raiz.aberto = false; raiz.nativo = null; raiz.ctrl = null; }
        raiz.jaVisto = null; raiz.jaVistoTexto = "";
        return;
      }
      var c = item.controller;
      if (!raiz.esperando && c === raiz.jaVisto && String(c.dialogText) === raiz.jaVistoTexto) return;
      if (raiz.recemFechada(item)) return;
      raiz.jaVisto = c; raiz.jaVistoTexto = String(c.dialogText);
      if (raiz.descartar) { raiz.esperando = false; espera.stop(); raiz.descartarJanela(item); return; }
      raiz.carregar(item);
    }
  }

  // ---------------------------------------------------------------- JSON
  // 10/12/2026: fechado com resposta a caminho (trocou de aba no meio da acao): a janela que chega depois
  // e fechada em silencio, sem reabrir o modulo por cima do outro
  property bool descartar: false
  property var fechadoC: null
  property string fechadoTexto: ""
  property real fechadoAte: 0
  function novoPedido() { fechadoC = null; fechadoAte = 0; }
  function marcarFechado(c) { if (c) { fechadoC = c; fechadoTexto = String(c.dialogText); fechadoAte = Date.now() + 1500; } }
  function recemFechada(item) {
    var c = item ? item.controller : null;
    return !!c && c === fechadoC && Date.now() < fechadoAte && String(c.dialogText) === fechadoTexto;
  }
  function descartarJanela(item) {
    descartar = false;
    item.opacity = 0; item.enabled = false;
    var c = item.controller, b = temBotao(c, "Fechar");
    if (b >= 0) { try { c.answerButtonClicked(b, -1); } catch (e) {} }
    devolver(item);
  }

  function devolver(item) { if (item) { try { item.opacity = 1; item.enabled = true; } catch (e) {} } }

  function carregar(item) {
    var n = nome();
    if (base.length === 0 || n.length === 0) { soltar(item); return; }
    var c = item.controller;
    item.opacity = 0; item.enabled = false;           // esconde ja: evita piscar enquanto o JSON chega
    var x = new XMLHttpRequest;
    x.onreadystatechange = function() {
      if (x.readyState !== 4) return;
      var d = null;
      if (x.status === 200) { try { d = JSON.parse(x.responseText); } catch (e) { d = null; } }
      var linhas = c.selectionList ? c.selectionList.length : 0;
      if (!d || d.v !== 1 || linhas !== lista(d.s).length || lista(d.c).length === 0) { soltar(item); return; }
      raiz.dados = d;
      raiz.ctrl = c;
      raiz.nativo = item;
      raiz.esperando = false;
      espera.stop();
      if (raiz.cat < 0 || raiz.cat >= lista(d.c).length) raiz.cat = 0;
      if (raiz.modo < 1 || raiz.modo > Math.max(1, lista(d.md).length)) raiz.modo = 1;
      if (raiz.daCategoria(raiz.cat).indexOf(raiz.sel) < 0) {
        var l = raiz.daCategoria(raiz.cat);
        raiz.sel = l.length > 0 ? l[0] : -1;
      }
      raiz.aberto = true;
    };
    x.open("GET", base + "?imbue=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }

  // fora do trilho: devolve a nativa e sai da frente
  function soltar(item) {
    devolver(item);
    esperando = false; descartar = false; espera.stop();
    aberto = false; nativo = null; ctrl = null;
  }

  function escolherModo(m) {
    modo = m;
    var l = daCategoria(cat);
    if (l.indexOf(sel) < 0) sel = l.length > 0 ? l[0] : -1;
  }

  function escolherCategoria(ci) {
    cat = ci;
    var l = daCategoria(ci);
    if (l.indexOf(sel) < 0) sel = l.length > 0 ? l[0] : -1;
  }

  // ---------------------------------------------------------------- respostas pela nativa
  function temBotao(c, rotulo) {
    var bs = c ? c.answerButtons : null;
    if (!bs) return -1;
    for (var i = 0; i < bs.length; i++) if (String(bs[i]) === rotulo) return i;
    return -1;
  }

  function fechar() {
    var c = ctrl, b = temBotao(c, "Fechar");
    marcarFechado(c);
    descartar = esperando;
    devolver(nativo);
    aberto = false; nativo = null; ctrl = null;
    if (c && b >= 0) { try { c.answerButtonClicked(b, -1); } catch (e) {} }
  }

  function comprar(q) {
    var c = ctrl, b = temBotao(c, q === 5 ? "Comprar 5" : "Comprar");
    if (!c || b < 0 || sel < 0 || esperando) return;
    var item = nativo;
    nativo = null; ctrl = null; jaVisto = null; jaVistoTexto = "";
    esperando = true;                                    // a janela do modulo fica; a nativa fecha e volta
    espera.restart();
    try { c.answerButtonClicked(b, sel); } catch (e) { soltar(item); return; }
    devolver(item);                                      // a nativa ja fechou; o Item volta visivel para a proxima
  }

  // sem a janela nova em 4 s: sai da frente (a compra tambem avisa pela mensagem do servidor)
  Timer {
    id: espera
    interval: 4000
    onTriggered: if (raiz.esperando) raiz.soltar(null)
  }

  // ---------------------------------------------------------------- componentes (pecas do client, como o Legendary)
  // visual escolhido pelo Felipe em 08/12: opcao B, padrao Tibia (as mesmas medidas do imbue.otui)
  function img(k) { return Qt.resolvedUrl("imbue/" + k + ".png") }

  component Moldura: BorderImage {
    border { left: 2; top: 2; right: 2; bottom: 2 }
    horizontalTileMode: BorderImage.Repeat; verticalTileMode: BorderImage.Repeat
  }

  // caixa 2pixel com faixa de titulo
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

  component Slot: BorderImage {
    id: sl
    property int ic: 0
    property int tam: 32
    source: raiz.img("slot")
    border { left: 3; top: 3; right: 3; bottom: 3 }
    ScalableObjectDisplay {
      anchors.centerIn: parent
      width: sl.tam; height: sl.tam
      showBackground: false; scaleFactor: sl.tam / 32; animated: true
      typeid: sl.ic
    }
  }

  // caixa preta de valor com a moeda
  component Valor: BorderImage {
    id: vl
    property string texto: ""
    property color corTexto: raiz.branco
    height: 20
    source: raiz.img("valor"); border { left: 2; top: 2; right: 2; bottom: 2 }
    Image { id: mo; width: 12; height: 12; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } source: raiz.img("icon-goldcoin") }
    TibiaText {
      anchors { right: mo.left; rightMargin: 3; verticalCenter: parent.verticalCenter }
      text: vl.texto; color: vl.corTexto; font.bold: true
    }
  }

  // botao cinza (button-grey do 15.40); afundado = aba ativa
  component Cinza: BorderImage {
    id: bt
    property bool afundado: false
    property bool ativo: true
    property string texto: ""
    property color cor: raiz.cinzaCap
    signal clicado()
    source: raiz.img((afundado || ma.pressed) ? "button-grey-down" : "button-grey-up")
    border { left: 1; top: 1; right: 1; bottom: 1 }
    TibiaText {
      anchors.centerIn: parent; anchors.horizontalCenterOffset: ma.pressed ? 1 : 0; anchors.verticalCenterOffset: ma.pressed ? 1 : 0
      visible: bt.texto !== ""; text: bt.texto; font.bold: true; color: bt.ativo ? bt.cor : "#727272"
    }
    MouseArea { id: ma; anchors.fill: parent; enabled: bt.ativo; onClicked: bt.clicado() }
  }

  // ---------------------------------------------------------------- janela
  property bool movido: false
  function centralizar(p) {
    if (!p.parent || movido) return;
    p.x = Math.round((p.parent.width - p.width) / 2);
    p.y = Math.round((p.parent.height - p.height) / 2);
  }

  TibiaDialogFrameWithCaption {
    id: painel
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.aberto
    onVisibleChanged: if (visible) { raiz.movido = false; raiz.centralizar(painel); painel.forceActiveFocus() }
    focus: visible
    Keys.onEscapePressed: (e) => { e.accepted = true; if (!raiz.esperando) raiz.fechar() }
    z: 10000
    caption: "Pergaminhos de Imbuement"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 608 + 2 * marginsToContent
    height: topMarginToContent + 436 + marginsToContent
    // client pequeno: a janela encolhe para caber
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
      id: conteudo
      x: painel.marginsToContent; y: painel.topMarginToContent
      width: 608; height: 436

      // ------------------------------------------------ abas das categorias (icone em cima, nome embaixo)
      Row {
        x: 0; y: 0
        spacing: 2
        Repeater {
          model: raiz.categorias().length
          delegate: Cinza {
            id: aba
            required property int index
            readonly property var c: raiz.categorias()[index]
            readonly property var l: raiz.daCategoria(index)
            width: 120; height: 46
            afundado: raiz.cat === index
            onClicado: raiz.escolherCategoria(aba.index)
            ScalableObjectDisplay {
              anchors { top: parent.top; topMargin: 3; horizontalCenter: parent.horizontalCenter }
              width: 24; height: 24
              showBackground: false; scaleFactor: 24 / 32; animated: true
              typeid: aba.l.length > 0 && raiz.scroll(aba.l[0]) ? Number(raiz.scroll(aba.l[0]).i) : 0
            }
            TibiaText {
              anchors { bottom: parent.bottom; bottomMargin: 4; horizontalCenter: parent.horizontalCenter }
              text: aba.c ? aba.c.n : ""; color: raiz.branco
            }
          }
        }
      }

      // ------------------------------------------------ faixa da categoria
      Item {
        x: 0; y: 52; width: 608; height: 36
        Moldura { anchors.fill: parent; source: raiz.img("frame") }
        TibiaText {
          x: 10; y: 3; width: 608 - 10 - 170
          elide: Text.ElideRight
          text: raiz.categorias()[raiz.cat] ? raiz.categorias()[raiz.cat].n : ""; color: raiz.cinzaCap; font.bold: true
        }
        TibiaText {
          x: 10; width: 608 - 10 - 170
          anchors { bottom: parent.bottom; bottomMargin: 4 }
          elide: Text.ElideRight
          text: raiz.categorias()[raiz.cat] ? raiz.categorias()[raiz.cat].d : ""; color: raiz.cinza
        }
        // seletor 20 horas | 7 dias (o escolhido fica afundado e dourado)
        Repeater {
          model: raiz.temModos() ? 2 : 0
          delegate: Cinza {
            required property int index
            readonly property var md: raiz.modos()[index]
            x: 608 - 6 - 76 - (1 - index) * 80; y: 6; width: 76; height: 24
            texto: md ? md.n : ""
            afundado: raiz.modo === index + 1
            cor: raiz.modo === index + 1 ? raiz.dourado : raiz.cinza
            onClicado: raiz.escolherModo(index + 1)
          }
        }
      }

      // ------------------------------------------------ lista dos pergaminhos
      Caixa {
        x: 0; y: 94; width: 300; height: 296
        titulo: raiz.temModos() && raiz.modos()[raiz.modo - 1] ? "Pergaminhos de " + raiz.modos()[raiz.modo - 1].n : "Pergaminhos"
        Column {
          x: 5; y: 22; width: 290
          spacing: 3
          Repeater {
            model: raiz.daCategoria(raiz.cat)
            delegate: Item {
              id: linha
              required property var modelData
              readonly property int idx: Number(modelData)
              readonly property var s: raiz.scroll(idx)
              readonly property bool escolhida: raiz.sel === idx
              width: 290; height: 42
              Moldura { anchors.fill: parent; source: raiz.img("frame-dark") }
              Rectangle { anchors.fill: parent; anchors.margins: 1; color: linha.escolhida ? "#24ffffff" : (mal.containsMouse ? "#10ffffff" : "transparent") }
              Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: linha.escolhida ? raiz.dourado : "transparent" }
              Slot { x: 2; anchors.verticalCenter: parent.verticalCenter; width: 38; height: 38; ic: linha.s ? Number(linha.s.i) : 0 }
              TibiaText { x: 48; y: 5; width: parent.width - 54; elide: Text.ElideRight; text: linha.s ? linha.s.n : ""; color: "#f4f4f4"; font.bold: true }
              TibiaText { x: 48; y: 22; width: parent.width - 54; elide: Text.ElideRight; text: linha.s ? linha.s.e : ""; color: raiz.cinza }
              MouseArea { id: mal; anchors.fill: parent; hoverEnabled: true; onClicked: raiz.sel = linha.idx }
            }
          }
        }
      }

      // ------------------------------------------------ comprar
      Caixa {
        id: compra
        readonly property var s: raiz.scroll(raiz.sel)
        readonly property real preco: s ? (Number(s.pn) || raiz.preco()) : raiz.preco()
        readonly property bool da1: raiz.banco() >= preco
        readonly property bool da5: raiz.banco() >= preco * 5
        x: 308; y: 94; width: 300; height: 296
        titulo: "Comprar"
        Slot {
          id: grande
          anchors { top: parent.top; topMargin: 30; horizontalCenter: parent.horizontalCenter }
          width: 70; height: 70; tam: 64; ic: compra.s ? Number(compra.s.i) : 0
        }
        TibiaText {
          id: nomeCompra
          anchors { top: grande.bottom; topMargin: 8; horizontalCenter: parent.horizontalCenter }
          text: compra.s ? compra.s.n : "Escolha um pergaminho"; color: "#f4f4f4"; font.bold: true
        }
        TibiaText {
          id: efeitoCompra
          anchors { top: nomeCompra.bottom; topMargin: 3; horizontalCenter: parent.horizontalCenter }
          text: compra.s ? compra.s.e : ""; color: raiz.cinza
        }
        Item {
          x: 30; width: parent.width - 60; height: 40
          anchors.top: efeitoCompra.bottom; anchors.topMargin: 18
          visible: !!compra.s
          TibiaText { x: 0; y: 3; text: "Custo:"; color: raiz.cinzaCap }
          Valor {
            x: 60; y: 0; width: parent.width - 60
            texto: (compra.s && compra.s.p ? compra.s.p : raiz.curto(compra.preco)) + " gold do banco"
          }
          TibiaText {
            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
            text: (compra.da1 ? "tem " : "falta - tem ") + raiz.curto(raiz.banco())
            color: compra.da1 ? raiz.verde : raiz.vermelho
          }
        }
        Cinza {
          x: parent.width / 2 - 5 - 110; y: parent.height - 12 - 30; width: 110; height: 30
          texto: "Comprar"
          ativo: !!compra.s && compra.da1 && !raiz.esperando
          onClicado: raiz.comprar(1)
        }
        Cinza {
          x: parent.width / 2 + 5; y: parent.height - 12 - 30; width: 110; height: 30
          texto: "Comprar 5"
          ativo: !!compra.s && compra.da5 && !raiz.esperando
          onClicado: raiz.comprar(5)
        }
      }

      // ------------------------------------------------ rodape: banco, aviso, fechar
      Valor {
        x: 0; y: 436 - 22; width: 170
        texto: raiz.dados ? "Banco: " + raiz.dados.bk : ""
      }
      TibiaText {
        x: 180; y: 436 - 22; width: 608 - 180 - 70 - 10; height: 22
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; wrapMode: Text.WordWrap
        readonly property var r: raiz.dados ? raiz.dados.r : null
        text: r && r.t ? (r.ok ? "Comprado: " : "") + r.t : "Vai para a mochila. Use no item para aplicar."
        color: r && r.t ? (r.ok ? raiz.verde : raiz.vermelho) : raiz.cinza
      }
      Cinza {
        x: 608 - 70; y: 436 - 22; width: 70; height: 22
        texto: "Fechar"
        ativo: !raiz.esperando
        onClicado: raiz.fechar()
      }
    }
  }
}
