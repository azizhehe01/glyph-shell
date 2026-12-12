import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

// =============================================================================
// Nothing OS 3.0 / glyph-shell Native Settings Modal (SUPER + ,)
// Phase 2: APPEARANCE Tab (Live Hyprland Opacity, Blur, Rounding, Animations)
// =============================================================================
PanelWindow {
    id: root

    property var notchRef: null
    readonly property var updatesData: (notchRef && notchRef.updatesData)
        ? notchRef.updatesData
        : ({ "total": 0, "dnf_count": 0, "flatpak_count": 0, "updated_at": "--:--", "packages": [] })
    readonly property int pendingUpdatesCount: (updatesData && updatesData.total) ? updatesData.total : 0
    readonly property bool checkingUpdates: notchRef ? notchRef.checkingUpdates : false

    WlrLayershell.namespace: "quickshell:settings"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.showWindow ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: WlrLayershell.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"

    property bool isOpen: false
    property bool showWindow: false
    visible: showWindow

    property string activeTab: "appearance"

    // Live Settings State
    property real inactiveOpacity: 0.30
    property real activeOpacity: 1.00
    property int cornerRounding: 10
    property bool dimInactive: true
    property real dimStrength: 0.18
    property bool blurEnabled: true
    property int blurSize: 10
    property int blurPasses: 3
    property bool animationsEnabled: true
    property bool gamemodeActive: false
    property string notchAutoHide: "any_window"
    property int volumeTimeoutMs: 1000
    property int brightnessTimeoutMs: 1000
    property string statusToast: ""

    Component.onCompleted: root.loadSettings()

    readonly property int modalW: 540
    readonly property int modalH: 548

    FontLoader { id: fontNdot57; source: Qt.resolvedUrl("../assets/fonts/Ndot57-Regular.otf") }
    FontLoader { id: fontNType;  source: Qt.resolvedUrl("../assets/fonts/NType82-Regular.otf") }
    FontLoader { id: fontNMono;  source: Qt.resolvedUrl("../assets/fonts/LetteraMonoLL-Regular.otf") }

    HyprlandFocusGrab {
        id: focusGrab
        windows: [root]
        active: false
        onCleared: {
            if (root.isOpen) root.close();
        }
    }

    Timer {
        id: grabDelayTimer
        interval: 45
        repeat: false
        onTriggered: {
            focusGrab.active = root.isOpen;
        }
    }

    Timer {
        id: toastTimer
        interval: 2200
        repeat: false
        onTriggered: root.statusToast = ""
    }

    function showToast(msg: string): void {
        root.statusToast = msg;
        toastTimer.restart();
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.isOpen
        onActivated: root.close()
    }

    Shortcut {
        sequence: "Meta+,"
        enabled: root.isOpen
        onActivated: root.close()
    }

    function applyParsedSettings(d): void {
        if (!d) return;
        if (d.inactive_opacity !== undefined) root.inactiveOpacity = Number(d.inactive_opacity);
        if (d.active_opacity !== undefined) root.activeOpacity = Number(d.active_opacity);
        if (d.rounding !== undefined) root.cornerRounding = Number(d.rounding);
        if (d.dim_inactive !== undefined) root.dimInactive = !!d.dim_inactive;
        if (d.dim_strength !== undefined) root.dimStrength = Number(d.dim_strength);
        if (d.blur_enabled !== undefined) root.blurEnabled = !!d.blur_enabled;
        if (d.blur_size !== undefined) root.blurSize = Number(d.blur_size);
        if (d.blur_passes !== undefined) root.blurPasses = Number(d.blur_passes);
        if (d.animations_enabled !== undefined) root.animationsEnabled = !!d.animations_enabled;
        if (d.gamemode !== undefined) root.gamemodeActive = !!d.gamemode;
        if (d.notch_auto_hide !== undefined) root.notchAutoHide = String(d.notch_auto_hide);
        if (d.volume_timeout_ms !== undefined) root.volumeTimeoutMs = Number(d.volume_timeout_ms);
        if (d.brightness_timeout_ms !== undefined) root.brightnessTimeoutMs = Number(d.brightness_timeout_ms);
        if (root.notchRef && root.notchRef.applyShellPrefs) {
            root.notchRef.applyShellPrefs(root.notchAutoHide, root.volumeTimeoutMs, root.brightnessTimeoutMs);
        }
    }

    function commitShellSetting(key: string, val: string): void {
        if (root.notchRef && root.notchRef.applyShellPrefs) {
            root.notchRef.applyShellPrefs(root.notchAutoHide, root.volumeTimeoutMs, root.brightnessTimeoutMs);
        }
        Quickshell.execDetached(["python3", Quickshell.shellDir + "/settings/settings.py", "set-shell", key, val]);
        root.showToast("SHELL · SAVED");
    }

    function loadSettings(): void {
        loadProc.running = false;
        loadProc.running = true;
    }

    function previewSetting(key: string, val: string): void {
        Quickshell.execDetached(["python3", Quickshell.shellDir + "/settings/settings.py", "preview", key, val]);
    }

    function commitSetting(key: string, val: string): void {
        Quickshell.execDetached(["python3", Quickshell.shellDir + "/settings/settings.py", "set", key, val]);
        root.showToast("SAVED · " + key.toUpperCase().replace("_", " "));
    }

    function toggleGamemode(): void {
        gamemodeProc.running = false;
        gamemodeProc.running = true;
    }

    function resetDefaults(): void {
        resetProc.running = false;
        resetProc.running = true;
    }

    function refreshUpdates(): void {
        if (root.notchRef) {
            root.notchRef.checkUpdates(true);
            root.showToast("CHECKING UPDATES...");
        }
    }

    function launchUpgradeInKitty(): void {
        Quickshell.execDetached(["python3", Quickshell.shellDir + "/settings/updates.py", "upgrade"]);
        root.close();
    }

    function open(): void {
        root.openTab("appearance");
    }

    function openTab(tabName: string): void {
        root.activeTab = tabName ? tabName : "appearance";
        root.loadSettings();
        root.showWindow = true;
        root.isOpen = true;
        grabDelayTimer.restart();
    }

    function close(): void {
        focusGrab.active = false;
        root.isOpen = false;
        if (!fadeAnim.running) root.showWindow = false;
    }

    function toggle(): void {
        if (root.isOpen) root.close();
        else root.open();
    }

    IpcHandler {
        target: "settings"
        function toggle(): void { root.toggle(); }
        function open(): void { root.open(); }
        function openTab(tab: string): void { root.openTab(tab); }
        function close(): void { root.close(); }
    }

    Process {
        id: loadProc
        command: ["python3", Quickshell.shellDir + "/settings/settings.py", "get"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var raw = this.text.trim();
                    if (raw) root.applyParsedSettings(JSON.parse(raw));
                } catch (e) {}
            }
        }
    }

    Process {
        id: gamemodeProc
        command: ["python3", Quickshell.shellDir + "/settings/settings.py", "gamemode"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var raw = this.text.trim();
                    if (raw) {
                        root.applyParsedSettings(JSON.parse(raw));
                        root.showToast(root.gamemodeActive ? "GAMEMODE · ON" : "GAMEMODE · OFF");
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: resetProc
        command: ["python3", Quickshell.shellDir + "/settings/settings.py", "reset"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var raw = this.text.trim();
                    if (raw) {
                        root.applyParsedSettings(JSON.parse(raw));
                        root.showToast("DEFAULTS RESTORED");
                    }
                } catch (e) {}
            }
        }
    }

    // Reusable Nothing OS Slider Component
    component SettingSlider: Item {
        id: slRoot
        property string label: ""
        property string valueText: ""
        property real minVal: 0.0
        property real maxVal: 1.0
        property real stepVal: 0.05
        property real currentVal: 0.5
        property bool accentRed: false
        signal previewed(real v)
        signal committed(real v)

        Layout.fillWidth: true
        height: 44

        readonly property real norm: Math.max(0.0, Math.min(1.0, (currentVal - minVal) / Math.max(0.0001, maxVal - minVal)))

        function valueFromX(px: real): real {
            var ratio = Math.max(0.0, Math.min(1.0, px / Math.max(1, trackRect.width)));
            var raw = minVal + ratio * (maxVal - minVal);
            var stepped = Math.round(raw / stepVal) * stepVal;
            return Math.max(minVal, Math.min(maxVal, stepped));
        }

        RowLayout {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right

            Text {
                text: slRoot.label
                font.family: fontNMono.name || "monospace"
                font.pixelSize: 10
                font.letterSpacing: 1.0
                color: Qt.rgba(1, 1, 1, 0.78)
            }

            Item { Layout.fillWidth: true }

            Text {
                text: slRoot.valueText
                font.family: fontNdot57.name || "monospace"
                font.pixelSize: 13
                color: slRoot.accentRed ? "#D71921" : "#FFFFFF"
            }
        }

        Rectangle {
            id: trackRect
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            height: 6
            radius: 3
            color: Qt.rgba(1, 1, 1, 0.14)

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(6, parent.width * slRoot.norm)
                radius: 3
                color: slRoot.accentRed ? "#D71921" : "#FFFFFF"
            }

            Rectangle {
                width: 14
                height: 14
                radius: 7
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(parent.width - width, parent.width * slRoot.norm - width / 2))
                color: "#FFFFFF"
                border.width: 2
                border.color: slRoot.accentRed ? "#D71921" : "#0A0C10"
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => {
                    var v = slRoot.valueFromX(mouse.x - 8);
                    slRoot.currentVal = v;
                    slRoot.previewed(v);
                }
                onPositionChanged: mouse => {
                    if (pressed) {
                        var v = slRoot.valueFromX(mouse.x - 8);
                        if (Math.abs(v - slRoot.currentVal) >= slRoot.stepVal * 0.4) {
                            slRoot.currentVal = v;
                            slRoot.previewed(v);
                        }
                    }
                }
                onReleased: {
                    slRoot.committed(slRoot.currentVal);
                }
            }
        }
    }

    // Reusable Nothing OS Toggle Pill
    component SettingToggle: Rectangle {
        id: tgRoot
        property string label: ""
        property bool checked: false
        signal toggled(bool newVal)

        Layout.fillWidth: true
        height: 40
        radius: 12
        color: tgMa.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.05)
        border.width: 1
        border.color: tgRoot.checked ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.10)

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12

            Text {
                text: tgRoot.label
                font.family: fontNMono.name || "monospace"
                font.pixelSize: 10
                font.letterSpacing: 0.9
                color: "#FFFFFF"
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                width: 36
                height: 18
                radius: 9
                color: tgRoot.checked ? "#D71921" : Qt.rgba(1, 1, 1, 0.16)
                Behavior on color { ColorAnimation { duration: 140 } }

                Rectangle {
                    width: 12
                    height: 12
                    radius: 6
                    anchors.verticalCenter: parent.verticalCenter
                    x: tgRoot.checked ? 21 : 3
                    color: "#FFFFFF"
                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }
            }
        }

        MouseArea {
            id: tgMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tgRoot.toggled(!tgRoot.checked)
        }
    }

    // Click outside modal to close
    MouseArea {
        anchors.fill: parent
        onClicked: root.close()
    }

    // Main Frosted Glass Settings Modal Card
    Item {
        id: modalCard
        anchors.centerIn: parent
        width: root.modalW
        height: root.modalH

        opacity: root.isOpen ? 1.0 : 0.0
        scale: root.isOpen ? 1.0 : 0.94

        Behavior on opacity {
            NumberAnimation {
                id: fadeAnim
                duration: 200
                easing.type: Easing.OutQuint
                onRunningChanged: {
                    if (!running && !root.isOpen) root.showWindow = false;
                }
            }
        }
        Behavior on scale {
            NumberAnimation { duration: 220; easing.type: Easing.OutQuint }
        }

        // Prevent inside clicks from closing modal
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
        }

        // Frosted Glass Surface
        Rectangle {
            anchors.fill: parent
            radius: 26
            color: Qt.rgba(0.06, 0.07, 0.09, 0.72)
            border.width: 1
            border.color: Qt.rgba(1.0, 1.0, 1.0, 0.16)

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 26
                anchors.rightMargin: 26
                height: 1
                color: Qt.rgba(1.0, 1.0, 1.0, 0.24)
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 14

            // 1. HEADER
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 8
                    height: 8
                    radius: 4
                    color: "#D71921"
                }

                Text {
                    text: "GLYPH SETTINGS"
                    font.family: fontNdot57.name || "monospace"
                    font.pixelSize: 16
                    font.letterSpacing: 1.5
                    color: "#FFFFFF"
                }

                Text {
                    text: root.statusToast !== "" ? ("· " + root.statusToast) : "· HYPRLAND LIVE"
                    font.family: fontNMono.name || "monospace"
                    font.pixelSize: 9
                    font.letterSpacing: 0.8
                    color: root.statusToast !== "" ? "#30D158" : Qt.rgba(1, 1, 1, 0.45)
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    width: 26
                    height: 26
                    radius: 13
                    color: closeMa.containsMouse ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.08)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.14)

                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        font.pixelSize: 10
                        color: "#FFFFFF"
                    }

                    MouseArea {
                        id: closeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.close()
                    }
                }
            }

            // 2. TAB BAR (Appearance & Updates; Shell coming in Phase 4)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: 112
                    radius: 14
                    color: root.activeTab === "appearance" ? "#FFFFFF" : (tabAppMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
                    border.width: 1
                    border.color: root.activeTab === "appearance" ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.12)

                    Text {
                        anchors.centerIn: parent
                        text: "APPEARANCE"
                        font.family: fontNMono.name || "monospace"
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.8
                        color: root.activeTab === "appearance" ? "#0A0C10" : "#FFFFFF"
                    }

                    MouseArea {
                        id: tabAppMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activeTab = "appearance"
                    }
                }

                Rectangle {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: tabUpdRow.implicitWidth + 26
                    radius: 14
                    color: root.activeTab === "updates" ? "#FFFFFF" : (tabUpdMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
                    border.width: 1
                    border.color: root.activeTab === "updates" ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.12)

                    Row {
                        id: tabUpdRow
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: "UPDATES"
                            font.family: fontNMono.name || "monospace"
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 0.8
                            color: root.activeTab === "updates" ? "#0A0C10" : "#FFFFFF"
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Rectangle {
                            visible: root.pendingUpdatesCount > 0
                            height: 16
                            width: updCntTxt.implicitWidth + 10
                            radius: 8
                            color: "#D71921"
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                id: updCntTxt
                                anchors.centerIn: parent
                                text: String(root.pendingUpdatesCount)
                                font.family: fontNMono.name || "monospace"
                                font.pixelSize: 8
                                font.bold: true
                                color: "#FFFFFF"
                            }
                        }
                    }

                    MouseArea {
                        id: tabUpdMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activeTab = "updates"
                    }
                }

                Rectangle {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: 82
                    radius: 14
                    color: root.activeTab === "shell" ? "#FFFFFF" : (tabShellMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
                    border.width: 1
                    border.color: root.activeTab === "shell" ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.12)

                    Text {
                        anchors.centerIn: parent
                        text: "SHELL"
                        font.family: fontNMono.name || "monospace"
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.8
                        color: root.activeTab === "shell" ? "#0A0C10" : "#FFFFFF"
                    }

                    MouseArea {
                        id: tabShellMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activeTab = "shell"
                    }
                }

                Item { Layout.fillWidth: true }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.rgba(1, 1, 1, 0.10)
            }

            // 3A. APPEARANCE CONTROLS
            ColumnLayout {
                visible: root.activeTab === "appearance"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                SettingSlider {
                    label: "INACTIVE WINDOW OPACITY"
                    minVal: 0.20
                    maxVal: 1.00
                    stepVal: 0.05
                    currentVal: root.inactiveOpacity
                    accentRed: true
                    valueText: Math.round(root.inactiveOpacity * 100) + "%"
                    onPreviewed: v => {
                        root.inactiveOpacity = v;
                        root.previewSetting("inactive_opacity", v.toFixed(2));
                    }
                    onCommitted: v => root.commitSetting("inactive_opacity", v.toFixed(2))
                }

                SettingSlider {
                    label: "ACTIVE WINDOW OPACITY"
                    minVal: 0.50
                    maxVal: 1.00
                    stepVal: 0.05
                    currentVal: root.activeOpacity
                    valueText: Math.round(root.activeOpacity * 100) + "%"
                    onPreviewed: v => {
                        root.activeOpacity = v;
                        root.previewSetting("active_opacity", v.toFixed(2));
                    }
                    onCommitted: v => root.commitSetting("active_opacity", v.toFixed(2))
                }

                SettingSlider {
                    label: "BLUR SIZE"
                    minVal: 1
                    maxVal: 20
                    stepVal: 1
                    currentVal: root.blurSize
                    valueText: root.blurSize + "PX"
                    onPreviewed: v => {
                        root.blurSize = Math.round(v);
                        root.previewSetting("blur_size", String(root.blurSize));
                    }
                    onCommitted: v => root.commitSetting("blur_size", String(Math.round(v)))
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14

                    SettingSlider {
                        label: "BLUR PASSES"
                        minVal: 1
                        maxVal: 5
                        stepVal: 1
                        currentVal: root.blurPasses
                        valueText: root.blurPasses + "X"
                        onPreviewed: v => {
                            root.blurPasses = Math.round(v);
                            root.previewSetting("blur_passes", String(root.blurPasses));
                        }
                        onCommitted: v => root.commitSetting("blur_passes", String(Math.round(v)))
                    }

                    SettingSlider {
                        label: "CORNER ROUNDING"
                        minVal: 0
                        maxVal: 24
                        stepVal: 1
                        currentVal: root.cornerRounding
                        valueText: root.cornerRounding + "PX"
                        onPreviewed: v => {
                            root.cornerRounding = Math.round(v);
                            root.previewSetting("rounding", String(root.cornerRounding));
                        }
                        onCommitted: v => root.commitSetting("rounding", String(Math.round(v)))
                    }
                }

                SettingSlider {
                    label: "DIM INACTIVE STRENGTH"
                    minVal: 0.00
                    maxVal: 0.50
                    stepVal: 0.02
                    currentVal: root.dimStrength
                    valueText: Math.round(root.dimStrength * 100) + "%"
                    onPreviewed: v => {
                        root.dimStrength = v;
                        root.previewSetting("dim_strength", v.toFixed(2));
                    }
                    onCommitted: v => root.commitSetting("dim_strength", v.toFixed(2))
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 8

                    SettingToggle {
                        label: "WINDOW BLUR"
                        checked: root.blurEnabled
                        onToggled: nv => {
                            root.blurEnabled = nv;
                            root.commitSetting("blur_enabled", nv ? "true" : "false");
                        }
                    }

                    SettingToggle {
                        label: "DIM INACTIVE"
                        checked: root.dimInactive
                        onToggled: nv => {
                            root.dimInactive = nv;
                            root.commitSetting("dim_inactive", nv ? "true" : "false");
                        }
                    }

                    SettingToggle {
                        label: "ANIMATIONS"
                        checked: root.animationsEnabled
                        onToggled: nv => {
                            root.animationsEnabled = nv;
                            root.commitSetting("animations_enabled", nv ? "true" : "false");
                        }
                    }

                    SettingToggle {
                        label: "GAMEMODE"
                        checked: root.gamemodeActive
                        onToggled: () => root.toggleGamemode()
                    }
                }

                Item { Layout.fillHeight: true }
            }

            // 3B. UPDATES TAB (DNF + Flatpak Summary, Scrollable Package List, Upgrade Action)
            ColumnLayout {
                visible: root.activeTab === "updates"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12

                // Summary Cards Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.fillWidth: true
                        height: 68
                        radius: 14
                        color: Qt.rgba(1, 1, 1, 0.05)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.12)

                        Column {
                            anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                text: "DNF PACKAGES"
                                font.family: fontNMono.name || "monospace"
                                font.pixelSize: 9
                                font.letterSpacing: 0.9
                                color: Qt.rgba(1, 1, 1, 0.52)
                            }
                            Text {
                                text: String(root.updatesData.dnf_count || 0)
                                font.family: fontNdot57.name || "monospace"
                                font.pixelSize: 24
                                color: (root.updatesData.dnf_count || 0) > 0 ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.40)
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 68
                        radius: 14
                        color: Qt.rgba(1, 1, 1, 0.05)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.12)

                        Column {
                            anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                text: "FLATPAK APPS"
                                font.family: fontNMono.name || "monospace"
                                font.pixelSize: 9
                                font.letterSpacing: 0.9
                                color: Qt.rgba(1, 1, 1, 0.52)
                            }
                            Text {
                                text: String(root.updatesData.flatpak_count || 0)
                                font.family: fontNdot57.name || "monospace"
                                font.pixelSize: 24
                                color: (root.updatesData.flatpak_count || 0) > 0 ? "#D71921" : Qt.rgba(1, 1, 1, 0.40)
                            }
                        }
                    }
                }

                // Meta Bar: Last Checked + Manual Refresh Button
                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: root.checkingUpdates
                            ? "CHECKING DNF & FLATPAK..."
                            : ("LAST CHECK · " + (root.updatesData.updated_at || "--:--") + "  (AUTO 24H)")
                        font.family: fontNMono.name || "monospace"
                        font.pixelSize: 9
                        font.letterSpacing: 0.7
                        color: root.checkingUpdates ? "#D71921" : Qt.rgba(1, 1, 1, 0.48)
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        height: 24
                        width: 82
                        radius: 12
                        color: refBtnMa.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.08)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.16)

                        Text {
                            anchors.centerIn: parent
                            text: root.checkingUpdates ? "WAIT..." : "↻ REFRESH"
                            font.family: fontNMono.name || "monospace"
                            font.pixelSize: 9
                            font.bold: true
                            color: "#FFFFFF"
                        }

                        MouseArea {
                            id: refBtnMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: !root.checkingUpdates
                            onClicked: root.refreshUpdates()
                        }
                    }
                }

                // Scrollable Package List Container
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 14
                    color: Qt.rgba(0, 0, 0, 0.28)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.09)
                    clip: true

                    Text {
                        visible: !root.updatesData.packages || root.updatesData.packages.length === 0
                        anchors.centerIn: parent
                        text: root.checkingUpdates ? "SCANNING REPOSITORIES..." : "SYSTEM UP TO DATE · 0 PENDING"
                        font.family: fontNMono.name || "monospace"
                        font.pixelSize: 10
                        font.letterSpacing: 1.0
                        color: Qt.rgba(1, 1, 1, 0.45)
                    }

                    ListView {
                        id: updatesListView
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 4
                        clip: true
                        model: root.updatesData.packages || []

                        delegate: Rectangle {
                            width: updatesListView.width
                            height: 30
                            radius: 8
                            color: rowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.03)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name || ""
                                    font.family: fontNMono.name || "monospace"
                                    font.pixelSize: 10
                                    color: "#FFFFFF"
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: modelData.version || ""
                                    font.family: fontNMono.name || "monospace"
                                    font.pixelSize: 9
                                    color: Qt.rgba(1, 1, 1, 0.50)
                                    Layout.maximumWidth: 140
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    height: 16
                                    width: modelData.source === "flatpak" ? 54 : 34
                                    radius: 8
                                    color: modelData.source === "flatpak" ? Qt.rgba(0.84, 0.10, 0.13, 0.28) : Qt.rgba(1, 1, 1, 0.12)

                                    Text {
                                        anchors.centerIn: parent
                                        text: (modelData.source || "dnf").toUpperCase()
                                        font.family: fontNMono.name || "monospace"
                                        font.pixelSize: 8
                                        font.bold: true
                                        color: modelData.source === "flatpak" ? "#FF6B6B" : Qt.rgba(1, 1, 1, 0.85)
                                    }
                                }
                            }

                            MouseArea {
                                id: rowMa
                                anchors.fill: parent
                                hoverEnabled: true
                            }
                        }
                    }
                }
            }

            // 3C. SHELL TAB (Notch Auto-Hide, OSD Timeouts, Quick Jump)
            ColumnLayout {
                visible: root.activeTab === "shell"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14

                Text {
                    text: "NOTCH AUTO-HIDE MODE"
                    font.family: fontNMono.name || "monospace"
                    font.pixelSize: 10
                    font.letterSpacing: 1.0
                    color: Qt.rgba(1, 1, 1, 0.72)
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 8

                    Repeater {
                        model: [
                            { id: "any_window",      title: "ANY WINDOW",       sub: "Hide whenever any app is open" },
                            { id: "not_antigravity", title: "KEEP ON IDE",      sub: "Show on desktop & Antigravity" },
                            { id: "antigravity",     title: "HIDE ON IDE",      sub: "Hide only on Antigravity IDE" },
                            { id: "never",           title: "ALWAYS VISIBLE",   sub: "Never auto-hide the Notch" }
                        ]

                        delegate: Rectangle {
                            readonly property bool selected: root.notchAutoHide === modelData.id
                            Layout.fillWidth: true
                            Layout.preferredHeight: 54
                            radius: 12
                            color: selected
                                ? Qt.rgba(0.84, 0.10, 0.13, 0.24)
                                : (ahMa.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.05))
                            border.width: 1
                            border.color: selected ? "#D71921" : Qt.rgba(1, 1, 1, 0.12)

                            Column {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2

                                Text {
                                    text: (selected ? "● " : "") + modelData.title
                                    font.family: fontNMono.name || "monospace"
                                    font.pixelSize: 10
                                    font.bold: true
                                    font.letterSpacing: 0.7
                                    color: "#FFFFFF"
                                }
                                Text {
                                    width: parent.width
                                    text: modelData.sub
                                    font.family: fontNType.name || "sans-serif"
                                    font.pixelSize: 9
                                    color: Qt.rgba(1, 1, 1, 0.54)
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: ahMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.notchAutoHide = modelData.id;
                                    root.commitShellSetting("notch_auto_hide", modelData.id);
                                }
                            }
                        }
                    }
                }

                SettingSlider {
                    label: "VOLUME OSD DURATION"
                    minVal: 600
                    maxVal: 3000
                    stepVal: 200
                    currentVal: root.volumeTimeoutMs
                    valueText: (root.volumeTimeoutMs / 1000).toFixed(1) + "S"
                    onPreviewed: v => { root.volumeTimeoutMs = Math.round(v); }
                    onCommitted: v => {
                        root.volumeTimeoutMs = Math.round(v);
                        root.commitShellSetting("volume_timeout_ms", String(root.volumeTimeoutMs));
                    }
                }

                SettingSlider {
                    label: "BRIGHTNESS OSD DURATION"
                    minVal: 600
                    maxVal: 3000
                    stepVal: 200
                    currentVal: root.brightnessTimeoutMs
                    valueText: (root.brightnessTimeoutMs / 1000).toFixed(1) + "S"
                    onPreviewed: v => { root.brightnessTimeoutMs = Math.round(v); }
                    onCommitted: v => {
                        root.brightnessTimeoutMs = Math.round(v);
                        root.commitShellSetting("brightness_timeout_ms", String(root.brightnessTimeoutMs));
                    }
                }

                Text {
                    text: "QUICK JUMP"
                    font.family: fontNMono.name || "monospace"
                    font.pixelSize: 10
                    font.letterSpacing: 1.0
                    color: Qt.rgba(1, 1, 1, 0.72)
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        radius: 12
                        color: qjWpMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.14)

                        Text {
                            anchors.centerIn: parent
                            text: "WALLPAPER STUDIO · CTRL+SUPER+W"
                            font.family: fontNMono.name || "monospace"
                            font.pixelSize: 9
                            font.bold: true
                            color: "#FFFFFF"
                        }

                        MouseArea {
                            id: qjWpMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.close();
                                Quickshell.execDetached(["qs", "-p", Quickshell.shellDir, "ipc", "call", "wallpaper", "toggle"]);
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        radius: 12
                        color: qjKbMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.14)

                        Text {
                            anchors.centerIn: parent
                            text: "KEYBINDS · CTRL+SUPER+K"
                            font.family: fontNMono.name || "monospace"
                            font.pixelSize: 9
                            font.bold: true
                            color: "#FFFFFF"
                        }

                        MouseArea {
                            id: qjKbMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.close();
                                Quickshell.execDetached(["qs", "-p", Quickshell.shellDir, "ipc", "call", "keybinds", "toggle"]);
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }
            }

            // 4. FOOTER
            RowLayout {
                Layout.fillWidth: true

                Rectangle {
                    visible: root.activeTab === "appearance"
                    height: 28
                    width: 124
                    radius: 14
                    color: resetMa.containsMouse ? Qt.rgba(0.84, 0.10, 0.13, 0.30) : Qt.rgba(1, 1, 1, 0.07)
                    border.width: 1
                    border.color: resetMa.containsMouse ? "#D71921" : Qt.rgba(1, 1, 1, 0.14)

                    Text {
                        anchors.centerIn: parent
                        text: "RESET DEFAULTS"
                        font.family: fontNMono.name || "monospace"
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 0.7
                        color: "#FFFFFF"
                    }

                    MouseArea {
                        id: resetMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.resetDefaults()
                    }
                }

                Rectangle {
                    visible: root.activeTab === "updates"
                    height: 30
                    width: 184
                    radius: 15
                    color: upgMa.containsMouse ? "#FF2A32" : "#D71921"

                    Text {
                        anchors.centerIn: parent
                        text: "↑ UPDATE ALL IN KITTY"
                        font.family: fontNMono.name || "monospace"
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.7
                        color: "#FFFFFF"
                    }

                    MouseArea {
                        id: upgMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.launchUpgradeInKitty()
                    }
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: "[SUPER+,] TOGGLE · [ESC] CLOSE"
                    font.family: fontNMono.name || "monospace"
                    font.pixelSize: 9
                    font.letterSpacing: 0.6
                    color: Qt.rgba(1, 1, 1, 0.42)
                }
            }
        }
    }
}
