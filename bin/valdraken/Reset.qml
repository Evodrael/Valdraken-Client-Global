import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Reset de Personagem em janela no client Global - 10/12/2026 (opcao B, o mesmo desenho do game_reset do OTC).
// Carregado por um Loader no PovTimer.qml (bin/valdraken/).
//
// O servidor (data/scripts/talkactions/player/reset.lua) manda a ModalWindow "Reset de Personagem" (sem linhas;
// botoes Resetar / Fechar) e grava o JSON em valdraken_reset logo antes. Este modulo vigia o dialogPlaceholder,
// pede <loginWebService>?reset=<nome>, esconde a nativa e mostra a dele.
// Resetar: a confirmacao e desenhada AQUI; so depois do "Resetar" dela este modulo responde "Resetar" na nativa.
// O servidor manda entao a ModalWindow "Confirmar reset" (Confirmar / Cancelar), que este modulo esconde e
// responde "Confirmar". Se o reset nao puder ser feito, volta a principal com r = motivo e o JSON e relido.
// Sem resposta (ou JSON que nao bate) a nativa fica, como no client sem o modulo.
//
// JSON v1: rs nx lv lr lvt lrt lf lvok pz rk pr fa vc bk cu b=[{n,a,d}] q=[{k,ic,n,t,p,ok,x}] r={ok,t}
Item {
  id: raiz
  width: 0; height: 0

  property var win: Window.window
  property string base: ""
  property var dados: null
  property bool aberto: false
  property bool confAberta: false       // a confirmacao desenhada aqui
  property var nativo: null
  property var ctrl: null
  property Item placeholder: null
  property var jaVisto: null
  property string jaVistoTexto: ""
  property bool esperando: false        // respondeu "Resetar": espera a "Confirmar reset" (ou a principal com o motivo)
  property bool confirmado: false       // ja respondeu "Confirmar": espera a queda do reset (ou a principal)
  readonly property string titulo: "Reset de Personagem"
  readonly property string tituloConf: "Confirmar reset"
  readonly property color dourado: "#f2d38a"
  readonly property color verde: "#8fd16a"
  readonly property color vermelho: "#ff6a6a"
  readonly property color laranja: "#ff9c6b"
  readonly property color aviso: "#ff8a6a"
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
  function bonus() { return dados ? lista(dados.b) : []; }
  function reqs() { return dados ? lista(dados.q) : []; }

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
    if (!(raiz.janela(item, 4, raiz.titulo) !== null || ((raiz.esperando || raiz.confirmado) && raiz.janela(item, 4, raiz.tituloConf) !== null))) return;
    item.opacity = 0; item.enabled = false;
    raiz.jaVisto = null;
    vigia.restart();
  }

  // o client REAPROVEITA o Item e o controller: a janela fechada so fica invisivel
  function janela(item, fundo, tit) {
    if (!item || fundo > 4) return null;
    var c = item.controller;
    if (c && item.visible !== false && c.dialogTitle === tit && typeof c.dialogText === "string")
      return item;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = janela(filhos[i], fundo + 1, tit);
      if (r) return r;
    }
    return null;
  }

  Timer {
    interval: 200; repeat: true
    running: raiz.placeholder !== null
    onTriggered: {
      // caiu do jogo (o reset desconecta): o titulo perde o " - <nome>" e a janela some na hora
      if (raiz.aberto && raiz.nome().length === 0) { raiz.soltar(null); return; }
      vigia.restart();
    }
  }

  Timer {
    id: vigia
    interval: 40
    onTriggered: {
      // 1) a "Confirmar reset" do servidor, so quando fomos nos que pedimos
      var conf = raiz.janela(raiz.placeholder, 0, raiz.tituloConf);
      if (conf && raiz.esperando && !raiz.confirmado) { raiz.responderConfirmacao(conf); return; }
      if (conf && raiz.confirmado) { conf.opacity = 0; conf.enabled = false; return; }
      // 2) a principal
      var item = raiz.janela(raiz.placeholder, 0, raiz.titulo);
      if (!item) {
        if (raiz.aberto && raiz.nativo && !raiz.esperando) { raiz.aberto = false; raiz.confAberta = false; raiz.nativo = null; raiz.ctrl = null; }
        raiz.jaVisto = null; raiz.jaVistoTexto = "";
        return;
      }
      var c = item.controller;
      if (!raiz.esperando && c === raiz.jaVisto && String(c.dialogText) === raiz.jaVistoTexto) return;
      raiz.jaVisto = c; raiz.jaVistoTexto = String(c.dialogText);
      raiz.carregar(item);
    }
  }

  // ---------------------------------------------------------------- JSON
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
      if (!d || d.v !== 1 || lista(d.q).length === 0 || lista(d.b).length === 0 || raiz.temBotao(c, "Resetar") < 0) { soltar(item); return; }
      raiz.dados = d;
      raiz.ctrl = c;
      raiz.nativo = item;
      raiz.esperando = false;
      raiz.confirmado = false;
      espera.stop();
      raiz.aberto = true;
    };
    x.open("GET", base + "?reset=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }

  // fora do trilho: devolve a nativa e sai da frente
  function soltar(item) {
    devolver(item);
    esperando = false; confirmado = false; espera.stop();
    aberto = false; confAberta = false; nativo = null; ctrl = null;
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
    aberto = false; confAberta = false; nativo = null; ctrl = null;
    if (c && b >= 0) { try { c.answerButtonClicked(b, -1); } catch (e) {} }
  }

  // "Resetar" da confirmacao daqui: responde "Resetar" na principal escondida
  function resetar() {
    var c = ctrl, b = temBotao(c, "Resetar");
    confAberta = false;
    if (!c || b < 0 || esperando || !(dados && dados.pr)) return;
    var item = nativo;
    nativo = null; ctrl = null; jaVisto = null; jaVistoTexto = "";
    esperando = true; confirmado = false;                // a janela do modulo fica; a nativa fecha
    espera.restart();
    try { c.answerButtonClicked(b, -1); } catch (e) { soltar(item); return; }
    devolver(item);                                      // a nativa ja fechou; o Item volta visivel para a proxima
  }

  // a "Confirmar reset" do servidor: esconde e responde "Confirmar" (o jogador ja confirmou aqui)
  function responderConfirmacao(item) {
    var c = item.controller, b = temBotao(c, "Confirmar");
    item.opacity = 0; item.enabled = false;
    if (b < 0) { soltar(item); return; }
    confirmado = true;
    espera.restart();
    try { c.answerButtonClicked(b, -1); } catch (e) { soltar(item); return; }
    devolver(item);
  }

  // sem a janela seguinte em 5 s: sai da frente (depois do reset o jogador cai, e isso tambem fecha aqui)
  Timer {
    id: espera
    interval: 5000
    onTriggered: if (raiz.esperando) raiz.soltar(null)
  }

  // ---------------------------------------------------------------- componentes (pecas do client, como o !imbue)
  function img(k) { return Qt.resolvedUrl("reset/" + k + ".png") }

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

  // caixa preta de valor com a moeda
  component Valor: BorderImage {
    id: vl
    property string texto: ""
    height: 22
    source: raiz.img("valor"); border { left: 2; top: 2; right: 2; bottom: 2 }
    Image { id: mo; width: 12; height: 12; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } source: raiz.img("icon-goldcoin") }
    TibiaText {
      anchors { right: mo.left; rightMargin: 3; verticalCenter: parent.verticalCenter }
      text: vl.texto; color: "#f4f4f4"; font.bold: true
    }
  }

  // botao cinza (button-grey do 15.40)
  component Cinza: BorderImage {
    id: bt
    property bool ativo: true
    property string texto: ""
    property color cor: raiz.cinzaCap
    property color corInativo: "#727272"
    signal clicado()
    source: raiz.img(ma.pressed ? "button-grey-down" : "button-grey-up")
    border { left: 1; top: 1; right: 1; bottom: 1 }
    TibiaText {
      anchors.centerIn: parent; anchors.horizontalCenterOffset: ma.pressed ? 1 : 0; anchors.verticalCenterOffset: ma.pressed ? 1 : 0
      text: bt.texto; font.bold: true; color: bt.ativo ? bt.cor : bt.corInativo
    }
    MouseArea { id: ma; anchors.fill: parent; enabled: bt.ativo; onClicked: bt.clicado() }
  }

  component Marca: Image {
    property bool ok: false
    width: 12; height: 12
    source: raiz.img(ok ? "ok" : "falta")
  }

  // ---------------------------------------------------------------- janela principal
  property bool movido: false
  function centralizar(p) {
    if (!p.parent || movido) return;
    p.x = Math.round((p.parent.width - p.width) / 2);
    p.y = Math.round((p.parent.height - p.height) / 2);
  }

  function textoAviso() {
    var d = dados;
    if (!d) return "";
    if (esperando) return "Resetando...";
    if (d.r && d.r.t) return d.r.t;
    if (d.pr) return "Tudo pronto para o reset #" + d.nx;
    if (d.rk) return "Sem reset com Red Skull";
    var fa = Number(d.fa) || 0;
    if (fa > 0) return fa === 1 ? "Falta 1 requisito" : "Faltam " + fa + " requisitos";
    return "Vá para uma Protection Zone";
  }
  function corAviso() {
    var d = dados;
    if (!d) return cinza;
    if (esperando) return dourado;
    if (d.r && d.r.t) return d.r.ok ? verde : vermelho;
    return d.pr ? verde : vermelho;
  }

  TibiaDialogFrameWithCaption {
    id: painel
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.aberto
    onVisibleChanged: if (visible) { raiz.movido = false; raiz.centralizar(painel); painel.forceActiveFocus() }
    focus: visible && !raiz.confAberta
    Keys.onEscapePressed: (e) => { e.accepted = true; if (!raiz.esperando) raiz.fechar() }
    z: 10000
    caption: "Reset de Personagem"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 608 + 2 * marginsToContent
    height: topMarginToContent + 407 + marginsToContent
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
      width: 608; height: 407

      // ------------------------------------------------ faixa do topo
      Item {
        x: 0; y: 0; width: 608; height: 36
        Moldura { anchors.fill: parent; source: raiz.img("frame") }
        TibiaText {
          anchors { top: parent.top; topMargin: 3; horizontalCenter: parent.horizontalCenter }
          text: raiz.dados ? "Reset #" + raiz.dados.nx : ""; color: raiz.cinzaCap; font.bold: true
        }
        TibiaText {
          anchors { bottom: parent.bottom; bottomMargin: 4; horizontalCenter: parent.horizontalCenter }
          readonly property var d: raiz.dados
          text: !d ? "" : ("Você tem " + d.rs + (Number(d.rs) === 1 ? " reset" : " resets") + "  ·  level exigido " + d.lrt + "  ·  "
                + (d.lvok ? "level atingido" : "faltam " + d.lf + " levels") + (d.pz ? "  ·  em PZ" : "  ·  fora da PZ"))
          color: raiz.cinza
        }
      }

      // ------------------------------------------------ seu personagem (antes >> depois)
      Caixa {
        x: 0; y: 42; width: 250; height: 318
        titulo: "Seu personagem"
        Column {
          x: 5; y: 22; width: 240
          spacing: 3
          Repeater {
            model: raiz.bonus().length
            delegate: Item {
              id: lb
              required property int index
              readonly property var b: raiz.bonus()[index]
              width: 240; height: 26
              Moldura { anchors.fill: parent; source: raiz.img("frame-dark") }
              TibiaText { x: 8; anchors.verticalCenter: parent.verticalCenter; text: lb.b ? lb.b.n : ""; color: raiz.cinza }
              TibiaText {
                id: dep
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                text: lb.b ? lb.b.d : ""; color: raiz.verde; font.bold: true
              }
              TibiaText {
                anchors { right: dep.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                text: lb.b ? lb.b.a + " »" : ""; color: raiz.branco
              }
            }
          }
        }
        TibiaText {
          x: 8; y: 22 + 6 * 26 + 5 * 3 + 8; width: 234
          wrapMode: Text.WordWrap
          text: raiz.dados ? "Valores de " + raiz.dados.vc + ". Do 21º reset em diante os ganhos de dano, defesa, vida e mana caem (cada reset vale uma fração)." : ""
          color: raiz.cinza
        }
      }

      // ------------------------------------------------ requisitos
      Caixa {
        x: 258; y: 42; width: 350; height: 318
        titulo: raiz.dados ? "Requisitos do reset #" + raiz.dados.nx : "Requisitos"

        // level com barra
        Item {
          x: 5; y: 22; width: 340; height: 24
          readonly property var d: raiz.dados
          Moldura { anchors.fill: parent; source: raiz.img("frame-dark") }
          TibiaText { x: 8; anchors.verticalCenter: parent.verticalCenter; text: "Level"; color: raiz.branco }
          Marca { id: mLv; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } ok: !!(parent.d && parent.d.lvok) }
          Rectangle {
            id: trilho
            x: 62; width: mLv.x - 12 - 62; height: 14
            anchors.verticalCenter: parent.verticalCenter
            color: "#0b0b0b"; border.width: 1; border.color: "#3a3a3a"
            readonly property real frac: parent.d ? Math.max(0, Math.min(1, Number(parent.d.lv) / Math.max(1, Number(parent.d.lr)))) : 0
            Rectangle {
              x: 2; y: 2; height: parent.height - 4
              width: Math.floor((parent.width - 4) * trilho.frac)
              color: trilho.parent.d && trilho.parent.d.lvok ? "#4f9a2c" : "#a98632"
            }
            TibiaText {
              anchors.centerIn: parent
              text: trilho.parent.d ? trilho.parent.d.lvt + " / " + trilho.parent.d.lrt : ""; color: "#ffffff"
            }
          }
        }

        Column {
          x: 5; y: 48; width: 340
          spacing: 2
          Repeater {
            model: raiz.reqs().length
            delegate: Item {
              id: lr
              required property int index
              readonly property var q: raiz.reqs()[index]
              width: 340; height: 24
              Moldura { anchors.fill: parent; source: raiz.img("frame-dark") }
              ScalableObjectDisplay {
                x: 5; anchors.verticalCenter: parent.verticalCenter
                width: 20; height: 20
                visible: !!lr.q && (lr.q.k !== "hp" && lr.q.k !== "gold")
                showBackground: false; scaleFactor: 20 / 32; animated: true
                typeid: lr.q && (lr.q.k !== "hp" && lr.q.k !== "gold") ? Number(lr.q.ic) : 0
              }
              Image {
                x: 9; anchors.verticalCenter: parent.verticalCenter
                width: 12; height: 12
                visible: !!lr.q && (lr.q.k === "hp" || lr.q.k === "gold")
                source: raiz.img(lr.q && lr.q.k === "gold" ? "icon-goldcoin" : "hpoints")
              }
              TibiaText { x: 32; anchors.verticalCenter: parent.verticalCenter; text: lr.q ? lr.q.n : ""; color: raiz.branco }
              Marca { id: mk; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } ok: !!(lr.q && lr.q.ok) }
              TibiaText {
                id: prec
                width: 46; x: mk.x - 10 - width
                anchors.verticalCenter: parent.verticalCenter
                text: lr.q ? lr.q.p : ""; color: raiz.dourado
              }
              TibiaText {
                id: barraTxt
                width: 8; x: prec.x - 4 - width
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: "/"; color: raiz.cinza
              }
              TibiaText {
                width: 60; x: barraTxt.x - 4 - width
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                text: lr.q ? lr.q.t : ""; color: lr.q && lr.q.ok ? raiz.verde : raiz.vermelho
              }
              MouseArea {
                id: dica; anchors.fill: parent; hoverEnabled: true
              }
              TibiaText {
                visible: dica.containsMouse && !!lr.q
                z: 5
                anchors { right: parent.right; rightMargin: 30; verticalCenter: parent.verticalCenter }
                text: lr.q ? lr.q.x : ""
                color: raiz.cinzaCap
                Rectangle { anchors.fill: parent; anchors.margins: -3; z: -1; color: "#f0101010"; border.color: "#60ffffff" }
              }
            }
          }
        }
      }

      // ------------------------------------------------ rodape: banco, aviso, resetar, fechar
      Valor {
        x: 0; y: 407 - 22; width: 150
        texto: raiz.dados ? "Banco: " + raiz.dados.bk : ""
      }
      TibiaText {
        x: 158; y: 407 - 26; width: 608 - 158 - 64 - 6 - 170 - 8; height: 26
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; wrapMode: Text.WordWrap
        text: raiz.textoAviso(); color: raiz.corAviso()
      }
      Cinza {
        x: 608 - 64 - 6 - 170; y: 407 - 26; width: 170; height: 26
        texto: "Resetar personagem"; cor: raiz.dourado; corInativo: "#7a6a4a"
        ativo: !!(raiz.dados && raiz.dados.pr) && !raiz.esperando
        onClicado: raiz.confAberta = true
      }
      Cinza {
        x: 608 - 64; y: 407 - 26; width: 64; height: 26
        texto: "Fechar"
        ativo: !raiz.esperando
        onClicado: raiz.fechar()
      }
    }

    // ------------------------------------------------ confirmacao (por cima, centralizada); Enter = Cancelar
    Rectangle {
      anchors.fill: parent
      visible: raiz.confAberta
      color: "#a0000000"
      MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    }
    TibiaDialogFrameWithCaption {
      id: conf
      visible: raiz.confAberta
      z: 2
      caption: "Confirmar reset"
      source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
      width: 348 + 2 * marginsToContent
      height: topMarginToContent + 217 + marginsToContent
      x: Math.round((painel.width - width) / 2)
      y: Math.round((painel.height - height) / 2)
      focus: visible
      onVisibleChanged: if (visible) forceActiveFocus()
      Keys.onReturnPressed: (e) => { e.accepted = true; raiz.confAberta = false }
      Keys.onEnterPressed: (e) => { e.accepted = true; raiz.confAberta = false }
      Keys.onEscapePressed: (e) => { e.accepted = true; raiz.confAberta = false }

      Item {
        x: conf.marginsToContent; y: conf.topMarginToContent
        width: 348; height: 217
        readonly property var d: raiz.dados
        readonly property var b: raiz.bonus()
        TibiaText {
          y: 0; width: parent.width; horizontalAlignment: Text.AlignHCenter
          text: parent.d ? "Reset " + parent.d.rs + " » " + parent.d.nx : ""; color: raiz.laranja; font.bold: true
        }
        TibiaText {
          y: 20; width: parent.width; horizontalAlignment: Text.AlignHCenter
          text: parent.b.length > 2 ? "Dano " + parent.b[1].a + " » " + parent.b[1].d + "  ·  Defesa " + parent.b[2].a + " » " + parent.b[2].d : ""
          color: raiz.cinza
        }
        Item {
          y: 42; width: parent.width; height: 76
          Moldura { anchors.fill: parent; source: raiz.img("frame-dark") }
          TibiaText {
            x: 10; y: 6; width: parent.width - 18
            wrapMode: Text.WordWrap
            text: "Ao confirmar:\n- você volta para o level 9\n- tudo que está equipado vai para a inbox\n- vai para o templo e é desconectado"
            color: raiz.aviso
          }
        }
        TibiaText {
          y: 124; width: parent.width; height: 30
          horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
          text: parent.d ? "Cobra " + parent.d.cu + " (mochila primeiro, depois o stash)." : ""
          color: raiz.cinza
        }
        Cinza {
          x: parent.width / 2 - 5 - 100; y: 217 - 26; width: 100; height: 26
          texto: "Resetar"
          onClicado: raiz.resetar()
        }
        Cinza {
          x: parent.width / 2 + 5; y: 217 - 26; width: 100; height: 26
          texto: "Cancelar"; cor: raiz.dourado
          onClicado: raiz.confAberta = false
        }
      }
    }
  }
}
