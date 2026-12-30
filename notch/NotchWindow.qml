import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects

// Interactive notch hanging from the top-center edge of the screen.
// • Default: Two angry white eyes tracking the cursor & blinking.
// • On Volume Change: Smoothly morphs into Nothing OS dot-matrix volume OSD.
PanelWindow {
    id: root

    WlrLayershell.namespace: "quickshell:notch"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.isMenuOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: WlrLayershell.Ignore

    readonly property bool isMenuOpen: showWifiMenu || showBluetoothMenu
    function closeAllMenus(): void {
        closeWifiMenu();
        closeBluetoothMenu();
    }

    HyprlandFocusGrab {
        id: menuFocusGrab
        windows: [root]
        active: false
        onCleared: {
            if (root.showDisplayMenu) {
                displayAutoApplyTimer.stop();
                root.showDisplayMenu = false;
            }
            if (root.isMenuOpen) {
                root.closeAllMenus();
            }
        }
    }

    Timer {
        id: menuFocusTimer
        interval: 40
        repeat: false
        onTriggered: {
            menuFocusGrab.active = root.isMenuOpen;
        }
    }

    onIsMenuOpenChanged: {
        if (isMenuOpen) {
            menuFocusTimer.restart();
        } else {
            menuFocusGrab.active = false;
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.isMenuOpen
        onActivated: {
            if (root.passwordPromptSsid !== "") {
                root.passwordPromptSsid = "";
                root.enteredPassword = "";
            } else {
                root.closeAllMenus();
            }
        }
    }

    // =========================================================================
    // User Configurations (Bisa Diatur Di Sini)
    // =========================================================================
    // User Configurations (Bisa Diatur Di Sini)
    // =========================================================================
    // Durasi berapa lama HUD volume muncul sebelum kembali jadi mata (dalam milidetik)
    // 1000 = 1.0 detik, 1200 = 1.2 detik, 1800 = 1.8 detik
    property int volumeTimeoutMs: 1000

    // Durasi berapa lama HUD kecerahan (brightness) muncul sebelum kembali jadi mata (dalam milidetik)
    property int brightnessTimeoutMs: 1000

    // Durasi berapa lama menu display HDMI (Super+P) muncul sebelum otomatis terpilih & menutup (ms)
    // 1000 = 1.0 detik, 1400 = 1.4 detik, 2000 = 2.0 detik, 2800 = 2.8 detik
    property int displayTimeoutMs: 1000

    // Kecepatan animasi transisi morphing (ms)
    property int animDuration: 200

    // Mode Auto-Hide Notch:
    //   "any_window"      : Sembunyikan notch jika ada jendela apapun aktif / terbuka (Default)
    //   "not_antigravity" : Sembunyikan notch jika aplikasi aktif BUKAN Antigravity
    //   "antigravity"     : Sembunyikan notch jika aplikasi aktif ADALAH Antigravity
    //   "never"           : Selalu tampilkan notch
    property string autoHideMode: "any_window"

    function applyShellPrefs(hideMode: string, volMs: int, briMs: int): void {
        if (hideMode && hideMode !== "") root.autoHideMode = hideMode;
        if (volMs >= 600 && volMs <= 3000) root.volumeTimeoutMs = volMs;
        if (briMs >= 600 && briMs <= 3000) root.brightnessTimeoutMs = briMs;
    }

    // Reserve the notch height so tiled windows start below it.
    // Default false agar jendela aplikasi dapat ruang layar penuh 100% tanpa terpotong 38px
    property bool reserveSpace: false
    exclusiveZone: reserveSpace ? notchH : 0

    // ---------------------------------------------------------------------
    // Nothing OS Typography
    // ---------------------------------------------------------------------
    FontLoader { id: fontNdot57; source: Qt.resolvedUrl("../assets/fonts/Ndot57-Regular.otf") }
    FontLoader { id: fontNType;  source: Qt.resolvedUrl("../assets/fonts/NType82-Regular.otf") }
    FontLoader { id: fontNMono;  source: Qt.resolvedUrl("../assets/fonts/LetteraMonoLL-Regular.otf") }

    // ---------------------------------------------------------------------
    // Pipewire Audio Volume Integration
    // ---------------------------------------------------------------------
    readonly property PwNode audioSink: Pipewire.defaultAudioSink
    readonly property bool audioReady: audioSink !== null && audioSink.ready && audioSink.audio !== null
    readonly property real volumeLevel: audioReady ? audioSink.audio.volume : 0.0
    readonly property bool isMuted: audioReady ? audioSink.audio.muted : false
    readonly property int volumePercent: isMuted ? 0 : Math.round(volumeLevel * 100)
    readonly property string audioOutputKind: {
        if (!audioReady || !audioSink) return "speaker";
        var props = audioSink.properties || ({});
        var blob = (
            (audioSink.name || "") + " " +
            (audioSink.description || "") + " " +
            (audioSink.nickname || "") + " " +
            (props["node.name"] || "") + " " +
            (props["node.description"] || "") + " " +
            (props["media.name"] || "") + " " +
            (props["device.api"] || "") + " " +
            (props["device.icon_name"] || "") + " " +
            (props["device.form_factor"] || "") + " " +
            (props["device.bus"] || "")
        ).toLowerCase();

        var twsKeys = ["tws", "tozo", "aerosound", "buds", "airpods", "pods", "earbuds", "freebuds", "wf-", "ear (", "in-ear", "iem"];
        for (var i = 0; i < twsKeys.length; i++) {
            if (blob.indexOf(twsKeys[i]) !== -1) return "tws";
        }
        if (blob.indexOf("headphone") !== -1 || blob.indexOf("headset") !== -1 ||
            blob.indexOf("bluez") !== -1 || blob.indexOf("bluetooth") !== -1 ||
            blob.indexOf("fiio") !== -1 || blob.indexOf("eh13") !== -1 ||
            blob.indexOf("handsfree") !== -1) {
            return "headphone";
        }
        if (blob.indexOf("hdmi") !== -1 || blob.indexOf("displayport") !== -1 || blob.indexOf("video-display") !== -1) {
            return "hdmi";
        }
        return "speaker";
    }

    // Keep default audio sink properties live and responsive
    PwObjectTracker { objects: audioSink !== null ? [audioSink] : [] }


    // ---------------------------------------------------------------------
    // WiFi Manager Properties
    // ---------------------------------------------------------------------
    property bool showWifiMenu: false
    property var wifiData: ({ "wifi_enabled": true, "active_ssid": "", "active_ip": "", "networks": [] })
    readonly property var wifiNetworks: (root.wifiData && root.wifiData.networks) ? root.wifiData.networks : []
    readonly property bool isWifiConnected: root.wifiData && (root.wifiData.active_ssid !== "" && root.wifiData.active_ssid !== null)
    property bool isScanningWifi: false
    property string connectingWifiSsid: ""
    property string passwordPromptSsid: ""
    property string enteredPassword: ""
    property bool showPasswordText: false
    property bool showWifiQrView: false
    property bool loadingWifiQr: false
    property bool showQrPasswordText: false
    property bool qrPasswordCopied: false
    property var wifiQrData: ({ "success": false, "ssid": "", "security": "WPA", "password": "", "size": 0, "matrix": [] })

    // ---------------------------------------------------------------------
    // Bluetooth Manager Properties (Ctrl + Super + B — Pure BlueZ Native)
    // ---------------------------------------------------------------------
    property bool showBluetoothMenu: false
    property var btData: ({ "bt_enabled": true, "active_device": "", "connected_count": 0, "devices": [] })
    readonly property var btDevices: (root.btData && root.btData.devices) ? root.btData.devices : []
    readonly property bool isBtConnected: root.btData && (root.btData.connected_count > 0)
    property bool isScanningBt: false
    property string busyBtMac: ""

    property bool showVolume: false
    property int lastVolumePercent: -1
    property bool lastMutedState: false
    property bool audioSyncReady: false

    // ---------------------------------------------------------------------
    // Display Brightness Integration (Nothing OS Dot-Matrix HUD)
    // ---------------------------------------------------------------------
    property real brightnessLevel: 0.36
    readonly property int brightnessPercent: Math.round(brightnessLevel * 100)
    property bool showBrightness: false
    property int lastBrightnessPercent: -1
    property bool brightnessSyncReady: false
    readonly property int brightnessBodyW: 248

    // ---------------------------------------------------------------------
    // Delayed Screenshot Countdown Integration (Super + Print)
    // ---------------------------------------------------------------------
    property bool showScreenshotCountdown: false
    property int screenshotCountdownSec: 0
    property int screenshotCountdownTotal: 5
    property string screenshotCountdownMode: "FULL"
    readonly property int countdownBodyW: 238

    IpcHandler {
        target: "screenshot"
        function countdown(sec: int, total: int, mode: string): void {
            root.showVolume = false;
            root.showBrightness = false;
            root.screenshotCountdownSec = sec;
            root.screenshotCountdownTotal = total > 0 ? total : 5;
            root.screenshotCountdownMode = mode ? mode : "FULL";
            root.showScreenshotCountdown = true;
        }
        function hide(): void {
            root.showScreenshotCountdown = false;
        }
    }

    Component.onCompleted: {
        root.queryWifi();
        root.queryBrightness();
    }

    onVolumePercentChanged: {
        if (!audioSyncReady) {
            lastVolumePercent = volumePercent;
            return;
        }
        if (volumePercent !== lastVolumePercent) {
            lastVolumePercent = volumePercent;
            triggerVolumeOsd();
        }
    }

    onIsMutedChanged: {
        if (!audioSyncReady) {
            lastMutedState = isMuted;
            return;
        }
        if (isMuted !== lastMutedState) {
            lastMutedState = isMuted;
            triggerVolumeOsd();
        }
    }

    Timer {
        interval: 800
        running: true
        onTriggered: root.audioSyncReady = true
    }

    function triggerVolumeOsd() {
        root.showBrightness = false;
        root.showVolume = true;
        volumeDismissTimer.restart();
    }

    Timer {
        id: volumeDismissTimer
        interval: root.volumeTimeoutMs
        onTriggered: root.showVolume = false
    }

    function setVolumeDelta(delta: real): void {
        if (!audioReady) return;
        audioSink.audio.muted = false;
        audioSink.audio.volume = Math.max(0.0, Math.min(1.0, volumeLevel + delta));
    }

    function toggleMute(): void {
        if (!audioReady) return;
        audioSink.audio.muted = !audioSink.audio.muted;
    }

    // ---------------------------------------------------------------------
    // Brightness Control & Hardware Sync Functions
    // ---------------------------------------------------------------------
    Timer {
        interval: 1000
        running: true
        onTriggered: {
            root.brightnessSyncReady = true;
            root.queryBrightness();
        }
    }

    function triggerBrightnessOsd(): void {
        root.showVolume = false;
        root.showBrightness = true;
        brightnessDismissTimer.restart();
    }

    Timer {
        id: brightnessDismissTimer
        interval: root.brightnessTimeoutMs
        onTriggered: root.showBrightness = false
    }

    function adjustBrightnessDelta(delta: int): void {
        var currentPct = root.brightnessPercent;
        var newPct = Math.max(1, Math.min(100, currentPct + delta));
        root.brightnessLevel = newPct / 100.0;
        root.lastBrightnessPercent = newPct;
        root.triggerBrightnessOsd();

        if (delta > 0) {
            Quickshell.execDetached(["brightnessctl", "-e4", "-n2", "set", delta + "%+"]);
        } else {
            Quickshell.execDetached(["brightnessctl", "-e4", "-n2", "set", Math.abs(delta) + "%-"]);
        }
        brightnessSyncTimer.restart();
    }

    function setBrightnessPercent(pct: int): void {
        var target = Math.max(1, Math.min(100, pct));
        root.brightnessLevel = target / 100.0;
        root.lastBrightnessPercent = target;
        root.triggerBrightnessOsd();
        Quickshell.execDetached(["brightnessctl", "-e4", "-n2", "set", target + "%"]);
        brightnessSyncTimer.restart();
    }

    Timer {
        id: brightnessSyncTimer
        interval: 150
        repeat: false
        onTriggered: root.queryBrightness()
    }

    Process {
        id: queryBrightnessProc
        command: ["brightnessctl", "-m"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var out = text.trim();
                // Format: intel_backlight,backlight,34248,36%,96000
                var parts = out.split(",");
                if (parts.length >= 4) {
                    var pctStr = parts[3].replace("%", "").trim();
                    var pct = parseInt(pctStr);
                    if (!isNaN(pct)) {
                        if (root.brightnessSyncReady && root.lastBrightnessPercent !== -1 && Math.abs(pct - root.lastBrightnessPercent) >= 2) {
                            root.brightnessLevel = pct / 100.0;
                            root.lastBrightnessPercent = pct;
                            root.triggerBrightnessOsd();
                        } else {
                            root.brightnessLevel = pct / 100.0;
                            root.lastBrightnessPercent = pct;
                        }
                    }
                }
            }
        }
    }

    function queryBrightness(): void {
        if (!queryBrightnessProc.running) {
            queryBrightnessProc.running = true;
        }
    }

    Timer {
        id: backlightWatcher
        interval: 2000
        repeat: true
        running: true
        onTriggered: {
            if (!root.showBrightness) {
                root.queryBrightness();
            }
        }
    }

    // ---------------------------------------------------------------------
    // Quickshell IPC Handler for Brightness: qs ipc call brightness <cmd>
    // ---------------------------------------------------------------------
    IpcHandler {
        target: "brightness"

        function up(): void {
            root.adjustBrightnessDelta(5);
        }
        function down(): void {
            root.adjustBrightnessDelta(-5);
        }
        function show(): void {
            root.queryBrightness();
            root.triggerBrightnessOsd();
        }
        function set(pct: int): void {
            root.setBrightnessPercent(pct);
        }
    }

    // ---------------------------------------------------------------------
    // Geometry & Smooth Hardware-Accelerated Sizing
    // ---------------------------------------------------------------------
    readonly property int baseBodyW: 168
    readonly property int volumeBodyW: 248
    readonly property int statusBodyW: Math.max(336, Math.min(540, Math.ceil(statusPeekRow.implicitWidth) + 38))
    readonly property int reliefBodyW: 420
    readonly property int rageBodyW: 468
    readonly property int displayBodyW: 460
    readonly property int wifiBodyW: 340
    readonly property int btBodyW: 348
    property real animatedBodyW: {
        if (showBluetoothMenu) return btBodyW;
        if (showWifiMenu) return wifiBodyW;
        if (showDisplayMenu) return displayBodyW;
        if (showScreenshotCountdown) return countdownBodyW;
        if (showBrightness) return brightnessBodyW;
        if (showVolume) return volumeBodyW;
        if (showBatteryRage) return rageBodyW;
        if (showBatteryRelief) return reliefBodyW;
        if (showStatusPeek) return statusBodyW;
        return baseBodyW;
    }

    Behavior on animatedBodyW {
        NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic }
    }

    readonly property int baseNotchH: 38
    readonly property int statusNotchH: 42
    readonly property int reliefNotchH: 54
    readonly property int rageNotchH: 64
    readonly property int displayNotchH: 84
    readonly property int wifiNotchH: root.showWifiQrView ? 316 : 284
    readonly property int btNotchH: 284
    property real animatedNotchH: {
        if (showBluetoothMenu) return btNotchH;
        if (showWifiMenu) return wifiNotchH;
        if (showDisplayMenu) return displayNotchH;
        if (showBatteryRage) return rageNotchH;
        if (showBatteryRelief) return reliefNotchH;
        if (showStatusPeek) return statusNotchH;
        return baseNotchH;
    }

    Behavior on animatedNotchH {
        NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic }
    }

    readonly property int notchH: 38
    readonly property int bottomRadius: 14
    readonly property int shoulder: 10     // concave fillet on each side

    readonly property int eyeW: 36
    readonly property int eyeH: 18
    readonly property int eyeGap: 26
    readonly property int pupilSize: 12

    // Full-screen transparent layer-shell window; click-through outside notchVisual when menus are closed
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"


    // ---------------------------------------------------------------------
    // WiFi Manager Integration (Nothing OS Dot-Matrix Style)
    // ---------------------------------------------------------------------
    function toggleWifiMenu(): void {
        if (root.showWifiMenu) {
            root.closeWifiMenu();
        } else {
            root.openWifiMenu();
        }
    }

    function openWifiMenu(): void {
        root.showDisplayMenu = false;
        root.showBluetoothMenu = false;
        root.showVolume = false;
        root.showWifiMenu = true;
        root.passwordPromptSsid = "";
        root.enteredPassword = "";
        root.showWifiQrView = false;
        root.showQrPasswordText = false;
        root.qrPasswordCopied = false;
        root.queryWifi();
    }

    function closeWifiMenu(): void {
        root.showWifiMenu = false;
        root.passwordPromptSsid = "";
        root.enteredPassword = "";
        root.showWifiQrView = false;
        root.showQrPasswordText = false;
        root.qrPasswordCopied = false;
    }

    function openWifiQr(ssid: string): void {
        root.loadingWifiQr = true;
        root.showWifiQrView = true;
        root.showQrPasswordText = false;
        root.qrPasswordCopied = false;
        root.passwordPromptSsid = "";
        shareWifiProc.targetSsid = ssid ? ssid : "";
        shareWifiProc.running = false;
        shareWifiProc.running = true;
    }

    function closeWifiQr(): void {
        root.showWifiQrView = false;
        root.showQrPasswordText = false;
        root.qrPasswordCopied = false;
    }

    function copyWifiQrPassword(): void {
        if (!root.wifiQrData || !root.wifiQrData.password) return;
        Quickshell.execDetached(["wl-copy", root.wifiQrData.password]);
        root.qrPasswordCopied = true;
        qrCopyResetTimer.restart();
    }

    function queryWifi(): void {
        root.isScanningWifi = true;
        queryWifiProc.running = false;
        queryWifiProc.running = true;
    }

    function toggleWifiRadio(): void {
        toggleWifiProc.running = false;
        toggleWifiProc.running = true;
    }

    function connectToNetwork(ssid, pwd): void {
        root.connectingWifiSsid = ssid;
        connectWifiProc.targetSsid = ssid;
        connectWifiProc.targetPwd = pwd ? pwd : "";
        connectWifiProc.running = false;
        connectWifiProc.running = true;
    }

    function disconnectCurrent(): void {
        disconnectWifiProc.running = false;
        disconnectWifiProc.running = true;
    }

    IpcHandler {
        target: "wifi"
        function toggle(): void { root.toggleWifiMenu(); }
        function scan(): void { root.queryWifi(); }
        function open(): void { root.openWifiMenu(); }
        function close(): void { root.closeWifiMenu(); }
    }

    Process {
        id: queryWifiProc
        command: ["python3", Quickshell.shellDir + "/notch/wifi.py", "scan"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.isScanningWifi = false;
                try {
                    let raw = this.text.trim();
                    if (raw) root.wifiData = JSON.parse(raw);
                } catch (e) {}
            }
        }
    }

    Process {
        id: toggleWifiProc
        command: ["python3", Quickshell.shellDir + "/notch/wifi.py", "toggle"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.queryWifi()
        }
    }

    Process {
        id: connectWifiProc
        property string targetSsid: ""
        property string targetPwd: ""
        command: targetPwd ? ["python3", Quickshell.shellDir + "/notch/wifi.py", "connect", targetSsid, targetPwd]
                           : ["python3", Quickshell.shellDir + "/notch/wifi.py", "connect", targetSsid]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.connectingWifiSsid = "";
                let ok = false;
                try {
                    let res = JSON.parse(this.text.trim());
                    ok = !!res.success;
                } catch (e) {}

                if (ok) {
                    root.passwordPromptSsid = "";
                    root.enteredPassword = "";
                    root.showPasswordText = false;
                } else if (connectWifiProc.targetSsid !== "") {
                    // If saved connection failed (e.g. password changed/missing), open password input
                    root.passwordPromptSsid = connectWifiProc.targetSsid;
                }
                root.queryWifi();
            }
        }
    }

    Process {
        id: disconnectWifiProc
        command: ["python3", Quickshell.shellDir + "/notch/wifi.py", "disconnect"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.queryWifi()
        }
    }

    Timer {
        id: qrCopyResetTimer
        interval: 1600
        repeat: false
        onTriggered: root.qrPasswordCopied = false
    }

    Process {
        id: shareWifiProc
        property string targetSsid: ""
        command: targetSsid !== ""
            ? ["python3", Quickshell.shellDir + "/notch/wifi.py", "share", targetSsid]
            : ["python3", Quickshell.shellDir + "/notch/wifi.py", "share"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.loadingWifiQr = false;
                try {
                    let raw = this.text.trim();
                    if (raw) {
                        root.wifiQrData = JSON.parse(raw);
                        qrDotCanvas.requestPaint();
                    }
                } catch (e) {}
            }
        }
    }

    // ---------------------------------------------------------------------
    // Bluetooth Manager Integration (Nothing OS Dot-Matrix Style — BlueZ)
    // ---------------------------------------------------------------------
    function toggleBluetoothMenu(): void {
        if (root.showBluetoothMenu) {
            root.closeBluetoothMenu();
        } else {
            root.openBluetoothMenu();
        }
    }

    function openBluetoothMenu(): void {
        root.showDisplayMenu = false;
        root.showWifiMenu = false;
        root.showVolume = false;
        root.showBrightness = false;
        root.showBluetoothMenu = true;
        root.busyBtMac = "";
        root.queryBluetooth(false);
    }

    function closeBluetoothMenu(): void {
        root.showBluetoothMenu = false;
        root.busyBtMac = "";
    }

    function queryBluetooth(doScan: bool): void {
        root.isScanningBt = true;
        queryBtProc.mode = doScan ? "scan" : "status";
        queryBtProc.running = false;
        queryBtProc.running = true;
    }

    function toggleBtRadio(): void {
        root.isScanningBt = true;
        toggleBtProc.running = false;
        toggleBtProc.running = true;
    }

    function connectBtDevice(mac: string): void {
        root.busyBtMac = mac;
        connectBtProc.targetMac = mac;
        connectBtProc.running = false;
        connectBtProc.running = true;
    }

    function disconnectBtDevice(mac: string): void {
        root.busyBtMac = mac;
        disconnectBtProc.targetMac = mac;
        disconnectBtProc.running = false;
        disconnectBtProc.running = true;
    }

    function forgetBtDevice(mac: string): void {
        root.busyBtMac = mac;
        forgetBtProc.targetMac = mac;
        forgetBtProc.running = false;
        forgetBtProc.running = true;
    }

    IpcHandler {
        target: "bluetooth"
        function toggle(): void { root.toggleBluetoothMenu(); }
        function open(): void { root.openBluetoothMenu(); }
        function close(): void { root.closeBluetoothMenu(); }
        function scan(): void { root.queryBluetooth(true); }
    }

    Process {
        id: queryBtProc
        property string mode: "status"
        command: ["python3", Quickshell.shellDir + "/notch/bluetooth.py", mode]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.isScanningBt = false;
                root.busyBtMac = "";
                try {
                    let raw = this.text.trim();
                    if (raw) root.btData = JSON.parse(raw);
                } catch (e) {}
            }
        }
    }

    Process {
        id: toggleBtProc
        command: ["python3", Quickshell.shellDir + "/notch/bluetooth.py", "toggle"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.isScanningBt = false;
                try {
                    let raw = this.text.trim();
                    if (raw) root.btData = JSON.parse(raw);
                } catch (e) {}
            }
        }
    }

    Process {
        id: connectBtProc
        property string targetMac: ""
        command: ["python3", Quickshell.shellDir + "/notch/bluetooth.py", "connect", targetMac]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.busyBtMac = "";
                try {
                    let raw = this.text.trim();
                    if (raw) root.btData = JSON.parse(raw);
                } catch (e) {}
            }
        }
    }

    Process {
        id: disconnectBtProc
        property string targetMac: ""
        command: ["python3", Quickshell.shellDir + "/notch/bluetooth.py", "disconnect", targetMac]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.busyBtMac = "";
                try {
                    let raw = this.text.trim();
                    if (raw) root.btData = JSON.parse(raw);
                } catch (e) {}
            }
        }
    }

    Process {
        id: forgetBtProc
        property string targetMac: ""
        command: ["python3", Quickshell.shellDir + "/notch/bluetooth.py", "forget", targetMac]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.busyBtMac = "";
                try {
                    let raw = this.text.trim();
                    if (raw) root.btData = JSON.parse(raw);
                } catch (e) {}
            }
        }
    }

    // ---------------------------------------------------------------------
    // Display / HDMI Projection Management (Super + P Windows-Style)
    // ---------------------------------------------------------------------
    property bool showDisplayMenu: false
    property int selectedDisplayIndex: 0
    property string activeDisplayMode: "laptop"

    ListModel {
        id: displayModesModel
        ListElement { modeId: "laptop";    label: "PC ONLY";   desc: "Laptop";  iconSource: "../assets/display-laptop.svg" }
        ListElement { modeId: "duplicate"; label: "DUPLICATE"; desc: "Mirror";  iconSource: "../assets/display-duplicate.svg" }
        ListElement { modeId: "extend";    label: "EXTEND";    desc: "Dual";    iconSource: "../assets/display-extend.svg" }
        ListElement { modeId: "second";    label: "SECOND";    desc: "HDMI";    iconSource: "../assets/display-second.svg" }
    }

    Timer {
        id: displayAutoApplyTimer
        interval: root.displayTimeoutMs
        onTriggered: root.confirmAndCloseDisplay()
    }

    Timer {
        id: displayDismissTimer
        interval: 600
        onTriggered: root.showDisplayMenu = false
    }

    function triggerDisplayMenu(): void {
        if (!showDisplayMenu) {
            showDisplayMenu = true;
            queryDisplayProc.running = true;
        } else {
            // Cycle through options on subsequent Super + P
            selectedDisplayIndex = (selectedDisplayIndex + 1) % displayModesModel.count;
        }
        displayAutoApplyTimer.restart();
    }

    function selectAndApply(idx: int): void {
        selectedDisplayIndex = idx;
        applyCurrentDisplayMode();
        displayDismissTimer.restart();
    }

    function confirmAndCloseDisplay(): void {
        applyCurrentDisplayMode();
        root.showDisplayMenu = false;
    }

    function applyCurrentDisplayMode(): void {
        if (selectedDisplayIndex >= 0 && selectedDisplayIndex < displayModesModel.count) {
            let m = displayModesModel.get(selectedDisplayIndex).modeId;
            activeDisplayMode = m;
            applyDisplayProc.targetMode = m;
            applyDisplayProc.running = true;
        }
    }

    IpcHandler {
        target: "display"
        function toggle(): void { root.triggerDisplayMenu(); }
        function next(): void {
            root.selectedDisplayIndex = (root.selectedDisplayIndex + 1) % displayModesModel.count;
            displayAutoApplyTimer.restart();
        }
        function prev(): void {
            root.selectedDisplayIndex = (root.selectedDisplayIndex + displayModesModel.count - 1) % displayModesModel.count;
            displayAutoApplyTimer.restart();
        }
        function select(idx: int): void { root.selectAndApply(idx); }
        function apply(): void { root.confirmAndCloseDisplay(); }
        function close(): void { root.showDisplayMenu = false; }
    }

    Process {
        id: queryDisplayProc
        command: ["python3", Quickshell.shellDir + "/notch/display.py", "get"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                let current = this.text.trim();
                for (let i = 0; i < displayModesModel.count; ++i) {
                    if (displayModesModel.get(i).modeId === current) {
                        root.selectedDisplayIndex = i;
                        root.activeDisplayMode = current;
                        break;
                    }
                }
            }
        }
    }

    Process {
        id: applyDisplayProc
        property string targetMode: "laptop"
        command: ["python3", Quickshell.shellDir + "/notch/display.py", targetMode]
        running: false
    }

    // Stable screen-space center coordinate (tidak pernah goyang saat notch resize)
    readonly property real screenCenterX: root.screen ? (root.screen.x + root.screen.width / 2) : 960
    readonly property real originY: root.screen ? root.screen.y : 0

    // Latest global cursor position and active window class (fed by cursor.py)
    property real cursorX: screenCenterX
    property real cursorY: 400
    property string activeAppClass: "none"
    property int workspaceWindows: 0

    // Auto-hide & window focus intelligence + Dynamic Island Hover Status Capsule
    readonly property bool isAntigravityActive: activeAppClass.toLowerCase().indexOf("antigravity") !== -1 || activeAppClass.toLowerCase().indexOf("code") !== -1
    readonly property bool hasActiveWindow: activeAppClass !== "none" && activeAppClass !== ""
    readonly property bool hasWindow: hasActiveWindow || workspaceWindows > 0

    // Live Clock for Status Capsule
    SystemClock {
        id: notchClock
        precision: SystemClock.Minutes
    }

    // Battery & WiFi Status + Low Battery Rage (<= 15%) & Charger Relief Mode
    property int batteryPct: 100
    property string batteryStatus: "Full"
    property string prevBatteryStatus: ""
    property string activeWifiSsid: "WIFI"
    property bool activeWifiConnected: true

    property int lowBatteryThreshold: 15
    property bool isBatterySnoozed: false
    property bool testRageOverride: false
    property bool showBatteryRelief: false

    readonly property var rageMessages: [
        "CHARGE YOUR FUCKING LAPTOP RIGHT NOW!",
        "PLUG ME IN BEFORE I DIE MOTHERFUCKER!",
        "I'M DYING HERE · FIND THE DAMN CHARGER!",
        "FEED ME ELECTRICITY RIGHT FUCKING NOW!",
        "STOP IGNORING ME · PLUG THE CHARGER IN!"
    ]
    property int rageMessageIdx: 0

    readonly property var reliefMessages: [
        "AHHH LEGA... SWEET FUCKING ELECTRICITY ⚡",
        "FINALLY PLUGGED IN · THANK YOU BRE ⚡",
        "POWER CONNECTED · NASIB AMAN SEKARANG ⚡"
    ]
    property int reliefMessageIdx: 0

    readonly property bool showBatteryRage: {
        if (root.showBatteryRelief) return false;
        if (root.testRageOverride) return true;
        if (root.isBatterySnoozed) return false;
        return root.batteryPct <= root.lowBatteryThreshold &&
               root.batteryStatus !== "Charging" &&
               root.batteryStatus !== "Full";
    }

    onShowBatteryRageChanged: {
        if (showBatteryRage) {
            root.rageMessageIdx = Math.floor(Math.random() * root.rageMessages.length);
        }
    }

    // Cycle savage message every 4.5s while raging
    Timer {
        interval: 4500
        running: root.showBatteryRage
        repeat: true
        onTriggered: {
            root.rageMessageIdx = (root.rageMessageIdx + 1) % root.rageMessages.length;
        }
    }

    // Snooze timer (4 minutes when user clicks the raging notch in an emergency)
    Timer {
        id: batterySnoozeTimer
        interval: 240000
        repeat: false
        onTriggered: {
            root.isBatterySnoozed = false;
        }
    }

    // Relief display duration (3.2s after plugging in charger, then auto-hide)
    Timer {
        id: batteryReliefTimer
        interval: 3200
        repeat: false
        onTriggered: {
            root.showBatteryRelief = false;
        }
    }

    function triggerChargerRelief(): void {
        root.testRageOverride = false;
        root.isBatterySnoozed = false;
        root.reliefMessageIdx = Math.floor(Math.random() * root.reliefMessages.length);
        root.showBatteryRelief = true;
        batteryReliefTimer.restart();
    }

    IpcHandler {
        target: "battery"
        function rage(): void {
            root.showBatteryRelief = false;
            root.isBatterySnoozed = false;
            root.rageMessageIdx = Math.floor(Math.random() * root.rageMessages.length);
            root.testRageOverride = true;
        }
        function relief(): void {
            root.triggerChargerRelief();
        }
        function stop(): void {
            root.testRageOverride = false;
            root.showBatteryRelief = false;
        }
    }

    function syncBatteryState(newPct: int, newStatus: string): void {
        // Detect charger plugged in!
        if (root.prevBatteryStatus !== "" &&
            root.prevBatteryStatus !== "Charging" &&
            root.prevBatteryStatus !== "Full" &&
            (newStatus === "Charging" || newStatus === "Full") &&
            (root.showBatteryRage || newPct <= root.lowBatteryThreshold + 5)) {
            root.triggerChargerRelief();
        }
        if (newStatus === "Charging" || newStatus === "Full") {
            root.isBatterySnoozed = false;
            root.testRageOverride = false;
        }

        root.prevBatteryStatus = newStatus;
        root.batteryPct = newPct;
        root.batteryStatus = newStatus;
    }

    // Real-time D-Bus UPower listener (instant 0ms reaction when AC charger is plugged/unplugged)
    readonly property var upowerDev: UPower.displayDevice
    Connections {
        target: UPower
        function onOnBatteryChanged() {
            var pct = root.upowerDev ? Math.round(root.upowerDev.percentage * 100) : root.batteryPct;
            var st = UPower.onBattery ? "Discharging" : (pct >= 100 ? "Full" : "Charging");
            root.syncBatteryState(pct, st);
        }
    }
    Connections {
        target: root.upowerDev
        function onStateChanged() {
            if (!root.upowerDev) return;
            var pct = Math.round(root.upowerDev.percentage * 100);
            var st = "Discharging";
            if (!UPower.onBattery || root.upowerDev.state === UPowerDeviceState.Charging || root.upowerDev.state === UPowerDeviceState.PendingCharge) {
                st = (root.upowerDev.state === UPowerDeviceState.FullyCharged || pct >= 100) ? "Full" : "Charging";
            } else if (root.upowerDev.state === UPowerDeviceState.FullyCharged) {
                st = "Full";
            }
            root.syncBatteryState(pct, st);
        }
        function onPercentageChanged() {
            if (!root.upowerDev) return;
            root.batteryPct = Math.round(root.upowerDev.percentage * 100);
        }
    }

    Process {
        id: notchStatusProc
        command: ["python3", Quickshell.shellDir + "/notch/status.py"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let raw = this.text.trim();
                    if (raw) {
                        let d = JSON.parse(raw);
                        let newPct = d.battery_pct !== undefined ? d.battery_pct : root.batteryPct;
                        let newStatus = d.battery_status !== undefined ? d.battery_status : root.batteryStatus;
                        root.syncBatteryState(newPct, newStatus);
                        if (d.wifi_ssid !== undefined) root.activeWifiSsid = d.wifi_ssid;
                        if (d.wifi_connected !== undefined) root.activeWifiConnected = d.wifi_connected;
                    }
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 2500
        running: true
        repeat: true
        onTriggered: {
            if (!notchStatusProc.running) notchStatusProc.running = true;
        }
    }

    // ---------------------------------------------------------------------
    // System Update Indicator (Fedora DNF + Flatpak, 24h Cache + Manual Refresh)
    // ---------------------------------------------------------------------
    property var settingsRef: null
    property var updatesData: ({ "total": 0, "dnf_count": 0, "flatpak_count": 0, "updated_at": "", "packages": [] })
    readonly property int pendingUpdatesCount: (updatesData && updatesData.total) ? updatesData.total : 0
    property bool checkingUpdates: false

    function checkUpdates(forceRefresh: bool): void {
        if (updatesCheckProc.running) return;
        root.checkingUpdates = true;
        updatesCheckProc.mode = forceRefresh ? "refresh" : "status";
        updatesCheckProc.running = true;
    }

    Process {
        id: updatesCheckProc
        property string mode: "status"
        command: ["python3", Quickshell.shellDir + "/settings/updates.py", mode]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.checkingUpdates = false;
                try {
                    let raw = this.text.trim();
                    if (raw) root.updatesData = JSON.parse(raw);
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 86400000 // 24 hours
        running: true
        repeat: true
        onTriggered: root.checkUpdates(true)
    }

    IpcHandler {
        target: "updates"
        function refresh(): void { root.checkUpdates(true); }
        function reload(): void { root.checkUpdates(false); }
    }

    // Hover detection:
    // - When notch is tucked away: flick cursor to top edge (cursorY <= 10) near center
    // - When notch is visible: keep open while cursor is inside the expanded notch capsule
    property bool showStatusPeek: false
    readonly property bool rawHoverNotch: {
        if (showStatusPeek || !hasWindow) {
            return cursorY <= (root.animatedNotchH + 10) && Math.abs(cursorX - screenCenterX) <= (root.animatedBodyW / 2 + 24);
        }
        return cursorY <= 10 && Math.abs(cursorX - screenCenterX) <= 190;
    }

    onRawHoverNotchChanged: {
        if (rawHoverNotch) {
            hoverHoldTimer.stop();
            root.showStatusPeek = true;
            if (!notchStatusProc.running) notchStatusProc.running = true;
        } else {
            hoverHoldTimer.restart();
        }
    }

    Timer {
        id: hoverHoldTimer
        interval: 480
        repeat: false
        onTriggered: {
            if (!root.rawHoverNotch) {
                root.showStatusPeek = false;
            }
        }
    }

    readonly property bool isHoveringTop: root.rawHoverNotch || root.showStatusPeek

    readonly property bool shouldHide: {
        // Jangan sembunyikan jika menu WiFi sedang dibuka
        if (showWifiMenu || showBluetoothMenu) return false;
        // Jangan sembunyikan jika menu Display / HDMI sedang dibuka
        if (showDisplayMenu) return false;
        // Jangan sembunyikan jika volume, brightness, atau countdown screenshot sedang aktif
        if (showVolume || showBrightness || showScreenshotCountdown) return false;
        // Force drop-down saat baterai <= 15% (Rage Mode) atau saat charger baru dicolok (Relief Mode)
        if (showBatteryRage || showBatteryRelief) return false;
        // Munculkan jika user mengarahkan kursor ke ujung atas layar / notch (hover-to-peek)
        if (isHoveringTop) return false;

        if (autoHideMode === "any_window") {
            // Sembunyikan jika ada jendela aplikasi apapun terbuka/aktif (misal terminal, browser, dsb)
            return hasWindow;
        } else if (autoHideMode === "not_antigravity") {
            // Sembunyikan ketika window aktif dan window tersebut BUKAN Antigravity
            return hasActiveWindow && !isAntigravityActive;
        } else if (autoHideMode === "antigravity") {
            // Sembunyikan ketika window Antigravity sedang aktif
            return isAntigravityActive;
        }
        return false;
    }

    Process {
        id: cursorProc
        command: ["python3", Quickshell.shellDir + "/notch/cursor.py"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                const p = data.trim().split(" ");
                if (p.length >= 2) {
                    root.cursorX = Number(p[0]);
                    root.cursorY = Number(p[1]);
                    if (p.length >= 3) {
                        root.activeAppClass = p[2];
                    }
                    if (p.length >= 4) {
                        root.workspaceWindows = Number(p[3]);
                    }
                }
            }
        }
        onRunningChanged: if (!running) restartTimer.start()
    }

    Timer {
        id: restartTimer
        interval: 2000
        onTriggered: cursorProc.running = true
    }

    // When a menu is open, capture clicks anywhere outside notchVisual to dismiss it (same pattern as Sidebar/Wallpaper)
    mask: Region {
        x: (root.isMenuOpen || root.showDisplayMenu) ? 0 : Math.round(notchVisual.x)
        y: 0
        width: (root.isMenuOpen || root.showDisplayMenu) ? root.width : Math.round(notchVisual.width)
        height: (root.isMenuOpen || root.showDisplayMenu) ? root.height : (root.shouldHide ? 0 : Math.round(notchVisual.height + notchVisual.y))
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.isMenuOpen || root.showDisplayMenu
        hoverEnabled: false
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: {
            if (root.showDisplayMenu) {
                displayAutoApplyTimer.stop();
                root.showDisplayMenu = false;
            }
            if (root.isMenuOpen) {
                root.closeAllMenus();
            }
        }
    }

    // ---------------------------------------------------------------------
    // Visual Notch Container (Smoothly animates width inside stable window)
    // ---------------------------------------------------------------------
    Item {
        id: notchVisual
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.shouldHide ? -notchVisual.height : 0
        opacity: root.shouldHide ? 0.0 : 1.0
        width: Math.round(root.animatedBodyW + root.shoulder * 2)
        height: Math.round(root.animatedNotchH)

        Behavior on y {
            NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
        }

        Behavior on opacity {
            NumberAnimation { duration: 200 }
        }

        // GPU-Accelerated Notch Shape with Smooth Concave Top Shoulders
        Shape {
            id: notchShape
            anchors.fill: parent
            layer.enabled: true
            layer.samples: 4

            ShapePath {
                fillColor: "#000000"
                strokeColor: "transparent"
                startX: 0
                startY: 0

                // Top-Left Concave Shoulder
                PathQuad {
                    x: root.shoulder
                    y: root.shoulder
                    controlX: root.shoulder
                    controlY: 0
                }

                // Left Edge down to bottom-left corner
                PathLine {
                    x: root.shoulder
                    y: notchVisual.height - root.bottomRadius
                }

                // Bottom-Left Rounded Corner
                PathQuad {
                    x: root.shoulder + root.bottomRadius
                    y: notchVisual.height
                    controlX: root.shoulder
                    controlY: notchVisual.height
                }

                // Bottom Edge across to bottom-right corner
                PathLine {
                    x: notchVisual.width - root.shoulder - root.bottomRadius
                    y: notchVisual.height
                }

                // Bottom-Right Rounded Corner
                PathQuad {
                    x: notchVisual.width - root.shoulder
                    y: notchVisual.height - root.bottomRadius
                    controlX: notchVisual.width - root.shoulder
                    controlY: notchVisual.height
                }

                // Right Edge up to top-right shoulder
                PathLine {
                    x: notchVisual.width - root.shoulder
                    y: root.shoulder
                }

                // Top-Right Concave Shoulder
                PathQuad {
                    x: notchVisual.width
                    y: 0
                    controlX: notchVisual.width - root.shoulder
                    controlY: 0
                }
            }
        }

        // Wheel adjustment & Right-click to mute directly on notch
        WheelHandler {
            enabled: !root.showDisplayMenu && !root.showWifiMenu && !root.showBluetoothMenu
            onWheel: function(event) {
                let delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.pixelDelta.y;
                if (root.showBrightness) {
                    if (delta > 0) root.adjustBrightnessDelta(5);
                    else if (delta < 0) root.adjustBrightnessDelta(-5);
                } else {
                    if (delta > 0) root.setVolumeDelta(0.05);
                    else if (delta < 0) root.setVolumeDelta(-0.05);
                }
                event.accepted = true;
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: !root.showDisplayMenu && !root.showWifiMenu && !root.showBluetoothMenu && !root.showVolume && !root.showBrightness
            acceptedButtons: Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleMute()
        }


        // Left-click on notch: cancel countdown, close open notch menu, snooze rage, or toggle WiFi menu
        MouseArea {
            anchors.fill: parent
            enabled: !root.showVolume && !root.showBrightness
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.showScreenshotCountdown) {
                    Quickshell.execDetached(["rm", "-f", "/tmp/glyph_screenshot_pid"]);
                    root.showScreenshotCountdown = false;
                } else if (root.showDisplayMenu) {
                    displayAutoApplyTimer.stop();
                    root.showDisplayMenu = false;
                } else if (root.isMenuOpen) {
                    root.closeAllMenus();
                } else if (root.showBatteryRage) {
                    root.testRageOverride = false;
                    root.isBatterySnoozed = true;
                    batterySnoozeTimer.restart();
                } else if (root.showBatteryRelief) {
                    root.showBatteryRelief = false;
                } else {
                    root.toggleWifiMenu();
                }
            }
        }

        // -----------------------------------------------------------------
        // DEFAULT VIEW: Interactive Angry Eyes (when idle & not hovered)
        // -----------------------------------------------------------------
        Row {
            id: eyeRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 1
            spacing: root.eyeGap

            readonly property bool activeView: !root.showScreenshotCountdown && !root.showVolume && !root.showBrightness && !root.showDisplayMenu && !root.showWifiMenu && !root.showBluetoothMenu && !root.showBatteryRage && !root.showBatteryRelief && !root.showStatusPeek
            opacity: activeView ? 1.0 : 0.0
            scale: activeView ? 1.0 : 0.85
            visible: activeView || opacity > 0.05

            Behavior on opacity { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }
            Behavior on scale   { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }

            Eye { side: -1 }
            Eye { side: 1 }
        }

        // -----------------------------------------------------------------
        // LOW BATTERY RAGE VIEW (<= 15%): Furious Red Eyes + Savage Text + Plug Animation
        // -----------------------------------------------------------------
        Row {
            id: batteryRageRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14

            readonly property bool activeView: root.showBatteryRage && !root.showVolume && !root.showBrightness && !root.showDisplayMenu && !root.showWifiMenu && !root.showBluetoothMenu
            opacity: activeView ? 1.0 : 0.0
            scale: activeView ? 1.0 : 0.88
            visible: activeView || opacity > 0.05

            Behavior on opacity { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }
            Behavior on scale   { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }

            // 1. Left: Vibrating Furious Crimson Eyes
            Item {
                width: 68
                height: 32
                anchors.verticalCenter: parent.verticalCenter

                property real shakeOffset: 0
                SequentialAnimation on shakeOffset {
                    running: batteryRageRow.activeView
                    loops: Animation.Infinite
                    NumberAnimation { to: -2.2; duration: 45 }
                    NumberAnimation { to: 2.2;  duration: 45 }
                    NumberAnimation { to: -1.5; duration: 45 }
                    NumberAnimation { to: 0;    duration: 90 }
                    PauseAnimation  { duration: 350 }
                }

                Row {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: parent.shakeOffset
                    spacing: 8

                    Repeater {
                        model: [-1, 1]
                        delegate: Item {
                            width: 26
                            height: 16
                            Rectangle {
                                id: rageEyeMask
                                anchors.fill: parent
                                radius: 8
                                visible: false
                            }
                            Item {
                                anchors.fill: parent
                                layer.enabled: true
                                layer.effect: OpacityMask { maskSource: rageEyeMask }

                                Rectangle {
                                    anchors.fill: parent
                                    color: "#FF3B30"
                                }
                                Rectangle {
                                    width: 8
                                    height: 8
                                    radius: 4
                                    color: "#000000"
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: 1
                                }
                                // Steep Angry V-Brow
                                Rectangle {
                                    width: 38
                                    height: 16
                                    color: "#000000"
                                    x: -6
                                    y: -9
                                    rotation: -22 * modelData
                                    transformOrigin: Item.Center
                                    antialiasing: true
                                }
                            }
                        }
                    }
                }
            }

            // 2. Center: Critical Battery % + Varied Savage Text
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                width: 274

                Row {
                    spacing: 6
                    Text {
                        text: "⚠ CRITICAL · " + root.batteryPct + "%"
                        font.family: fontNdot57.name || "monospace"
                        font.pixelSize: 12
                        color: "#FF3B30"
                    }
                    Text {
                        text: "[CLICK TO SNOOZE]"
                        font.family: fontNMono.name || "monospace"
                        font.pixelSize: 8
                        color: Qt.rgba(1.0, 1.0, 1.0, 0.38)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Text {
                    width: parent.width
                    text: root.rageMessages[root.rageMessageIdx] || "CHARGE YOUR FUCKING LAPTOP RIGHT NOW!"
                    font.family: fontNType.name || "sans-serif"
                    font.pixelSize: 11
                    font.bold: true
                    color: "#FFFFFF"
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            // 3. Right: Animated Plug Thrusting into Socket
            Item {
                width: 68
                height: 36
                anchors.verticalCenter: parent.verticalCenter

                property real plugShift: 0
                SequentialAnimation on plugShift {
                    running: batteryRageRow.activeView
                    loops: Animation.Infinite
                    NumberAnimation { to: 13; duration: 340; easing.type: Easing.InOutQuad }
                    PauseAnimation  { duration: 120 }
                    NumberAnimation { to: 0;  duration: 260; easing.type: Easing.OutQuad }
                    PauseAnimation  { duration: 180 }
                }

                // Moving Cord + 2-Prong Plug
                Item {
                    x: parent.plugShift
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 20

                    // Cord
                    Rectangle {
                        x: 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: 10
                        height: 3
                        radius: 1.5
                        color: "#FFFFFF"
                    }
                    // Plug Body
                    Rectangle {
                        x: 9
                        anchors.verticalCenter: parent.verticalCenter
                        width: 13
                        height: 14
                        radius: 3
                        color: "#FFFFFF"
                    }
                    // Top Prong
                    Rectangle {
                        x: 21
                        y: 5
                        width: 7
                        height: 2.5
                        radius: 1
                        color: "#FF3B30"
                    }
                    // Bottom Prong
                    Rectangle {
                        x: 21
                        y: 12.5
                        width: 7
                        height: 2.5
                        radius: 1
                        color: "#FF3B30"
                    }
                }

                // Wall Socket Outlet on the Right
                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 24
                    radius: 4
                    color: Qt.rgba(1.0, 1.0, 1.0, 0.14)
                    border.width: 1.2
                    border.color: "#FF3B30"

                    // Top Slot
                    Rectangle {
                        x: 3
                        y: 6
                        width: 4
                        height: 3
                        radius: 1
                        color: "#FF3B30"
                    }
                    // Bottom Slot
                    Rectangle {
                        x: 3
                        y: 14
                        width: 4
                        height: 3
                        radius: 1
                        color: "#FF3B30"
                    }
                }
            }
        }

        // -----------------------------------------------------------------
        // CHARGER RELIEF VIEW: Happy Relieved Eyes (^ ^) + Plug Connected
        // -----------------------------------------------------------------
        Row {
            id: batteryReliefRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14

            readonly property bool activeView: root.showBatteryRelief && !root.showVolume && !root.showBrightness && !root.showDisplayMenu && !root.showWifiMenu && !root.showBluetoothMenu
            opacity: activeView ? 1.0 : 0.0
            scale: activeView ? 1.0 : 0.88
            visible: activeView || opacity > 0.05

            Behavior on opacity { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }
            Behavior on scale   { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }

            // 1. Left: Happy Relieved Eyes (^  ^)
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Repeater {
                    model: 2
                    delegate: Canvas {
                        width: 24
                        height: 16
                        onPaint: {
                            var ctx = getContext("2d");
                            ctx.reset();
                            ctx.beginPath();
                            ctx.arc(12, 14, 8, Math.PI * 1.15, Math.PI * 1.85, false);
                            ctx.lineWidth = 3.2;
                            ctx.lineCap = "round";
                            ctx.strokeStyle = "#30D158";
                            ctx.stroke();
                        }
                    }
                }
            }

            // 2. Center: Relieved Status & Message
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                width: 248

                Text {
                    text: "⚡ CHARGING CONNECTED · " + root.batteryPct + "%"
                    font.family: fontNdot57.name || "monospace"
                    font.pixelSize: 12
                    color: "#30D158"
                }

                Text {
                    width: parent.width
                    text: root.reliefMessages[root.reliefMessageIdx] || "AHHH LEGA... SWEET FUCKING ELECTRICITY ⚡"
                    font.family: fontNType.name || "sans-serif"
                    font.pixelSize: 11
                    font.bold: true
                    color: "#FFFFFF"
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            // 3. Right: Snapped-In Plug + Green Spark
            Item {
                width: 54
                height: 28
                anchors.verticalCenter: parent.verticalCenter

                // Cord
                Rectangle {
                    x: 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12
                    height: 3
                    radius: 1.5
                    color: "#30D158"
                }
                // Plug Body Snapped against Socket
                Rectangle {
                    x: 15
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14
                    height: 15
                    radius: 3
                    color: "#30D158"
                }
                // Socket
                Rectangle {
                    x: 30
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 22
                    radius: 4
                    color: Qt.rgba(0.19, 0.82, 0.35, 0.22)
                    border.width: 1.2
                    border.color: "#30D158"

                    Text {
                        anchors.centerIn: parent
                        text: "⚡"
                        font.pixelSize: 11
                    }
                }
            }
        }

        // -----------------------------------------------------------------
        // HOVER STATUS VIEW: Dynamic Island Status Capsule (Battery · Clock · WiFi)
        // -----------------------------------------------------------------
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, notchVisual.width - root.shoulder * 2 - 16)
            height: parent.height
            clip: true

            readonly property bool activeView: root.showStatusPeek && !root.showScreenshotCountdown && !root.showBatteryRage && !root.showBatteryRelief && !root.showVolume && !root.showBrightness && !root.showDisplayMenu && !root.showWifiMenu && !root.showBluetoothMenu
            opacity: activeView ? 1.0 : 0.0
            scale: activeView ? 1.0 : 0.90
            visible: activeView || opacity > 0.05

            Behavior on opacity { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }
            Behavior on scale   { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }

            Row {
                id: statusPeekRow
                anchors.centerIn: parent
                spacing: 14

            // 1. Left Segment: Battery Icon + Dot-Matrix Percentage
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: {
                        if (root.batteryStatus === "Charging") return "󰂄";
                        if (root.batteryPct >= 85) return "󰁹";
                        if (root.batteryPct >= 65) return "󰂀";
                        if (root.batteryPct >= 45) return "󰁾";
                        if (root.batteryPct >= 25) return "󰁼";
                        return "󰁺";
                    }
                    font.family: "FiraCode Nerd Font"
                    font.pixelSize: 15
                    color: {
                        if (root.batteryStatus === "Charging") return "#30D158";
                        if (root.batteryPct <= 20) return "#FF3B30";
                        return "#30D158";
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.batteryPct + "%"
                    font.family: fontNdot57.name || "monospace"
                    font.pixelSize: 15
                    color: (root.batteryPct <= 20 && root.batteryStatus !== "Charging") ? "#FF3B30" : "#FFFFFF"
                }
            }

            // Dot Separator
            Rectangle {
                width: 3
                height: 3
                radius: 1.5
                color: Qt.rgba(1.0, 1.0, 1.0, 0.32)
                anchors.verticalCenter: parent.verticalCenter
            }

            // 2. Center Segment: Live Clock & Short Date
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(notchClock.date, "HH:mm")
                    font.family: fontNdot57.name || "monospace"
                    font.pixelSize: 15
                    color: "#FFFFFF"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(notchClock.date, "ddd dd MMM").toUpperCase()
                    font.family: fontNMono.name || "monospace"
                    font.pixelSize: 10
                    font.letterSpacing: 0.6
                    color: Qt.rgba(1.0, 1.0, 1.0, 0.65)
                }
            }

            // Dot Separator
            Rectangle {
                width: 3
                height: 3
                radius: 1.5
                color: Qt.rgba(1.0, 1.0, 1.0, 0.32)
                anchors.verticalCenter: parent.verticalCenter
            }

            // 3. Right Segment: Active WiFi SSID
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Image {
                    width: 14
                    height: 14
                    anchors.verticalCenter: parent.verticalCenter
                    source: root.activeWifiConnected
                        ? Qt.resolvedUrl("../assets/wifi-dot.svg")
                        : Qt.resolvedUrl("../assets/wifi-off-dot.svg")
                    sourceSize: Qt.size(14, 14)
                    opacity: 0.9
                }

                Text {
                    id: statusWifiText
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.activeWifiSsid || "OFFLINE"
                    font.family: fontNMono.name || "monospace"
                    font.pixelSize: 10
                    font.letterSpacing: 0.6
                    color: root.activeWifiConnected ? "#FFFFFF" : Qt.rgba(1.0, 1.0, 1.0, 0.50)
                    width: Math.min(implicitWidth, 185)
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            // 4. Optional Update Indicator Segment (visible only when updates > 0)
            Rectangle {
                visible: root.pendingUpdatesCount > 0
                width: 3
                height: 3
                radius: 1.5
                color: Qt.rgba(1.0, 1.0, 1.0, 0.32)
                anchors.verticalCenter: parent.verticalCenter
            }

            Item {
                visible: root.pendingUpdatesCount > 0
                anchors.verticalCenter: parent.verticalCenter
                width: notchUpdRow.implicitWidth + 10
                height: 22

                Row {
                    id: notchUpdRow
                    anchors.centerIn: parent
                    spacing: 5

                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        color: "#D71921"
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "↑ " + root.pendingUpdatesCount
                        font.family: fontNdot57.name || "monospace"
                        font.pixelSize: 14
                        color: "#FFFFFF"
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.showStatusPeek = false;
                        if (root.settingsRef) root.settingsRef.openTab("updates");
                    }
                }
            }
            }
        }

        // -----------------------------------------------------------------
        // VOLUME VIEW: Nothing OS Dot-Matrix Volume OSD
        // -----------------------------------------------------------------
        Row {
            id: volumeOsdRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12

            opacity: (root.showVolume && !root.showBrightness && !root.showDisplayMenu && !root.showWifiMenu && !root.showBluetoothMenu) ? 1.0 : 0.0
            scale: (root.showVolume && !root.showBrightness && !root.showDisplayMenu && !root.showWifiMenu && !root.showBluetoothMenu) ? 1.0 : 0.85
            visible: !root.showDisplayMenu && !root.showWifiMenu && !root.showBluetoothMenu && !root.showBrightness && (!root.showVolume || opacity > 0.05)

            Behavior on opacity { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }
            Behavior on scale   { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }

            // 1. Dynamic Dot-Matrix Audio Output Icon (Speaker / Headphone / TWS / HDMI)
            Item {
                width: 19
                height: 19
                anchors.verticalCenter: parent.verticalCenter

                Image {
                    anchors.fill: parent
                    source: {
                        if (root.audioOutputKind === "tws") return Qt.resolvedUrl("../assets/volume-tws-dot.svg");
                        if (root.audioOutputKind === "headphone") return Qt.resolvedUrl("../assets/volume-headphone-dot.svg");
                        if (root.audioOutputKind === "hdmi") return Qt.resolvedUrl("../assets/volume-hdmi-dot.svg");
                        return root.isMuted
                            ? Qt.resolvedUrl("../assets/volume-mute-dot.svg")
                            : Qt.resolvedUrl("../assets/volume-dot.svg");
                    }
                    sourceSize: Qt.size(38, 38)
                    opacity: (root.isMuted && root.audioOutputKind !== "speaker") ? 0.42 : 1.0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                // Subtle Nothing Red mute dot on non-speaker icons when muted
                Rectangle {
                    visible: root.isMuted && root.audioOutputKind !== "speaker"
                    width: 6
                    height: 6
                    radius: 3
                    color: "#D71921"
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleMute()
                }
            }

            // 2. Nothing OS Dot-Matrix Segmented Bar (16 discrete dot-capsules)
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                Repeater {
                    model: 16
                    Rectangle {
                        width: 4
                        height: 8
                        radius: 2
                        readonly property real dotThreshold: (index + 0.5) / 16.0
                        readonly property bool active: !root.isMuted && (root.volumeLevel >= dotThreshold)
                        color: active ? "#FFFFFF" : Qt.rgba(1.0, 1.0, 1.0, 0.18)

                        Behavior on color {
                            ColorAnimation { duration: 70 }
                        }
                    }
                }
            }

            // 3. Dot-Matrix Numerical Volume Percentage (Ndot57)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 42
                text: root.isMuted ? "MUTED" : (root.volumePercent + "%")
                font.pixelSize: root.isMuted ? 10 : 13
                font.family: root.isMuted ? (fontNMono.name || "Fira Sans") : (fontNdot57.name || "Fira Sans")
                font.letterSpacing: 0.5
                color: root.isMuted ? Qt.rgba(1.0, 1.0, 1.0, 0.55) : "#FFFFFF"
            }
        }

        // -----------------------------------------------------------------
        // BRIGHTNESS VIEW: Nothing OS Dot-Matrix Brightness OSD
        // -----------------------------------------------------------------
        Row {
            id: brightnessOsdRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12

            opacity: (root.showBrightness && !root.showVolume && !root.showDisplayMenu && !root.showWifiMenu && !root.showBluetoothMenu) ? 1.0 : 0.0
            scale: (root.showBrightness && !root.showVolume && !root.showDisplayMenu && !root.showWifiMenu && !root.showBluetoothMenu) ? 1.0 : 0.85
            visible: !root.showDisplayMenu && !root.showWifiMenu && !root.showBluetoothMenu && !root.showVolume && (!root.showBrightness || opacity > 0.05)

            Behavior on opacity { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }
            Behavior on scale   { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }

            // 1. Dot-Matrix Sun / Brightness Icon (Nothing OS Dot-Matrix Style)
            Item {
                width: 18
                height: 18
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: [
                        // Core Ring
                        {x: 9, y: 6.5, r: 1.0}, {x: 9, y: 11.5, r: 1.0},
                        {x: 6.5, y: 9, r: 1.0}, {x: 11.5, y: 9, r: 1.0},
                        {x: 7.2, y: 7.2, r: 0.9}, {x: 10.8, y: 7.2, r: 0.9},
                        {x: 7.2, y: 10.8, r: 0.9}, {x: 10.8, y: 10.8, r: 0.9},
                        // Cardinal Rays
                        {x: 9, y: 3.5, r: 1.0}, {x: 9, y: 1.5, r: 0.9},
                        {x: 9, y: 14.5, r: 1.0}, {x: 9, y: 16.5, r: 0.9},
                        {x: 3.5, y: 9, r: 1.0}, {x: 1.5, y: 9, r: 0.9},
                        {x: 14.5, y: 9, r: 1.0}, {x: 16.5, y: 9, r: 0.9},
                        // Diagonal Rays
                        {x: 4.8, y: 4.8, r: 0.95}, {x: 13.2, y: 4.8, r: 0.95},
                        {x: 4.8, y: 13.2, r: 0.95}, {x: 13.2, y: 13.2, r: 0.95}
                    ]
                    Rectangle {
                        x: modelData.x - modelData.r
                        y: modelData.y - modelData.r
                        width: modelData.r * 2
                        height: modelData.r * 2
                        radius: modelData.r
                        color: "#FFFFFF"
                    }
                }
            }

            // 2. Nothing OS Dot-Matrix Segmented Bar (16 discrete dot-capsules)
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                Repeater {
                    model: 16
                    Rectangle {
                        width: 4
                        height: 8
                        radius: 2
                        readonly property real dotThreshold: (index + 0.5) / 16.0
                        readonly property bool active: root.brightnessLevel >= dotThreshold
                        color: active ? "#FFFFFF" : Qt.rgba(1.0, 1.0, 1.0, 0.18)

                        Behavior on color {
                            ColorAnimation { duration: 70 }
                        }
                    }
                }
            }

            // 3. Dot-Matrix Numerical Brightness Percentage (Ndot57)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 42
                text: root.brightnessPercent + "%"
                font.pixelSize: 13
                font.family: fontNdot57.name || "Fira Sans"
                font.letterSpacing: 0.5
                color: "#FFFFFF"
            }
        }

        // -----------------------------------------------------------------
        // SCREENSHOT COUNTDOWN VIEW: Nothing OS Dot-Matrix Timer HUD
        // -----------------------------------------------------------------
        Row {
            id: screenshotCountdownRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            readonly property bool activeView: root.showScreenshotCountdown && !root.showDisplayMenu && !root.showWifiMenu && !root.showBluetoothMenu
            opacity: activeView ? 1.0 : 0.0
            scale: activeView ? 1.0 : 0.85
            visible: activeView || opacity > 0.05

            Behavior on opacity { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }
            Behavior on scale   { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }

            // 1. Pulsing Nothing Red Recording Dot
            Rectangle {
                width: 8
                height: 8
                radius: 4
                color: "#D71921"
                anchors.verticalCenter: parent.verticalCenter
            }

            // 2. Mode Label (CAP · FULL / CAP · AREA)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "CAP · " + root.screenshotCountdownMode
                font.family: fontNMono.name || "monospace"
                font.pixelSize: 10
                font.letterSpacing: 0.8
                color: Qt.rgba(1.0, 1.0, 1.0, 0.78)
            }

            // 3. 5-Dot Countdown Capsule Bar
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Repeater {
                    model: root.screenshotCountdownTotal
                    Rectangle {
                        width: 5
                        height: 8
                        radius: 2.5
                        readonly property bool active: (index < root.screenshotCountdownSec)
                        color: active ? (root.screenshotCountdownSec <= 2 ? "#D71921" : "#FFFFFF") : Qt.rgba(1.0, 1.0, 1.0, 0.18)

                        Behavior on color {
                            ColorAnimation { duration: 120 }
                        }
                    }
                }
            }

            // 4. Dot-Matrix Remaining Seconds (Ndot57)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                horizontalAlignment: Text.AlignRight
                text: root.screenshotCountdownSec + "S"
                font.pixelSize: 14
                font.family: fontNdot57.name || "monospace"
                color: root.screenshotCountdownSec <= 2 ? "#D71921" : "#FFFFFF"
            }
        }

        // -----------------------------------------------------------------
        // DISPLAY / HDMI PROJECTION MENU (NOTHING OS DOT-MATRIX STYLE)
        // -----------------------------------------------------------------
        Item {
            id: displayMenuContainer
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 4
            width: parent.width - root.shoulder * 2 - 14
            height: parent.height - 8

            opacity: root.showDisplayMenu ? 1.0 : 0.0
            scale: root.showDisplayMenu ? 1.0 : 0.92
            visible: root.showDisplayMenu

            Behavior on opacity { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }
            Behavior on scale   { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }

            // Header: Red Dot Indicator + Title + Keyboard shortcut hints
            Row {
                id: displayHeader
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.top: parent.top
                anchors.topMargin: 4
                spacing: 7

                Rectangle {
                    width: 6
                    height: 6
                    radius: 3
                    color: "#D71921"
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: "PROJECT DISPLAY"
                    font.family: fontNMono.name || "monospace"
                    font.pixelSize: 10
                    font.letterSpacing: 1.5
                    font.bold: true
                    color: "#FFFFFF"
                }

                Text {
                    text: "·  HDMI"
                    font.family: fontNMono.name || "monospace"
                    font.pixelSize: 9
                    font.letterSpacing: 0.8
                    color: "#666666"
                }
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.top: parent.top
                anchors.topMargin: 5
                text: "[SUPER+P] CYCLE"
                font.family: fontNMono.name || "monospace"
                font.pixelSize: 9
                color: "#777777"
            }

            // Cards Row: 4 Projection Options (PC ONLY, DUPLICATE, EXTEND, SECOND)
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: displayHeader.bottom
                anchors.topMargin: 7
                spacing: 8

                Repeater {
                    model: displayModesModel

                    Rectangle {
                        id: modeCard
                        width: Math.floor((displayMenuContainer.width - 24) / 4)
                        height: 44
                        radius: 8

                        readonly property bool isSelected: root.selectedDisplayIndex === index

                        color: isSelected ? "#FFFFFF" : (cardMouse.containsMouse ? "#242424" : "#121212")
                        border.color: isSelected ? "#FFFFFF" : (cardMouse.containsMouse ? "#444444" : "#222222")
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: 130 } }
                        Behavior on border.color { ColorAnimation { duration: 130 } }

                        Row {
                            anchors.centerIn: parent
                            spacing: 7

                            Item {
                                width: 20
                                height: 20
                                anchors.verticalCenter: parent.verticalCenter

                                Image {
                                    id: cardIcon
                                    anchors.fill: parent
                                    source: Qt.resolvedUrl(model.iconSource)
                                    sourceSize: Qt.size(24, 24)
                                    visible: false
                                }

                                ColorOverlay {
                                    anchors.fill: cardIcon
                                    source: cardIcon
                                    color: modeCard.isSelected ? "#000000" : (cardMouse.containsMouse ? "#FFFFFF" : "#888888")
                                    Behavior on color { ColorAnimation { duration: 130 } }
                                }
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1

                                Text {
                                    text: model.label
                                    font.family: fontNType.name || "Fira Sans"
                                    font.pixelSize: 10
                                    font.bold: true
                                    color: modeCard.isSelected ? "#000000" : (cardMouse.containsMouse ? "#FFFFFF" : "#E0E0E0")
                                }

                                Text {
                                    text: modeCard.isSelected ? "● ACTIVE" : model.desc
                                    font.family: fontNMono.name || "monospace"
                                    font.pixelSize: 8
                                    color: modeCard.isSelected ? "#333333" : "#666666"
                                }
                            }
                        }

                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectAndApply(index)
                            onEntered: {
                                root.selectedDisplayIndex = index;
                                displayAutoApplyTimer.restart();
                            }
                        }
                    }
                }
            }
        }

        // -----------------------------------------------------------------
        // WIFI MANAGER MENU (NOTHING OS DOT-MATRIX STYLE)
        // -----------------------------------------------------------------
        Item {
            id: wifiMenuContainer
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 4
            width: parent.width - root.shoulder * 2 - 12
            height: parent.height - 8

            opacity: (root.showWifiMenu && !root.showDisplayMenu) ? 1.0 : 0.0
            scale: (root.showWifiMenu && !root.showDisplayMenu) ? 1.0 : 0.94
            visible: root.showWifiMenu && !root.showDisplayMenu

            Behavior on opacity { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }
            Behavior on scale   { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }

            // 1. Header: Red Dot + "WIFI" + Status + Rescan + Radio Toggle + Close
            Item {
                id: wifiHeader
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 4
                height: 24

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7

                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        color: "#D71921"
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "WIFI"
                        font.family: fontNMono.name || "monospace"
                        font.pixelSize: 11
                        font.letterSpacing: 1.4
                        font.bold: true
                        color: "#FFFFFF"
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: root.isScanningWifi ? "· SCANNING..." : (root.isWifiConnected ? ("· " + root.wifiData.active_ssid) : "· DISCONNECTED")
                        font.family: fontNMono.name || "monospace"
                        font.pixelSize: 9
                        font.letterSpacing: 0.6
                        color: root.isWifiConnected ? "#88FF88" : "#777777"
                        elide: Text.ElideRight
                        width: 130
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    // Rescan Button
                    Rectangle {
                        width: 22
                        height: 22
                        radius: 4
                        color: rescanMa.containsMouse ? "#2A2A2A" : "transparent"
                        anchors.verticalCenter: parent.verticalCenter

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            source: Qt.resolvedUrl("../assets/refresh-dot.svg")
                            sourceSize: Qt.size(28, 28)
                        }

                        MouseArea {
                            id: rescanMa
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.queryWifi()
                        }
                    }

                    // Radio Toggle Switch
                    Rectangle {
                        width: 38
                        height: 18
                        radius: 9
                        anchors.verticalCenter: parent.verticalCenter
                        color: (root.wifiData && root.wifiData.wifi_enabled) ? "#222222" : "#181818"
                        border.color: (root.wifiData && root.wifiData.wifi_enabled) ? "#444444" : "#333333"
                        border.width: 1

                        Rectangle {
                            width: 12
                            height: 12
                            radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            x: (root.wifiData && root.wifiData.wifi_enabled) ? 22 : 4
                            color: (root.wifiData && root.wifiData.wifi_enabled) ? "#FFFFFF" : "#555555"
                            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleWifiRadio()
                        }
                    }

                    // Close Button
                    Rectangle {
                        width: 18
                        height: 18
                        radius: 9
                        color: closeWifiMa.containsMouse ? "#333333" : "transparent"
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            font.pixelSize: 10
                            color: "#888888"
                        }

                        MouseArea {
                            id: closeWifiMa
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.closeWifiMenu()
                        }
                    }
                }
            }

            // Separator Line
            Rectangle {
                id: wifiSep
                anchors.top: wifiHeader.bottom
                anchors.topMargin: 4
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: "#1F1F1F"
            }

            // 2. Network List (ListView)
            ListView {
                id: wifiListView
                visible: !root.showWifiQrView
                anchors.top: wifiSep.bottom
                anchors.topMargin: 4
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: wifiFooter.top
                anchors.bottomMargin: 8
                clip: true
                spacing: 3
                model: root.wifiNetworks

                delegate: Rectangle {
                    id: netItem
                    width: wifiListView.width
                    height: (root.passwordPromptSsid === modelData.ssid) ? 66 : 34
                    radius: 6
                    color: netMouse.containsMouse ? "#1E1E1E" : "#121212"
                    border.color: modelData.is_connected ? "#333333" : (netMouse.containsMouse ? "#2A2A2A" : "transparent")
                    border.width: 1

                    Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 100 } }

                    // Row when not prompting password
                    Item {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 34

                        // Left: Indicator + SSID
                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Rectangle {
                                width: 5
                                height: 5
                                radius: 2.5
                                color: modelData.is_connected ? "#D71921" : (modelData.is_saved ? "#888888" : "transparent")
                                border.color: modelData.is_connected ? "#D71921" : (modelData.is_saved ? "#888888" : "#444444")
                                border.width: 1
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: modelData.ssid
                                font.family: fontNType.name || "Fira Sans"
                                font.pixelSize: 11
                                font.bold: modelData.is_connected
                                color: modelData.is_connected ? "#FFFFFF" : (netMouse.containsMouse ? "#FFFFFF" : "#CCCCCC")
                                elide: Text.ElideRight
                                width: Math.max(100, netItem.width - ((modelData.is_connected || modelData.is_saved) ? 112 : 78))
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        // Right: Sinyal Dot-Matrix + Lock Icon
                        Row {
                            id: wifiRightIcons
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            // Lock Icon (if secured)
                            Image {
                                width: 12
                                height: 12
                                source: Qt.resolvedUrl("../assets/lock-dot.svg")
                                sourceSize: Qt.size(24, 24)
                                visible: modelData.is_locked
                                opacity: 0.7
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // Nothing OS Dot-Matrix Signal Bar (4 discrete vertical dot columns)
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2.5

                                Rectangle {
                                    width: 2.5
                                    height: 4
                                    radius: 1
                                    color: (modelData.bars >= 1) ? "#FFFFFF" : "#333333"
                                    anchors.bottom: parent.bottom
                                }
                                Rectangle {
                                    width: 2.5
                                    height: 7
                                    radius: 1
                                    color: (modelData.bars >= 2) ? "#FFFFFF" : "#333333"
                                    anchors.bottom: parent.bottom
                                }
                                Rectangle {
                                    width: 2.5
                                    height: 10
                                    radius: 1
                                    color: (modelData.bars >= 3) ? "#FFFFFF" : "#333333"
                                    anchors.bottom: parent.bottom
                                }
                                Rectangle {
                                    width: 2.5
                                    height: 13
                                    radius: 1
                                    color: (modelData.bars >= 4) ? "#FFFFFF" : "#333333"
                                    anchors.bottom: parent.bottom
                                }
                            }
                        }

                        MouseArea {
                            id: netMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton && modelData.is_locked) {
                                    // Right-click always opens password input (useful to change saved password)
                                    root.passwordPromptSsid = (root.passwordPromptSsid === modelData.ssid) ? "" : modelData.ssid;
                                    root.enteredPassword = "";
                                    root.showPasswordText = false;
                                    return;
                                }
                                if (modelData.is_connected) {
                                    root.disconnectCurrent();
                                } else if (modelData.is_saved || !modelData.is_locked) {
                                    root.connectToNetwork(modelData.ssid, "");
                                } else {
                                    root.passwordPromptSsid = (root.passwordPromptSsid === modelData.ssid) ? "" : modelData.ssid;
                                    root.enteredPassword = "";
                                    root.showPasswordText = false;
                                }
                            }
                        }

                        // QR Share Pill (sibling after netMouse so clicks open QR cleanly)
                        Rectangle {
                            id: qrTriggerBtn
                            visible: modelData.is_connected || modelData.is_saved
                            anchors.right: wifiRightIcons.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 26
                            height: 18
                            radius: 4
                            color: qrTriggerMa.containsMouse ? "#D71921" : "#1F1F1F"
                            border.width: 1
                            border.color: qrTriggerMa.containsMouse ? "#D71921" : "#333333"

                            Text {
                                anchors.centerIn: parent
                                text: "QR"
                                font.family: fontNMono.name || "monospace"
                                font.pixelSize: 8
                                font.bold: true
                                color: "#FFFFFF"
                            }

                            MouseArea {
                                id: qrTriggerMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openWifiQr(modelData.ssid)
                            }
                        }
                    }

                    // Inline Password Input Drawer
                    Item {
                        id: pwdDrawer
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 30
                        visible: root.passwordPromptSsid === modelData.ssid

                        onVisibleChanged: {
                            if (visible) {
                                pwdFocusDelay.restart();
                            }
                        }

                        Component.onCompleted: {
                            if (visible) {
                                pwdFocusDelay.restart();
                            }
                        }

                        Timer {
                            id: pwdFocusDelay
                            interval: 45
                            repeat: false
                            onTriggered: {
                                if (pwdDrawer.visible) {
                                    pwdInput.forceActiveFocus();
                                }
                            }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.margins: 3
                            spacing: 6

                            Rectangle {
                                width: parent.width - 68
                                height: parent.height
                                radius: 4
                                color: "#000000"
                                border.color: pwdInput.activeFocus ? "#D71921" : "#444444"
                                border.width: 1

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.IBeamCursor
                                    onClicked: pwdInput.forceActiveFocus()
                                }

                                TextInput {
                                    id: pwdInput
                                    anchors.left: parent.left
                                    anchors.right: toggleShowPwdBtn.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 4
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: fontNMono.name || "monospace"
                                    font.pixelSize: 10
                                    color: "#FFFFFF"
                                    clip: true
                                    selectByMouse: true
                                    echoMode: root.showPasswordText ? TextInput.Normal : TextInput.Password
                                    focus: root.passwordPromptSsid === modelData.ssid
                                    onTextChanged: root.enteredPassword = text
                                    onAccepted: {
                                        if (text.length > 0) {
                                            root.connectToNetwork(modelData.ssid, text);
                                        }
                                    }
                                    Keys.onEscapePressed: {
                                        root.passwordPromptSsid = "";
                                        root.enteredPassword = "";
                                    }

                                    Text {
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        text: "ENTER PASSWORD..."
                                        font.family: fontNMono.name || "monospace"
                                        font.pixelSize: 9
                                        color: "#555555"
                                        visible: !pwdInput.text && !pwdInput.inputMethodComposing
                                    }
                                }

                                // Show / Hide Password Toggle
                                Rectangle {
                                    id: toggleShowPwdBtn
                                    anchors.right: parent.right
                                    anchors.rightMargin: 3
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 28
                                    height: parent.height - 6
                                    radius: 3
                                    color: showPwdMa.containsMouse ? "#222222" : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.showPasswordText ? "HIDE" : "SHOW"
                                        font.family: fontNMono.name || "monospace"
                                        font.pixelSize: 8
                                        color: root.showPasswordText ? "#D71921" : "#888888"
                                    }

                                    MouseArea {
                                        id: showPwdMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.showPasswordText = !root.showPasswordText;
                                            pwdInput.forceActiveFocus();
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                width: 56
                                height: parent.height
                                radius: 4
                                color: (root.connectingWifiSsid === modelData.ssid) ? "#444444" : "#D71921"

                                Text {
                                    anchors.centerIn: parent
                                    text: (root.connectingWifiSsid === modelData.ssid) ? "WAIT..." : "CONNECT"
                                    font.family: fontNMono.name || "monospace"
                                    font.pixelSize: 9
                                    font.bold: true
                                    color: "#FFFFFF"
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.enteredPassword.length > 0) {
                                            root.connectToNetwork(modelData.ssid, root.enteredPassword);
                                        } else {
                                            pwdInput.forceActiveFocus();
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 2B. Nothing Dot-Matrix QR Share View (In-place)
            Item {
                id: wifiQrContainer
                visible: root.showWifiQrView
                anchors.top: wifiSep.bottom
                anchors.topMargin: 6
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: wifiFooter.top
                anchors.bottomMargin: 6

                // Sub-header: <- BACK | SSID Badge
                Item {
                    id: qrSubHeader
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 22

                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: qrBackTxt.implicitWidth + 14
                        height: 20
                        radius: 5
                        color: qrBackMa.containsMouse ? "#262626" : "#161616"
                        border.width: 1
                        border.color: "#2E2E2E"

                        Text {
                            id: qrBackTxt
                            anchors.centerIn: parent
                            text: "← BACK"
                            font.family: fontNMono.name || "monospace"
                            font.pixelSize: 9
                            font.bold: true
                            color: "#FFFFFF"
                        }

                        MouseArea {
                            id: qrBackMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.closeWifiQr()
                        }
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 96
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                        text: (root.wifiQrData && root.wifiQrData.ssid)
                            ? ("SSID · " + root.wifiQrData.ssid)
                            : "SHARE WIFI"
                        font.family: fontNMono.name || "monospace"
                        font.pixelSize: 10
                        font.bold: true
                        color: "#FFFFFF"
                    }
                }

                // Center White Quiet-Zone QR Card (Gaya B: Nothing Dot-Matrix + Red Cores)
                Rectangle {
                    id: qrCard
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -2
                    width: 156
                    height: 156
                    radius: 12
                    color: "#FFFFFF"

                    onVisibleChanged: {
                        if (visible) qrDotCanvas.requestPaint();
                    }

                    Canvas {
                        id: qrDotCanvas
                        anchors.fill: parent
                        anchors.margins: 10

                        onPaint: {
                            var ctx = getContext("2d");
                            ctx.fillStyle = "#FFFFFF";
                            ctx.fillRect(0, 0, width, height);

                            var mat = root.wifiQrData ? root.wifiQrData.matrix : null;
                            var n = root.wifiQrData ? (root.wifiQrData.size || 0) : 0;
                            if (!mat || n <= 0) return;

                            var cell = Math.min(width, height) / n;
                            var ox = (width - cell * n) * 0.5;
                            var oy = (height - cell * n) * 0.5;

                            for (var r = 0; r < n; r++) {
                                var row = mat[r];
                                for (var c = 0; c < n; c++) {
                                    if (row[c] !== 1) continue;

                                    var px = ox + c * cell;
                                    var py = oy + r * cell;

                                    // Identify the three 7x7 finder patterns
                                    var inTL = (r < 7 && c < 7);
                                    var inTR = (r < 7 && c >= n - 7);
                                    var inBL = (r >= n - 7 && c < 7);

                                    if (inTL || inTR || inBL) {
                                        var fr = inBL ? (r - (n - 7)) : r;
                                        var fc = inTR ? (c - (n - 7)) : c;

                                        if (fr >= 2 && fr <= 4 && fc >= 2 && fc <= 4) {
                                            // Inner 3x3 Nothing Red core
                                            ctx.fillStyle = "#D71921";
                                            ctx.fillRect(px, py, cell * 0.98, cell * 0.98);
                                        } else {
                                            // Outer 7x7 crisp black finder ring
                                            ctx.fillStyle = "#0A0A0C";
                                            ctx.fillRect(px, py, cell * 0.98, cell * 0.98);
                                        }
                                    } else {
                                        // Nothing Dot-Matrix circular data module
                                        ctx.fillStyle = "#0A0A0C";
                                        ctx.beginPath();
                                        ctx.arc(px + cell * 0.5, py + cell * 0.5, cell * 0.43, 0, Math.PI * 2);
                                        ctx.fill();
                                    }
                                }
                            }
                        }
                    }

                    // Loading / Error Overlay
                    Rectangle {
                        anchors.fill: parent
                        radius: 12
                        color: Qt.rgba(1, 1, 1, 0.94)
                        visible: root.loadingWifiQr || !(root.wifiQrData && root.wifiQrData.success)

                        Text {
                            anchors.centerIn: parent
                            width: parent.width - 20
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: root.loadingWifiQr
                                ? "GENERATING QR..."
                                : ((root.wifiQrData && root.wifiQrData.error) ? root.wifiQrData.error : "QR UNAVAILABLE")
                            font.family: fontNMono.name || "monospace"
                            font.pixelSize: 9
                            font.bold: true
                            color: root.loadingWifiQr ? "#333333" : "#D71921"
                        }
                    }
                }

                // Bottom Password + SHOW / COPY Row
                Item {
                    id: qrBottomBar
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 26

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 4
                        anchors.right: qrActionsRow.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: {
                            if (!root.wifiQrData || !root.wifiQrData.password) return "PASS · OPEN NETWORK";
                            if (root.showQrPasswordText) return "PASS · " + root.wifiQrData.password;
                            return "PASS · ••••••••";
                        }
                        font.family: fontNMono.name || "monospace"
                        font.pixelSize: 9
                        color: "#CCCCCC"
                    }

                    Row {
                        id: qrActionsRow
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        visible: root.wifiQrData && root.wifiQrData.password && root.wifiQrData.password !== ""

                        Rectangle {
                            width: 40
                            height: 20
                            radius: 5
                            color: qrShowMa.containsMouse ? "#282828" : "#181818"
                            border.width: 1
                            border.color: root.showQrPasswordText ? "#D71921" : "#333333"

                            Text {
                                anchors.centerIn: parent
                                text: root.showQrPasswordText ? "HIDE" : "SHOW"
                                font.family: fontNMono.name || "monospace"
                                font.pixelSize: 8
                                font.bold: true
                                color: root.showQrPasswordText ? "#D71921" : "#CCCCCC"
                            }

                            MouseArea {
                                id: qrShowMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.showQrPasswordText = !root.showQrPasswordText
                            }
                        }

                        Rectangle {
                            width: 46
                            height: 20
                            radius: 5
                            color: root.qrPasswordCopied ? "#D71921" : (qrCopyMa.containsMouse ? "#282828" : "#181818")
                            border.width: 1
                            border.color: root.qrPasswordCopied ? "#D71921" : "#333333"

                            Text {
                                anchors.centerIn: parent
                                text: root.qrPasswordCopied ? "COPIED" : "COPY"
                                font.family: fontNMono.name || "monospace"
                                font.pixelSize: 8
                                font.bold: true
                                color: "#FFFFFF"
                            }

                            MouseArea {
                                id: qrCopyMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.copyWifiQrPassword()
                            }
                        }
                    }
                }
            }

            // 3. Footer: Shortcuts & status hint
            Item {
                id: wifiFooter
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                height: 18

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    text: (root.wifiData && root.wifiData.active_ip) ? ("IP: " + root.wifiData.active_ip) : "NO INTERNET"
                    font.family: fontNMono.name || "monospace"
                    font.pixelSize: 9
                    color: "#666666"
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[SUPER+W] TOGGLE"
                    font.family: fontNMono.name || "monospace"
                    font.pixelSize: 9
                    color: "#666666"
                }
            }
        }

        // -----------------------------------------------------------------
        // BLUETOOTH MANAGER MENU (NOTHING OS DOT-MATRIX STYLE — CTRL+SUPER+B)
        // -----------------------------------------------------------------
        Item {
            id: btMenuContainer
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 4
            width: parent.width - root.shoulder * 2 - 12
            height: parent.height - 8

            opacity: (root.showBluetoothMenu && !root.showDisplayMenu && !root.showWifiMenu) ? 1.0 : 0.0
            scale: (root.showBluetoothMenu && !root.showDisplayMenu && !root.showWifiMenu) ? 1.0 : 0.94
            visible: root.showBluetoothMenu && !root.showDisplayMenu && !root.showWifiMenu

            Behavior on opacity { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }
            Behavior on scale   { NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic } }

            // 1. Header: Bluetooth Dot-Matrix Icon, Title, Active Status, Scan & Power Toggle
            Item {
                id: btHeader
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 30

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7

                    Image {
                        width: 14
                        height: 14
                        source: Qt.resolvedUrl("../assets/bluetooth-dot.svg")
                        sourceSize: Qt.size(20, 20)
                        opacity: (root.btData && root.btData.bt_enabled) ? 1.0 : 0.4
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "BLUETOOTH"
                        font.family: fontNMono.name || "monospace"
                        font.pixelSize: 11
                        font.letterSpacing: 1.4
                        font.bold: true
                        color: "#FFFFFF"
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: {
                            if (!root.btData || !root.btData.bt_enabled) return "· OFF";
                            if (root.isScanningBt) return "· SCANNING...";
                            if (root.isBtConnected && root.btData.active_device) return "· " + root.btData.active_device.toUpperCase();
                            return "· READY";
                        }
                        font.family: fontNMono.name || "monospace"
                        font.pixelSize: 9
                        font.letterSpacing: 0.6
                        color: root.isBtConnected ? "#88FF88" : "#777777"
                        elide: Text.ElideRight
                        width: 116
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    // Scan Nearby Devices Button
                    Rectangle {
                        width: 22
                        height: 22
                        radius: 4
                        color: btScanMa.containsMouse ? "#2A2A2A" : "transparent"
                        anchors.verticalCenter: parent.verticalCenter

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            source: Qt.resolvedUrl("../assets/refresh-dot.svg")
                            sourceSize: Qt.size(28, 28)
                            opacity: root.isScanningBt ? 0.45 : 0.9
                        }

                        MouseArea {
                            id: btScanMa
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.queryBluetooth(true)
                        }
                    }

                    // Bluetooth Power Toggle Switch
                    Rectangle {
                        width: 38
                        height: 18
                        radius: 9
                        anchors.verticalCenter: parent.verticalCenter
                        color: (root.btData && root.btData.bt_enabled) ? "#222222" : "#181818"
                        border.color: (root.btData && root.btData.bt_enabled) ? "#444444" : "#333333"
                        border.width: 1

                        Rectangle {
                            width: 12
                            height: 12
                            radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            x: (root.btData && root.btData.bt_enabled) ? 22 : 4
                            color: (root.btData && root.btData.bt_enabled) ? "#FFFFFF" : "#555555"
                            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleBtRadio()
                        }
                    }

                    // Close Button
                    Rectangle {
                        width: 18
                        height: 18
                        radius: 9
                        color: closeBtMa.containsMouse ? "#333333" : "transparent"
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            font.pixelSize: 10
                            color: "#888888"
                        }

                        MouseArea {
                            id: closeBtMa
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.closeBluetoothMenu()
                        }
                    }
                }
            }

            // Separator Line
            Rectangle {
                id: btSep
                anchors.top: btHeader.bottom
                anchors.topMargin: 4
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: "#1F1F1F"
            }

            // 2. Bluetooth Devices List (ListView)
            ListView {
                id: btListView
                anchors.top: btSep.bottom
                anchors.topMargin: 6
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: btFooter.top
                anchors.bottomMargin: 6
                clip: true
                spacing: 4
                model: root.btDevices

                // Empty State
                Text {
                    anchors.centerIn: parent
                    visible: root.btDevices.length === 0
                    text: (!root.btData || !root.btData.bt_enabled)
                        ? "[ BLUETOOTH POWERED OFF ]"
                        : (root.isScanningBt ? "[ SCANNING DEVICES... ]" : "[ NO PAIRED DEVICES FOUND ]")
                    font.family: fontNMono.name || "monospace"
                    font.pixelSize: 10
                    color: "#666666"
                }

                delegate: Rectangle {
                    id: btRow
                    width: btListView.width
                    height: 36
                    radius: 8
                    color: modelData.is_connected
                        ? "#1A1A1A"
                        : (btMouse.containsMouse ? "#151515" : "#0B0B0B")
                    border.width: 1
                    border.color: modelData.is_connected
                        ? "#3A3A3A"
                        : (btMouse.containsMouse ? "#2A2A2A" : "#161616")

                    readonly property bool isBusy: root.busyBtMac === modelData.mac

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 9

                        // Status Dot (Red when connected, subtle gray when paired)
                        Rectangle {
                            width: 6
                            height: 6
                            radius: 3
                            color: modelData.is_connected ? "#D71921" : (modelData.is_paired ? "#555555" : "#282828")
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        // Category Icon (Headset / Input / Bluetooth)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: {
                                if (modelData.icon_type === "audio") return "󰋋";
                                if (modelData.icon_type === "input") return "󰍽";
                                if (modelData.icon_type === "phone") return "󰄜";
                                return "󰂯";
                            }
                            font.family: "FiraCode Nerd Font"
                            font.pixelSize: 14
                            color: modelData.is_connected ? "#FFFFFF" : "#AAAAAA"
                        }

                        // Device Name & Battery Badge
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.name
                            font.family: fontNType.name || "Fira Sans"
                            font.pixelSize: 12
                            font.bold: modelData.is_connected
                            color: modelData.is_connected ? "#FFFFFF" : "#D0D0D0"
                            elide: Text.ElideRight
                            width: (modelData.is_connected && modelData.codec && modelData.codec.length > 0) ? 112 : 145
                        }
                    }

                    MouseArea {
                        id: btMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (btRow.isBusy) return;
                            if (modelData.is_connected) {
                                root.disconnectBtDevice(modelData.mac);
                            } else {
                                root.connectBtDevice(modelData.mac);
                            }
                        }
                    }

                    // Right Side: Codec Pill + Battery % + Action Pill + Forget Button
                    Row {
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        z: 2

                        // Audio Codec Badge (LDAC / AAC / SBC / aptX / etc.)
                        Rectangle {
                            id: codecBadge
                            visible: modelData.is_connected && modelData.codec !== undefined && modelData.codec.length > 0
                            height: 17
                            width: codecLabel.implicitWidth + 10
                            radius: 5
                            anchors.verticalCenter: parent.verticalCenter
                            readonly property bool isHiRes: {
                                var c = (modelData.codec || "").toUpperCase();
                                return c === "LDAC" || c.indexOf("APTX") === 0 || c.indexOf("LC3") === 0 || c === "SBC-XQ";
                            }
                            color: isHiRes ? "#1F1908" : "#181818"
                            border.width: 1
                            border.color: isHiRes ? "#B8891E" : "#383838"

                            Text {
                                id: codecLabel
                                anchors.centerIn: parent
                                text: modelData.codec || ""
                                font.family: fontNMono.name || "monospace"
                                font.pixelSize: 8
                                font.letterSpacing: 0.6
                                font.bold: true
                                color: codecBadge.isHiRes ? "#F7C948" : "#C8C8C8"
                            }
                        }

                        Text {
                            visible: modelData.battery !== undefined && modelData.battery >= 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.battery + "%"
                            font.family: fontNdot57.name || "monospace"
                            font.pixelSize: 11
                            color: "#88FF88"
                        }

                        Rectangle {
                            height: 20
                            width: actionLabel.implicitWidth + 14
                            radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            color: btRow.isBusy
                                ? "#282828"
                                : (modelData.is_connected
                                    ? (btMouse.containsMouse ? "#D71921" : "#242424")
                                    : (btMouse.containsMouse ? "#FFFFFF" : "#1C1C1C"))

                            Text {
                                id: actionLabel
                                anchors.centerIn: parent
                                text: {
                                    if (btRow.isBusy) return "WAIT...";
                                    if (modelData.is_connected) return btMouse.containsMouse ? "DISCONNECT" : "CONNECTED";
                                    if (modelData.is_paired) return "CONNECT";
                                    return "PAIR";
                                }
                                font.family: fontNMono.name || "monospace"
                                font.pixelSize: 8
                                font.letterSpacing: 0.6
                                font.bold: true
                                color: (!btRow.isBusy && !modelData.is_connected && btMouse.containsMouse)
                                    ? "#000000"
                                    : (modelData.is_connected && !btMouse.containsMouse ? "#88FF88" : "#FFFFFF")
                            }
                        }

                        // Forget / Unpair Button (shown on paired devices)
                        Rectangle {
                            visible: modelData.is_paired && !btRow.isBusy
                            width: 20
                            height: 20
                            radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            color: forgetMa.containsMouse ? "#D71921" : "#181818"
                            border.width: 1
                            border.color: forgetMa.containsMouse ? "#D71921" : "#2C2C2C"

                            Text {
                                anchors.centerIn: parent
                                text: "󰆴"
                                font.family: "FiraCode Nerd Font"
                                font.pixelSize: 10
                                color: forgetMa.containsMouse ? "#FFFFFF" : "#777777"
                            }

                            MouseArea {
                                id: forgetMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.forgetBtDevice(modelData.mac)
                            }
                        }
                    }
                }
            }

            // 3. Footer: Status & Shortcut Hint
            Item {
                id: btFooter
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                height: 18

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.isBtConnected
                        ? (root.btData.connected_count + " ACTIVE · BLUEZ NATIVE")
                        : (root.btDevices.length + " PAIRED · BLUEZ NATIVE")
                    font.family: fontNMono.name || "monospace"
                    font.pixelSize: 9
                    color: "#666666"
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[CTRL+SUPER+B] TOGGLE"
                    font.family: fontNMono.name || "monospace"
                    font.pixelSize: 9
                    color: "#666666"
                }
            }
        }
    }

    // ---------------------------------------------------------------------
    // Blink: both eyes squash vertically every 3–6 s (sometimes double)
    // ---------------------------------------------------------------------
    property real lidScale: 1.0

    SequentialAnimation {
        id: blinkAnim
        NumberAnimation { target: root; property: "lidScale"; to: 0.08; duration: 70; easing.type: Easing.InQuad }
        NumberAnimation { target: root; property: "lidScale"; to: 1.0; duration: 110; easing.type: Easing.OutQuad }
    }

    Timer {
        id: blinkTimer
        interval: 3500
        running: true
        repeat: true
        onTriggered: {
            blinkAnim.restart();
            if (Math.random() < 0.2) doubleBlink.start();
            interval = 3000 + Math.random() * 3000;
        }
    }

    Timer {
        id: doubleBlink
        interval: 240
        onTriggered: blinkAnim.restart()
    }

    // ---------------------------------------------------------------------
    // Eyes Component with Stable Screen Coordinates
    // ---------------------------------------------------------------------
    component Eye: Item {
        id: eye
        property int side: 1

        width: root.eyeW + 10
        height: root.eyeH + 8

        // Eye center in stable screen coordinates (bebas getaran/jitter saat notch resize)
        readonly property real gx: root.screenCenterX + (eye.side * (root.eyeGap / 2 + root.eyeW / 2))
        readonly property real gy: root.originY + root.notchH / 2

        readonly property real dx: root.cursorX - gx
        readonly property real dy: root.cursorY - gy
        readonly property real dist: Math.max(1, Math.sqrt(dx * dx + dy * dy))
        readonly property real reach: Math.min(1, dist / 260)

        // Parallax 1: Sclera (bagian putih) ikut bergerak ke arah kursor
        readonly property real scleraShiftX: (dx / dist) * 4.5 * reach
        readonly property real scleraShiftY: (dy / dist) * 2.8 * reach

        // Parallax 2: Pupil bergerak lebih jauh di dalam bola mata
        readonly property real pupilMaxX: (root.eyeW - root.pupilSize) / 2 - 2
        readonly property real pupilMaxY: (root.eyeH - root.pupilSize) / 2 - 1

        transform: Scale {
            origin.x: eye.width / 2
            origin.y: eye.height / 2
            yScale: root.lidScale
        }

        // Eyeball wrapper yang bergeser dinamis mengikuti kursor
        Item {
            id: scleraWrapper
            width: root.eyeW
            height: root.eyeH
            x: (parent.width - width) / 2 + eye.scleraShiftX
            y: (parent.height - height) / 2 + eye.scleraShiftY

            Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
            Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }

            // Sedikit rotasi dinamis agar tatapan mata makin hidup
            rotation: (-3 * eye.side) + ((eye.dx / eye.dist) * 3.5 * eye.reach)
            Behavior on rotation { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }

            Rectangle {
                id: eyeMask
                anchors.fill: parent
                radius: height / 2
                visible: false
            }

            Item {
                anchors.fill: parent
                layer.enabled: true
                layer.effect: OpacityMask { maskSource: eyeMask }

                // Sclera (Bagian Putih)
                Rectangle {
                    anchors.fill: parent
                    color: "#FFFFFF"
                }

                // Pupil (Hitam) yang bergerak di dalam bagian putih
                Rectangle {
                    width: root.pupilSize
                    height: root.pupilSize
                    radius: width / 2
                    color: "#000000"
                    x: scleraWrapper.width / 2 - width / 2 + (eye.dx / eye.dist) * eye.pupilMaxX * eye.reach
                    y: scleraWrapper.height / 2 - height / 2 + (eye.dy / eye.dist) * eye.pupilMaxY * eye.reach

                    Behavior on x { NumberAnimation { duration: 80; easing.type: Easing.OutQuad } }
                    Behavior on y { NumberAnimation { duration: 80; easing.type: Easing.OutQuad } }
                }

                // Angry brow: kelopak atas / alis galak yang intensitasnya bereaksi saat menatap ke bawah
                Rectangle {
                    width: scleraWrapper.width * 1.4
                    height: scleraWrapper.height
                    color: "#000000"
                    x: (scleraWrapper.width - width) / 2
                    y: -height + scleraWrapper.height * 0.32 + Math.max(-1, (eye.dy / eye.dist) * 2.0 * eye.reach)
                    rotation: -14 * eye.side
                    transformOrigin: Item.Center
                    antialiasing: true

                    Behavior on y { NumberAnimation { duration: 100; easing.type: Easing.OutQuad } }
                }
            }
        }
    }
}
