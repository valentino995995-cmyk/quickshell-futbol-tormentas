import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    // ---------- estado ----------
    property var payload: ({})
    property bool shown: true
    property bool wasRaining: false
    property var liveRain: null
    property bool dataProcessed: false
    property string seenStr: ""
    property int phase: 0
    property bool seenLoaded: false
    property bool pendingFetch: false
    property string pendingCache: ""  // caché leída antes de cargar seen.txt: se procesa recién con seenLoaded
    property real lastAlarmAt: 0  // epoch s; cooldown de alarma: 2 h
    property bool stormTest: false
    property int stormTestLeft: 0  // ticks de 50 ms restantes
    property bool quakeTest: false
    property int quakeTestLeft: 0
    property bool calmTest: false
    property int calmTestLeft: 0

    readonly property int lvl: root.payload.level !== undefined ? root.payload.level : 0
    readonly property real lat: root.payload.lat !== undefined ? root.payload.lat : -4.9038939
    readonly property real lon: root.payload.lon !== undefined ? root.payload.lon : -80.6852794
    readonly property string place: root.payload.place !== undefined ? root.payload.place : "Sullana, Piura"
    readonly property var events: root.payload.events !== undefined ? root.payload.events : []
    readonly property var quakes: root.payload.quakes !== undefined ? root.payload.quakes : []
    readonly property var topQuake: quakes.length > 0 ? quakes[0] : null
    readonly property bool rainingNow: liveRain ? ([51,53,55,56,57,61,63,65,66,67,71,73,75,77,80,81,82,85,86,95,96,99].indexOf(liveRain.code) >= 0 || (liveRain.curPrec || 0) > 0) : ([51,53,55,56,57,61,63,65,66,67,71,73,75,77,80,81,82,85,86,95,96,99].indexOf(root.payload.code) >= 0 || (root.payload.curPrec || 0) > 0)
    readonly property var rainCode: liveRain ? liveRain.code : root.payload.code
    readonly property var rainMm: liveRain ? liveRain.curPrec : root.payload.curPrec
    readonly property bool tranquilo: calmTest || (dataProcessed && lvl <= 1 && !rainingNow && !hotRojo && !hotNaranjaHidro && !quakeActive && !stormTest && !quakeTest)
    readonly property bool quakeActive: topQuake !== null && (Date.now() - topQuake.time < 86400000)
    readonly property bool hotRojo: {
        for (var i = 0; i < events.length; i++)
            if (events[i].kind === "hidro" && events[i].nivel === "ROJO") return true;
        return false;
    }
    readonly property bool hotNaranjaHidro: {
        for (var j = 0; j < events.length; j++)
            if (events[j].kind === "hidro" && events[j].nivel === "NARANJA") return true;
        return false;
    }
    // El dibujo cambia según el evento: río crecido > tormenta > nube > calma
    readonly property string scene: !dataProcessed ? "calma" : stormTest ? "tormenta" : quakeTest ? "sismo" : calmTest ? "calma" : quakeActive ? "sismo" : (hotRojo || hotNaranjaHidro) ? "rio" : (lvl >= 2 ? "tormenta" : (lvl >= 1 ? "nube" : "calma"))
    readonly property string sceneLabel: !dataProcessed ? "⏳ Conectando con SENAMHI, el pronóstico y USGS…" : stormTest ? "⛈️ PRUEBA DE TORMENTA ELÉCTRICA — relámpagos y lluvia intensa (simulacro)" : calmTest ? "☀️ CLIMA TRANQUILO por ahora — sin tormenta, sin lluvia y sin alertas vigentes" : quakeTest ? "🌋 PRUEBA DE SISMO M6.5 — edificios temblando y sismógrafo (simulacro)" : quakeActive ? ("🌋 Sismo M" + topQuake.mag.toFixed(1) + " — " + topQuake.place + " · a " + Math.round(topQuake.dist) + " km de ti")
        : scene === "rio" ? "🌊 Río Chira crecido — riesgo de desborde: aléjate de la ribera"
        : scene === "tormenta"
        ? "⛈️ Nube de tormenta con descargas eléctricas"
        : scene === "nube" ? "🌥️ Nubosidad convectiva: puede crecer a tormenta"
        : "☀️ Sin tormenta por ahora"
    readonly property string lvlText: !dataProcessed ? "⏳ Cargando situación climática…" : calmTest ? "☀️ CLIMA TRANQUILO (prueba)" : quakeTest ? "🌋 PRUEBA DE SISMO M6.5 🌋" : stormTest ? "⚡ PRUEBA DE TORMENTA ELÉCTRICA ⚡" : ["Nivel 0 — Sin tormenta", "Nivel 1 — Vigilancia", "Nivel 2 — Moderada",
                                       "Nivel 3 — Alta", "Nivel 4 — Muy alta", "Nivel 5 — ¡EXTREMA!"][lvl]
    readonly property string lvlColor: !dataProcessed ? "#16264a" : calmTest ? "#1d7a4d" : quakeTest ? "#8f2d00" : stormTest ? "#7a5200" : ["#1d7a4d", "#8a6d00", "#9c7a00", "#b34a00", "#b30f2a", "#7d0d20"][lvl]
    readonly property string cardColor: lvl >= 4 ? "#20060e" : lvl === 3 ? "#1c1008" : "#0b1224"
    readonly property string spokenTop: {
        if (events.length > 0)
            return "Alerta SENAMHI. " + events[0].title + ". Nivel " + events[0].nivel + ". Aléjate de la ribera del río Chira y no cruces cauces crecidos.";
        return "Detector de tormentas. Nivel " + lvl + ". Busca refugio si hay relámpagos.";
    }

    function lvlName(l) {
        return ["Sin tormenta", "Vigilancia", "Moderada", "Alta", "Muy alta", "EXTREMA"][l];
    }
    function sanitize(id) { return String(id).replace(/[^A-Za-z0-9_\-]/g, "_"); }
    function isSeen(id) { return ("\n" + seenStr + "\n").indexOf("\n" + sanitize(id) + "\n") >= 0; }
    function markSeen(id) {
        if (isSeen(id)) return;
        seenStr = seenStr + sanitize(id) + "\n";
        Quickshell.execDetached(["sh", "-c",
            "mkdir -p ~/.local/state/tormentas && printf '%s\\n' '" + sanitize(id) + "' >> ~/.local/state/tormentas/seen.txt"]);
    }
    function fireOnce(id, spoken, secs) {
        if (isSeen(id)) return;               // ← una sola vez por el mismo evento
        markSeen(id);                          // se registra siempre: se muestra, aunque no suene
        shown = true;                            // la alerta aparece sola en pantalla
        lastAlarmAt = Date.now() / 1000;  // en vivo: sin cooldown
        Quickshell.execDetached(["sh", "-c", "mkdir -p ~/.local/state/tormentas && date +%s > ~/.local/state/tormentas/last_alarm.txt"]);
        Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/alarm.py"), String(secs), spoken]);
        Quickshell.execDetached(["notify-send", "-u", "critical", "⚡ Detector de tormentas — SENAMHI", spoken]);
    }
    function processData(line) {
        if (!line || line.length < 10) return;
        try { root.payload = JSON.parse(line); } catch (e) { console.log("tormentas: JSON inválido", e); return; }
        // Sin modo "silent": un aviso que NO está en seen.txt suena la primera vez
        // que se ve (aunque sea en la primera carga). Los ya sonados quedan en
        // seen.txt y fireOnce no repite. Una alarma por sondeo: el resto, al siguiente.
        var firedSenamhi = false;
        for (var i = 0; i < events.length; i++) {
            var e = events[i];
            var gkey = (e.group && e.group.length > 0) ? e.group : e.id;
            if (e.nivel === "ROJO" || e.nivel === "NARANJA") {
                if (!firedSenamhi && !isSeen(gkey)) {
                    fireOnce(gkey,
                        "Alerta de SENAMHI. " + e.title + ". Nivel " + e.nivel + ". Aléjate de la ribera del río y no cruces cauces crecidos.",
                        e.nivel === "ROJO" ? 12 : 8);
                    firedSenamhi = true;
                }
            } else if (!isSeen(e.id)) markSeen(e.id);
        }
        if (!firedSenamhi && (lvl >= 5 || (root.payload.rain24 || 0) >= 60 || (root.payload.peak24 || 0) >= 18)) {
            var day = new Date().toISOString().slice(0, 10);
            fireOnce("lluvia-extrema-" + day + "-" + lat.toFixed(1),
                "Alerta extrema por lluvia intensa o tormenta en tu zona. Busca refugio en zona alta y aléjate del río Chira.", 12);
        }
        for (var qi = 0; qi < quakes.length; qi++) {
            var qe = quakes[qi], qkey = "quake-" + qe.id;
            if (isSeen(qkey)) continue;
            var qAgeH = (Date.now() - qe.time) / 3600000;
            if (qAgeH > 1) { markSeen(qkey); continue; }  // SOLO suena si ocurrio hace <1 h
            if (qe.mag >= 7 && qe.dist <= 1000) lastAlarmAt = 0;      // M7+ cercano ignora el cooldown
            fireOnce(qkey, "Alerta de sismo. Magnitud " + qe.mag.toFixed(1) + ". " + qe.place + ". A " + Math.round(qe.dist) + " kilometros de ti. Manten la calma y alejate de ventanales.", qe.mag >= 7 ? 14 : 10);
        }
        var _rn = [51,53,55,56,57,61,63,65,66,67,71,73,75,77,80,81,82,85,86,95,96,99].indexOf(root.payload.code) >= 0 || (root.payload.curPrec || 0) > 0;
        if (_rn && !root.wasRaining) root.shown = true;   // empezó a llover: mostrar la tarjeta
        root.wasRaining = _rn;
        root.dataProcessed = true;
    }
    function startStormTest(secs) {
        shown = true; stormTest = true; stormTestLeft = secs * 20;
        Quickshell.execDetached(["notify-send", "-u", "critical", "⚡ PRUEBA de tormenta eléctrica", "Simulacro: nube, rayos, lluvia y alarma de prueba."]);
        Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/alarm.py"), "8", "Prueba de tormenta eléctrica. Busca refugio. Esto es un simulacro."]);
    }
    function findScreen() {
        for (var i = 0; i < Quickshell.screens.length; i++)
            if (Quickshell.screens[i].name === "HDMI-A-1") return Quickshell.screens[i];
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }
    function startStormVisual(secs) {
        shown = true; stormTest = true; stormTestLeft = secs * 20;
        Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/thunder.py"), "2.5"]);
    }
    function startQuakeTest(secs) {
        shown = true; quakeTest = true; quakeTestLeft = secs * 20;
        Quickshell.execDetached(["notify-send", "-u", "critical", "🌋 PRUEBA de sismo M6.5", "Simulacro: edificios temblando, sismografo y alarma de prueba."]);
        Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/alarm.py"), "8", "Prueba de sismo. Magnitud seis punto cinco. Manten la calma y alejate de ventanales. Esto es un simulacro."]);
    }
    function onLiveRain(line) {
        try {
            var o = JSON.parse(line); root.liveRain = o;
            var rn = [51,53,55,56,57,61,63,65,66,67,71,73,75,77,80,81,82,85,86,95,96,99].indexOf(o.code) >= 0 || (o.curPrec || 0) > 0;
            if (rn && !root.wasRaining) root.shown = true;   // empezó a llover (en vivo)
            root.wasRaining = rn;
        } catch (e) { console.log("tormentas rain:", e); }
    }
    function showShown() { shown = true; console.log("tormentas showShown -> true"); }
    function toggleShown() { shown = !shown; console.log("tormentas toggleShown ->", shown); }
    function startCalmTest(secs) { shown = true; calmTest = true; calmTestLeft = secs * 20; }
    function startFetch() { if (seenLoaded) fetchProc.running = true; else pendingFetch = true; }
    function rnd(i) { var x = Math.sin(i * 127.1 + 311.7) * 43758.5453; return x - Math.floor(x); }

    // ---------- dibujos (Canvas) ----------
    function drawMap(c, w, h) {
        c.reset();
        // Perú estilizado [lon, lat]
        var peru = [[-80.9,-3.6],[-80.7,-4.6],[-80.3,-5.6],[-79.9,-6.8],[-78.7,-8.0],[-77.8,-9.4],[-77.2,-10.9],
            [-76.2,-12.3],[-75.2,-13.5],[-74.1,-14.9],[-73.1,-16.1],[-72.0,-17.3],[-70.5,-18.3],[-69.8,-18.4],
            [-68.9,-17.4],[-68.7,-16.2],[-69.2,-15.2],[-69.9,-14.0],[-70.7,-12.8],[-71.4,-11.4],[-72.3,-10.0],
            [-73.4,-8.9],[-74.2,-7.6],[-74.9,-6.4],[-75.8,-5.4],[-74.9,-4.5],[-73.9,-4.0],[-74.3,-3.3],
            [-76.2,-3.3],[-78.2,-3.5],[-79.8,-3.6]];
        var lonMin = -83.4, lonMax = -67.8, latMin = -19.2, latMax = -0.2;
        function X(lon) { return (lon - lonMin) / (lonMax - lonMin) * w; }
        function Y(lat) { return (latMax - lat) / (latMax - latMin) * h; }
        // fondo océano / tierra
        c.fillStyle = "#0d2b4d"; c.fillRect(0, 0, w, h);
        c.beginPath();
        for (var i = 0; i < peru.length; i++) {
            var px = X(peru[i][0]), py = Y(peru[i][1]);
            if (i === 0) c.moveTo(px, py); else c.lineTo(px, py);
        }
        c.closePath();
        c.fillStyle = "#3b66a8"; c.fill(); c.strokeStyle = "#9fc4ff"; c.lineWidth = 1.6; c.stroke();
        // región Piura resaltada
        var piura = [[-81.2,-3.4],[-79.4,-3.4],[-79.3,-4.3],[-79.7,-5.2],[-80.6,-5.9],[-81.2,-5.2]];
        c.beginPath();
        for (var p = 0; p < piura.length; p++) {
            var qx = X(piura[p][0]), qy = Y(piura[p][1]);
            if (p === 0) c.moveTo(qx, qy); else c.lineTo(qx, qy);
        }
        c.closePath();
        var pulse = (phase % 60) / 60;
        c.fillStyle = "rgba(255,138,42," + (0.35 + 0.4 * Math.abs(Math.sin(phase * 0.05))) + ")"; c.fill();
        c.strokeStyle = "#ff8a2a"; c.lineWidth = 2; c.stroke();
        // marcador de tu zona (Sullana aprox.)
        var mx = X(lon), my = Y(lat);
        c.beginPath(); c.arc(mx, my, 4 + pulse * 16, 0, Math.PI * 2);
        c.strokeStyle = "rgba(255,46,77," + (1 - pulse) + ")"; c.lineWidth = 2.5; c.stroke();
        c.beginPath(); c.arc(mx, my, 5, 0, Math.PI * 2);
        c.fillStyle = "#ff2e4d"; c.fill(); c.strokeStyle = "#ffffff"; c.lineWidth = 1.8; c.stroke();
        c.fillStyle = "#ffffff"; c.font = "bold 12px sans-serif"; c.fillText(place.split(",")[0], mx + 10, my + 4);
        if (topQuake) {
            var ex = X(topQuake.lon), ey = Y(topQuake.lat);
            if (ex > 0 && ex < w && ey > 0 && ey < h) {
                var ep = (phase % 70) / 70;
                c.beginPath(); c.arc(ex, ey, 5 + ep * 20, 0, Math.PI * 2);
                c.strokeStyle = "rgba(255,138,42," + (1 - ep) + ")"; c.lineWidth = 2.5; c.stroke();
                c.beginPath(); c.arc(ex, ey, 4, 0, Math.PI * 2);
                c.fillStyle = "#ff8a2a"; c.fill(); c.strokeStyle = "#ffffff"; c.lineWidth = 1.5; c.stroke();
                c.fillStyle = "#ffb26b"; c.font = "bold 11px sans-serif";
                c.fillText("M" + topQuake.mag.toFixed(1), ex + 9, ey - 7);
            }
        }
        c.fillStyle = "#cfe1ff"; c.font = "11px sans-serif"; c.fillText("PERÚ · Piura", 8, h - 8);
    }

    function bolt(c, x, y, s, alpha) {
        c.beginPath();
        c.moveTo(x, y); c.lineTo(x + 14 * s, y); c.lineTo(x + 5 * s, y + 22 * s);
        c.lineTo(x + 13 * s, y + 22 * s); c.lineTo(x - 4 * s, y + 52 * s);
        c.lineTo(x + 1 * s, y + 28 * s); c.lineTo(x - 7 * s, y + 28 * s); c.closePath();
        c.fillStyle = "rgba(255,210,63," + alpha + ")"; c.fill();
        c.strokeStyle = "rgba(255,230,140," + alpha + ")"; c.lineWidth = 1.5; c.stroke();
    }

    function drawScene(c, w, h) {
        c.reset();
        var g = c.createLinearGradient(0, 0, 0, h);
        if (scene === "sismo") { g.addColorStop(0, "#3a2418"); g.addColorStop(1, "#6b3a1f"); }
        else if (scene === "rio") { g.addColorStop(0, "#5a6b8a"); g.addColorStop(0.55, "#8fa3bd"); g.addColorStop(1, "#31517a"); }
        else if (scene === "tormenta") { g.addColorStop(0, "#141a33"); g.addColorStop(1, "#2a2340"); }
        else if (scene === "nube") { g.addColorStop(0, "#22355e"); g.addColorStop(1, "#3d5a87"); }
        else { g.addColorStop(0, "#2b6cb0"); g.addColorStop(1, "#7db3e8"); }
        c.fillStyle = g; c.fillRect(0, 0, w, h);
        var flash = (phase % 55 < 7) && (scene === "tormenta" || scene === "rio");

        if (scene === "sismo") {
            var magQ = quakeTest ? 6.5 : (topQuake ? topQuake.mag : 6.0);
            var shQ = Math.sin(phase * 0.85) * (magQ - 5.0) * 2.4;
            c.fillStyle = "#2b2f3d";
            for (var bi = 0; bi < 6; bi++) {
                var bx = 10 + bi * 64 + shQ * (bi % 2 ? 1 : -1);
                var bh = 52 + ((bi * 37) % 46);
                c.fillRect(bx, h - 58 - bh, 42, bh);
                c.fillStyle = "#ffd27a";
                for (var wy2 = 0; wy2 < 3; wy2++)
                    for (var wx2 = 0; wx2 < 3; wx2++)
                        if ((bi + wy2 + wx2) % 2 === 0) c.fillRect(bx + 8 + wx2 * 12, h - 58 - bh + 10 + wy2 * 16, 6, 8);
                c.fillStyle = "#2b2f3d";
            }
            c.fillStyle = "#1d1410"; c.fillRect(0, h - 58, w, 58);
            c.strokeStyle = "#ff8a2a"; c.lineWidth = 3; c.beginPath();
            for (var gx = 0; gx <= w; gx += 18) {
                var gy = h - 58 + ((gx / 18) % 2 === 0 ? 2 : 10) + Math.sin(phase * 0.85) * 1.5;
                if (gx === 0) c.moveTo(gx, gy); else c.lineTo(gx, gy);
            }
            c.stroke();
            c.strokeStyle = "rgba(255,255,255,0.25)"; c.lineWidth = 1.5; c.beginPath();
            c.moveTo(0, h - 28); c.lineTo(w, h - 28); c.stroke();
            c.strokeStyle = "#ff2e4d"; c.lineWidth = 2.5; c.beginPath();
            for (var sx = 0; sx <= w; sx += 5) {
                var sy = (h - 28) + Math.sin(sx * 0.22 + phase * 0.9) * magQ * 2.6 * (0.35 + 0.65 * Math.abs(Math.sin(sx * 0.012 + phase * 0.05)));
                if (sx === 0) c.moveTo(sx, sy); else c.lineTo(sx, sy);
            }
            c.stroke();
            c.fillStyle = "rgba(255,210,63,0.85)"; c.font = "bold 20px sans-serif";
            c.fillText("M" + magQ.toFixed(1), w - 58, 30);
        } else if (scene === "calma") {
            c.beginPath(); c.arc(w - 52, 42, 22, 0, Math.PI * 2); c.fillStyle = "#ffd23f"; c.fill();
            c.fillStyle = "#1d5c33"; c.fillRect(0, h - 34, w, 34);
        } else if (scene === "nube" || scene === "tormenta" || scene === "rio") {
            // nube grande
            c.fillStyle = scene === "tormenta" ? "#39415e" : "#43567d";
            var cy = 44, cx = w / 2;
            var blobs = [[-110, 10, 62], [-55, -16, 78], [5, -24, 88], [68, -10, 72], [118, 12, 56]];
            for (var i = 0; i < blobs.length; i++) {
                c.beginPath(); c.ellipse(cx + blobs[i][0], cy + blobs[i][1], blobs[i][2], blobs[i][2] * 0.52, 0, 0, Math.PI * 2); c.fill();
            }
            c.fillRect(cx - 150, cy, 300, 26);
            if (scene === "tormenta") {
                // rayos que parpadean
                var a1 = flash ? 1 : 0.30 + 0.2 * Math.abs(Math.sin(phase * 0.2));
                bolt(c, cx - 90, cy + 22, 1.15, a1);
                bolt(c, cx + 45, cy + 22, 0.95, flash ? 0.95 : 0.22);
                bolt(c, cx + 130, cy + 16, 0.7, 0.3 + 0.25 * Math.abs(Math.sin(phase * 0.13 + 2)));
                // lluvia
                c.strokeStyle = "rgba(180,220,255,0.65)"; c.lineWidth = 1.4; c.beginPath();
                var elvl = stormTest ? 5 : lvl;
                var drops = 30 + elvl * 26;
                for (var d = 0; d < drops; d++) {
                    var rx = rnd(d) * w, ry = (rnd(d + 500) * h * 0.6 + phase * (3 + elvl)) % (h * 0.75);
                    c.moveTo(rx, 60 + ry); c.lineTo(rx - 3, 60 + ry + 13);
                }
                c.stroke();
                c.fillStyle = "#16281a"; c.fillRect(0, h - 26, w, 26);
            }
            if (scene === "rio") {
                // colinas + orillas
                c.fillStyle = "#4a5d3f";
                c.beginPath(); c.moveTo(0, h - 46);
                for (var x1 = 0; x1 <= w; x1 += 24) c.lineTo(x1, h - 52 - Math.sin(x1 * 0.02) * 7);
                c.lineTo(w, h); c.lineTo(0, h); c.closePath(); c.fill();
                // nivel del agua según severidad (rojo = desborde visual)
                var rise = hotRojo ? h * 0.17 : h * 0.10;
                var wy = h - 44 - rise;
                c.beginPath(); c.moveTo(0, wy);
                for (var x = 0; x <= w; x += 10)
                    c.lineTo(x, wy + Math.sin(x * 0.055 + phase * 0.12) * 4);
                c.lineTo(w, h); c.lineTo(0, h); c.closePath();
                var wg = c.createLinearGradient(0, wy, 0, h);
                wg.addColorStop(0, hotRojo ? "#ff5b4d" : "#4db8ff"); wg.addColorStop(1, "#14508f");
                c.fillStyle = wg; c.fill();
                // espuma / oleaje
                c.strokeStyle = "rgba(255,255,255,0.75)"; c.lineWidth = 2; c.beginPath();
                for (var s2 = 0; s2 < 3; s2++) {
                    var fy = wy + 14 + s2 * 15;
                    for (var x2 = 0; x2 <= w; x2 += 14) {
                        var yy = fy + Math.sin(x2 * 0.09 + phase * 0.18 + s2) * 3;
                        if (x2 === 0) c.moveTo(x2, yy); else c.lineTo(x2, yy);
                    }
                }
                c.stroke();
                // casita en la orilla izquierda (zona alta)
                c.fillStyle = "#e8dcc3"; c.fillRect(16, h - 106, 34, 26);
                c.fillStyle = "#9c3b2e"; c.beginPath();
                c.moveTo(11, h - 106); c.lineTo(33, h - 124); c.lineTo(55, h - 106); c.closePath(); c.fill();
                // árbol derecha
                c.fillStyle = "#5a3d1e"; c.fillRect(w - 46, h - 84, 7, 26);
                c.fillStyle = "#2e7d46";
                c.beginPath(); c.arc(w - 42, h - 96, 19, 0, Math.PI * 2); c.fill();
                if (hotRojo && flash) bolt(c, w - 150, 58, 0.8, 0.85);
            }
        }
        if (scene !== "tormenta" && !calmTest && (rainingNow || lvl >= 3)) {
            var rc = rainingNow ? 110 : 55;
            c.strokeStyle = "rgba(180,220,255,0.6)"; c.lineWidth = 1.4; c.beginPath();
            for (var rd = 0; rd < rc; rd++) {
                var rx2 = rnd(rd + 900) * w, ry2 = (rnd(rd + 1400) * h * 0.65 + phase * 6) % (h * 0.8);
                c.moveTo(rx2, ry2); c.lineTo(rx2 - 3, ry2 + 13);
            }
            c.stroke();
        }
        if (flash) { c.fillStyle = "rgba(220,236,255,0.20)"; c.fillRect(0, 0, w, h); }
    }

    // ---------- datos ----------
    Process {
        id: loadSeen
        command: ["sh", "-c", "cat ~/.local/state/tormentas/seen.txt 2>/dev/null"]
        stdout: SplitParser { onRead: (line) => { root.seenStr += line + "\n"; } }
        onExited: (code, status) => { root.seenLoaded = true; if (root.pendingCache !== "") { var c = root.pendingCache; root.pendingCache = ""; root.processData(c); } if (root.pendingFetch) { root.pendingFetch = false; fetchProc.running = true; } }
    }
    Process {
        id: loadLast
        command: ["sh", "-c", "cat ~/.local/state/tormentas/last_alarm.txt 2>/dev/null"]
        stdout: SplitParser { onRead: (line) => { var v = parseInt(line); if (v > 0) root.lastAlarmAt = v; } }
    }
    Process {
        id: loadCache
        command: ["sh", "-c", "cat ~/.local/state/tormentas/cache.json 2>/dev/null"]
        stdout: SplitParser { onRead: (line) => { try { var o = JSON.parse(line); if (o && o.updated && (Date.now() - new Date(o.updated).getTime() < 900000)) { if (root.seenLoaded) root.processData(line); else root.pendingCache = line; } } catch (e) {} } }
    }
    Process {
        id: fetchProc
        command: ["python3", Quickshell.shellPath("scripts/fetch.py")]
        stdout: SplitParser { onRead: (line) => root.processData(line) }
        stderr: SplitParser { onRead: (line) => console.log("tormentas fetch:", line) }
    }
    Timer {
        id: animTimer; interval: 50; running: root.shown; repeat: true
        onTriggered: { root.phase = (root.phase + 1) % 360; if (root.stormTestLeft > 0) { root.stormTestLeft--; if (root.stormTestLeft === 0) root.stormTest = false; } if (root.quakeTestLeft > 0) { root.quakeTestLeft--; if (root.quakeTestLeft === 0) root.quakeTest = false; } if (root.calmTestLeft > 0) { root.calmTestLeft--; if (root.calmTestLeft === 0) root.calmTest = false; } sceneCanvas.requestPaint(); mapCanvas.requestPaint(); }
    }
    Process {
        id: rainProc
        command: ["python3", Quickshell.shellPath("scripts/rain.py"), String(root.lat), String(root.lon)]
        stdout: SplitParser { onRead: (line) => root.onLiveRain(line) }
        stderr: SplitParser { onRead: (line) => console.log("tormentas rain:", line) }
    }
    Timer {
        interval: 60000; running: true; repeat: true
        onTriggered: rainProc.running = true
    }
    Timer {
        interval: 120000; running: true; repeat: true
        onTriggered: root.startFetch()
    }
    Component.onCompleted: { loadSeen.running = true; loadLast.running = true; loadCache.running = true; rainProc.running = true; root.startFetch(); }

    IpcHandler {
        target: "tormentas"
        function toggle(): void { root.toggleShown(); }
        function togglecard(): void { root.toggleShown(); }
        function showcard(): void { root.showShown(); }
        function show(): void { root.shown = true; }
        function hide(): void { root.shown = false; }
        function refresh(): void { root.startFetch(); }
        function test(): void {
            Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/alarm.py"), "5",
                "Prueba de alarma del detector de tormentas."]);
        }
        function teststorm(): void { root.startStormTest(20); }
        function testquake(): void { root.startQuakeTest(20); }
        function testthunder(): void { root.startStormVisual(15); }
        function testcalm(): void { root.startCalmTest(25); }
        function testauto(): void { root.fireOnce("testauto-" + Date.now(), "Prueba de alarma automatica. Detector de tormentas.", 6); }
        function where(): void { console.log("tormentas WHERE w=", win.width, "h=", win.height, "x=", win.x, "y=", win.y, "shown=", root.shown, "vis=", win.visible, "screen=", win.screen ? win.screen.name : "null"); }
        function status(): void { console.log("tormentas:", root.lvlText, root.place, "escena:", root.scene, "sismo:", root.topQuake ? ("M" + root.topQuake.mag + " " + root.topQuake.place) : "ninguno M6+"); }
    }

    // ---------- ventana ----------
    PanelWindow {
        id: win
        visible: root.shown
        screen: root.findScreen()
        anchors { top: true; bottom: true; left: true; right: true }
        implicitWidth: 604
        implicitHeight: 1010
        // Se muestra EN EL CENTRO de la pantalla; el resto no bloquea el mouse
        Region {
            id: cardMask
            x: Math.max(0, (win.width - 604) / 2)
            y: Math.max(0, (win.height - 1010) / 2)
            width: 604
            height: 1010
        }
        mask: cardMask
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        aboveWindows: true
        WlrLayershell.namespace: "detector-tormentas"
        WlrLayershell.layer: WlrLayer.Overlay

        Rectangle {
            width: 604
            height: 1010
            anchors.centerIn: parent
            radius: 24
            color: root.cardColor
            border.width: root.lvl >= 4 || root.hotRojo ? 3 : 1
            border.color: root.lvl >= 4 || root.hotRojo ? "#ff2e4d" : "#3a4a75"
            clip: true

            Column {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 10

                Text { text: "⚡ Detector de tormentas eléctricas"; color: "#ffffff"; font.pixelSize: 25; font.bold: true }
                Text {
                    width: parent.width; wrapMode: Text.Wrap
                    text: "📍 " + root.place + "  ·  SENAMHI + pronóstico  ·  Río Chira / El Niño"
                    color: "#9db3d8"; font.pixelSize: 13
                }

                Rectangle {
                    width: parent.width; height: 30; radius: 9; color: root.lvlColor
                    Text {
                        anchors.centerIn: parent
                        text: root.calmTest ? root.lvlText : (root.lvlText + "  ·  " + (root.payload.score !== undefined ? root.payload.score : "—") + "/100")
                        color: "#ffffff"; font.pixelSize: 16; font.bold: true
                    }
                }

                // Cartel de lluvia en vivo
                Rectangle {
                    width: parent.width; height: (root.rainingNow && !root.calmTest) ? 28 : 0; radius: 9; color: "#14508f"; visible: root.rainingNow && !root.calmTest
                    Text {
                        anchors.centerIn: parent
                        text: "🌧️ LLUVIENDO AHORA · código " + (root.rainCode || "—") + " · " + (root.rainMm || 0) + " mm"
                        color: "#ffffff"; font.pixelSize: 14; font.bold: true
                    }
                }

                // Cartel de clima tranquilo
                Rectangle {
                    width: parent.width; height: root.tranquilo ? 28 : 0; radius: 9; color: "#1d7a4d"; visible: root.tranquilo
                    Text {
                        anchors.centerIn: parent
                        text: "☀️ CLIMA TRANQUILO por ahora" + (root.liveRain && root.liveRain.temp !== undefined ? " · " + root.liveRain.temp + "°C" : "") + (root.calmTest ? " (prueba)" : "")
                        color: "#ffffff"; font.pixelSize: 14; font.bold: true
                    }
                }

                // Banner rojo pulsante si hay aviso ROJO del río
                Rectangle {
                    width: parent.width; height: (root.hotRojo && !root.calmTest) ? 34 : 0; radius: 9; color: "#b30f2a"
                    visible: root.hotRojo && !root.calmTest
                    Text {
                        anchors.centerIn: parent
                        text: "🚨 RÍO CHIRA EN ROJO — no cruces cauces crecidos"
                        color: "#ffffff"; font.pixelSize: 14; font.bold: true
                    }
                    SequentialAnimation on opacity {
                        running: root.hotRojo; loops: Animation.Infinite
                        NumberAnimation { to: 0.55; duration: 550 }
                        NumberAnimation { to: 1.0; duration: 550 }
                    }
                }

                // Dibujos según evento + mapa del Perú
                Row {
                    spacing: 12
                    Item {
                        width: 176; height: 196
                        Canvas { id: mapCanvas; anchors.fill: parent; onPaint: root.drawMap(getContext("2d"), width, height) }
                    }
                    Item {
                        width: 392; height: 196
                        Canvas { id: sceneCanvas; anchors.fill: parent; onPaint: root.drawScene(getContext("2d"), width, height) }
                    }
                }
                Text {
                    width: parent.width; wrapMode: Text.Wrap
                    text: root.sceneLabel; color: "#cfe1ff"; font.pixelSize: 14; font.bold: true
                }

                // Barras de intensidad
                Column {
                    spacing: 6; width: parent.width
                    Row {
                        spacing: 8; width: parent.width
                        Text { text: "⚡ CAPE"; color: "#cfe1ff"; font.pixelSize: 12; width: 150 }
                        Rectangle {
                            width: 330; height: 11; radius: 6; color: "#0a1224"
                            Rectangle { width: 330 * Math.min(1, (root.payload.cape || 0) / 3000); height: parent.height; radius: 6; color: "#ffd23f" }
                        }
                        Text { text: Math.round(root.payload.cape || 0) + " J/kg"; color: "#ffffff"; font.pixelSize: 12 }
                    }
                    Row {
                        spacing: 8; width: parent.width
                        Text { text: "🌧️ Prob. lluvia"; color: "#cfe1ff"; font.pixelSize: 12; width: 150 }
                        Rectangle {
                            width: 330; height: 11; radius: 6; color: "#0a1224"
                            Rectangle { width: 330 * (root.payload.pp || 0) / 100; height: parent.height; radius: 6; color: "#4db8ff" }
                        }
                        Text { text: Math.round(root.payload.pp || 0) + " %"; color: "#ffffff"; font.pixelSize: 12 }
                    }
                    Row {
                        spacing: 8; width: parent.width
                        Text { text: "💧 Lluvia pico"; color: "#cfe1ff"; font.pixelSize: 12; width: 150 }
                        Rectangle {
                            width: 330; height: 11; radius: 6; color: "#0a1224"
                            Rectangle { width: 330 * Math.min(1, (root.payload.prec || 0) / 15); height: parent.height; radius: 6; color: "#7c6bff" }
                        }
                        Text { text: (root.payload.prec || 0).toFixed(1) + " mm/h"; color: "#ffffff"; font.pixelSize: 12 }
                    }
                    Row {
                        spacing: 8; width: parent.width
                        Text { text: "💨 Ráfagas"; color: "#cfe1ff"; font.pixelSize: 12; width: 150 }
                        Rectangle {
                            width: 330; height: 11; radius: 6; color: "#0a1224"
                            Rectangle { width: 330 * Math.min(1, (root.payload.gust || 0) / 80); height: parent.height; radius: 6; color: "#ff8a2a" }
                        }
                        Text { text: Math.round(root.payload.gust || 0) + " km/h"; color: "#ffffff"; font.pixelSize: 12 }
                    }
                }

                Text {
                    width: parent.width; wrapMode: Text.Wrap
                    text: "🌊 El Niño / lluvia intensa: " + (root.payload.rain24 || 0) + " mm en 24 h · " + (root.payload.rain72 || 0) + " mm en 72 h · pico " + (root.payload.peak24 || 0) + " mm/h"
                    color: "#9db3d8"; font.pixelSize: 13
                }

                // Sismos M6.0+ (solo 6.0 o más activa la alarma)
                Column {
                    spacing: 6; width: parent.width
                    Text { text: "🌋 Sismos M6.0+ (USGS) — solo se activa con 6.0 o más"; color: "#ffffff"; font.pixelSize: 14; font.bold: true }
                    Repeater {
                        model: root.quakes.slice(0, 3)
                        delegate: Rectangle {
                            width: parent.width; height: 42; radius: 10
                            color: modelData.mag >= 7 ? "#3d0a16" : modelData.mag >= 6.5 ? "#33200a" : "#141c33"
                            border.color: modelData.mag >= 7 ? "#ff2e4d" : modelData.mag >= 6.5 ? "#ff8a2a" : "#3a4a75"
                            border.width: 1
                            Row {
                                anchors.fill: parent; anchors.margins: 7; spacing: 8
                                Rectangle {
                                    width: 52; height: 20; radius: 10; anchors.verticalCenter: parent.verticalCenter
                                    color: modelData.mag >= 7 ? "#b30f2a" : modelData.mag >= 6.5 ? "#b34a00" : "#8a6d00"
                                    Text { anchors.centerIn: parent; text: "M" + modelData.mag.toFixed(1); color: "#fff"; font.pixelSize: 11; font.bold: true }
                                }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter; width: parent.width - 62
                                    Text { width: parent.width; elide: Text.ElideRight; text: "🌋 " + modelData.place; color: "#ffffff"; font.pixelSize: 12; font.bold: true }
                                    Text { text: "prof. " + Math.round(modelData.depth) + " km · a " + Math.round(modelData.dist) + " km de ti"; color: "#9db3d8"; font.pixelSize: 11 }
                                }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Quickshell.execDetached(["xdg-open", modelData.url]) }
                        }
                    }
                    Text {
                        visible: root.quakes.length === 0
                        text: "Sin sismos M6.0+ en tu región en los últimos 7 días."
                        color: "#9db3d8"; font.pixelSize: 12
                    }
                }

                // Avisos SENAMHI vigentes (Chira / Piura / tu zona)
                Column {
                    spacing: 6; width: parent.width
                    Text { text: "SENAMHI — avisos vigentes (en vivo · 1 vez por evento)"; color: "#ffffff"; font.pixelSize: 14; font.bold: true }
                    Text { text: "Cada aviso nuevo suena al momento, una sola vez por evento/episodio."; color: "#9db3d8"; font.pixelSize: 11 }
                    Repeater {
                        model: root.events.slice(0, 3)
                        delegate: Rectangle {
                            width: parent.width; height: 52; radius: 10
                            color: modelData.nivel === "ROJO" ? "#3d0a16" : modelData.nivel === "NARANJA" ? "#33200a" : "#141c33"
                            border.color: modelData.nivel === "ROJO" ? "#ff2e4d" : modelData.nivel === "NARANJA" ? "#ff8a2a" : "#3a4a75"
                            border.width: 1
                            Row {
                                anchors.fill: parent; anchors.margins: 8; spacing: 8
                                Rectangle {
                                    width: 74; height: 20; radius: 10; anchors.verticalCenter: parent.verticalCenter
                                    color: modelData.nivel === "ROJO" ? "#b30f2a" : modelData.nivel === "NARANJA" ? "#b34a00" : "#8a6d00"
                                    Text { anchors.centerIn: parent; text: modelData.nivel; color: "#fff"; font.pixelSize: 11; font.bold: true }
                                }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter; width: parent.width - 90
                                    Text {
                                        width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                                        text: (modelData.kind === "hidro" ? "🌊 " : "⛈️ ") + modelData.title
                                        color: "#ffffff"; font.pixelSize: 12; font.bold: true
                                    }
                                    Text { text: "Nro. " + modelData.nro + " · " + modelData.inicio + " → " + modelData.fin; color: "#9db3d8"; font.pixelSize: 11 }
                                }
                            }
                        }
                    }
                    Text {
                        visible: root.events.length === 0
                        text: root.payload.events === undefined ? "Cargando avisos de SENAMHI…" : "Sin avisos SENAMHI vigentes para tu zona."
                        color: "#9db3d8"; font.pixelSize: 12
                    }
                }

                // Botones
                Row {
                    spacing: 8
                    Rectangle {
                        width: 150; height: 38; radius: 11; color: "#8f1229"
                        Text { anchors.centerIn: parent; text: "🔊 Escuchar aviso (1 vez)"; color: "#fff"; font.pixelSize: 13; font.bold: true }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/alarm.py"), "8", root.spokenTop])
                        }
                    }
                    Rectangle {
                        width: 130; height: 38; radius: 11; color: "#16264a"
                        Text { anchors.centerIn: parent; text: "↻ Actualizar"; color: "#fff"; font.pixelSize: 13; font.bold: true }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.startFetch() }
                    }
                    Rectangle {
                        width: 110; height: 38; radius: 11; color: "#16264a"
                        Text { anchors.centerIn: parent; text: "Ocultar"; color: "#fff"; font.pixelSize: 13; font.bold: true }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.shown = false }
                    }
                }
                Row {
                    spacing: 8
                    Rectangle {
                        width: 150; height: 38; radius: 11; color: "#7a5200"
                        Text { anchors.centerIn: parent; text: "⚡ Probar tormenta"; color: "#fff"; font.pixelSize: 13; font.bold: true }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.startStormTest(20) }
                    }
                    Rectangle {
                        width: 150; height: 38; radius: 11; color: "#8f2d00"
                        Text { anchors.centerIn: parent; text: "🌋 Probar sismo"; color: "#fff"; font.pixelSize: 13; font.bold: true }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.startQuakeTest(20) }
                    }
                }
                Text {
                    text: "Mostrar de nuevo:  qs -c tormentas ipc call tormentas togglecard"
                    color: "#63779f"; font.pixelSize: 11
                }
            }
        }
    }
}
