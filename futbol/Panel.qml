import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Panel flotante de marcadores.
Item {
    id: root

    property bool open: false
    property var scores: null
    property var selected: null
    property var reminders: null
    property var leagueSel: null
    property var teamSel: null

    function openTeam(t): void {
        if (!t)
            return;
        selected = null;
        leagueSel = null;
        teamSel = t;
    }

    function leagueBySlug(slug): var {
        if (!scores || !scores.leagues)
            return null;
        for (var i = 0; i < scores.leagues.length; i++) {
            if (scores.leagues[i].slug === slug)
                return scores.leagues[i];
        }
        return null;
    }
    function openLeague(L): void {
        if (!L)
            return;
        selected = null;
        leagueSel = L;
    }
    function openLeagueBySlug(slug): void {
        openLeague(leagueBySlug(slug));
    }

    function isReminder(m): bool {
        return reminders ? reminders.has(m) : false;
    }
    function toggleReminder(m): void {
        if (reminders)
            reminders.toggle(m);
    }
    function toggleReminderById(id): void {
        if (!scores || !scores.matches)
            return;
        for (var i = 0; i < scores.matches.length; i++) {
            if (String(scores.matches[i].id) === String(id)) {
                toggleReminder(scores.matches[i]);
                return;
            }
        }
    }

    function openDetail(m): void {
        if (!m)
            return;
        selected = m;
    }
    function openDetailAt(i): void {
        if (scores && scores.matches && i >= 0 && i < scores.matches.length)
            openDetail(scores.matches[i]);
    }
    function openDetailById(id): void {
        if (!scores || !scores.matches)
            return;
        for (var i = 0; i < scores.matches.length; i++) {
            if (String(scores.matches[i].id) === String(id)) {
                openDetail(scores.matches[i]);
                return;
            }
        }
    }
    function testGoal(): void {
        if (detailView.active)
            detailView.testGoal();
    }
    function setDetailTab(k): void {
        if (detailView.active)
            detailView.detailTab = k;
    }
    onOpenChanged: {
        if (!open) {
            selected = null;
            leagueSel = null;
            teamSel = null;
        }
    }

    // Pantalla donde se muestra: la de la ventana activa si se puede saber,
    // si no la primera que reporte Quickshell.
    property var targetScreen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    property bool pendingOpen: false

    signal closeRequested()
    signal readyToShow()

    // Pregunta a KWin por la salida activa antes de abrir (funciona en Plasma;
    // en otros compositores falla y se usa targetScreen tal cual).
    function requestOpen(): void {
        pendingOpen = true;
        if (!screenProbe.running)
            screenProbe.running = true;
    }

    Process {
        id: screenProbe
        command: ["qdbus6", "org.kde.KWin", "/KWin", "org.kde.KWin.activeOutputName"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var name = text.trim();
                if (name.length === 0)
                    return;
                for (var i = 0; i < Quickshell.screens.length; i++) {
                    if (Quickshell.screens[i].name === name) {
                        root.targetScreen = Quickshell.screens[i];
                        return;
                    }
                }
            }
        }
        onExited: {
            if (root.pendingOpen) {
                root.pendingOpen = false;
                root.readyToShow();
            }
        }
    }

    property string tab: "todo"          // todo | vivo | clubes | selecciones
    property color bg: "#0d0f13"
    property color card: "#14171d"
    property color line: Qt.rgba(1, 1, 1, 0.07)
    property color pill: Qt.rgba(1, 1, 1, 0.08)
    property color pillBorder: Qt.rgba(1, 1, 1, 0.13)
    property color hover: Qt.rgba(1, 1, 1, 0.03)
    property color logoBg: Qt.rgba(1, 1, 1, 0.06)
    property color shadow: Qt.rgba(0, 0, 0, 0.45)
    property color text: "#f2f4f8"
    property color dim: "#8b93a7"
    property color accent: "#3ddc84"
    property color live: "#ff4d5e"

    function timeOf(iso): string {
        var d = new Date(iso);
        return isNaN(d.getTime()) ? "--:--" : Qt.formatDateTime(d, "HH:mm");
    }

    // ── tema por competición (Data.compThemes) ──
    function compTheme(slug): var {
        if (scores && scores.compThemes && slug && scores.compThemes[slug])
            return scores.compThemes[slug];
        return null;
    }
    function colOf(s, fb): color {
        if (!s)
            return fb;
        var h = String(s).replace("#", "");
        if (h.length !== 6)
            return fb;
        var n = parseInt(h, 16);
        if (isNaN(n))
            return fb;
        return Qt.rgba(((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255, 1);
    }
    function compAccent(slug): color {
        var t = compTheme(slug);
        return t ? colOf(t.accent, "#cfd5e2") : "#cfd5e2";
    }
    function compPrimary(slug): color {
        var t = compTheme(slug);
        return t ? colOf(t.primary, "#39415a") : "#39415a";
    }
    function compLogo(slug): string {
        var t = compTheme(slug);
        return t ? (t.logo || "") : "";
    }

    // "Hoy", "Mañana" o "jue 8 dic" para partidos que no son de hoy
    function dayOf(iso): string {
        var d = new Date(iso);
        if (isNaN(d.getTime()))
            return "";
        var n = new Date();
        var d0 = new Date(n.getFullYear(), n.getMonth(), n.getDate());
        var dm = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        var days = Math.round((dm - d0) / 86400000);
        if (days === 0)
            return "Hoy";
        if (days === 1)
            return "Mañana";
        var dias = ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"];
        return dias[d.getDay()] + " " + d.getDate() + " " + ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"][d.getMonth()];
    }

    // filas planas: cabeceras de competición + partidos
    readonly property var rows: {
        var t = tab;
        var ms = (scores && scores.matches) ? scores.matches : [];
        var out = [];
        if (!scores)
            return out;

        var pick = [];
        for (var i = 0; i < ms.length; i++) {
            var m = ms[i];
            if (t === "vivo" && m.state !== "in")
                continue;
            if (t === "clubes" && m.group !== "clubes")
                continue;
            if (t === "selecciones" && m.group !== "selecciones")
                continue;
            pick.push(m);
        }

        for (var k = 0; k < scores.leagues.length; k++) {
            var L = scores.leagues[k];
            var group = pick.filter(function (x) { return x.slug === L.slug; });
            if (group.length === 0)
                continue;
            var live = group.filter(function (x) { return x.state === "in"; }).length;
            out.push({ kind: "header", title: L.name, count: group.length, live: live, slug: L.slug });
            for (var j = 0; j < group.length; j++)
                out.push({ kind: "match", m: group[j] });
        }
        return out;
    }

    readonly property var tabsModel: [
        { key: "todo", label: "Todo" },
        { key: "vivo", label: "En vivo" },
        { key: "clubes", label: "Clubes" },
        { key: "selecciones", label: "Selecciones" },
        { key: "tablas", label: "Tablas" },
        { key: "equipos", label: "Equipos" }
    ]

    PanelWindow {
        id: win
        visible: root.open
        screen: root.targetScreen
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "futbol"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        // fondo: clic para cerrar
        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: 0.55
            MouseArea {
                anchors.fill: parent
                onClicked: root.closeRequested()
            }
        }

        Rectangle {
            id: sheet
            anchors.centerIn: parent
            width: Math.min(880, parent.width - 80)
            height: Math.min(780, parent.height - 80)
            radius: 22
            color: root.bg
            border.width: 1
            border.color: root.line
            clip: true

            // sombra suave
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: root.shadow
                z: -1
                anchors.margins: -1
            }

            Keys.onEscapePressed: {
                if (root.selected !== null)
                    root.selected = null;
                else if (root.teamSel !== null)
                    root.teamSel = null;
                else if (root.leagueSel !== null)
                    root.leagueSel = null;
                else
                    root.closeRequested();
            }
            focus: true

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // ── cabecera ───────────────────────────────────────────────
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.selected === null && root.leagueSel === null && root.teamSel === null ? 74 : 0
                    visible: root.selected === null && root.leagueSel === null && root.teamSel === null

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 24
                        anchors.rightMargin: 22
                        spacing: 12

                        Text {
                            text: "⚽"
                            font.pixelSize: 24
                        }
                        ColumnLayout {
                            spacing: 1
                            Text {
                                text: "FÚTBOL"
                                color: root.text
                                font.family: "Inter"
                                font.pixelSize: 19
                                font.weight: Font.Bold
                                font.letterSpacing: 2.2
                            }
                            Text {
                                text: scores && scores.updatedAt ? "Actualizado " + scores.updatedAt
                                                             : "Cargando marcadores…"
                                color: root.dim
                                font.family: "Inter"
                                font.pixelSize: 11
                            }
                        }

                        Item { Layout.fillWidth: true }

                        // chip EN VIVO
                        Rectangle {
                            visible: (scores ? scores.liveCount : 0) > 0
                            implicitWidth: liveRow.implicitWidth + 22
                            implicitHeight: 26
                            radius: 13
                            color: Qt.rgba(1, 0.3, 0.37, 0.14)
                            border.width: 1
                            border.color: Qt.rgba(1, 0.3, 0.37, 0.35)

                            RowLayout {
                                id: liveRow
                                anchors.centerIn: parent
                                spacing: 6
                                Rectangle {
                                    width: 7
                                    height: 7
                                    radius: 4
                                    color: root.live
                                    SequentialAnimation on opacity {
                                        loops: Animation.Infinite
                                        NumberAnimation { to: 0.25; duration: 750; easing.type: Easing.InOutQuad }
                                        NumberAnimation { to: 1; duration: 750; easing.type: Easing.InOutQuad }
                                    }
                                }
                                Text {
                                    text: (scores ? scores.liveCount : 0) + " en vivo"
                                    color: root.live
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }
                            }
                        }

                        // chip Perú
                        Rectangle {
                            visible: scores && scores.peruMatch
                            implicitWidth: peruRow.implicitWidth + 22
                            implicitHeight: 26
                            radius: 13
                            color: Qt.rgba(0.85, 0.06, 0.14, 0.18)
                            border.width: 1
                            border.color: Qt.rgba(0.85, 0.06, 0.14, 0.5)
                            RowLayout {
                                id: peruRow
                                anchors.centerIn: parent
                                spacing: 6
                                Text { text: "🇵🇪"; font.pixelSize: 12 }
                                Text {
                                    text: scores && scores.peruMatch
                                          ? "Perú · " + (scores.peruMatch.state === "in"
                                             ? (scores.peruMatch.detail || "en vivo")
                                             : root.dayOf(scores.peruMatch.date) + " " + root.timeOf(scores.peruMatch.date))
                                          : ""
                                    color: "#ff8087"
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }
                            }
                        }
                    }
                }

                // ── pestañas ───────────────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 24
                    Layout.rightMargin: 24
                    Layout.bottomMargin: 10
                    spacing: 8
                    visible: root.selected === null && root.leagueSel === null && root.teamSel === null
                    Repeater {
                        model: root.tabsModel
                        delegate: Rectangle {
                            required property var modelData
                            implicitWidth: tabText.implicitWidth + 26
                            implicitHeight: 30
                            radius: 15
                            color: root.tab === modelData.key ? root.pill : "transparent"
                            border.width: 1
                            border.color: root.tab === modelData.key ? root.pillBorder : "transparent"
                            Text {
                                id: tabText
                                anchors.centerIn: parent
                                text: modelData.label
                                color: root.tab === modelData.key ? root.text : root.dim
                                font.family: "Inter"
                                font.pixelSize: 12
                                font.weight: root.tab === modelData.key ? Font.DemiBold : Font.Normal
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.tab = modelData.key
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        visible: root.reminders && root.reminders.count > 0
                        implicitWidth: remChip.implicitWidth + 16
                        implicitHeight: 22
                        radius: 11
                        color: Qt.rgba(0.24, 0.86, 0.52, 0.12)
                        border.width: 1
                        border.color: Qt.rgba(0.24, 0.86, 0.52, 0.3)
                        RowLayout {
                            id: remChip
                            anchors.centerIn: parent
                            spacing: 4
                            Text { text: "🔔"; font.pixelSize: 10 }
                            Text {
                                text: root.reminders ? root.reminders.count : 0
                                color: root.accent
                                font.family: "Inter"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                    Text {
                        text: "Super+F · Esc"
                        color: "#586074"
                        font.family: "Inter"
                        font.pixelSize: 10
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: root.line
                    visible: root.selected === null && root.leagueSel === null && root.teamSel === null
                }

                // ── lista ──────────────────────────────────────────────────
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.selected === null && root.leagueSel === null && root.teamSel === null && root.tab !== "tablas" && root.tab !== "equipos"

                    ListView {
                        id: list
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        topMargin: 6
                        bottomMargin: 14
                        clip: true
                        model: root.rows
                        spacing: 0
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Item {
                            id: rowItem
                            required property var modelData
                            width: ListView.view ? ListView.view.width : 0
                            height: modelData.kind === "header" ? 40 : 62

                            // ── cabecera de competición ──
                            Item {
                                anchors.fill: parent
                                visible: rowItem.modelData.kind === "header"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 8
                                    Rectangle {
                                        width: 24
                                        height: 24
                                        radius: 12
                                        color: Qt.rgba(root.compPrimary(rowItem.modelData.slug).r,
                                                      root.compPrimary(rowItem.modelData.slug).g,
                                                      root.compPrimary(rowItem.modelData.slug).b, 0.22)
                                        border.width: 1
                                        border.color: Qt.rgba(root.compAccent(rowItem.modelData.slug).r,
                                                              root.compAccent(rowItem.modelData.slug).g,
                                                              root.compAccent(rowItem.modelData.slug).b, 0.45)
                                        Image {
                                            anchors.fill: parent
                                            anchors.margins: 4
                                            source: root.compLogo(rowItem.modelData.slug)
                                            fillMode: Image.PreserveAspectFit
                                            asynchronous: true
                                            visible: status === Image.Ready
                                        }
                                    }
                                    Text {
                                        text: rowItem.modelData.kind === "header" ? rowItem.modelData.title : ""
                                        color: root.compAccent(rowItem.modelData.slug)
                                        font.family: "Inter"
                                        font.pixelSize: 12
                                        font.weight: Font.Bold
                                        font.letterSpacing: 0.6
                                    }
                                    Rectangle {
                                        visible: rowItem.modelData.kind === "header" && rowItem.modelData.live > 0
                                        width: 6
                                        height: 6
                                        radius: 3
                                        color: root.live
                                    }
                                    Item { Layout.fillWidth: true }
                                    Rectangle {
                                        implicitWidth: verTxt.implicitWidth + 16
                                        implicitHeight: 22
                                        radius: 11
                                        color: verHover.containsMouse ? root.pill : "transparent"
                                        border.width: 1
                                        border.color: verHover.containsMouse ? root.pillBorder : root.line
                                        Text {
                                            id: verTxt
                                            anchors.centerIn: parent
                                            text: "Ver fechas ›"
                                            color: "#9fb2d8"
                                            font.family: "Inter"
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                        }
                                        HoverHandler { id: verHover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler {
                                            onTapped: root.openLeagueBySlug(rowItem.modelData.slug)
                                        }
                                    }
                                    Text {
                                        text: rowItem.modelData.kind !== "header" ? "" : (rowItem.modelData.count + (rowItem.modelData.count === 1 ? " partido" : " partidos"))
                                        color: "#5d6579"
                                        font.family: "Inter"
                                        font.pixelSize: 10
                                    }
                                }
                            }

                            // ── partido ──
                            Rectangle {
                                anchors.fill: parent
                                anchors.topMargin: 1
                                anchors.bottomMargin: 1
                                visible: rowItem.modelData.kind === "match"
                                radius: 12
                                color: rowItem.modelData.kind === "match" && rowItem.modelData.m.isPeru
                                       ? Qt.rgba(0.85, 0.06, 0.14, 0.10)
                                       : (hover.containsMouse ? root.hover : "transparent")
                                border.width: rowItem.modelData.kind === "match" && rowItem.modelData.m.isPeru ? 1 : 0
                                border.color: Qt.rgba(0.85, 0.06, 0.14, 0.35)

                                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    onTapped: function (point) {
                                        if (rowItem.modelData.kind !== "match")
                                            return;
                                        // la campana tiene su propio botón
                                        if (point.position.x > rowItem.width - 62)
                                            return;
                                        root.openDetail(rowItem.modelData.m);
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 10

                                    // local
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        spacing: 9
                                        Rectangle {
                                            width: 26
                                            height: 26
                                            radius: 13
                                            color: root.logoBg
                                            Image {
                                                anchors.fill: parent
                                                anchors.margins: 2
                                                source: rowItem.modelData.kind === "match" ? rowItem.modelData.m.home.logo : ""
                                                fillMode: Image.PreserveAspectFit
                                                asynchronous: true
                                                visible: status === Image.Ready
                                            }
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: rowItem.modelData.kind === "match" ? rowItem.modelData.m.home.short : ""
                                            color: root.text
                                            font.family: "Inter"
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }
                                    }

                                    // marcador
                                    ColumnLayout {
                                        Layout.preferredWidth: 86
                                        spacing: 1
                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: {
                                                if (rowItem.modelData.kind !== "match") return "";
                                                var m = rowItem.modelData.m;
                                                if (m.state === "pre") return root.timeOf(m.date);
                                                return m.homeScore + " - " + m.awayScore;
                                            }
                                            color: rowItem.modelData.kind === "match" && rowItem.modelData.m.state === "in"
                                                   ? root.text : (rowItem.modelData.kind === "match" && rowItem.modelData.m.state === "post"
                                                                  ? "#a9b1c4" : root.dim)
                                            font.family: "Inter"
                                            font.pixelSize: 17
                                            font.weight: Font.Bold
                                        }
                                        RowLayout {
                                            Layout.alignment: Qt.AlignHCenter
                                            spacing: 4
                                            Rectangle {
                                                visible: rowItem.modelData.kind === "match" && rowItem.modelData.m.state === "in"
                                                width: 5
                                                height: 5
                                                radius: 3
                                                color: root.live
                                                SequentialAnimation on opacity {
                                                    loops: Animation.Infinite
                                                    NumberAnimation { to: 0.2; duration: 700 }
                                                    NumberAnimation { to: 1; duration: 700 }
                                                }
                                            }
                                            Text {
                                                text: {
                                                    if (rowItem.modelData.kind !== "match") return "";
                                                    var m = rowItem.modelData.m;
                                                    if (m.state === "in") return m.detail || "EN VIVO";
                                                    if (m.state === "post") return "Final";
                                                    return root.dayOf(m.date);
                                                }
                                                color: rowItem.modelData.kind === "match" && rowItem.modelData.m.state === "in"
                                                       ? root.live : "#6c7488"
                                                font.family: "Inter"
                                                font.pixelSize: 9
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                    }

                                    // visitante
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        spacing: 9
                                        layoutDirection: Qt.RightToLeft
                                        Rectangle {
                                            width: 26
                                            height: 26
                                            radius: 13
                                            color: root.logoBg
                                            Image {
                                                anchors.fill: parent
                                                anchors.margins: 2
                                                source: rowItem.modelData.kind === "match" ? rowItem.modelData.m.away.logo : ""
                                                fillMode: Image.PreserveAspectFit
                                                asynchronous: true
                                                visible: status === Image.Ready
                                            }
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignRight
                                            text: rowItem.modelData.kind === "match" ? rowItem.modelData.m.away.short : ""
                                            color: root.text
                                            font.family: "Inter"
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                            elide: Text.ElideLeft
                                            maximumLineCount: 1
                                        }
                                    }

                                    // recordatorio (solo partidos por jugar)
                                    Rectangle {
                                        visible: rowItem.modelData.kind === "match"
                                                 && rowItem.modelData.m.state === "pre"
                                        Layout.preferredWidth: 26
                                        Layout.preferredHeight: 26
                                        radius: 13
                                        color: root.isReminder(rowItem.modelData.m)
                                               ? Qt.rgba(0.24, 0.86, 0.52, 0.16)
                                               : (bellHover.containsMouse ? root.pill : "transparent")
                                        Text {
                                            anchors.centerIn: parent
                                            text: root.isReminder(rowItem.modelData.m) ? "🔔" : "🔕"
                                            font.pixelSize: 12
                                            opacity: root.isReminder(rowItem.modelData.m) ? 1.0 : 0.5
                                        }
                                        HoverHandler { id: bellHover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler {
                                            onTapped: root.toggleReminder(rowItem.modelData.m)
                                        }
                                    }

                                    Text {
                                        text: "›"
                                        color: "#3f4655"
                                        font.pixelSize: 17
                                        Layout.preferredWidth: 8
                                    }
                                }
                            }
                        }
                    }

                    // degradado inferior: insinúa que hay más contenido
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 28
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 1.0; color: root.bg }
                        }
                    }

                    // vacío / cargando
                    Text {
                        anchors.centerIn: parent
                        visible: root.rows.length === 0
                        text: !scores || (!scores.loadedOnce && scores.loading) ? "Cargando marcadores…"
                              : (scores && scores.lastError ? "No pude actualizar (" + scores.lastError + ")" : "No hay partidos en esta categoría")
                        color: root.dim
                        font.family: "Inter"
                        font.pixelSize: 13
                    }
                }

                LeagueView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.selected === null && root.leagueSel !== null && root.teamSel === null
                    active: root.open && root.selected === null && root.leagueSel !== null && root.teamSel === null
                    league: root.leagueSel
                    reminders: root.reminders
                    themes: (root.scores && root.scores.compThemes) ? root.scores.compThemes : ({})
                    onBackRequested: root.leagueSel = null
                    onOpenMatch: function (m) { root.openDetail(m); }
                }

                MatchDetail {
                    id: detailView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.selected !== null
                    active: root.open && root.selected !== null
                    match: root.selected
                    scores: root.scores
                    reminders: root.reminders
                    onBackRequested: root.selected = null
                }

                StandingsView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.selected === null && root.leagueSel === null && root.teamSel === null && root.tab === "tablas"
                    active: root.open && root.selected === null && root.leagueSel === null && root.teamSel === null && root.tab === "tablas"
                    leagues: (root.scores && root.scores.tableLeagues) ? root.scores.tableLeagues : []
                    themes: (root.scores && root.scores.compThemes) ? root.scores.compThemes : ({})
                    onOpenLeague: function (l) { root.openLeague(l); }
                }

                TeamsView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.selected === null && root.leagueSel === null && root.teamSel === null && root.tab === "equipos"
                    active: root.open && root.selected === null && root.leagueSel === null && root.teamSel === null && root.tab === "equipos"
                    onOpenTeam: function (t) { root.openTeam(t); }
                }

                TeamView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.teamSel !== null && root.selected === null
                    active: root.open && root.teamSel !== null && root.selected === null
                    team: root.teamSel
                    reminders: root.reminders
                    onBackRequested: root.teamSel = null
                    onOpenMatch: function (m) { root.openDetail(m); }
                }
            }
        }
    }
}
