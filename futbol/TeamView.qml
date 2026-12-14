import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Ficha de un equipo ambientada en sus colores: emblema grande, estadio
// con foto, frase y cántico (con voz sintetizada), plantilla, noticias,
// partidos e historia (entrenadores y jugadores históricos).
Item {
    id: root

    property var team: null
    property bool active: false
    property var reminders: null

    property var payload: null
    property bool loading: false
    property string errorText: ""
    property string chantMsg: ""
    property string teamTab: "resumen"
    property string loadedKey: ""

    signal backRequested()
    signal openMatch(var m)

    property color bg: "#0d0f13"
    property color card: "#14171d"
    property color line: Qt.rgba(1, 1, 1, 0.07)
    property color pill: Qt.rgba(1, 1, 1, 0.08)
    property color pillBorder: Qt.rgba(1, 1, 1, 0.13)
    property color hover: Qt.rgba(1, 1, 1, 0.03)
    property color dim: "#8b93a7"
    property color text: "#f2f4f8"
    property color accent: "#3ddc84"
    property color live: "#ff4d5e"

    readonly property var tabsModel: [
        { key: "resumen", label: "Resumen" },
        { key: "plantilla", label: "Plantilla" },
        { key: "noticias", label: "Noticias" },
        { key: "partidos", label: "Partidos" },
        { key: "historia", label: "Historia" }
    ]

    property var cmd: [
        "python3", Quickshell.shellDir + "/scripts/team.py",
        team ? String(team.slug || "") : "",
        team ? String(team.id || "") : "",
        team ? String(team.name || "") : "",
        team ? String(team.league || team.group || "") : ""
    ]

    // ── datos del equipo (payload o, mientras carga, la fila de la lista) ──
    function tInfo(): var {
        if (payload && payload.team)
            return payload.team;
        return team;
    }
    function tName(): string {
        var t = tInfo();
        return t ? (t.name || "") : "";
    }
    function tLogo(): string {
        var t = tInfo();
        return t ? (t.logo || "") : "";
    }
    function colOf(s, fb): color {
        if (!s)
            return fb;
        var h = String(s).replace("#", "");
        if (h === "000000" || h === "ffffff" || h.length !== 6)
            return fb;
        var n = parseInt(h, 16);
        if (isNaN(n))
            return fb;
        return Qt.rgba(((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255, 1);
    }
    function darken(c, f): color {
        return Qt.rgba(c.r * f, c.g * f, c.b * f, 1);
    }
    readonly property color primary: colOf(tInfo() ? tInfo().color : "", "#46506e")
    readonly property color secondary: colOf(tInfo() ? tInfo().alternateColor : "", primary)

    function txt(v): string {
        return v ? String(v) : "";
    }
    function cantico(): string {
        return (payload && payload.cantico) ? payload.cantico : "";
    }
    function chantPlaying(): bool {
        return chantProc.running || audioProc.running;
    }
    function stopChant(): void {
        chantProc.running = false;
        audioProc.running = false;
    }
    function toggleChant(): void {
        if (root.chantPlaying()) {
            root.stopChant();
            return;
        }
        var au = (payload && payload.canticoAudio) ? String(payload.canticoAudio) : "";
        if (au.length > 0) {
            audioProc.command = ["bash", Quickshell.shellDir + "/scripts/chant_play.sh", au];
            audioProc.running = true;
            return;
        }
        var txt = cantico();
        if (txt.length === 0)
            return;
        chantProc.command = ["espeak-ng", "-v", "es", "-s", "100", "-p", "35", txt];
        chantProc.running = true;
    }
    function saveChantUrl(): void {
        if (!team || chantSaveProc.running)
            return;
        root.stopChant();
        chantMsg = "Guardando…";
        chantSaveProc.command = [
            "python3", Quickshell.shellDir + "/scripts/set_chant_url.py",
            String(team.slug || ""), String(team.id || ""), root.tName(),
            urlInput.text.trim()
        ];
        chantSaveProc.running = true;
    }
    function handleChantSave(text): void {
        var ok = false;
        try {
            var d = JSON.parse(text);
            ok = d && d.ok === true;
        } catch (e) {
            ok = false;
        }
        if (ok) {
            chantMsg = urlInput.text.trim().length > 0
                       ? "✓ Link guardado. Descargando audio la primera vez…" : "✓ Link quitado";
            payload = null;
            load();
        } else {
            chantMsg = "No se pudo guardar el link";
        }
    }

    function timeOf(iso): string {
        var d = new Date(iso);
        return isNaN(d.getTime()) ? "--:--" : Qt.formatDateTime(d, "HH:mm");
    }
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
    function timeAgo(iso): string {
        var d = new Date(iso);
        if (isNaN(d.getTime()))
            return "";
        var mins = Math.round((Date.now() - d.getTime()) / 60000);
        if (mins < 1)
            return "ahora";
        if (mins < 60)
            return "hace " + mins + " min";
        var h = Math.round(mins / 60);
        if (h < 24)
            return "hace " + h + " h";
        var days = Math.round(h / 24);
        if (days === 1)
            return "ayer";
        return "hace " + days + " días";
    }
    function isReminder(m): bool {
        return reminders ? reminders.has(m) : false;
    }
    function toggleReminder(m): void {
        if (reminders)
            reminders.toggle(m);
    }

    function keyOfTeam(): string {
        return team ? (String(team.slug || "") + "/" + String(team.id || "")) : "";
    }

    function load(): void {
        if (!active || !team || proc.running)
            return;
        if (!payload)
            loading = true;
        errorText = "";
        proc.running = true;
    }

    function handle(text): void {
        loading = false;
        if (!text || text.length === 0) {
            errorText = "sin respuesta";
            return;
        }
        var d = null;
        try {
            d = JSON.parse(text);
        } catch (e) {
            errorText = "respuesta inválida";
            return;
        }
        if (!d || !d.ok) {
            errorText = (d && d.error) ? d.error : "no se pudo cargar el equipo";
            return;
        }
        // respuesta de otro equipo (cambio rápido): descartar y recargar
        if (d.team && team && String(d.team.id) !== String(team.id || "")) {
            load();
            return;
        }
        payload = d;
        loadedKey = keyOfTeam();
        var src = d.canticoAudioSource ? String(d.canticoAudioSource) : "";
        if (src.indexOf("http") === 0)
            urlInput.text = src;
        chantMsg = "";
    }

    onActiveChanged: {
        if (active && team) {
            teamTab = "resumen";
            load();
        } else if (!active) {
            root.stopChant();
        }
    }
    onTeamChanged: {
        if (active && team) {
            payload = null;
            errorText = "";
            teamTab = "resumen";
            root.stopChant();
            load();
        }
    }
    Component.onCompleted: {
        if (active && team)
            load();
    }

    Process {
        id: proc
        command: root.cmd
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.handle(text)
        }
    }

    Process {
        id: chantProc
        running: false
    }

    Process {
        id: audioProc
        running: false
    }

    Process {
        id: chantSaveProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.handleChantSave(text)
        }
    }

    // filas de datos (resumen)
    readonly property var infoRows: {
        var p = payload;
        var out = [];
        if (!p || !p.team)
            return out;
        var t = p.team;
        function add(k, v) {
            if (v && String(v).length > 0)
                out.push({ k: k, v: String(v) });
        }
        add("Apodo", t.nickname);
        add("Estadio", t.venue);
        add(t.isNational ? "Sede" : "Ciudad", t.isNational ? t.country : ((t.city || "") + (t.country ? ", " + t.country : "")));
        add("Récord", t.record);
        add("En la tabla", t.standing);
        add("Temporada", t.season);
        add(t.isNational ? "Confederación" : "Competición", t.group);
        add("Entrenador actual", p.coachNow);
        return out;
    }

    // plantilla agrupada por posición
    function playerGroups(): var {
        if (!payload || !payload.players)
            return [];
        var labels = ["Arquero", "Defensor", "Mediocampista", "Delantero", "Otro"];
        var all = payload.players;
        var out = [];
        for (var i = 0; i < labels.length; i++) {
            var arr = [];
            for (var j = 0; j < all.length; j++) {
                if ((all[j].pos || "Otro") === labels[i])
                    arr.push(all[j]);
            }
            if (arr.length > 0)
                out.push({ pos: labels[i], players: arr });
        }
        return out;
    }

    // partidos con cabeceras Recientes / Próximos
    readonly property var schedRows: {
        var p = payload;
        var tmp = root.teamTab;
        var out = [];
        if (!p || !p.schedule)
            return out;
        var now = Date.now();
        var past = [];
        var future = [];
        for (var i = 0; i < p.schedule.length; i++) {
            var m = p.schedule[i];
            var t = new Date(m.date).getTime();
            if (!isNaN(t) && t < now - 10800000)
                past.push(m);
            else
                future.push(m);
        }
        if (past.length > 0) {
            out.push({ kind: "header", label: "Últimos resultados" });
            for (var a = 0; a < past.length; a++)
                out.push({ kind: "match", m: past[a] });
        }
        if (future.length > 0) {
            out.push({ kind: "header", label: "Próximos partidos" });
            for (var b = 0; b < future.length; b++)
                out.push({ kind: "match", m: future[b] });
        }
        return out;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ── barra volver ──
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 42

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 18
                spacing: 8

                Rectangle {
                    width: 28
                    height: 28
                    radius: 14
                    color: backHover.containsMouse ? root.pill : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "←"
                        color: root.dim
                        font.pixelSize: 16
                    }
                    HoverHandler { id: backHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.backRequested() }
                }
                Text {
                    text: (root.tInfo() && root.tInfo().isNational) ? "Selección" : "Equipo"
                    color: root.dim
                    font.family: "Inter"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    width: 28
                    height: 28
                    radius: 14
                    color: refreshHover.containsMouse ? root.pill : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "↻"
                        color: root.dim
                        font.pixelSize: 16
                    }
                    HoverHandler { id: refreshHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.load() }
                }
            }
        }

        // ── hero ambientado en los colores del equipo ──
        Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.preferredHeight: 150
            radius: 16
            clip: true
            border.width: 1
            border.color: root.line
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: root.darken(root.primary, 0.85) }
                GradientStop { position: 0.55; color: root.darken(root.primary, 0.45) }
                GradientStop { position: 1.0; color: root.darken(root.secondary, 0.35) }
            }

            // franjas de colores del equipo abajo
            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 0
                spacing: 0
                Rectangle { Layout.fillWidth: true; height: 5; color: root.primary }
                Rectangle { Layout.fillWidth: true; height: 5; color: root.secondary }
                Rectangle { Layout.fillWidth: true; height: 5; color: root.darken(root.primary, 0.5) }
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 16

                Rectangle {
                    width: 92
                    height: 92
                    radius: 46
                    color: Qt.rgba(1, 1, 1, 0.12)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.25)
                    Image {
                        anchors.fill: parent
                        anchors.margins: 9
                        source: root.tLogo()
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        visible: status === Image.Ready
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: root.tLogo().length === 0
                        text: root.tInfo() ? (root.tInfo().abbr || "") : ""
                        color: root.text
                        font.family: "Inter"
                        font.pixelSize: 20
                        font.weight: Font.Bold
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Text {
                        Layout.fillWidth: true
                        text: root.tName()
                        color: "#ffffff"
                        font.family: "Inter"
                        font.pixelSize: 24
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                    Text {
                        visible: root.payload && root.payload.frase && root.payload.frase.length > 0
                        Layout.fillWidth: true
                        text: root.payload ? ("“" + root.payload.frase + "”") : ""
                        color: Qt.rgba(1, 1, 1, 0.75)
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.italic: true
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                    RowLayout {
                        spacing: 6
                        Rectangle {
                            visible: root.txt(root.tInfo() ? root.tInfo().abbr : "").length > 0 && root.txt(root.tInfo() ? root.tInfo().abbr : "").length <= 5
                            implicitWidth: abbrChip.implicitWidth + 16
                            implicitHeight: 22
                            radius: 11
                            color: Qt.rgba(0, 0, 0, 0.30)
                            Text {
                                id: abbrChip
                                anchors.centerIn: parent
                                text: root.tInfo() ? (root.tInfo().abbr || "") : ""
                                color: "#ffffff"
                                font.family: "Inter"
                                font.pixelSize: 11
                                font.weight: Font.Bold
                            }
                        }
                        Rectangle {
                            visible: root.txt(root.tInfo() ? (root.tInfo().league || root.tInfo().group) : "").length > 0
                            implicitWidth: grpChip.implicitWidth + 16
                            implicitHeight: 22
                            radius: 11
                            color: Qt.rgba(0, 0, 0, 0.30)
                            Text {
                                id: grpChip
                                anchors.centerIn: parent
                                text: root.tInfo() ? (root.tInfo().league || root.tInfo().group || "") : ""
                                color: "#ffffff"
                                font.family: "Inter"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                        }
                        Text {
                            visible: root.txt(root.tInfo() ? root.tInfo().standing : "").length > 0
                            text: root.tInfo() ? (root.tInfo().standing || "") : ""
                            color: Qt.rgba(1, 1, 1, 0.8)
                            font.family: "Inter"
                            font.pixelSize: 11
                        }
                    }
                }
            }
        }

        // ── pestañas internas ──
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.topMargin: 10
            Layout.bottomMargin: 10
            spacing: 8
            Repeater {
                model: root.tabsModel
                delegate: Rectangle {
                    required property var modelData
                    implicitWidth: tTxt.implicitWidth + 24
                    implicitHeight: 30
                    radius: 15
                    color: root.teamTab === modelData.key ? root.darken(root.primary, 0.9) : "transparent"
                    border.width: 1
                    border.color: root.teamTab === modelData.key ? Qt.rgba(1, 1, 1, 0.25) : "transparent"
                    Text {
                        id: tTxt
                        anchors.centerIn: parent
                        text: modelData.label
                        color: root.teamTab === modelData.key ? "#ffffff" : root.dim
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: root.teamTab === modelData.key ? Font.DemiBold : Font.Normal
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.teamTab = modelData.key
                    }
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // ── RESUMEN ──
            Flickable {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 2
                anchors.bottomMargin: 14
                visible: root.teamTab === "resumen"
                clip: true
                contentHeight: resumenCol.implicitHeight + 4
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: resumenCol
                    width: parent.width
                    spacing: 12

                    // estadio con foto
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 190
                        radius: 14
                        clip: true
                        color: root.darken(root.primary, 0.4)
                        border.width: 1
                        border.color: root.line
                        visible: root.txt(root.tInfo() ? root.tInfo().venue : "").length > 0

                        Image {
                            anchors.fill: parent
                            source: root.tInfo() ? (root.tInfo().stadiumImage || "") : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            visible: status === Image.Ready
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: !root.tInfo() || !root.tInfo().stadiumImage
                            text: "🏟️"
                            font.pixelSize: 52
                        }
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 64
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: "transparent" }
                                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.72) }
                            }
                        }
                        ColumnLayout {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 12
                            spacing: 1
                            Text {
                                text: root.tInfo() ? (root.tInfo().venue || "") : ""
                                color: "#ffffff"
                                font.family: "Inter"
                                font.pixelSize: 15
                                font.weight: Font.Bold
                            }
                            Text {
                                visible: root.tInfo() && ((root.tInfo().city || "") + (root.tInfo().country || "")).length > 0
                                text: root.tInfo() ? (((root.tInfo().city || "") + (root.tInfo().country ? ", " + root.tInfo().country : ""))) : ""
                                color: Qt.rgba(1, 1, 1, 0.75)
                                font.family: "Inter"
                                font.pixelSize: 11
                            }
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 8
                            visible: root.txt(root.tInfo() ? root.tInfo().stadiumImage : "").length > 0
                            text: "Foto: Wikipedia / Wikimedia Commons"
                            color: Qt.rgba(1, 1, 1, 0.55)
                            font.family: "Inter"
                            font.pixelSize: 8
                        }
                        TapHandler {
                            enabled: root.txt(root.tInfo() ? root.tInfo().stadiumSource : "").length > 0
                            onTapped: {
                                if (root.tInfo() && root.tInfo().stadiumSource)
                                    Qt.openUrlExternally(root.tInfo().stadiumSource);
                            }
                        }
                    }

                    // datos
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: datosCol.implicitHeight + 20
                        visible: root.infoRows.length > 0
                        radius: 14
                        color: root.card
                        border.width: 1
                        border.color: root.line

                        ColumnLayout {
                            id: datosCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            spacing: 6
                            Repeater {
                                model: root.infoRows
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 10
                                    Text {
                                        Layout.preferredWidth: 130
                                        text: modelData.k
                                        color: "#5d6579"
                                        font.family: "Inter"
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.v
                                        color: root.text
                                        font.family: "Inter"
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }
                                }
                            }
                        }
                    }

                    // frase
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: fraseCol.implicitHeight + 24
                        visible: root.payload && root.payload.frase && root.payload.frase.length > 0
                        radius: 14
                        color: Qt.rgba(root.primary.r, root.primary.g, root.primary.b, 0.16)
                        border.width: 1
                        border.color: Qt.rgba(root.primary.r, root.primary.g, root.primary.b, 0.45)

                        ColumnLayout {
                            id: fraseCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            spacing: 4
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "LA FRASE"
                                color: "#5d6579"
                                font.family: "Inter"
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                font.letterSpacing: 1.5
                            }
                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: root.payload ? ("“" + (root.payload.frase || "") + "”") : ""
                                color: root.text
                                font.family: "Inter"
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                font.italic: true
                                wrapMode: Text.WordWrap
                            }
                        }
                    }

                    // cántico con sonido
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: canticoCol.implicitHeight + 24
                        visible: root.payload && root.payload.cantico && root.payload.cantico.length > 0
                        radius: 14
                        color: root.card
                        border.width: 1
                        border.color: root.line

                        ColumnLayout {
                            id: canticoCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            spacing: 6
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "🎵 EL CÁNTICO"
                                color: "#5d6579"
                                font.family: "Inter"
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                font.letterSpacing: 1.5
                            }
                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: root.payload ? (root.payload.cantico || "") : ""
                                color: root.text
                                font.family: "Inter"
                                font.pixelSize: 12
                                wrapMode: Text.WordWrap
                            }
                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 8
                                Rectangle {
                                    implicitWidth: chantTxt.implicitWidth + 22
                                    implicitHeight: 32
                                    radius: 16
                                    color: root.chantPlaying() ? "#ff4d5e" : root.darken(root.primary, 0.9)
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.2)
                                    Text {
                                        id: chantTxt
                                        anchors.centerIn: parent
                                        text: root.chantPlaying() ? "⏹ Detener"
                                              : (root.payload && root.payload.canticoAudio ? "▶ Escuchar cántico (audio real)" : "▶ Escuchar cántico")
                                        color: "#ffffff"
                                        font.family: "Inter"
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: root.toggleChant() }
                                }
                                Text {
                                    text: (root.payload && root.payload.canticoAudio)
                                          ? "audio real (mpv)"
                                          : "voz sintetizada (espeak-ng, en español)"
                                    color: "#5d6579"
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                visible: root.payload && root.payload.canticoAudioSource
                                         && String(root.payload.canticoAudioSource).length > 0
                                text: root.payload ? ("Fuente: " + (root.payload.canticoAudioSource || "")) : ""
                                color: "#5d6579"
                                font.family: "Inter"
                                font.pixelSize: 9
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                            // link de YouTube/MP3 del usuario para este equipo
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                implicitHeight: 32
                                radius: 16
                                color: Qt.rgba(1, 1, 1, 0.05)
                                border.width: 1
                                border.color: root.line
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 6
                                    spacing: 6
                                    Text { text: "🔗"; font.pixelSize: 11 }
                                    TextInput {
                                        id: urlInput
                                        Layout.fillWidth: true
                                        color: root.text
                                        font.family: "Inter"
                                        font.pixelSize: 11
                                        clip: true
                                        selectByMouse: true
                                        Text {
                                            visible: urlInput.text.length === 0
                                            text: "Pega un link de YouTube o MP3 para este cántico…"
                                            color: "#5d6579"
                                            font.family: "Inter"
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Rectangle {
                                    implicitWidth: saveChantTxt.implicitWidth + 20
                                    implicitHeight: 28
                                    radius: 14
                                    color: root.darken(root.primary, 0.9)
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.2)
                                    Text {
                                        id: saveChantTxt
                                        anchors.centerIn: parent
                                        text: "Guardar link"
                                        color: "#ffffff"
                                        font.family: "Inter"
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: root.saveChantUrl() }
                                }
                                Rectangle {
                                    visible: root.payload && root.payload.canticoAudioSource
                                             && String(root.payload.canticoAudioSource).indexOf("http") === 0
                                    implicitWidth: removeChantTxt.implicitWidth + 20
                                    implicitHeight: 28
                                    radius: 14
                                    color: "transparent"
                                    border.width: 1
                                    border.color: root.line
                                    Text {
                                        id: removeChantTxt
                                        anchors.centerIn: parent
                                        text: "✕ Quitar link"
                                        color: root.dim
                                        font.family: "Inter"
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                    TapHandler {
                                        onTapped: {
                                            urlInput.text = "";
                                            root.saveChantUrl();
                                        }
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    visible: root.chantMsg.length > 0
                                    text: root.chantMsg
                                    color: root.accent
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }
                                Text {
                                    visible: root.chantMsg.length === 0
                                    text: "YouTube/MP3: se descarga sola vez (yt-dlp) y queda en caché"
                                    color: "#5d6579"
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                }
                            }
                        }
                    }

                    // colores del equipo
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 74
                        visible: root.payload && root.payload.team
                                 && ((root.payload.team.color || "").length === 6 || (root.payload.team.alternateColor || "").length === 6)
                        radius: 14
                        color: root.card
                        border.width: 1
                        border.color: root.line

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 14
                            ColumnLayout {
                                spacing: 3
                                Rectangle {
                                    width: 64
                                    height: 34
                                    radius: 8
                                    color: root.primary
                                    border.width: 1
                                    border.color: root.line
                                }
                                Text {
                                    text: root.payload && root.payload.team ? ("#" + (root.payload.team.color || "").toUpperCase()) : ""
                                    color: root.dim
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                }
                            }
                            ColumnLayout {
                                spacing: 3
                                Rectangle {
                                    width: 64
                                    height: 34
                                    radius: 8
                                    color: root.secondary
                                    border.width: 1
                                    border.color: root.line
                                }
                                Text {
                                    text: root.payload && root.payload.team ? ("#" + (root.payload.team.alternateColor || "").toUpperCase()) : ""
                                    color: root.dim
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "Colores del equipo"
                                color: root.dim
                                font.family: "Inter"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }

            // ── PLANTILLA ──
            ListView {
                id: squadList
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 2
                anchors.bottomMargin: 14
                visible: root.teamTab === "plantilla"
                clip: true
                model: root.playerGroups()
                boundsBehavior: Flickable.StopAtBounds

                delegate: ColumnLayout {
                    required property var modelData
                    width: squadList.width
                    spacing: 2

                    Text {
                        Layout.topMargin: 8
                        text: modelData.pos + " · " + modelData.players.length
                        color: "#cfd5e2"
                        font.family: "Inter"
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        font.letterSpacing: 0.5
                    }
                    Repeater {
                        model: modelData.players
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 10
                            Text {
                                Layout.preferredWidth: 34
                                horizontalAlignment: Text.AlignRight
                                text: modelData.num
                                color: "#5d6579"
                                font.family: "Inter"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData.name
                                color: root.text
                                font.family: "Inter"
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                            Text {
                                visible: modelData.age !== "" && modelData.age !== undefined
                                text: modelData.age ? (modelData.age + " años") : ""
                                color: "#5d6579"
                                font.family: "Inter"
                                font.pixelSize: 10
                            }
                        }
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                visible: root.teamTab === "plantilla" && root.payload && root.playerGroups().length === 0
                text: "Sin plantilla disponible"
                color: root.dim
                font.family: "Inter"
                font.pixelSize: 12
            }

            // ── NOTICIAS ──
            ListView {
                id: newsList
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 2
                anchors.bottomMargin: 14
                visible: root.teamTab === "noticias"
                clip: true
                spacing: 6
                model: (root.payload && root.payload.news) ? root.payload.news : []
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: newsCard
                    required property var modelData
                    width: newsList.width
                    height: 86
                    radius: 10
                    color: newsHover.containsMouse ? Qt.rgba(1, 1, 1, 0.055) : Qt.rgba(1, 1, 1, 0.025)
                    border.width: 1
                    border.color: root.line

                    HoverHandler { id: newsHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            if (newsCard.modelData.link.length > 0)
                                Qt.openUrlExternally(newsCard.modelData.link);
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 9

                        Rectangle {
                            visible: newsCard.modelData.image.length > 0
                            Layout.preferredWidth: 118
                            Layout.preferredHeight: 68
                            radius: 7
                            clip: true
                            color: Qt.rgba(1, 1, 1, 0.05)
                            Image {
                                anchors.fill: parent
                                source: newsCard.modelData.image
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                visible: status === Image.Ready
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 3
                            Text {
                                Layout.fillWidth: true
                                text: newsCard.modelData.headline
                                color: root.text
                                font.family: "Inter"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: text.length > 0
                                text: newsCard.modelData.description
                                color: root.dim
                                font.family: "Inter"
                                font.pixelSize: 9
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            Item { Layout.fillHeight: true }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text {
                                    text: newsCard.modelData.source
                                    color: "#5d6579"
                                    font.family: "Inter"
                                    font.pixelSize: 8
                                    font.weight: Font.DemiBold
                                }
                                Text { text: "·"; color: "#3f4655"; font.pixelSize: 8 }
                                Text {
                                    text: root.timeAgo(newsCard.modelData.published)
                                    color: "#5d6579"
                                    font.family: "Inter"
                                    font.pixelSize: 8
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    visible: newsCard.modelData.link.length > 0
                                    text: "Leer en ESPN ↗"
                                    color: "#7f9fd0"
                                    font.family: "Inter"
                                    font.pixelSize: 8
                                }
                            }
                        }
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                visible: root.teamTab === "noticias" && root.payload
                         && (!root.payload.news || root.payload.news.length === 0)
                text: "Sin noticias de este equipo"
                color: root.dim
                font.family: "Inter"
                font.pixelSize: 12
            }

            // ── PARTIDOS ──
            ListView {
                id: schedList
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                topMargin: 4
                bottomMargin: 14
                visible: root.teamTab === "partidos"
                clip: true
                model: root.schedRows
                spacing: 0
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: srow
                    required property var modelData
                    width: ListView.view ? ListView.view.width : 0
                    height: modelData.kind === "header" ? 36 : 54

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        visible: srow.modelData.kind === "header"
                        text: srow.modelData.kind === "header" ? srow.modelData.label : ""
                        color: root.darken(root.primary, 1.6)
                        font.family: "Inter"
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        font.letterSpacing: 0.5
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.topMargin: 1
                        anchors.bottomMargin: 1
                        visible: srow.modelData.kind === "match"
                        radius: 12
                        color: sHover.containsMouse ? root.hover : "transparent"

                        HoverHandler { id: sHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: function (point) {
                                if (srow.modelData.kind !== "match")
                                    return;
                                if (point.position.x > srow.width - 72)
                                    return;
                                root.openMatch(srow.modelData.m);
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 0
                                spacing: 9
                                Rectangle {
                                    width: 26
                                    height: 26
                                    radius: 13
                                    color: Qt.rgba(1, 1, 1, 0.06)
                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        source: srow.modelData.kind === "match" ? srow.modelData.m.home.logo : ""
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                        visible: status === Image.Ready
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: srow.modelData.kind === "match" ? srow.modelData.m.home.short : ""
                                    color: root.text
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }
                            }

                            ColumnLayout {
                                Layout.preferredWidth: 92
                                spacing: 1
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: {
                                        if (srow.modelData.kind !== "match") return "";
                                        var m = srow.modelData.m;
                                        if (m.state === "pre") return root.timeOf(m.date);
                                        return (m.homeScore !== "" && m.homeScore !== undefined ? m.homeScore : "0")
                                               + " - " + (m.awayScore !== "" && m.awayScore !== undefined ? m.awayScore : "0");
                                    }
                                    color: srow.modelData.kind === "match" && srow.modelData.m.state === "post" ? "#a9b1c4" : root.text
                                    font.family: "Inter"
                                    font.pixelSize: 16
                                    font.weight: Font.Bold
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: {
                                        if (srow.modelData.kind !== "match") return "";
                                        var mm = srow.modelData.m;
                                        if (mm.state === "in") return mm.detail || "EN VIVO";
                                        if (mm.state === "post") return "Final";
                                        return root.dayOf(mm.date);
                                    }
                                    color: srow.modelData.kind === "match" && srow.modelData.m.state === "in" ? root.live : "#6c7488"
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 0
                                spacing: 9
                                layoutDirection: Qt.RightToLeft
                                Rectangle {
                                    width: 26
                                    height: 26
                                    radius: 13
                                    color: Qt.rgba(1, 1, 1, 0.06)
                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        source: srow.modelData.kind === "match" ? srow.modelData.m.away.logo : ""
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                        visible: status === Image.Ready
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    text: srow.modelData.kind === "match" ? srow.modelData.m.away.short : ""
                                    color: root.text
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    elide: Text.ElideLeft
                                    maximumLineCount: 1
                                }
                            }

                            Rectangle {
                                visible: srow.modelData.kind === "match" && srow.modelData.m.state === "pre"
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 26
                                radius: 13
                                color: root.isReminder(srow.modelData.m)
                                       ? Qt.rgba(0.24, 0.86, 0.52, 0.16)
                                       : (sBellHover.containsMouse ? root.pill : "transparent")
                                Text {
                                    anchors.centerIn: parent
                                    text: root.isReminder(srow.modelData.m) ? "🔔" : "🔕"
                                    font.pixelSize: 12
                                    opacity: root.isReminder(srow.modelData.m) ? 1.0 : 0.5
                                }
                                HoverHandler { id: sBellHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: root.toggleReminder(srow.modelData.m) }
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
            Text {
                anchors.centerIn: parent
                visible: root.teamTab === "partidos" && root.payload && root.schedRows.length === 0
                text: "Sin partidos recientes ni próximos"
                color: root.dim
                font.family: "Inter"
                font.pixelSize: 12
            }

            // ── HISTORIA ──
            Flickable {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 2
                anchors.bottomMargin: 14
                visible: root.teamTab === "historia"
                clip: true
                contentHeight: histCol.implicitHeight + 4
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: histCol
                    width: parent.width
                    spacing: 12

                    Text {
                        text: "Entrenadores históricos"
                        color: "#cfd5e2"
                        font.family: "Inter"
                        font.pixelSize: 13
                        font.weight: Font.Bold
                    }
                    Text {
                        visible: !root.payload || !root.payload.coachesHist || root.payload.coachesHist.length === 0
                        text: "La fuente no incluye entrenadores históricos de este equipo."
                        color: root.dim
                        font.family: "Inter"
                        font.pixelSize: 11
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Repeater {
                        model: (root.payload && root.payload.coachesHist) ? root.payload.coachesHist : []
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 10
                            Text { text: "🧢"; font.pixelSize: 13 }
                            Text {
                                text: modelData
                                color: root.text
                                font.family: "Inter"
                                font.pixelSize: 13
                                font.weight: Font.Medium
                            }
                        }
                    }

                    Text {
                        Layout.topMargin: 6
                        text: "Jugadores históricos"
                        color: "#cfd5e2"
                        font.family: "Inter"
                        font.pixelSize: 13
                        font.weight: Font.Bold
                    }
                    Text {
                        visible: !root.payload || !root.payload.playersHist || root.payload.playersHist.length === 0
                        text: "La fuente no incluye jugadores históricos de este equipo."
                        color: root.dim
                        font.family: "Inter"
                        font.pixelSize: 11
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Repeater {
                        model: (root.payload && root.payload.playersHist) ? root.payload.playersHist : []
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 10
                            Rectangle {
                                width: 6
                                height: 20
                                radius: 3
                                color: root.primary
                            }
                            Text {
                                text: modelData
                                color: root.text
                                font.family: "Inter"
                                font.pixelSize: 13
                                font.weight: Font.Medium
                            }
                        }
                    }

                    Text {
                        Layout.topMargin: 6
                        text: "Destacados esta temporada"
                        color: "#cfd5e2"
                        font.family: "Inter"
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        visible: root.payload && root.payload.leaders && root.payload.leaders.length > 0
                    }
                    Repeater {
                        model: (root.payload && root.payload.leaders) ? root.payload.leaders : []
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 10
                            Text {
                                Layout.fillWidth: true
                                text: modelData.name
                                color: root.text
                                font.family: "Inter"
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                            Text {
                                text: modelData.category + " · " + modelData.detail
                                color: "#5d6579"
                                font.family: "Inter"
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }
                    }
                }
            }

            // cargando / error
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 6
                visible: root.loading && !root.payload
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Cargando equipo…"
                    color: root.dim
                    font.family: "Inter"
                    font.pixelSize: 13
                }
            }
            Text {
                anchors.centerIn: parent
                width: parent.width - 80
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: !root.loading && !root.payload && root.errorText.length > 0
                text: "No pude cargar el equipo\n" + root.errorText
                color: "#ff8087"
                font.family: "Inter"
                font.pixelSize: 12
            }
        }
    }
}
