import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Bigorna do Selo (fim da Rime) em janela no client Global - 06/12/2026.
// Carregado por um Loader no PovTimer.qml (bin/valdraken/).
//
// O servidor (rime_bigorna_modulo.lua) manda a ModalWindow "Bigorna do Selo" (linhas = pecas de moonsilver da
// mochila; botoes Forjar/Fechar) e grava o JSON em valdraken_bigorna logo antes. Este modulo vigia o
// dialogPlaceholder, pede <loginWebService>?bigorna=<nome>, esconde a nativa e mostra a dele.
// Forjar = answerButtonClicked("Forjar", linha). A cena dura 7,5 s sem janela; no fim o servidor manda a
// ModalWindow de novo com o resultado (r) e este modulo rele o JSON. Falha na hora: a janela volta logo, com r.
// Sem resposta (ou numero de linhas diferente de pc) a nativa fica, como no client sem o modulo.
//
// JSON v1: fim={n,vr,k} et sl=[{s,t,f,fn}] lg pc=[{i,n,s,d,dn,ok,m}] cc=[{ic,n,q,t,ok}] bl r={ok,t,i}
Item {
  id: raiz
  width: 0; height: 0

  property var win: Window.window
  property string base: ""
  property var dados: null
  property bool aberto: false
  property int sel: -1
  property var nativo: null
  property var ctrl: null
  property Item placeholder: null
  property var jaVisto: null
  property string jaVistoTexto: ""
  property bool esperando: false        // apertou Forjar: espera a janela do resultado
  property bool confirmando: false
  property var resultado: null          // r mostrado na barra
  readonly property string titulo: "Bigorna do Selo"
  readonly property color dourado: "#f2d38a"
  readonly property color verde: "#8fd16a"
  readonly property color vermelho: "#ff6a6a"
  readonly property color cinza: "#a8a8a8"

  function corVariante(k) { return k === "umbral" ? "#c86bd8" : (k === "vazio" ? "#7fb2ff" : "#f2d38a"); }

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
    function onChildrenChanged() { vigia.restart() }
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
      raiz.jaVisto = c; raiz.jaVistoTexto = String(c.dialogText);
      raiz.carregar(item, raiz.esperando);
    }
  }

  // ---------------------------------------------------------------- JSON
  function devolver(item) { if (item) { try { item.opacity = 1; item.enabled = true; } catch (e) {} } }

  function carregar(item, depois) {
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
      if (!d || d.v !== 1 || linhas !== lista(d.pc).length) { soltar(item); return; }
      raiz.dados = d;
      raiz.ctrl = c;
      raiz.nativo = item;
      raiz.escolher();
      if (raiz.esperando || d.r) {
        raiz.esperando = false;
        espera.stop();
        if (d.r) raiz.mostrarResultado(d.r);
      }
      raiz.aberto = true;
    };
    x.open("GET", base + "?bigorna=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }

  // fora do trilho: devolve a nativa e sai da frente
  function soltar(item) {
    devolver(item);
    esperando = false; espera.stop(); confirmando = false;
    aberto = false; nativo = null; ctrl = null;
  }

  function escolher() {
    var pc = lista(dados ? dados.pc : null);
    if (sel >= 0 && sel < pc.length && pc[sel].ok) return;
    sel = -1;
    for (var i = 0; i < pc.length; i++) if (pc[i].ok) { sel = i; return; }
  }

  function faltaMaterial() {
    var cc = lista(dados ? dados.cc : null);
    for (var i = 0; i < cc.length; i++) if (!cc[i].ok) return true;
    return false;
  }

  function podeForjar() {
    return dados && String(dados.bl || "") === "" && sel >= 0 && !faltaMaterial() && !esperando && !barra.rodando;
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
    devolver(nativo);
    aberto = false; nativo = null; ctrl = null; confirmando = false;
    if (c && b >= 0) { try { c.answerButtonClicked(b, -1); } catch (e) {} }
  }

  function forjar() {
    var c = ctrl, b = temBotao(c, "Forjar");
    confirmando = false;
    if (!c || b < 0 || !podeForjar()) return;
    var item = nativo;
    nativo = null; ctrl = null; jaVisto = null; jaVistoTexto = "";
    esperando = true;                                    // a janela do modulo fica; a nativa fecha
    resultado = null;
    barra.tocar(7500);
    espera.restart();
    try { c.answerButtonClicked(b, sel); } catch (e) { soltar(item); return; }
    devolver(item);                                      // a nativa ja fechou; o Item volta visivel para a proxima
  }

  // sem a janela do resultado em 16 s: fecha (o resultado tambem chega pela mensagem do servidor)
  Timer {
    id: espera
    interval: 16000
    onTriggered: if (raiz.esperando) raiz.soltar(null)
  }

  function mostrarResultado(r) {
    resultado = r;
    if (!r.ok) barra.parar();
  }

  // ---------------------------------------------------------------- componentes (os mesmos do Craft.qml: visual do OTC)
  readonly property color branco: "#dfdfdf"
  readonly property color cinzaCap: "#c0c0c0"

  component Fundo: Rectangle {
    color: "#1b1b1b"
    border.width: 1
    border.color: "#080808"
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: "#4c4c4c" }
    Rectangle { anchors { top: parent.top; bottom: parent.bottom; right: parent.right } width: 1; color: "#4c4c4c" }
  }

  // bloco escuro do padrao (moldura 2px + fundo); borda dourada quando escolhido, vermelha quando falta
  component Bloco: Item {
    id: bl
    property bool sel: false
    property bool falta: false
    property color borda: "transparent"
    TibiaFrame2PixelUpFilled { anchors.fill: parent; source: "qrc:/images/2pixel-up-frame-borderimage.png"; opacity: 0.8 }
    Rectangle { anchors.fill: parent; anchors.margins: 2; color: bl.sel ? "#903a2f14" : "#70000000" }
    Rectangle {
      anchors.fill: parent; color: "transparent"; border.width: 1
      border.color: bl.sel ? "#f2d38a" : (bl.falta ? "#a0ff6a6a" : bl.borda)
    }
  }

  // moldura escura de item (2pixel-up-frame-borderimage-dark do OTC)
  component Slot: Fundo {
    property int ic: 0
    property int tam: 32
    width: 40; height: 40
    ScalableObjectDisplay {
      anchors.centerIn: parent
      width: parent.tam; height: parent.tam
      showBackground: false; scaleFactor: parent.tam / 32; animated: true
      typeid: parent.ic
    }
  }

  // ---------------------------------------------------------------- janela (mesmas medidas do bigorna.otui)
  property bool movido: false
  function centralizar(p) {
    if (!p.parent || movido) return;
    p.x = Math.max(0, Math.round((p.parent.width - p.width) / 2));
    p.y = Math.max(0, Math.round((p.parent.height - p.height) / 2));
  }

  TibiaDialogFrameWithCaption {
    id: painel
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.aberto
    onVisibleChanged: if (visible) { raiz.movido = false; raiz.centralizar(painel); painel.forceActiveFocus() }
    focus: visible
    Keys.onEscapePressed: (e) => { e.accepted = true; if (raiz.confirmando) raiz.confirmando = false; else if (!raiz.esperando) raiz.fechar() }
    z: 10000
    caption: "Bigorna do Selo"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 578 + 2 * marginsToContent
    height: topMarginToContent + 560 + marginsToContent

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
      width: 578; height: 560

      // ------------------------------------------------ o final escolhido (variante)
      Bloco {
        id: faixa
        x: 0; y: 0; width: 578; height: 46
        borda: raiz.dados ? "#80" + String(raiz.corVariante(raiz.dados.fim.k)).substring(1) : "transparent"
        TibiaText {
          anchors { top: parent.top; topMargin: 7; horizontalCenter: parent.horizontalCenter }
          text: raiz.dados ? "Final: " + raiz.dados.fim.n + "  -  " + raiz.dados.fim.vr : ""
          color: raiz.dados ? raiz.corVariante(raiz.dados.fim.k) : raiz.dourado; font.bold: true; font.pixelSize: 13
        }
        TibiaText {
          anchors { bottom: parent.bottom; bottomMargin: 6; horizontalCenter: parent.horizontalCenter }
          text: "Um elmo e uma arma estelares por personagem. A variante vem do final escolhido."
          color: raiz.cinza
        }
      }

      // ------------------------------------------------ os dois slots
      Repeater {
        model: raiz.dados ? raiz.lista(raiz.dados.sl) : []
        delegate: Bloco {
          id: cartaSlot
          required property var modelData
          required property int index
          readonly property bool feito: Number(modelData.f) > 0
          x: index === 0 ? 0 : 294; y: 54; width: 284; height: 64
          borda: feito ? "#808fd16a" : "transparent"
          Slot { id: moldura; x: 8; anchors.verticalCenter: parent.verticalCenter; ic: cartaSlot.feito ? Number(cartaSlot.modelData.f) : 0 }
          TibiaText {
            id: tituloSlot
            x: 58; y: 7; width: parent.width - 66; elide: Text.ElideRight
            text: (cartaSlot.modelData.s === "elmo" ? "ELMO ESTELAR" : "ARMA ESTELAR") + (cartaSlot.feito ? "  -  FORJADO" : "")
            color: cartaSlot.feito ? raiz.verde : raiz.cinzaCap; font.bold: true
          }
          // o nome da peca estelar e longo: quebra em 2 linhas em vez de cortar
          TibiaText {
            x: 58; anchors.top: tituloSlot.bottom; anchors.topMargin: 2; width: parent.width - 66
            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
            text: cartaSlot.feito ? cartaSlot.modelData.fn
              : (raiz.dados.lg ? "Peça antiga: um slot já foi usado" : (raiz.dados.et === "fechada" ? "-" : "Livre: ainda não forjado"))
            color: cartaSlot.feito ? raiz.branco : (raiz.dados.lg || raiz.dados.et === "fechada" ? raiz.cinza : raiz.dourado)
          }
        }
      }

      // ------------------------------------------------ pecas de moonsilver da mochila
      TibiaFrame2PixelUpFilledWithCaption {
        id: secPecas
        x: 0; y: 126; width: 578; height: 196
        caption: "PEÇAS DE MOONSILVER NA MOCHILA"
        source: "qrc:/images/2pixel-up-frame-borderimage.png"
        Flickable {
          id: flPecas
          x: 7; y: secPecas.captionHeight + 4
          width: parent.width - 14; height: parent.height - y - 5
          clip: true
          contentHeight: colPecas.height
          boundsBehavior: Flickable.StopAtBounds
          Column {
            id: colPecas
            width: flPecas.width
            spacing: 3
            Repeater {
              model: raiz.dados ? raiz.lista(raiz.dados.pc) : []
              delegate: Bloco {
                id: linha
                required property var modelData
                required property int index
                width: colPecas.width; height: 48
                sel: raiz.sel === index
                Slot { id: de; x: 6; anchors.verticalCenter: parent.verticalCenter; ic: Number(linha.modelData.i) || 0 }
                TibiaText {
                  id: seta
                  anchors { left: de.right; verticalCenter: parent.verticalCenter }
                  width: 22; horizontalAlignment: Text.AlignHCenter
                  text: ">>"; color: raiz.dourado; font.bold: true; font.pixelSize: 13
                }
                Slot { id: para; anchors { left: seta.right; verticalCenter: parent.verticalCenter } ic: Number(linha.modelData.d) || 0 }
                TibiaText {
                  x: para.x + 50; y: 8; width: parent.width - x - 8; elide: Text.ElideRight
                  text: linha.modelData.dn !== "" ? linha.modelData.dn : linha.modelData.n
                  color: linha.modelData.ok ? raiz.branco : raiz.cinza
                }
                TibiaText {
                  x: para.x + 50; y: parent.height - 22; width: parent.width - x - 8; elide: Text.ElideRight
                  text: linha.modelData.ok ? (linha.modelData.s === "elmo" ? "Elmo" : "Arma") + " de moonsilver: pode forjar" : linha.modelData.m
                  color: linha.modelData.ok ? raiz.verde : raiz.vermelho
                }
                MouseArea {
                  anchors.fill: parent
                  enabled: linha.modelData.ok && !raiz.esperando
                  onClicked: raiz.sel = linha.index
                }
              }
            }
          }
        }
        TibiaText {
          x: 16; y: 70; width: parent.width - 32
          horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
          visible: !!raiz.dados && raiz.lista(raiz.dados.pc).length === 0 && raiz.dados.et !== "fechada"
          text: "Ponha um elmo ou uma arma de moonsilver na mochila (não equipado) e use a bigorna de novo."
          color: raiz.cinza
        }
      }

      // ------------------------------------------------ custo em blocos (padrao aprovado)
      TibiaFrame2PixelUpFilledWithCaption {
        id: secCusto
        x: 0; y: 330; width: 578; height: 126
        caption: !raiz.dados ? "" : (raiz.dados.et === "fechada" ? "FORJA CONCLUÍDA"
          : (raiz.dados.et === "primeira" ? "CUSTO DA 1ª PEÇA: AS CHAMAS DA RIME" : "CUSTO DA 2ª PEÇA"))
        source: "qrc:/images/2pixel-up-frame-borderimage.png"
        Flow {
          x: 9; y: secCusto.captionHeight + 6; width: 3 * 180 + 2 * 6
          spacing: 6
          Repeater {
            model: raiz.dados && raiz.dados.et !== "fechada" ? raiz.lista(raiz.dados.cc) : []
            delegate: Bloco {
              id: bloco
              required property var modelData
              width: 180; height: 44
              falta: !modelData.ok
              Slot { x: 4; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36; ic: Number(bloco.modelData.ic) || 0 }
              TibiaText { x: 46; y: 7; width: parent.width - 50; elide: Text.ElideRight; text: bloco.modelData.q + " " + bloco.modelData.n; color: raiz.dourado }
              TibiaText { x: 46; y: parent.height - 21; width: parent.width - 50; elide: Text.ElideRight; text: bloco.modelData.t; color: bloco.modelData.ok ? raiz.verde : raiz.vermelho }
            }
          }
        }
        TibiaText {
          x: 16; y: 50; width: parent.width - 32
          horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
          visible: !!raiz.dados && raiz.dados.et === "fechada"
          text: "Você já tem as duas peças estelares: o elmo e a arma."
          color: raiz.verde; font.bold: true
        }
      }

      // ------------------------------------------------ acao: aviso + Forjar (ou a barra)
      TibiaText {
        x: 4; y: 464; width: 578 - 110 - 14; height: 30
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; wrapMode: Text.WordWrap
        visible: !barra.visible
        text: !raiz.dados ? "" : (raiz.dados.r && !raiz.dados.r.ok ? raiz.dados.r.t
          : (String(raiz.dados.bl) !== "" ? raiz.dados.bl
          : (raiz.faltaMaterial() ? (raiz.dados.et === "primeira" ? "Falta uma chama: peça à rainha Naerun no selo." : "Falta material para a segunda peça.")
          : (raiz.sel < 0 ? (raiz.lista(raiz.dados.pc).length > 0 ? "Nenhuma peça da mochila serve para o slot livre." : "Sem peça de moonsilver na mochila.") : ""))))
        color: raiz.dados && raiz.dados.et === "fechada" ? raiz.verde : raiz.vermelho
      }
      TibiaButton {
        id: botaoForjar
        x: 578 - 110; y: 464; width: 110; height: 30
        visible: !barra.visible
        text: "Forjar"
        enabled: raiz.podeForjar()
        onClicked: raiz.confirmando = true
      }
      // barra da forja: por cima da linha de acao enquanto as chamas acendem
      Fundo {
        id: barra
        x: 0; y: 464; width: 578; height: 30
        property bool rodando: false
        visible: rodando || raiz.resultado !== null
        Rectangle {
          id: fill
          x: 3; y: 3; height: parent.height - 6
          width: 0
          color: barra.rodando ? raiz.dourado : (raiz.resultado && raiz.resultado.ok ? "#3f7a2c" : "#7a2c2c")
          NumberAnimation on width { id: enche; running: false; from: 0; to: barra.width - 6; duration: 7500
            onStopped: barra.rodando = false }
        }
        TibiaText {
          anchors.centerIn: parent
          font.bold: true
          color: barra.rodando ? "#101010" : "#ffffff"
          text: barra.rodando ? (fill.width < barra.width / 3 ? "As chamas acendem..." : (fill.width < barra.width * 2 / 3 ? "Sombra... Luz..." : "...e o Dragão. A prata acorda."))
            : (raiz.resultado ? (raiz.resultado.ok ? "Forjado!  " + raiz.resultado.t : raiz.resultado.t) : "")
        }
        function tocar(ms) { enche.duration = ms; rodando = true; enche.restart(); }
        function parar() { enche.stop(); fill.width = barra.width - 6; rodando = false; }
      }
      Timer {
        interval: 4000; running: raiz.resultado !== null && !barra.rodando
        onTriggered: raiz.resultado = null
      }

      // ------------------------------------------------ rodape
      TibiaButton {
        x: 578 - 64; y: 536; width: 64; height: 24
        text: "Fechar"
        enabled: !raiz.esperando
        onClicked: raiz.fechar()
      }
    }
  }

  // ---------------------------------------------------------------- confirmacao (mesmas medidas do BigornaConfirm do OTC)
  TibiaDialogFrameWithCaption {
    id: caixaConf
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.confirmando && painel.visible
    z: 10010
    caption: "Forjar peça estelar"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 568 + 2 * marginsToContent
    height: topMarginToContent + colConf.height + marginsToContent
    x: painel.x + (painel.width - width) / 2
    y: painel.y + (painel.height - height) / 2
    focus: visible
    onVisibleChanged: if (visible) forceActiveFocus()
    // acao sem volta: Enter e Esc = Cancelar (forjar exige clicar no botao)
    Keys.onReturnPressed: (e) => { e.accepted = true; raiz.confirmando = false }
    Keys.onEscapePressed: (e) => { e.accepted = true; raiz.confirmando = false }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    Column {
      id: colConf
      x: caixaConf.marginsToContent; y: caixaConf.topMarginToContent
      width: 568
      spacing: 0
      readonly property var pc: raiz.dados && raiz.sel >= 0 ? raiz.lista(raiz.dados.pc)[raiz.sel] : null
      readonly property color corVar: raiz.dados ? raiz.corVariante(raiz.dados.fim.k) : raiz.dourado
      Item { width: 1; height: 6 }
      // antes >> depois: as duas pecas grandes, com o nome embaixo
      Item {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 480; height: 120
        Repeater {
          model: 2
          delegate: Bloco {
            id: grande
            required property int index
            readonly property bool depois: index === 1
            x: depois ? 280 : 0
            width: 200; height: 120
            borda: depois ? colConf.corVar : "transparent"
            Slot {
              id: mg
              anchors { top: parent.top; topMargin: 8; horizontalCenter: parent.horizontalCenter }
              width: 72; height: 72; tam: 64
              ic: !colConf.pc ? 0 : Number(grande.depois ? colConf.pc.d : colConf.pc.i)
            }
            TibiaText {
              anchors { top: mg.bottom; topMargin: 4; left: parent.left; right: parent.right; leftMargin: 6; rightMargin: 6 }
              horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
              text: !colConf.pc ? "" : (grande.depois ? colConf.pc.dn : colConf.pc.n)
              color: grande.depois ? colConf.corVar : raiz.branco
            }
          }
        }
        TibiaText {
          id: setaGrande
          anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 40 }
          text: ">>"; color: raiz.dourado; font.bold: true; font.pixelSize: 13
        }
        TibiaText {
          anchors { horizontalCenter: parent.horizontalCenter; top: setaGrande.bottom; topMargin: 4 }
          text: !colConf.pc ? "" : (colConf.pc.s === "elmo" ? "Elmo" : "Arma"); color: raiz.cinza
        }
      }
      Item { width: 1; height: 12 }
      TibiaText {
        anchors.horizontalCenter: parent.horizontalCenter
        text: raiz.dados && raiz.dados.et === "primeira" ? "CUSTO: AS CHAMAS DA RIME" : "CUSTO DA 2ª PEÇA"
        color: raiz.cinzaCap; font.bold: true
      }
      Item { width: 1; height: 6 }
      Flow {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 3 * 180 + 2 * 6
        spacing: 6
        Repeater {
          model: raiz.dados ? raiz.lista(raiz.dados.cc) : []
          delegate: Bloco {
            id: blocoConf
            required property var modelData
            width: 180; height: 44
            Slot { x: 4; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36; ic: Number(blocoConf.modelData.ic) || 0 }
            TibiaText { x: 46; y: 7; width: parent.width - 50; elide: Text.ElideRight; text: blocoConf.modelData.q + " " + blocoConf.modelData.n; color: raiz.dourado }
            TibiaText { x: 46; y: parent.height - 21; width: parent.width - 50; elide: Text.ElideRight; text: blocoConf.modelData.t; color: blocoConf.modelData.ok ? raiz.verde : raiz.vermelho }
          }
        }
      }
      Item { width: 1; height: 12 }
      TibiaText {
        x: 14; width: parent.width - 28; height: 44
        horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
        color: "#ff8a6a"
        text: !colConf.pc ? "" : "Esta será a sua peça estelar de " + (colConf.pc.s === "elmo" ? "elmo" : "arma") + " e não pode ser forjada de novo. "
          + (raiz.dados.et === "primeira" ? "Depois, a bigorna aceita " + (colConf.pc.s === "elmo" ? "a arma" : "o elmo") + " pagando fragmentos das chamas e poeira estelar." : "Depois desta, a bigorna fecha.")
      }
      Item { width: 1; height: 8 }
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 12
        TibiaButton { width: 110; height: 30; text: "Forjar"; onClicked: raiz.forjar() }
        TibiaButton { width: 110; height: 30; text: "Cancelar"; onClicked: raiz.confirmando = false }
      }
      Item { width: 1; height: 6 }
    }
  }
}
