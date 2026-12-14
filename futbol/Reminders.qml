import QtQuick
import Quickshell
import Quickshell.Io

// Recordatorios de partidos elegidos por el usuario.
// Guarda la lista en un JSON y avisa con una notificación 15 minutos antes.
Item {
    id: root

    // [{ id, date, home, away, league, notified }]
    property var items: []
    property bool ready: false
    property var queue: []
    property bool sending: false

    readonly property string storePath: Quickshell.cacheDir + "/futbol-reminders.json"
    readonly property int count: items.length

    function has(m): bool {
        if (!m)
            return false;
        var id = String(m.id);
        for (var i = 0; i < items.length; i++) {
            if (items[i].id === id)
                return true;
        }
        return false;
    }

    function toggle(m): void {
        if (!m)
            return;
        var id = String(m.id);
        var out = [];
        var found = false;
        for (var i = 0; i < items.length; i++) {
            if (items[i].id === id) {
                found = true;
                continue;
            }
            out.push(items[i]);
        }
        if (!found) {
            var h = m.home ? (m.home.short || m.home.name || "") : "";
            var a = m.away ? (m.away.short || m.away.name || "") : "";
            out.push({
                id: id,
                date: String(m.date),
                home: h,
                away: a,
                league: m.league || "",
                notified: false
            });
        }
        items = out;
        save();
        check();
    }

    function remove(id): void {
        var key = String(id);
        var out = [];
        for (var i = 0; i < items.length; i++) {
            if (items[i].id !== key)
                out.push(items[i]);
        }
        items = out;
        save();
    }

    function save(): void {
        try {
            file.setText(JSON.stringify(items));
        } catch (e) {}
    }

    function load(): void {
        if (ready)
            return;
        var txt = "";
        try {
            txt = file.text();
        } catch (e) {
            txt = "";
        }
        if (txt && txt.length > 0) {
            try {
                var arr = JSON.parse(txt);
                if (Array.isArray(arr)) {
                    var out = [];
                    for (var i = 0; i < arr.length; i++) {
                        var r = arr[i];
                        if (!r || !r.id || !r.date)
                            continue;
                        out.push({
                            id: String(r.id),
                            date: String(r.date),
                            home: String(r.home || ""),
                            away: String(r.away || ""),
                            league: String(r.league || ""),
                            notified: r.notified === true
                        });
                    }
                    items = out;
                }
            } catch (e) {}
        }
        ready = true;
        check();
    }

    // Revisa la lista: avisa si falta <= 15 min y olvida los partidos viejos.
    function check(): void {
        if (!ready)
            return;
        var now = Date.now();
        var out = [];
        var changed = false;
        var avisados = {};
        for (var i = 0; i < items.length; i++) {
            var r = items[i];
            var t = new Date(r.date).getTime();
            if (isNaN(t)) {
                changed = true;
                continue;
            }
            // seis horas después del inicio ya no tiene sentido conservarlo
            if (now - t > 21600000) {
                changed = true;
                continue;
            }
            if (!r.notified && t - now <= 900000 && now - t < 900000) {
                r.notified = true;
                changed = true;
                // mismo partido marcado desde la lista (id ESPN) y desde
                // la vista de liga (id 365): un solo aviso
                var clave = r.home + "|" + r.away + "|" + r.date;
                if (!avisados[clave]) {
                    avisados[clave] = true;
                    push(r, Math.round((t - now) / 60000));
                }
            }
            out.push(r);
        }
        if (changed) {
            items = out;
            save();
        }
    }

    function push(r, mins): void {
        var when = "";
        var d = new Date(r.date);
        if (!isNaN(d.getTime()))
            when = Qt.formatDateTime(d, "HH:mm");
        var title = "⚽ " + r.home + " vs " + r.away;
        var body = (r.league.length > 0 ? r.league + " · " : "")
                 + (when.length > 0 ? when + " · " : "")
                 + (mins <= 0 ? "empieza ahora" : "empieza en " + mins + " min");
        queue.push({ title: title, body: body });
        pump();
    }

    function demo(): void {
        queue.push({
            title: "⚽ Recordatorio de prueba",
            body: "Así se verá el aviso 15 minutos antes del partido."
        });
        pump();
    }

    function pump(): void {
        if (sending || queue.length === 0)
            return;
        var n = queue.shift();
        sending = true;
        sender.command = [
            "notify-send",
            "-a", "Fútbol",
            "-t", "15000",
            "-h", "string:x-canonical-private-synchronous:futbol-reminder",
            n.title, n.body
        ];
        sender.running = true;
    }

    FileView {
        id: file
        path: root.storePath
        blockLoading: true
        printErrors: false
        onLoaded: root.load()
    }

    Process {
        id: sender
        onExited: {
            root.sending = false;
            root.pump();
        }
    }

    Timer {
        interval: 20000
        repeat: true
        running: root.items.length > 0
        onTriggered: root.check()
    }

    Component.onCompleted: {
        if (file.loaded)
            root.load();
    }
}
