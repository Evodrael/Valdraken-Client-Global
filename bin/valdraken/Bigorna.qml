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

  readonly property bool fechada: !!dados && dados.et === "fechada"
  readonly property string chaveFinal: dados && (dados.fim.k === "umbral" || dados.fim.k === "vazio") ? dados.fim.k : "aurea"
  readonly property color corFinal: corVariante(chaveFinal)
  // a barra enche num tom escuro da cor do final: o texto branco le inteiro por cima
  readonly property color corBarra: chaveFinal === "umbral" ? "#7a3a88" : (chaveFinal === "vazio" ? "#2f5f9e" : "#8a6a1e")
  readonly property var escolhida: dados && sel >= 0 && sel < lista(dados.pc).length ? lista(dados.pc)[sel] : null
  // nome curto por id (o do servidor e longo para o circulo): [no ceu, na confirmacao]. Igual ao bigorna.lua do OTC.
  readonly property var nomes: ({
    41031: ["Light Flame", "Light Flame"], 41032: ["Shadow Flame", "Shadow Flame"], 41033: ["Dragon Flame", "Dragon Flame"],
    41036: ["Light Flame Frag.", "Light Frag."], 41037: ["Shadow Flame Frag.", "Shadow Frag."],
    41038: ["Dragon Flame Frag.", "Dragon Frag."], 41039: ["Stellar Dust", "Stellar Dust"]
  })

  function arte(nome) { return Qt.resolvedUrl("bigorna/" + nome + ".png"); }
  function nomeMaterial(c, qual) { var n = nomes[Number(c.ic)]; return n ? n[qual] : String(c.n); }
  // "tem 12" / "falta 38 - tem 12" / "falta: peca a Naerun" -> 12 / 12 / 0
  function quantoTem(c) { var m = String(c.t).match(/tem (\d+)/); return m ? Number(m[1]) : (c.ok ? Number(c.q) : 0); }
  function tier(nome) { var m = String(nome).match(/\(LT(\d+)\)/); return m ? Number(m[1]) : 0; }
  // "moonsilver battle visor (LT4)" -> "Battle Visor"
  function nomeCurto(nome) {
    return String(nome).replace(/\s*\(LT\d+\)/, "").replace(/^.*moonsilver\s+/, "")
      .replace(/(^|\s)([a-z])/g, function(m, a, b) { return a + b.toUpperCase(); });
  }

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

  // ---------------------------------------------------------------- componentes
  readonly property color branco: "#dfdfdf"
  readonly property color cinzaCap: "#c0c0c0"

  // moldura escura de 1 px (2pixel-up-frame-borderimage-dark do OTC)
  component Fundo: Rectangle {
    color: "#1b1b1b"
    border.width: 1
    border.color: "#080808"
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: "#4c4c4c" }
    Rectangle { anchors { top: parent.top; bottom: parent.bottom; right: parent.right } width: 1; color: "#4c4c4c" }
  }

  // item solto, sem moldura, em qualquer tamanho
  component Peca: Item {
    id: pecaItem
    property int ic: 0
    property int tam: 32
    width: tam; height: tam
    ScalableObjectDisplay {
      anchors.fill: parent
      showBackground: false; scaleFactor: pecaItem.tam / 32; animated: true
      typeid: pecaItem.ic
    }
  }

  // titulo de secao da coluna esquerda
  component Capa: Item {
    id: capa
    property string text: ""
    height: 17
    TibiaFrame2PixelUpFilled { anchors.fill: parent; source: "qrc:/images/2pixel-up-frame-borderimage.png" }
    TibiaText { anchors.centerIn: parent; text: capa.text; color: raiz.cinzaCap; font.bold: true }
  }

  // carta da coluna esquerda: slot estelar ou peca de moonsilver
  component Carta: Item {
    id: carta
    property int ic: 0
    property real opacidadeItem: 1
    property string nome: ""
    property string st: ""
    property color corNome: raiz.branco
    property color corSt: raiz.cinza
    property color borda: "#30ffffff"
    property color fundo: "#70000000"
    width: 208; height: 56
    Rectangle { anchors.fill: parent; color: carta.fundo; border.width: 1; border.color: carta.borda }
    Fundo { x: 8; y: 8; width: 40; height: 40 }
    Peca { x: 12; y: 12; ic: carta.ic; opacity: carta.opacidadeItem }
    TibiaText { x: 56; y: 8; width: parent.width - 60; elide: Text.ElideRight; text: carta.nome; color: carta.corNome; font.bold: true }
    TibiaText {
      x: 56; y: 24; width: parent.width - 60; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
      text: carta.st; color: carta.corSt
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
    width: 652 + 2 * marginsToContent
    height: topMarginToContent + 508 + marginsToContent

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

    // ---------------------------------------------- layout "Constelacao" (22/12/2026): mesmas medidas do bigorna.otui.
    // Artes em bigorna/ (geradas por _ferramentas\bigorna-layouts\arte.py), iguais as do OTC.
    Item {
      id: conteudo
      x: painel.marginsToContent; y: painel.topMarginToContent
      width: 652; height: 508

      // ------------------------------------------------ coluna esquerda: os dois slots
      Capa { id: capSlots; x: 0; y: 0; width: 208; text: "Suas peças estelares" }
      Repeater {
        model: raiz.dados ? raiz.lista(raiz.dados.sl) : []
        delegate: Carta {
          id: cartaSlot
          required property var modelData
          required property int index
          readonly property bool feito: Number(modelData.f) > 0
          readonly property bool agora: !feito && !raiz.dados.lg && raiz.escolhida !== null && raiz.escolhida.s === modelData.s
          readonly property bool ehElmo: modelData.s === "elmo"
          y: 22 + index * 62
          borda: feito ? "#a08fd16a" : "#30ffffff"
          ic: feito ? Number(modelData.f) : (agora ? Number(raiz.escolhida.d) : 0)
          opacidadeItem: agora ? 0.35 : 1
          nome: ehElmo ? "ELMO ESTELAR" : "ARMA ESTELAR"
          corNome: feito ? raiz.verde : raiz.cinzaCap
          st: feito ? (ehElmo ? "forjado" : "forjada")
            : (raiz.dados.lg ? "Peça antiga: um slot já foi usado"
            : (agora ? (ehElmo ? "será forjado agora" : "será forjada agora") : (raiz.fechada ? "-" : "livre")))
          corSt: feito ? raiz.branco : (agora ? raiz.corFinal : raiz.cinza)
        }
      }

      // ------------------------------------------------ pecas de moonsilver da mochila
      Capa { id: capPecas; x: 0; y: 154; width: 208; text: "Moonsilver na mochila" }
      Flickable {
        id: flPecas
        x: 0; y: 176; width: 208; height: 242
        clip: true
        contentHeight: colPecas.height
        boundsBehavior: Flickable.StopAtBounds
        readonly property bool rola: contentHeight > height
        Column {
          id: colPecas
          width: flPecas.rola ? 200 : 208
          spacing: 6
          Repeater {
            model: raiz.dados ? raiz.lista(raiz.dados.pc) : []
            delegate: Carta {
              id: linha
              required property var modelData
              required property int index
              readonly property bool marcada: raiz.sel === index
              width: colPecas.width
              opacity: marcada || modelData.ok ? 1 : 0.75
              borda: marcada ? raiz.corFinal : "#30ffffff"
              fundo: marcada ? Qt.rgba(raiz.corFinal.r * 0.3, raiz.corFinal.g * 0.3, raiz.corFinal.b * 0.3, 0.8) : "#70000000"
              ic: Number(modelData.i) || 0
              nome: raiz.nomeCurto(modelData.n) + (raiz.tier(modelData.n) > 0 ? "  LT " + raiz.tier(modelData.n) : "")
              corNome: modelData.ok ? raiz.branco : raiz.cinza
              st: modelData.ok ? (marcada ? "escolhida" : "clique para escolher") : (raiz.fechada ? "a forja já fechou" : modelData.m)
              corSt: modelData.ok ? (marcada ? raiz.corFinal : raiz.cinza) : raiz.vermelho
              MouseArea {
                anchors.fill: parent
                enabled: linha.modelData.ok && !raiz.esperando && !barra.rodando
                onClicked: raiz.sel = linha.index
              }
            }
          }
        }
      }
      // barra de rolagem fina (so quando passa de 4 pecas)
      Rectangle {
        x: 204; y: flPecas.y; width: 4; height: flPecas.height; color: "#50000000"
        visible: flPecas.rola
        Rectangle {
          width: 4; color: raiz.corFinal; opacity: 0.8
          height: Math.max(20, flPecas.height * flPecas.height / Math.max(1, flPecas.contentHeight))
          y: (flPecas.height - height) * flPecas.contentY / Math.max(1, flPecas.contentHeight - flPecas.height)
        }
      }
      TibiaText {
        x: 0; y: 187; width: 208
        horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
        visible: !!raiz.dados && raiz.lista(raiz.dados.pc).length === 0
        text: raiz.fechada ? "Você já tem as duas peças estelares."
          : "Ponha um elmo ou uma arma de moonsilver na mochila (não equipado) e use a bigorna de novo."
        color: raiz.cinza
      }

      // ------------------------------------------------ o ceu
      Item {
        id: ceu
        x: 216; y: 0; width: 436; height: 424
        Image { anchors.fill: parent; source: raiz.arte((raiz.fechada ? "feita-" : "ceu-") + raiz.chaveFinal) }
        // uma linha por material: acesa quando tem, tracejada quando falta; pulsa durante a forja
        Item {
          id: linhas
          anchors.fill: parent
          Repeater {
            model: raiz.dados && !raiz.fechada ? raiz.lista(raiz.dados.cc) : []
            delegate: Image {
              required property var modelData
              required property int index
              readonly property int n: raiz.lista(raiz.dados.cc).length
              anchors.fill: parent
              visible: n === 3 || n === 4
              source: !visible ? "" : raiz.arte(modelData.ok ? "linha-" + raiz.chaveFinal + "-" + n + "-" + (index + 1) : "falta-" + n + "-" + (index + 1))
            }
          }
          SequentialAnimation on opacity {
            running: barra.rodando; loops: Animation.Infinite
            NumberAnimation { from: 1; to: 0.25; duration: 400 }
            NumberAnimation { from: 0.25; to: 1; duration: 400 }
            onStopped: linhas.opacity = 1
          }
        }
        // a peca escolhida no meio
        Image { x: 138; y: 132; width: 160; height: 160; visible: !raiz.fechada; source: raiz.arte("disco-" + raiz.chaveFinal) }
        Peca { x: 170; y: 158; tam: 96; visible: !raiz.fechada && raiz.escolhida !== null; ic: raiz.escolhida ? Number(raiz.escolhida.d) : 0 }
        TibiaText {
          x: 148; y: 256; width: 140; horizontalAlignment: Text.AlignHCenter
          readonly property int lt: raiz.escolhida ? raiz.tier(raiz.escolhida.n) : 0
          visible: !raiz.fechada && lt > 0
          text: lt > 0 ? "LT " + lt + "  >>  LT " + raiz.tier(raiz.escolhida.dn) : ""
          color: raiz.corFinal; font.bold: true
        }
        TibiaText {
          x: 158; y: 196; width: 120; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
          visible: !!raiz.dados && !raiz.fechada && raiz.escolhida === null
          text: "Falta a peça de Moonsilver"; color: raiz.cinza
        }
        // materiais em volta
        Repeater {
          model: raiz.dados && !raiz.fechada ? raiz.lista(raiz.dados.cc) : []
          delegate: Item {
            id: no
            required property var modelData
            required property int index
            readonly property int n: raiz.lista(raiz.dados.cc).length
            readonly property real ang: -Math.PI / 2 + index * 2 * Math.PI / n + (n === 4 ? Math.PI / 4 : 0)
            x: Math.round(218 + 146 * Math.cos(ang)) - 68
            y: Math.round(212 + 146 * Math.sin(ang)) - 39
            width: 136; height: 104
            Image { x: 29; y: 0; width: 78; height: 78; source: raiz.arte(no.modelData.ok ? "no-ok" : "no-falta") }
            Peca { x: 48; y: 19; tam: 40; ic: Number(no.modelData.ic) || 0 }
            TibiaText { y: 72; width: 136; horizontalAlignment: Text.AlignHCenter; text: raiz.nomeMaterial(no.modelData, 0); color: raiz.dourado }
            TibiaText {
              y: 86; width: 136; horizontalAlignment: Text.AlignHCenter; font.bold: true
              text: raiz.quantoTem(no.modelData) + " / " + no.modelData.q
              color: no.modelData.ok ? raiz.verde : raiz.vermelho
            }
          }
        }
        // as duas pecas prontas
        Repeater {
          model: raiz.dados && raiz.fechada ? raiz.lista(raiz.dados.sl) : []
          delegate: Item {
            id: feita
            required property var modelData
            required property int index
            x: index === 0 ? 28 : 228; y: 152; width: 180; height: 180
            Peca { x: 42; y: 0; tam: 96; ic: Number(feita.modelData.f) || 0 }
            TibiaText {
              y: 146; width: 180; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
              text: Number(feita.modelData.f) > 0 ? feita.modelData.fn : "peça antiga"; color: raiz.branco
            }
          }
        }
        TibiaText {
          y: 9; width: parent.width; horizontalAlignment: Text.AlignHCenter
          text: raiz.dados && raiz.dados.fim.vr !== "" ? "Final: " + raiz.dados.fim.n + "  -  " + raiz.dados.fim.vr : ""
          color: raiz.corFinal; font.bold: true; font.pixelSize: 13
        }
        TibiaText {
          anchors { bottom: parent.bottom; bottomMargin: 11 }
          width: parent.width; horizontalAlignment: Text.AlignHCenter
          text: !raiz.dados ? "" : (raiz.fechada ? "Forja concluída: o elmo e a arma são seus."
            : (raiz.dados.et === "primeira" ? "1ª peça: as três chamas da Rime" : "2ª peça: fragmentos das chamas e poeira estelar"))
          color: raiz.fechada ? raiz.verde : raiz.cinza
        }
      }

      // ------------------------------------------------ acao: Forjar (ou a barra) e o aviso
      Image {
        id: botaoForjar
        x: 216 + 128; y: 434; width: 180; height: 34
        readonly property bool pode: raiz.podeForjar()
        visible: !barra.visible && !raiz.fechada
        source: raiz.arte(pode ? "botao-on" : "botao-off")
        TibiaText {
          anchors.centerIn: parent; text: "Forjar"; font.bold: true; font.pixelSize: 13
          color: !botaoForjar.pode ? "#7c7c7c" : (areaForjar.containsMouse ? "#ffffff" : "#fff6cf")
        }
        Rectangle { anchors.fill: parent; color: "#40000000"; visible: areaForjar.pressed && botaoForjar.pode }
        MouseArea {
          id: areaForjar
          anchors.fill: parent; hoverEnabled: true
          onClicked: if (botaoForjar.pode) raiz.confirmando = true
        }
      }
      // barra da forja: no lugar do botao enquanto as chamas acendem
      Fundo {
        id: barra
        x: 216; y: 434; width: 436; height: 34
        property bool rodando: false
        visible: rodando || raiz.resultado !== null
        Rectangle {
          id: fill
          x: 3; y: 3; height: parent.height - 6
          width: 0
          color: barra.rodando ? raiz.corBarra : (raiz.resultado && raiz.resultado.ok ? "#3f7a2c" : "#7a2c2c")
          NumberAnimation on width { id: enche; running: false; from: 0; to: barra.width - 6; duration: 7500
            onStopped: barra.rodando = false }
        }
        TibiaText {
          anchors.centerIn: parent
          width: parent.width - 16; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
          font.bold: true
          color: "#ffffff"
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
      TibiaText {
        x: 0; y: 478; width: 570; height: 30
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; wrapMode: Text.WordWrap
        visible: !barra.visible && !raiz.fechada
        text: !raiz.dados ? "" : (raiz.dados.r && !raiz.dados.r.ok ? raiz.dados.r.t
          : (String(raiz.dados.bl) !== "" ? raiz.dados.bl
          : (raiz.faltaMaterial() ? (raiz.dados.et === "primeira" ? "Falta uma chama: peça à rainha Naerun no selo." : "Falta material para a segunda peça.")
          : (raiz.sel < 0 ? (raiz.lista(raiz.dados.pc).length > 0 ? "Nenhuma peça da mochila serve para o slot livre." : "Sem peça de moonsilver na mochila.") : ""))))
        color: raiz.vermelho
      }
      TibiaButton {
        x: 652 - 64; y: 484; width: 64; height: 24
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
    width: 560 + 2 * marginsToContent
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
      width: 560
      spacing: 0
      readonly property var pc: raiz.dados && raiz.sel >= 0 ? raiz.lista(raiz.dados.pc)[raiz.sel] : null
      readonly property color corVar: raiz.dados ? raiz.corVariante(raiz.dados.fim.k) : raiz.dourado
      // antes >> depois, no mesmo ceu
      Image {
        width: 560; height: 170
        source: raiz.arte("confirma-" + raiz.chaveFinal)
        Peca { x: 118; y: 52; tam: 64; ic: colConf.pc ? Number(colConf.pc.i) : 0 }
        Peca { x: 362; y: 36; tam: 96; ic: colConf.pc ? Number(colConf.pc.d) : 0 }
      }
      Item {
        width: 560; height: 40
        TibiaText {
          x: 30; y: 6; width: 240; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
          text: colConf.pc ? colConf.pc.n : ""; color: raiz.branco
        }
        TibiaText {
          x: 290; y: 6; width: 240; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
          text: colConf.pc ? colConf.pc.dn : ""; color: colConf.corVar
        }
      }
      // o que a forja gasta
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 8
        Repeater {
          model: raiz.dados ? raiz.lista(raiz.dados.cc) : []
          delegate: Rectangle {
            id: gasto
            required property var modelData
            width: raiz.lista(raiz.dados.cc).length > 3 ? 134 : 160; height: 44
            color: "#70000000"; border.width: 1; border.color: "#30ffffff"
            Peca { x: 6; y: 6; ic: Number(gasto.modelData.ic) || 0 }
            TibiaText { x: 42; y: 7; width: parent.width - 43; elide: Text.ElideRight; text: raiz.nomeMaterial(gasto.modelData, 1); color: raiz.dourado }
            TibiaText { x: 42; y: 22; width: parent.width - 43; elide: Text.ElideRight; text: "gasta " + gasto.modelData.q; color: raiz.cinza }
          }
        }
      }
      Item { width: 1; height: 10 }
      TibiaText {
        x: 14; width: parent.width - 28; height: 32
        horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
        color: "#ff8a6a"
        text: !colConf.pc ? "" : (colConf.pc.s === "elmo" ? "Este será o seu elmo estelar e não pode ser forjado de novo. " : "Esta será a sua arma estelar e não pode ser forjada de novo. ")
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
