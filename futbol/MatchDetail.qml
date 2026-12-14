import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Detalle de un partido: marcador, probabilidades, TV, estadísticas,
// alineaciones y goles. La animación de gol solo vive aquí.
Item {
    id: root

    property var match: null
    property var scores: null
    property var reminders: null
    property bool active: false

    property var payload: null
    property bool loading: false
    property string errorText: ""
    property string game365: ""
    property bool firstLoad: true
    property var knownGoals: ({})
    property string detailTab: "resumen"

    property var roster: null
    property bool rosterLoading: false
    property string rosterError: ""
    property var rosterCmd: []

    property bool goalAnim: false
    property string goalPlayer: ""
    property string goalTeam: ""
    property var lastGoal: null

    property var cmd: []

    signal backRequested()

    // paleta
    property color bg: "#0d0f13"
    property color card: "#14171d"
    property color card2: "#181c23"
    property color line: Qt.rgba(1, 1, 1, 0.07)
    property color pill: Qt.rgba(1, 1, 1, 0.08)
    property color text: "#f2f4f8"
    property color dim: "#8b93a7"
    property color accent: "#3ddc84"
    property color live: "#ff4d5e"
    property color blue: "#6aa7ff"

    readonly property var tabsModel: [
        { key: "resumen", label: "Resumen" },
        { key: "stats", label: "Estadísticas" },
        { key: "once", label: "Alineaciones" },
        { key: "bajas", label: "Bajas" },
        { key: "plantillas", label: "Plantillas" },
        { key: "noticias", label: "Noticias" },
        { key: "goles", label: "Goles" }
    ]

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

    function timeOf(iso): string {
        var d = new Date(iso);
        return isNaN(d.getTime()) ? "--:--" : Qt.formatDateTime(d, "HH:mm");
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

    function home() {
        if (payload && payload.home)
            return payload.home;
        return match ? match.home : null;
    }
    function away() {
        if (payload && payload.away)
            return payload.away;
        return match ? match.away : null;
    }
    function matchState() {
        return (payload && payload.state) ? payload.state : (match ? match.state : "pre");
    }
    function isReminder(): bool {
        return reminders ? reminders.has(match) : false;
    }
    function toggleReminder(): void {
        if (reminders && match)
            reminders.toggle(match);
    }
    // ── tema por competición (Data.compThemes vía scores) ──
    function compTheme(): var {
        if (scores && scores.compThemes && match && match.slug && scores.compThemes[match.slug])
            return scores.compThemes[match.slug];
        return null;
    }
    readonly property var th: root.compTheme()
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
    readonly property color thPrimary: root.colOf(th ? th.primary : "", "#1b2436")
    readonly property color thSecondary: root.colOf(th ? th.secondary : "", "#2a3555")
    readonly property color thAccent: root.colOf(th ? th.accent : "", root.accent)
    function withA(c, a): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }
    function compLogo(): string {
        return th ? (th.logo || "") : "";
    }
    function scoreLine(): string {
        var h = home(), a = away();
        if (!h || !a)
            return "";
        if (matchState() === "pre")
            return timeOf(match ? match.date : new Date().toISOString());
        var hs = (h.score !== undefined && h.score !== null && h.score !== "") ? String(h.score) : "0";
        var as = (a.score !== undefined && a.score !== null && a.score !== "") ? String(a.score) : "0";
        return hs + " - " + as;
    }
    function statusLine(): string {
        if (matchState() === "in") {
            var d = payload && payload.detail ? payload.detail : "";
            if (!d || d === "?")
                d = "EN VIVO";
            return d;
        }
        if (matchState() === "post")
            return "Final";
        return match ? dayOf(match.date) : "";
    }
    function starters(side): var {
        if (!payload || !payload.lineups)
            return [];
        var l = payload.lineups[side];
        return l && l.starters ? l.starters : [];
    }
    function subs(side): var {
        if (!payload || !payload.lineups)
            return [];
        var l = payload.lineups[side];
        return l && l.subs ? l.subs : [];
    }
    function formation(side): string {
        if (!payload || !payload.lineups)
            return "";
        var l = payload.lineups[side];
        return (l && l.formation) ? l.formation : "";
    }
    readonly property var shownEvents: {
        var es = (payload && payload.events) ? payload.events : [];
        if (detailTab === "goles")
            return es.filter(function (e) { return e.type === "goal"; });
        return es;
    }
    function iconOf(t): string {
        if (t === "goal") return "⚽";
        if (t === "yellow") return "🟨";
        if (t === "red") return "🟥";
        if (t === "sub") return "🔁";
        return "•";
    }

    function teamOf(side) {
        return side === "home" ? home() : away();
    }
    function coachName(side): string {
        if (!payload || !payload.coach)
            return "";
        var c = payload.coach[side];
        return (c && c.name) ? c.name : "";
    }
    function missingList(side): var {
        if (!payload || !payload.missing)
            return [];
        var l = payload.missing[side];
        return l ? l : [];
    }
    function rosterName(side): string {
        if (roster && roster[side] && roster[side].name)
            return roster[side].name;
        var t = teamOf(side);
        return t ? (t.short || t.name) : "";
    }
    function rosterCount(side): int {
        if (!roster || !roster[side] || !roster[side].players)
            return 0;
        return roster[side].players.length;
    }
    function rosterGroups(side): var {
        if (!roster || !roster[side] || !roster[side].players)
            return [];
        var labels = ["Arquero", "Defensor", "Mediocampista", "Delantero", "Otro"];
        var all = roster[side].players;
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

    function seed365(): string {
        return (match && match.game365id) ? String(match.game365id) : "";
    }

    function load(): void {
        if (!active || !match)
            return;
        if (!payload)
            loading = true;
        if (game365.length === 0)
            game365 = seed365();
        var c = [
            "python3", Quickshell.shellDir + "/scripts/detail.py",
            String(match.slug), String(match.id),
            match.home.name, match.away.name,
            match.home.abbr, match.away.abbr,
            String(match.date), String(match.state), String(match.league)
        ];
        // el id 365 explícito solo va en refrescos (carga inicial lo
        // resuelve detail.py; así la TV multi-país sí se trae la 1ª vez)
        if (game365.length > 0 && payload)
            c.push(game365);
        cmd = c;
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
            errorText = (d && d.error) ? d.error : "no se pudo cargar";
            return;
        }
        errorText = "";
        var prevTv = (payload && payload.tv) ? payload.tv : [];
        var prevRef = (payload && payload.tvRef) ? payload.tvRef : [];
        if (d.tvCached) {
            d.tv = prevTv;
            d.tvRef = prevRef;
        }
        payload = d;
        if (d.game365id)
            game365 = String(d.game365id);

        // detectar goles nuevos solo mientras esta vista está abierta
        var goals = (d.events || []).filter(function (e) { return e.type === "goal"; });
        var ids = {};
        for (var i = 0; i < goals.length; i++)
            ids[goals[i].id] = true;
        if (!firstLoad) {
            for (var j = goals.length - 1; j >= 0; j--) {
                if (!knownGoals[goals[j].id]) {
                    triggerGoal(goals[j]);
                    break;
                }
            }
        }
        knownGoals = ids;
        firstLoad = false;
    }

    function loadRoster(): void {
        if (!active || !match || rosterLoading)
            return;
        if (roster)
            return;
        rosterLoading = true;
        rosterError = "";
        var hid = (match.home && match.home.id) ? String(match.home.id) : "";
        var aid = (match.away && match.away.id) ? String(match.away.id) : "";
        rosterCmd = [
            "python3", Quickshell.shellDir + "/scripts/roster.py",
            String(match.slug), hid, aid,
            match.home.name, match.away.name
        ];
        rosterProc.running = true;
    }

    function handleRoster(text): void {
        rosterLoading = false;
        if (!text || text.length === 0) {
            rosterError = "sin respuesta";
            return;
        }
        var d = null;
        try {
            d = JSON.parse(text);
        } catch (e) {
            rosterError = "respuesta inválida";
            return;
        }
        if (!d || !d.ok) {
            rosterError = (d && d.error) ? d.error : "no se pudo cargar";
            return;
        }
        roster = d;
        rosterError = "";
    }

    function triggerGoal(g): void {
        lastGoal = g;
        goalPlayer = g.player || "";
        goalTeam = g.teamName || "";
        if (!goalTeam) {
            var t = g.team === "away" ? away() : home();
            goalTeam = t ? t.name : "";
        }
        goalAnim = true;
        goalTimer.restart();
    }

    // prueba manual desde IPC
    function testGoal(): void {
        triggerGoal({ id: "test", player: "Jugador de prueba", team: "home", teamName: home() ? home().name : "Equipo" });
    }

    onActiveChanged: {
        if (active) {
            payload = null;
            errorText = "";
            loading = true;
            firstLoad = true;
            knownGoals = ({});
            goalAnim = false;
            detailTab = "resumen";
            game365 = seed365();
            roster = null;
            rosterError = "";
            rosterLoading = false;
            load();
        } else {
            timer.stop();
        }
    }
    onMatchChanged: {
        if (active) {
            roster = null;
            rosterError = "";
            rosterLoading = false;
            if (detailTab === "plantillas")
                loadRoster();
            payload = null;
            loading = true;
            firstLoad = true;
            knownGoals = ({});
            game365 = seed365();
            load();
        }
    }
    onDetailTabChanged: {
        if (detailTab === "plantillas")
            loadRoster();
    }
    Component.onCompleted: {
        if (active) {
            if (detailTab === "plantillas")
                loadRoster();
            if (!payload && !loading) {
                loading = true;
                load();
            }
        }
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
        id: rosterProc
        command: root.rosterCmd
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.handleRoster(text)
        }
    }

    Timer {
        id: timer
        interval: root.matchState() === "in" ? 20000 : 60000
        repeat: true
        running: root.active
        triggeredOnStart: false
        onTriggered: root.load()
    }

    Timer {
        id: goalTimer
        interval: 5200
        repeat: false
        onTriggered: root.goalAnim = false
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ── barra superior / volver ────────────────────────────────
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
                Image {
                    width: 22
                    height: 22
                    source: root.compLogo()
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    visible: status === Image.Ready
                }
                Text {
                    text: root.match ? root.match.league : ""
                    color: root.thAccent
                    font.family: "Inter"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    visible: root.match && root.matchState() === "pre"
                    implicitWidth: remPill.implicitWidth + 20
                    implicitHeight: 26
                    radius: 13
                    color: root.isReminder() ? Qt.rgba(0.24, 0.86, 0.52, 0.16) : root.pill
                    border.width: 1
                    border.color: root.isReminder() ? Qt.rgba(0.24, 0.86, 0.52, 0.45) : root.line
                    RowLayout {
                        id: remPill
                        anchors.centerIn: parent
                        spacing: 5
                        Text {
                            text: root.isReminder() ? "🔔" : "🔕"
                            font.pixelSize: 11
                        }
                        Text {
                            text: root.isReminder() ? "Recordatorio activo" : "Recordarme 15 min"
                            color: root.isReminder() ? root.accent : root.dim
                            font.family: "Inter"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.toggleReminder() }
                }
                Text {
                    visible: root.matchState() === "post"
                    text: "Finalizado"
                    color: "#6c7488"
                    font.family: "Inter"
                    font.pixelSize: 10
                }
            }
        }

        // ── marcador ───────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.preferredHeight: 116
            radius: 16
            clip: true
            border.width: 1
            border.color: root.withA(root.thAccent, 0.35)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: root.withA(root.thPrimary, 0.55) }
                GradientStop { position: 0.45; color: root.card }
                GradientStop { position: 1.0; color: root.withA(root.thSecondary, 0.40) }
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        width: 46
                        height: 46
                        Rectangle {
                            anchors.fill: parent
                            radius: 23
                            color: Qt.rgba(1, 1, 1, 0.06)
                        }
                        Image {
                            anchors.fill: parent
                            anchors.margins: 3
                            source: root.home() ? root.home().logo : ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            visible: status === Image.Ready
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: !root.home() || !root.home().logo
                            text: root.home() ? (root.home().abbr || "") : ""
                            color: root.dim
                            font.family: "Inter"
                            font.pixelSize: 10
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.home() ? (root.home().short || root.home().name) : ""
                        color: root.text
                        font.family: "Inter"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }

                ColumnLayout {
                    Layout.preferredWidth: 150
                    spacing: 2
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.scoreLine()
                        color: root.text
                        font.family: "Inter"
                        font.pixelSize: root.matchState() === "pre" ? 24 : 32
                        font.weight: Font.Bold
                    }
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        visible: root.matchState() === "in"
                        implicitWidth: liveTxt.implicitWidth + 18
                        implicitHeight: 20
                        radius: 10
                        color: Qt.rgba(1, 0.3, 0.37, 0.14)
                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 5
                            Rectangle {
                                width: 6; height: 6; radius: 3; color: root.live
                                SequentialAnimation on opacity {
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 0.2; duration: 700 }
                                    NumberAnimation { to: 1; duration: 700 }
                                }
                            }
                            Text {
                                id: liveTxt
                                text: root.payload && root.payload.clock ? root.payload.clock : "EN VIVO"
                                color: root.live
                                font.family: "Inter"
                                font.pixelSize: 10
                                font.weight: Font.Bold
                            }
                        }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        visible: root.matchState() === "pre"
                        text: root.statusLine()
                        color: root.dim
                        font.family: "Inter"
                        font.pixelSize: 10
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        width: 46
                        height: 46
                        Rectangle {
                            anchors.fill: parent
                            radius: 23
                            color: Qt.rgba(1, 1, 1, 0.06)
                        }
                        Image {
                            anchors.fill: parent
                            anchors.margins: 3
                            source: root.away() ? root.away().logo : ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            visible: status === Image.Ready
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: !root.away() || !root.away().logo
                            text: root.away() ? (root.away().abbr || "") : ""
                            color: root.dim
                            font.family: "Inter"
                            font.pixelSize: 10
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.away() ? (root.away().short || root.away().name) : ""
                        color: root.text
                        font.family: "Inter"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
            }
        }

        // ── probabilidad + TV ──────────────────────────────────────
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.topMargin: 10
            spacing: 8

            // 1X2
            Rectangle {
                visible: root.payload && root.payload.odds
                Layout.fillWidth: true
                Layout.preferredHeight: 64
                radius: 12
                color: root.card2
                border.width: 1
                border.color: root.line

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Text {
                            text: "PROBABILIDAD"
                            color: root.dim
                            font.family: "Inter"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            font.letterSpacing: 0.8
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            visible: root.payload && root.payload.odds && root.payload.odds.book
                            text: root.payload && root.payload.odds ? root.payload.odds.book : ""
                            color: "#586074"
                            font.family: "Inter"
                            font.pixelSize: 9
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 7
                        clip: true
                        Row {
                            anchors.fill: parent
                            spacing: 2
                            Rectangle {
                                width: Math.max(2, (parent.width - 4) * (root.payload && root.payload.odds ? root.payload.odds.ph : 33) / 100)
                                height: parent.height
                                radius: 3
                                color: root.accent
                            }
                            Rectangle {
                                width: Math.max(2, (parent.width - 4) * (root.payload && root.payload.odds ? root.payload.odds.pd : 33) / 100)
                                height: parent.height
                                radius: 3
                                color: "#7d8496"
                            }
                            Rectangle {
                                width: Math.max(2, (parent.width - 4) * (root.payload && root.payload.odds ? root.payload.odds.pa : 33) / 100)
                                height: parent.height
                                radius: 3
                                color: root.blue
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            text: "Local " + (root.payload && root.payload.odds ? root.payload.odds.ph : 0) + "%"
                            color: root.accent
                            font.family: "Inter"
                            font.pixelSize: 9
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "Empate " + (root.payload && root.payload.odds ? root.payload.odds.pd : 0) + "%"
                            color: "#9aa1b2"
                            font.family: "Inter"
                            font.pixelSize: 9
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "Visitante " + (root.payload && root.payload.odds ? root.payload.odds.pa : 0) + "%"
                            color: root.blue
                            font.family: "Inter"
                            font.pixelSize: 9
                        }
                    }
                }
            }

            // TV
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: tvCol.implicitHeight + 20
                radius: 12
                color: root.card2
                border.width: 1
                border.color: root.line

                Column {
                    id: tvCol
                    x: 10
                    y: 9
                    width: parent.width - 20
                    spacing: 5

                    RowLayout {
                        width: parent.width
                        spacing: 6
                        Text {
                            text: "DÓNDE VERLO"
                            color: root.dim
                            font.family: "Inter"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            font.letterSpacing: 0.8
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "TV por país"
                            color: "#4d5464"
                            font.family: "Inter"
                            font.pixelSize: 8
                        }
                    }

                    Flow {
                        width: parent.width
                        height: childrenRect.height
                        spacing: 5

                        Repeater {
                            model: (root.payload && root.payload.tv) ? root.payload.tv : []
                            delegate: Rectangle {
                                required property var modelData
                                implicitWidth: tvText.implicitWidth + 14
                                implicitHeight: 22
                                radius: 6
                                color: Qt.rgba(0.42, 0.65, 1, 0.14)
                                border.width: 1
                                border.color: Qt.rgba(0.42, 0.65, 1, 0.32)
                                Text {
                                    id: tvText
                                    anchors.centerIn: parent
                                    text: modelData
                                    color: "#a9c8ff"
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                }
                            }
                        }

                        Text {
                            visible: root.payload && root.payload.tvRef && root.payload.tvRef.length > 0
                            text: "Habituales:"
                            color: "#5d6579"
                            font.family: "Inter"
                            font.pixelSize: 9
                        }

                        Repeater {
                            model: (root.payload && root.payload.tvRef) ? root.payload.tvRef : []
                            delegate: Rectangle {
                                required property var modelData
                                implicitWidth: refText.implicitWidth + 12
                                implicitHeight: 20
                                radius: 6
                                color: Qt.rgba(1, 1, 1, 0.05)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.1)
                                Text {
                                    id: refText
                                    anchors.centerIn: parent
                                    text: modelData
                                    color: "#8b93a7"
                                    font.family: "Inter"
                                    font.pixelSize: 8
                                }
                            }
                        }

                        Text {
                            visible: !root.payload || ((!root.payload.tv || root.payload.tv.length === 0)
                                     && (!root.payload.tvRef || root.payload.tvRef.length === 0))
                            text: "Sin transmisión anunciada"
                            color: "#586074"
                            font.family: "Inter"
                            font.pixelSize: 10
                        }
                    }
                }
            }
        }

        // ── pestañas internas ─────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.topMargin: 10
            Layout.bottomMargin: 8
            spacing: 6
            Repeater {
                model: root.tabsModel
                delegate: Rectangle {
                    required property var modelData
                    implicitWidth: dtText.implicitWidth + 22
                    implicitHeight: 26
                    radius: 13
                    color: root.detailTab === modelData.key ? root.withA(root.thPrimary, 0.85) : "transparent"
                    border.width: 1
                    border.color: root.detailTab === modelData.key ? root.withA(root.thAccent, 0.45) : "transparent"
                    Text {
                        id: dtText
                        anchors.centerIn: parent
                        text: modelData.label
                        color: root.detailTab === modelData.key ? "#ffffff" : root.dim
                        font.family: "Inter"
                        font.pixelSize: 10
                        font.weight: root.detailTab === modelData.key ? Font.DemiBold : Font.Normal
                    }
                    TapHandler { onTapped: root.detailTab = modelData.key }
                }
            }
            Item { Layout.fillWidth: true }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: root.line
        }

        // ── contenido ──────────────────────────────────────────────
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // resumen / goles
            ListView {
                id: evList
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 8
                anchors.bottomMargin: 12
                visible: root.detailTab === "resumen" || root.detailTab === "goles"
                clip: true
                spacing: 4
                model: root.shownEvents
                boundsBehavior: Flickable.StopAtBounds

                header: Item {
                    width: evList.width
                    height: root.detailTab === "resumen" && root.payload && root.payload.venue ? 30 : 0
                    visible: height > 0
                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "📍 " + (root.payload && root.payload.venue ? root.payload.venue : "")
                        color: "#6c7488"
                        font.family: "Inter"
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        width: parent.width
                    }
                }

                delegate: Rectangle {
                    id: evRow
                    required property var modelData
                    width: evList.width
                    height: 46
                    radius: 10
                    color: evHover.containsMouse ? Qt.rgba(1, 1, 1, 0.035) : "transparent"

                    HoverHandler { id: evHover }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        Text {
                            Layout.preferredWidth: 34
                            text: evRow.modelData.clock || ""
                            color: "#6c7488"
                            font.family: "Inter"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: root.iconOf(evRow.modelData.type)
                            font.pixelSize: 14
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                text: evRow.modelData.player || evRow.modelData.text || ""
                                color: root.text
                                font.family: "Inter"
                                font.pixelSize: 12
                                font.weight: evRow.modelData.type === "goal" ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: text.length > 0
                                text: evRow.modelData.assist
                                      ? ("Asistencia: " + evRow.modelData.assist)
                                      : (evRow.modelData.type === "sub" ? (evRow.modelData.text || "Cambio") : "")
                                color: "#6c7488"
                                font.family: "Inter"
                                font.pixelSize: 9
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }
                        Text {
                            text: evRow.modelData.teamName || ""
                            color: root.dim
                            font.family: "Inter"
                            font.pixelSize: 10
                            elide: Text.ElideRight
                            Layout.maximumWidth: 140
                        }
                    }
                }
            }

            // estadísticas
            Flickable {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 8
                anchors.bottomMargin: 12
                visible: root.detailTab === "stats"
                clip: true
                contentHeight: statsCol.height
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: statsCol
                    width: parent.width
                    spacing: 2

                    Rectangle {
                        width: parent.width
                        height: 50
                        radius: 10
                        visible: root.coachName("home").length > 0 || root.coachName("away").length > 0
                        color: Qt.rgba(1, 1, 1, 0.035)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Column {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    text: "DIRECTOR TÉCNICO · " + (root.home() ? (root.home().short || root.home().name) : "")
                                    color: "#5d6579"
                                    font.family: "Inter"
                                    font.pixelSize: 8
                                    font.letterSpacing: 0.5
                                    elide: Text.ElideRight
                                    width: parent.width
                                }
                                Text {
                                    text: root.coachName("home").length > 0 ? root.coachName("home") : "—"
                                    color: root.text
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    width: parent.width
                                }
                            }

                            Rectangle {
                                width: 1
                                height: 28
                                color: root.line
                            }

                            Column {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    text: "DIRECTOR TÉCNICO · " + (root.away() ? (root.away().short || root.away().name) : "")
                                    color: "#5d6579"
                                    font.family: "Inter"
                                    font.pixelSize: 8
                                    font.letterSpacing: 0.5
                                    elide: Text.ElideRight
                                    width: parent.width
                                }
                                Text {
                                    text: root.coachName("away").length > 0 ? root.coachName("away") : "—"
                                    color: root.text
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    width: parent.width
                                }
                            }
                        }
                    }

                    Repeater {
                        model: (root.payload && root.payload.stats) ? root.payload.stats : []
                        delegate: Item {
                            required property var modelData
                            width: statsCol.width
                            height: 48

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 5

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text {
                                        text: modelData.home
                                        color: root.text
                                        font.family: "Inter"
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        Layout.preferredWidth: 56
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        text: modelData.label
                                        color: root.dim
                                        font.family: "Inter"
                                        font.pixelSize: 10
                                    }
                                    Text {
                                        text: modelData.away
                                        color: root.text
                                        font.family: "Inter"
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        horizontalAlignment: Text.AlignRight
                                        Layout.preferredWidth: 56
                                    }
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 6
                                    clip: true
                                    Row {
                                        anchors.fill: parent
                                        spacing: 2
                                        Rectangle {
                                            width: Math.max(2, (parent.width - 2) * modelData.hp / 100)
                                            height: parent.height
                                            radius: 3
                                            color: root.accent
                                        }
                                        Rectangle {
                                            width: Math.max(2, (parent.width - 2) * modelData.ap / 100)
                                            height: parent.height
                                            radius: 3
                                            color: root.blue
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        topPadding: 12
                        visible: !root.payload || !root.payload.stats || root.payload.stats.length === 0
                        text: root.matchState() === "pre" ? "Las estadísticas aparecen cuando empieza el partido."
                                                      : "Sin estadísticas disponibles."
                        color: root.dim
                        font.family: "Inter"
                        font.pixelSize: 12
                    }
                }
            }

            // alineaciones
            Flickable {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 8
                anchors.bottomMargin: 12
                visible: root.detailTab === "once"
                clip: true
                contentHeight: onceCol.height
                boundsBehavior: Flickable.StopAtBounds

                Item {
                    id: onceCol
                    width: parent.width
                    height: Math.max(onceRow.height, 40)

                    Row {
                        id: onceRow
                        width: parent.width
                        spacing: 16

                        Column {
                            width: (onceCol.width - 16) / 2
                            spacing: 1

                            RowLayout {
                                width: parent.width
                                spacing: 7
                                Rectangle {
                                    width: 22; height: 22; radius: 11; color: Qt.rgba(1, 1, 1, 0.06)
                                    Image {
                                        anchors.fill: parent; anchors.margins: 2
                                        source: root.home() ? root.home().logo : ""
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                        visible: status === Image.Ready
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: root.home() ? (root.home().short || root.home().name) : ""
                                    color: root.text
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: root.formation("home")
                                    color: root.dim
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                }
                            }
                            Text {
                                width: parent.width
                                visible: root.coachName("home").length > 0
                                text: "DT: " + root.coachName("home")
                                color: "#6c7488"
                                font.family: "Inter"
                                font.pixelSize: 9
                                elide: Text.ElideRight
                                topPadding: 2
                            }
                            Rectangle { width: parent.width; height: 1; color: root.line; }

                            Repeater {
                                model: root.starters("home")
                                delegate: Item {
                                    required property var modelData
                                    width: onceRow.width / 2 - 8
                                    height: 22
                                    RowLayout {
                                        anchors.fill: parent
                                        spacing: 6
                                        Text {
                                            Layout.preferredWidth: 20
                                            text: modelData.num || ""
                                            color: "#6c7488"
                                            font.family: "Inter"
                                            font.pixelSize: 9
                                            horizontalAlignment: Text.AlignRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: root.text
                                            font.family: "Inter"
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: modelData.posAbbr || ""
                                            color: "#5d6579"
                                            font.family: "Inter"
                                            font.pixelSize: 8
                                        }
                                    }
                                }
                            }

                            Text {
                                topPadding: 8
                                text: "SUPLENTES"
                                color: "#586074"
                                font.family: "Inter"
                                font.pixelSize: 8
                                font.weight: Font.Bold
                                font.letterSpacing: 0.7
                            }
                            Repeater {
                                model: root.subs("home")
                                delegate: Item {
                                    required property var modelData
                                    width: onceRow.width / 2 - 8
                                    height: 18
                                    RowLayout {
                                        anchors.fill: parent
                                        spacing: 6
                                        Text {
                                            Layout.preferredWidth: 20
                                            text: modelData.num || ""
                                            color: "#4d5464"
                                            font.family: "Inter"
                                            font.pixelSize: 8
                                            horizontalAlignment: Text.AlignRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: "#8b93a7"
                                            font.family: "Inter"
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }

                        Column {
                            width: (onceCol.width - 16) / 2
                            spacing: 1

                            RowLayout {
                                width: parent.width
                                spacing: 7
                                Rectangle {
                                    width: 22; height: 22; radius: 11; color: Qt.rgba(1, 1, 1, 0.06)
                                    Image {
                                        anchors.fill: parent; anchors.margins: 2
                                        source: root.away() ? root.away().logo : ""
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                        visible: status === Image.Ready
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: root.away() ? (root.away().short || root.away().name) : ""
                                    color: root.text
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: root.formation("away")
                                    color: root.dim
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                }
                            }
                            Text {
                                width: parent.width
                                visible: root.coachName("away").length > 0
                                text: "DT: " + root.coachName("away")
                                color: "#6c7488"
                                font.family: "Inter"
                                font.pixelSize: 9
                                elide: Text.ElideRight
                                topPadding: 2
                            }
                            Rectangle { width: parent.width; height: 1; color: root.line; }

                            Repeater {
                                model: root.starters("away")
                                delegate: Item {
                                    required property var modelData
                                    width: onceRow.width / 2 - 8
                                    height: 22
                                    RowLayout {
                                        anchors.fill: parent
                                        spacing: 6
                                        Text {
                                            Layout.preferredWidth: 20
                                            text: modelData.num || ""
                                            color: "#6c7488"
                                            font.family: "Inter"
                                            font.pixelSize: 9
                                            horizontalAlignment: Text.AlignRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: root.text
                                            font.family: "Inter"
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: modelData.posAbbr || ""
                                            color: "#5d6579"
                                            font.family: "Inter"
                                            font.pixelSize: 8
                                        }
                                    }
                                }
                            }

                            Text {
                                topPadding: 8
                                text: "SUPLENTES"
                                color: "#586074"
                                font.family: "Inter"
                                font.pixelSize: 8
                                font.weight: Font.Bold
                                font.letterSpacing: 0.7
                            }
                            Repeater {
                                model: root.subs("away")
                                delegate: Item {
                                    required property var modelData
                                    width: onceRow.width / 2 - 8
                                    height: 18
                                    RowLayout {
                                        anchors.fill: parent
                                        spacing: 6
                                        Text {
                                            Layout.preferredWidth: 20
                                            text: modelData.num || ""
                                            color: "#4d5464"
                                            font.family: "Inter"
                                            font.pixelSize: 8
                                            horizontalAlignment: Text.AlignRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: "#8b93a7"
                                            font.family: "Inter"
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: root.starters("home").length === 0 && root.starters("away").length === 0
                        text: "Alineaciones no disponibles todavía"
                        color: root.dim
                        font.family: "Inter"
                        font.pixelSize: 12
                    }
                }
            }

            // bajas / sancionados
            Flickable {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 8
                anchors.bottomMargin: 12
                visible: root.detailTab === "bajas"
                clip: true
                contentHeight: bajasRow.height
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: bajasRow
                    width: parent.width
                    spacing: 16

                    Repeater {
                        model: ["home", "away"]
                        delegate: Column {
                            id: bajaCol
                            required property string modelData
                            width: (bajasRow.width - 16) / 2
                            spacing: 2

                            RowLayout {
                                width: parent.width
                                spacing: 7

                                Rectangle {
                                    width: 22
                                    height: 22
                                    radius: 11
                                    color: Qt.rgba(1, 1, 1, 0.06)
                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        source: root.teamOf(bajaCol.modelData) ? root.teamOf(bajaCol.modelData).logo : ""
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                        visible: status === Image.Ready
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: root.rosterName(bajaCol.modelData)
                                    color: root.text
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: root.missingList(bajaCol.modelData).length + " bajas"
                                    color: "#6c7488"
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                }
                            }
                            Rectangle { width: parent.width; height: 1; color: root.line; }

                            Repeater {
                                model: root.missingList(bajaCol.modelData)
                                delegate: Rectangle {
                                    id: bajaItem
                                    required property var modelData
                                    width: bajaCol.width
                                    height: 46
                                    radius: 9
                                    color: bajaItem.modelData.status === "doubtful"
                                           ? Qt.rgba(0.94, 0.71, 0.36, 0.07)
                                           : Qt.rgba(1, 0.3, 0.37, 0.05)

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        spacing: 8

                                        Rectangle {
                                            width: 3
                                            height: 24
                                            radius: 2
                                            color: bajaItem.modelData.status === "doubtful" ? "#f0b45c" : root.live
                                        }

                                        Column {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            RowLayout {
                                                width: parent.width
                                                spacing: 5
                                                Text {
                                                    text: bajaItem.modelData.name
                                                    color: root.text
                                                    font.family: "Inter"
                                                    font.pixelSize: 11
                                                    font.weight: Font.DemiBold
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                Text {
                                                    visible: bajaItem.modelData.num.length > 0
                                                    text: "#" + bajaItem.modelData.num
                                                    color: "#5d6579"
                                                    font.family: "Inter"
                                                    font.pixelSize: 8
                                                }
                                            }
                                            Text {
                                                width: parent.width
                                                text: (bajaItem.modelData.pos.length > 0 ? bajaItem.modelData.pos + " · " : "")
                                                      + (bajaItem.modelData.reason.length > 0 ? bajaItem.modelData.reason : "Sin motivo informado")
                                                color: root.dim
                                                font.family: "Inter"
                                                font.pixelSize: 9
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                visible: bajaItem.modelData.return.length > 0
                                                text: "Vuelve: " + bajaItem.modelData.return
                                                color: "#6c7488"
                                                font.family: "Inter"
                                                font.pixelSize: 8
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Rectangle {
                                            implicitWidth: 38
                                            implicitHeight: 16
                                            radius: 5
                                            color: bajaItem.modelData.status === "doubtful"
                                                   ? Qt.rgba(0.94, 0.71, 0.36, 0.16)
                                                   : Qt.rgba(1, 0.3, 0.37, 0.16)
                                            Text {
                                                anchors.centerIn: parent
                                                text: bajaItem.modelData.status === "doubtful" ? "DUDA" : "BAJA"
                                                color: bajaItem.modelData.status === "doubtful" ? "#f0b45c" : "#ff6b77"
                                                font.family: "Inter"
                                                font.pixelSize: 8
                                                font.weight: Font.Bold
                                            }
                                        }
                                    }
                                }
                            }

                            Text {
                                width: parent.width
                                topPadding: 10
                                visible: root.missingList(bajaCol.modelData).length === 0
                                text: "Sin bajas confirmadas"
                                color: "#5d6579"
                                font.family: "Inter"
                                font.pixelSize: 10
                            }
                        }
                    }
                }
            }

            // plantillas completas
            Flickable {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 8
                anchors.bottomMargin: 12
                visible: root.detailTab === "plantillas"
                clip: true
                contentHeight: plantRow.height
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: plantRow
                    width: parent.width
                    spacing: 16

                    Repeater {
                        model: ["home", "away"]
                        delegate: Column {
                            id: plantCol
                            required property string modelData
                            width: (plantRow.width - 16) / 2
                            spacing: 1

                            RowLayout {
                                width: parent.width
                                spacing: 7

                                Rectangle {
                                    width: 24
                                    height: 24
                                    radius: 12
                                    color: Qt.rgba(1, 1, 1, 0.06)
                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        source: root.teamOf(plantCol.modelData) ? root.teamOf(plantCol.modelData).logo : ""
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                        visible: status === Image.Ready
                                    }
                                }
                                Column {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text {
                                        width: parent.width
                                        text: root.rosterName(plantCol.modelData)
                                        color: root.text
                                        font.family: "Inter"
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        width: parent.width
                                        visible: root.coachName(plantCol.modelData).length > 0
                                        text: "DT: " + root.coachName(plantCol.modelData)
                                        color: "#6c7488"
                                        font.family: "Inter"
                                        font.pixelSize: 8
                                        elide: Text.ElideRight
                                    }
                                }
                                Text {
                                    text: root.rosterCount(plantCol.modelData) + " jug."
                                    color: "#5d6579"
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                }
                            }
                            Rectangle { width: parent.width; height: 1; color: root.line; }

                            Repeater {
                                model: root.rosterGroups(plantCol.modelData)
                                delegate: Column {
                                    required property var modelData
                                    width: plantCol.width
                                    spacing: 0

                                    Text {
                                        width: parent.width
                                        topPadding: 7
                                        bottomPadding: 2
                                        text: modelData.pos.toUpperCase()
                                        color: "#586074"
                                        font.family: "Inter"
                                        font.pixelSize: 8
                                        font.weight: Font.Bold
                                        font.letterSpacing: 0.7
                                    }

                                    Repeater {
                                        model: modelData.players
                                        delegate: Item {
                                            required property var modelData
                                            width: plantCol.width
                                            height: 19
                                            RowLayout {
                                                anchors.fill: parent
                                                spacing: 6
                                                Text {
                                                    Layout.preferredWidth: 22
                                                    horizontalAlignment: Text.AlignRight
                                                    text: modelData.num || ""
                                                    color: "#5d6579"
                                                    font.family: "Inter"
                                                    font.pixelSize: 8
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name
                                                    color: root.text
                                                    font.family: "Inter"
                                                    font.pixelSize: 10
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    visible: modelData.age !== ""
                                                    text: modelData.age
                                                    color: "#4d5464"
                                                    font.family: "Inter"
                                                    font.pixelSize: 8
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Text {
                                width: parent.width
                                topPadding: 12
                                visible: root.roster !== null && root.rosterCount(plantCol.modelData) === 0
                                text: "Plantilla no disponible"
                                color: "#5d6579"
                                font.family: "Inter"
                                font.pixelSize: 10
                            }
                        }
                    }
                }
            }

            // noticias
            ListView {
                id: newsList
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 8
                anchors.bottomMargin: 12
                visible: root.detailTab === "noticias"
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
                                Text {
                                    text: "·"
                                    color: "#3f4655"
                                    font.pixelSize: 8
                                }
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
                visible: root.detailTab === "noticias"
                         && (!root.payload || !root.payload.news || root.payload.news.length === 0)
                text: "Sin noticias para este partido"
                color: root.dim
                font.family: "Inter"
                font.pixelSize: 12
            }

            // cargando / error
            Text {
                anchors.centerIn: parent
                visible: root.loading && !root.payload
                text: "Cargando partido…"
                color: root.dim
                font.family: "Inter"
                font.pixelSize: 13
            }
            Text {
                anchors.centerIn: parent
                width: parent.width - 60
                horizontalAlignment: Text.AlignHCenter
                visible: root.errorText.length > 0 && !root.payload
                text: "No pude cargar el partido\n" + root.errorText
                color: "#ff8087"
                font.family: "Inter"
                font.pixelSize: 12
            }
            Text {
                anchors.centerIn: parent
                visible: root.detailTab === "plantillas" && root.rosterLoading && !root.roster
                text: "Cargando plantillas…"
                color: root.dim
                font.family: "Inter"
                font.pixelSize: 13
            }
            Text {
                anchors.centerIn: parent
                width: parent.width - 60
                horizontalAlignment: Text.AlignHCenter
                visible: root.detailTab === "plantillas" && root.rosterError.length > 0 && !root.roster
                text: "No pude cargar las plantillas\n" + root.rosterError
                color: "#ff8087"
                font.family: "Inter"
                font.pixelSize: 12
            }
        }
    }

    // ── animación de gol ──────────────────────────────────────────
    Rectangle {
        id: goalLayer
        anchors.fill: parent
        z: 80
        visible: opacity > 0
        opacity: root.goalAnim ? 1 : 0
        color: Qt.rgba(0, 0, 0, 0.52)
        Behavior on opacity { NumberAnimation { duration: 180 } }
        MouseArea { anchors.fill: parent }

        Repeater {
            model: 22
            Rectangle {
                width: 5 + (index % 3) * 2
                height: 9 + (index % 4) * 3
                radius: 1
                x: (index * 137) % Math.max(1, goalLayer.width - 12)
                color: index % 4 === 0 ? "#3ddc84" : (index % 4 === 1 ? "#ffd166" : (index % 4 === 2 ? "#ff4d5e" : "#6aa7ff"))
                opacity: 0.9

                SequentialAnimation on y {
                    running: root.goalAnim
                    loops: 1
                    NumberAnimation {
                        from: -30
                        to: goalLayer.height + 30
                        duration: 1100 + (index % 7) * 120
                        easing.type: Easing.InQuad
                    }
                }
                SequentialAnimation on rotation {
                    running: root.goalAnim
                    loops: 1
                    NumberAnimation { from: 0; to: 360 + index * 30; duration: 1100 + (index % 5) * 140 }
                }
            }
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(430, parent.width - 80)
            height: 200
            radius: 22
            color: "#0d0f13"
            border.width: 1
            border.color: Qt.rgba(0.24, 0.86, 0.52, 0.45)
            scale: root.goalAnim ? 1 : 0.72
            Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutBack } }

            Column {
                anchors.centerIn: parent
                spacing: 4
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "¡GOOOL!"
                    color: root.accent
                    font.family: "Inter"
                    font.pixelSize: 52
                    font.weight: Font.Black
                    font.letterSpacing: 1.5
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.goalTeam
                    color: root.text
                    font.family: "Inter"
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.goalPlayer
                    color: root.dim
                    font.family: "Inter"
                    font.pixelSize: 13
                }
            }
        }
    }
}
