import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Bonus ativo de outfit, montaria e mochila no client Global (26/11/2026; vaga de mochila e reforma visual em 08/12/2026).
// Carregado pelo PovTimer.qml (que o Loader do MinimapPanel.qml patcheado carrega de <bin>/valdraken/): um botao "B"
// abre o painel. O botao procura o "E" (modo expert) do painel de combate e se muda para o lado dele, acima do PvP;
// enquanto nao acha (ou com o painel de combate minimizado, que esconde o E) fica no canto do minimapa.
// O servidor e quem decide (data-otservbr-global/scripts/custom/bonus_ativo.lua):
//   leitura: <loginWebService>?bonusativo=<nome> devolve o JSON da tabela valdraken_bonus_ativo (o mesmo do opcode do OTC):
//            o/m/b = listas {k, n, t, l, h} (l = lookType / clientid / itemid; h = possui / esta com o char),
//            ao/am/ab = escolhidos (-1 nunca escolheu, 0 nenhum), eo/em/eb = os que valem agora, tr = montaria
//            travada pela outfit, wo/wm/wb = espera em s, esp = espera entre trocas
//   escrita: o comando "!bonus o<lookType>" / "m<clientid>" / "b<itemid>" vai ao servidor pelo chatController.sendKeyword
//            do proprio client (o Chat tem objectName "chat"); sem ele, o comando fica escrito para o jogador mandar.
//   "!bonus ver" so regrava a tabela (a lista pode ter mudado desde o login).
// Servidor velho (JSON sem "b"): a coluna de mochila fica vazia, o resto funciona.
Item {
  id: raiz
  width: 18; height: 18

  property var win: Window.window
  property string base: ""
  property var dados: null
  property var chatCtl: null
  property bool aberto: false
  property string aviso: ""
  property var libera: ({ o: 0, m: 0, b: 0 })
  property real agora: Date.now() / 1000
  readonly property color dourado: "#f2d38a"
  readonly property color cinza: "#c0c0c0"
  readonly property color descricao: "#a8a8a8"
  readonly property color verde: "#8fd16a"
  readonly property color laranja: "#ff9c6b"

  // O painel fica pendurado no contentItem da janela: sem isto ele continuava aberto por cima da tela de login
  // quando a conexao caia (a tela de jogo so e escondida, nao destruida).
  onVisibleChanged: if (!visible) aberto = false

  // ---------------------------------------------------------------- botao "B" ao lado do "E" do painel de combate
  property Item alvo: null   // o botao "E" (modo expert); volta a null sozinho se o painel for recriado
  property Item casa: null   // o Item do CombatControls que recebe o B (fora dos GridLayouts, para nao entrar no layout)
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

  // posicao de um item dentro de um ancestral (le x, y e parent de cada degrau: a ligacao acompanha o layout)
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

  TibiaButton {
    id: botao
    // 10/12/2026: o botao saiu do painel; o modulo abre pela Central Valdraken (V e favoritos)
    visible: false
    parent: raiz.noCombate ? raiz.casa : raiz
    width: raiz.noCombate ? raiz.alvo.width : 18
    height: raiz.noCombate ? raiz.alvo.height : 18
    x: raiz.noCombate ? raiz.posicao(raiz.alvo, raiz.casa).x + raiz.alvo.width + 2 : 0
    y: raiz.noCombate ? raiz.posicao(raiz.alvo, raiz.casa).y : 0
    text: "B"
    tooltipText: "Bônus ativo de outfit, montaria e mochila"
    checkable: true
    useButtonShouldBeChecked: true
    buttonShouldBeChecked: raiz.aberto
    onClicked: raiz.alternar()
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
        if (!d || !d.o) { raiz.aviso = "Ainda sem dados: entre no jogo de novo."; return; }
        var t = Date.now() / 1000;
        raiz.libera = { o: t + (d.wo || 0), m: t + (d.wm || 0), b: t + (d.wb || 0) };
        raiz.dados = d;
      } catch (e) {
        raiz.aviso = "Resposta inválida do servidor.";
      }
    };
    x.open("GET", base + "?bonusativo=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }

  function alternar() {
    aberto = !aberto;
    if (aberto) {
      aviso = "";
      comando("!bonus ver");
      recarga.restart();
    }
  }

  function ativar(tipo, look) {
    var txt = "!bonus " + tipo + look;
    if (comando(txt)) {
      aviso = "";
    } else {
      aviso = "Mande no chat: " + txt;
    }
    recarga.restart();
  }

  Timer { id: recarga; interval: 900; onTriggered: raiz.carregar() }
  Timer {
    interval: 1000; repeat: true; running: raiz.aberto
    onTriggered: raiz.agora = Date.now() / 1000
  }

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

  // ---------------------------------------------------------------- dados por vaga ("o", "m", "b")
  readonly property var vagas: ({
    o: { nome: "Outfit", nenhuma: "Nenhuma outfit", esc: "ao", vale: "eo" },
    m: { nome: "Montaria", nenhuma: "Nenhuma montaria", esc: "am", vale: "em" },
    b: { nome: "Mochila", nenhuma: "Nenhuma mochila", esc: "ab", vale: "eb" }
  })

  function escolhido(tipo) {
    if (!dados) return -1;
    var v = dados[vagas[tipo].esc];
    return v === undefined ? -1 : v;
  }

  function valeAgora(tipo) {
    if (!dados) return 0;
    return dados[vagas[tipo].vale] || 0;
  }

  function achar(tipo, l) {
    var src = dados ? dados[tipo] : null;
    if (!src) return null;
    for (var i = 0; i < src.length; i++) if (src[i].l === l) return src[i];
    return null;
  }

  // quem possui vem primeiro (12/12/2026: sem a linha "nenhuma"; o "Remover" fica no cartao da vaga)
  function lista(tipo) {
    if (!dados || !dados[tipo]) return [];
    var src = dados[tipo], r = [];
    for (var i = 0; i < src.length; i++) if (src[i].h === 1) r.push(src[i]);
    for (var j = 0; j < src.length; j++) if (src[j].h !== 1) r.push(src[j]);
    return r;
  }

  // dica da linha sob o mouse (o texto completo do bonus + o que acontece ao clicar)
  property Item dicaAlvo: null
  property string dicaTexto: ""
  function dicaLinha(tipo, e, ativa, sem) {
    var t = e.n + "\n" + e.t;
    if (ativa && sem) return t + (tipo === "m" ? "\nSem efeito: a outfit escolhida não permite montaria." : "\nSem efeito: esta mochila não está com você.");
    if (ativa) return t;
    if (e.h !== 1) return t + (tipo === "b" ? "\nCarregue esta mochila (equipada ou dentro da mochila) para ativar."
                                           : "\nVocê ainda não possui esta " + (tipo === "o" ? "outfit." : "montaria."));
    var w = espera(tipo);
    return t + (w > 0 ? "\nPode trocar em " + tempo(w) + "." : "\nClique para ativar.");
  }

  function espera(tipo) {
    return Math.max(0, Math.ceil((libera[tipo] || 0) - agora));
  }

  // "29 min" (arredonda para cima) ou "45 s" abaixo de 1 minuto
  function tempo(s) {
    return s >= 60 ? Math.ceil(s / 60) + " min" : s + " s";
  }

  // a escolha ativa nao vale agora (montaria travada pela outfit, mochila que nao esta com o char)
  function semEfeito(tipo, e) {
    if (!e || e.l === 0 || escolhido(tipo) !== e.l) return false;
    if (tipo === "m") return dados.tr === 1;
    if (tipo === "b") return e.h !== 1;
    return false;
  }

  // faixa de cima: {n: nome, s: estado, c: cor, l: o que desenhar}
  function resumoVaga(tipo) {
    if (!dados) return { n: "", s: "", c: descricao, l: 0 };
    if (!dados[tipo]) return { n: "Indisponível", s: "o servidor ainda não tem esta vaga", c: descricao, l: 0 };
    var w = espera(tipo), trocar = w > 0 ? "troca em " + tempo(w) : "pode trocar";
    var esc = escolhido(tipo), vale = valeAgora(tipo), e;
    if (esc < 0) {
      e = achar(tipo, vale);
      return { n: e ? e.n : "Automática", s: (e ? "automática (vale a usada)" : "nenhuma em uso") + " - " + trocar,
               c: e ? verde : descricao, l: e ? vale : 0 };
    }
    if (esc === 0) return { n: vagas[tipo].nenhuma, s: "sem bônus - " + trocar, c: descricao, l: 0 };
    e = achar(tipo, esc);
    if (semEfeito(tipo, e))
      return { n: e.n, s: tipo === "m" ? "sem efeito: outfit sem montaria" : "sem efeito: não está com você",
               c: laranja, l: esc };
    return { n: e ? e.n : "?", s: "vale agora - " + trocar, c: verde, l: esc };
  }

  function rodape() {
    if (!dados) return aviso.length ? aviso : "Carregando...";
    var p = [];
    if (aviso.length) p.push(aviso);
    p.push("Clique numa linha para ativar. Passe o mouse para ver o bônus completo. Bônus iguais em vagas diferentes somam.");
    p.push("A mochila precisa estar com você (no depot não vale); absorção e imbuement só com ela equipada.");
    p.push("Cada vaga troca a cada " + tempo(dados.esp || 1800) + ". Os bônus por possuir outfits e montarias continuam ativos.");
    return p.join("\n");
  }

  // ---------------------------------------------------------------- figura: outfit/montaria pelo look, mochila pelo item
  component Figura: Item {
    property string tipo: "o"
    property int l: 0
    width: 44; height: 44
    OutfitAppearanceInstanceRenderer {
      anchors.fill: parent
      visible: parent.tipo !== "b" && parent.l > 0
      outfitId: visible ? parent.l : 0
      showNoOutfitImage: false
      shrinkToFit: true
      headColor: "#ffffff"; torsoColor: "#ffffff"; legsColor: "#ffffff"; detailColor: "#ffffff"
    }
    ScalableObjectDisplay {
      anchors.centerIn: parent
      width: 32; height: 32
      visible: parent.tipo === "b" && parent.l > 0
      showBackground: false; scaleFactor: 1; animated: true
      typeid: visible ? parent.l : 0
    }
  }

  // bloco escuro do padrao (fundo #00000070 + moldura 2pixel discreta)
  component Bloco: Item {
    property color borda: "#30ffffff"
    property color fundo: "#70000000"
    Rectangle { anchors.fill: parent; anchors.margins: 1; color: parent.fundo }
    Rectangle { anchors.fill: parent; color: "transparent"; border.color: parent.borda; border.width: 1 }
  }

  // ---------------------------------------------------------------- painel no mesmo arranjo da janela do OTC
  property bool movido: false   // o jogador arrastou o painel: para de recentralizar
  function centralizar() {
    if (!painel.parent || movido) return;
    painel.x = Math.max(0, Math.round((painel.parent.width - painel.width) / 2));
    painel.y = Math.max(0, Math.round((painel.parent.height - painel.height) / 2));
  }

  readonly property int larguraColuna: 300

  TibiaDialogFrameWithCaption {
    id: painel
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.aberto && raiz.visible
    onVisibleChanged: if (visible) { raiz.movido = false; raiz.centralizar() }
    onHeightChanged: raiz.centralizar()
    z: 10000
    caption: "Bônus ativo"
    // os componentes da Cipsoft usam "/images/...": instanciados daqui, o Qt resolveria a partir deste arquivo
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: raiz.larguraColuna * 3 + 24 + marginsToContent * 2
    height: fechar.y + fechar.height + marginsToContent

    // nada atravessa o painel para o mapa
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: (w) => w.accepted = true }

    // arrastar pela barra de titulo, como as janelas do client
    MouseArea {
      anchors { left: parent.left; right: parent.right; top: parent.top }
      height: painel.captionHeight
      drag.target: painel
      onPressed: raiz.movido = true
      drag.minimumX: 0; drag.minimumY: 0
      drag.maximumX: painel.parent ? painel.parent.width - painel.width : 0
      drag.maximumY: painel.parent ? painel.parent.height - painel.height : 0
    }

    TibiaText {
      id: intro
      anchors { left: parent.left; right: parent.right; top: parent.top }
      anchors.leftMargin: painel.marginsToContent; anchors.rightMargin: painel.marginsToContent
      anchors.topMargin: painel.topMarginToContent
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      color: raiz.cinza
      text: "Escolha 1 outfit, 1 montaria e 1 mochila: o bônus de cada uma vale com qualquer visual."
    }

    // faixa: o que cada vaga da agora
    Row {
      id: faixa
      anchors { left: intro.left; top: intro.bottom; topMargin: 8 }
      spacing: 12
      Repeater {
        model: ["o", "m", "b"]
        delegate: Bloco {
          id: vaga
          required property string modelData
          readonly property var r: raiz.resumoVaga(modelData)
          width: raiz.larguraColuna; height: 66
          borda: r.c === raiz.verde && raiz.escolhido(modelData) > 0 ? "#908fd16a" : (r.c === raiz.laranja ? "#90ff9c6b" : "#30ffffff")
          TibiaText {
            id: rotulo
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 4 }
            horizontalAlignment: Text.AlignHCenter
            text: raiz.vagas[vaga.modelData].nome
            color: raiz.espera(vaga.modelData) > 0 ? raiz.descricao : raiz.verde
          }
          Figura {
            x: 6; anchors { bottom: parent.bottom; bottomMargin: 3 }
            width: 40; height: 40
            tipo: vaga.modelData; l: vaga.r.l
          }
          TibiaText {
            id: nomeVaga
            anchors { left: parent.left; right: parent.right; top: rotulo.bottom; leftMargin: 52; rightMargin: 6; topMargin: 5 }
            text: vaga.r.n
            color: raiz.dourado
            elide: Text.ElideRight
          }
          TibiaText {
            anchors { left: nomeVaga.left; right: nomeVaga.right; top: nomeVaga.bottom; topMargin: 3 }
            text: vaga.r.s
            color: vaga.r.c
            elide: Text.ElideRight
          }
          // 12/12/2026: no lugar da linha "Nenhuma ..." do catalogo
          TibiaButton {
            anchors { right: parent.right; top: parent.top; rightMargin: 4; topMargin: 3 }
            width: 58; height: 16
            visible: raiz.dados !== null && raiz.dados[vaga.modelData] !== undefined && raiz.escolhido(vaga.modelData) !== 0
            text: "Remover"
            tooltipText: "Deixa a vaga sem bônus." + (raiz.espera(vaga.modelData) > 0
                ? "\nPode trocar em " + raiz.tempo(raiz.espera(vaga.modelData)) + "."
                : "\nDepois só troca de novo em " + raiz.tempo(raiz.dados ? (raiz.dados.esp || 1800) : 1800) + ".")
            onClicked: raiz.ativar(vaga.modelData, 0)
          }
        }
      }
    }

    Row {
      id: colunas
      anchors { left: intro.left; top: faixa.bottom; topMargin: 8 }
      spacing: 12
      // 12/12/2026 (proposta C): linhas compactas de 36 px; as tres caixas ficam com a altura da coluna mais alta.
      readonly property real alturaLista: {
        var m = 0;
        for (var i = 0; i < children.length; i++) {
          var c = children[i];
          if (c.conteudo !== undefined) m = Math.max(m, c.conteudo);
        }
        return m;
      }
      Repeater {
        model: ["o", "m", "b"]
        delegate: TibiaFrame2PixelUpFilledWithCaption {
          id: caixa
          required property string modelData
          readonly property real conteudo: listaVaga.height
          width: raiz.larguraColuna
          height: captionHeight + 4 + colunas.alturaLista + 5
          caption: raiz.vagas[modelData].nome
          source: "qrc:/images/2pixel-up-frame-borderimage.png"

          Column {
            id: listaVaga
            anchors { left: parent.left; right: parent.right; top: parent.top }
            anchors.leftMargin: 5; anchors.rightMargin: 5; anchors.topMargin: caixa.captionHeight + 4
            spacing: 3
            Repeater {
              model: raiz.lista(caixa.modelData)
              delegate: Bloco {
                id: linha
                required property var modelData
                readonly property var e: modelData
                readonly property string tipo: caixa.modelData
                readonly property bool tem: e.h === 1
                readonly property bool ativa: raiz.escolhido(tipo) === e.l
                readonly property bool sem: raiz.semEfeito(tipo, e)
                readonly property bool clicavel: tem && !ativa
                width: parent.width
                height: 36
                borda: ativa ? (sem ? "#90ff9c6b" : "#b08fd16a") : "#30ffffff"
                fundo: ativa ? (sem ? "#903a1c0c" : "#901c3a10") : (clicavel && maLinha.containsMouse ? "#18ffffff" : "#70000000")

                Item {
                  anchors.fill: parent
                  opacity: linha.tem ? 1 : 0.5

                  Figura {
                    id: previa
                    x: 2; width: 34; height: 34
                    anchors.verticalCenter: parent.verticalCenter
                    tipo: linha.tipo; l: linha.e.l || 0
                  }
                  TibiaText {
                    id: titulo
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 40; rightMargin: 6; topMargin: 4 }
                    text: linha.e.n || ""
                    color: raiz.dourado
                    elide: Text.ElideRight
                  }
                  TibiaText {
                    id: estadoLinha
                    anchors { right: parent.right; top: titulo.bottom; rightMargin: 6; topMargin: 2 }
                    text: linha.ativa ? (linha.sem ? "Sem efeito" : "Ativa") : (linha.tem ? "" : (linha.tipo === "b" ? "Não está" : "Não tem"))
                    color: linha.ativa ? (linha.sem ? raiz.laranja : raiz.verde) : raiz.descricao
                  }
                  TibiaText {
                    id: textoLinha
                    anchors { left: titulo.left; right: estadoLinha.left; top: titulo.bottom; topMargin: 2; rightMargin: 6 }
                    text: (linha.e.c && linha.e.c.length) ? linha.e.c : (linha.e.t || "")
                    color: raiz.verde
                    elide: Text.ElideRight
                  }
                }
                MouseArea {
                  id: maLinha
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: linha.clicavel ? Qt.PointingHandCursor : Qt.ArrowCursor
                  onContainsMouseChanged: {
                    if (containsMouse) { raiz.dicaTexto = raiz.dicaLinha(linha.tipo, linha.e, linha.ativa, linha.sem); raiz.dicaAlvo = linha; }
                    else if (raiz.dicaAlvo === linha) raiz.dicaAlvo = null;
                  }
                  onClicked: if (linha.clicavel) raiz.ativar(linha.tipo, linha.e.l)
                }
              }
            }
          }
        }
      }
    }

    TibiaText {
      id: rodapeTexto
      anchors { left: intro.left; right: intro.right; top: colunas.bottom; topMargin: 6 }
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      color: "#9a9a9a"
      text: raiz.rodape()
    }

    TibiaHorizontalSeparator {
      id: separador
      anchors { left: intro.left; right: intro.right; top: rodapeTexto.bottom; topMargin: 6 }
    }

    TibiaButton {
      id: fechar
      anchors { right: intro.right; top: separador.bottom; topMargin: 8 }
      width: 64
      text: "Fechar"
      onClicked: raiz.aberto = false
    }

    // dica da linha sob o mouse, logo abaixo dela
    TibiaText {
      visible: raiz.dicaAlvo !== null && painel.visible
      z: 100
      width: raiz.larguraColuna - 10
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      text: raiz.dicaTexto
      color: raiz.cinza
      Rectangle { anchors.fill: parent; anchors.margins: -4; color: "#f0101010"; z: -1; border.color: "#606060" }
      x: raiz.dicaAlvo ? raiz.dicaAlvo.mapToItem(painel, 0, 0).x + 5 : 0
      y: raiz.dicaAlvo ? raiz.dicaAlvo.mapToItem(painel, 0, 0).y + raiz.dicaAlvo.height + 6 : 0
    }
  }
}
