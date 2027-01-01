import QtQuick
import QtQuick.Layouts
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami
import org.kde.plasma.networkmanagement as PlasmaNM
import org.kde.bluezqt 1.0 as BluezQt
import org.kde.plasma.private.volume as PlasmaVolume
import org.kde.notificationmanager as NotificationManager
import org.kde.plasma.private.battery as BatteryControl
import org.kde.plasma.private.brightnesscontrolplugin as BrightnessPlugin

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation
    switchWidth: Kirigami.Units.gridUnit * 20
    switchHeight: Kirigami.Units.gridUnit * 20
    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground | PlasmaCore.Types.ConfigurableBackground

    // Subpage state: "" (main), "network", "bluetooth", "audio", "brightness"
    property string activeSubpage: ""

    // Power Profile & Night Light state synced via DBus
    property string currentPowerProfile: "balanced"
    property var powerProfileChoices: ["power-saver", "balanced", "performance"]
    property bool airplaneModeActive: false
    property bool nightLightAvailable: true
    property bool nightLightEnabled: false

    onExpandedChanged: {
        if (expanded) {
            refreshSystemState();
        } else {
            activeSubpage = "";
        }
    }

    Component.onCompleted: refreshSystemState()

    readonly property int normalVolume: 65536
    readonly property var defaultSink: PlasmaVolume.PreferredDevice.sink
    readonly property int volumePercent: {
        if (!defaultSink) return 0;
        return Math.round(defaultSink.volume / normalVolume * 100);
    }
    readonly property bool isMuted: defaultSink ? defaultSink.muted : true
    readonly property string volumeSymbolicIcon: {
        if (isMuted || volumePercent <= 0) return "audio-volume-muted-symbolic";
        if (volumePercent <= 33) return "audio-volume-low-symbolic";
        if (volumePercent <= 66) return "audio-volume-medium-symbolic";
        return "audio-volume-high-symbolic";
    }

    readonly property var btAdapter: BluezQt.Manager.usableAdapter
    readonly property bool btAvailable: btAdapter !== null
    readonly property bool btPowered: btAdapter ? btAdapter.powered : false
    readonly property int btConnectedCount: BluezQt.Manager.connectedDevices ? BluezQt.Manager.connectedDevices.length : 0
    readonly property string btSubtitle: {
        if (!btAvailable) return i18n("Unavailable");
        if (!btPowered) return i18n("Off");
        if (btConnectedCount === 1) {
            const dev = BluezQt.Manager.connectedDevices[0];
            return (dev && dev.friendlyName) ? dev.friendlyName : i18n("Connected");
        }
        if (btConnectedCount > 1) return i18np("%1 connected", "%1 connected", btConnectedCount);
        return i18n("Bluetooth");
    }

    readonly property bool hasWireless: availableDevices.wirelessDeviceAvailable
    readonly property bool wifiEnabled: enabledConnections.wirelessEnabled
    readonly property bool networkingEnabled: enabledConnections.networkingEnabled
    readonly property string rawConnIcon: connectionIcon.connectionIcon || ""
    readonly property bool isWiredConnected: rawConnIcon.indexOf("wired") !== -1 && rawConnIcon.indexOf("unavailable") === -1 && rawConnIcon.indexOf("disconnected") === -1
    readonly property bool isWifiConnected: rawConnIcon.indexOf("wireless") !== -1 && rawConnIcon.indexOf("disconnected") === -1 && rawConnIcon.indexOf("unavailable") === -1

    // Crisp monochrome symbolic icon for taskbar pill
    readonly property string pillNetworkIcon: {
        if (airplaneModeActive) return "transport-mode-flight";
        if (isWiredConnected) return "network-wired-activated-symbolic";
        if (isWifiConnected) return "network-wireless-connected-100-symbolic";
        if (hasWireless && wifiEnabled) return "network-wireless-symbolic";
        return "network-wireless-disconnected-symbolic";
    }

    // Active Wi-Fi SSID if connected via Wi-Fi
    property string activeWifiName: ""
    function refreshActiveWifiName() {
        let found = "";
        for (let i = 0; i < nmActiveTracker.count; ++i) {
            const item = nmActiveTracker.objectAt(i);
            if (item && item.isActivated && item.isWireless && item.connName.length > 0) {
                found = item.connName;
                break;
            }
        }
        activeWifiName = found;
    }

    readonly property string wifiTileSubtitle: {
        if (!hasWireless) return networkingEnabled ? i18n("Network") : i18n("Off");
        if (!wifiEnabled) return i18n("Off");
        if (activeWifiName.length > 0) return activeWifiName;
        if (isWiredConnected) return i18n("Wired");
        return i18n("Wi-Fi");
    }

    readonly property bool nightLightActive: root.nightLightEnabled && !BrightnessPlugin.NightLightInhibitor.inhibited

    readonly property bool dndFromSettings: {
        const until = notifSettings.notificationsInhibitedUntil;
        return until !== undefined && until !== null && !isNaN(until.getTime()) && until.getTime() > Date.now();
    }
    property bool dndActive: dndFromSettings
    onDndFromSettingsChanged: dndActive = dndFromSettings

    readonly property string powerProfileLabel: {
        if (currentPowerProfile === "performance") return i18n("Performance");
        if (currentPowerProfile === "power-saver") return i18n("Power Saver");
        return i18n("Balanced");
    }
    readonly property string powerProfileIcon: {
        if (currentPowerProfile === "performance") return "battery-profile-performance-symbolic";
        if (currentPowerProfile === "power-saver") return "battery-profile-powersave-symbolic";
        return "battery-profile-balanced-symbolic";
    }

    // Primary display brightness (works for both laptop backlights and DDC/CI external monitors)
    readonly property bool hasBrightness: brightnessControl.isBrightnessAvailable && brightnessDisplayTracker.count > 0
    readonly property var primaryDisplay: brightnessDisplayTracker.count > 0 ? brightnessDisplayTracker.objectAt(0) : null
    readonly property int primaryBrightnessPercent: {
        if (!primaryDisplay || primaryDisplay.maxVal <= 0) return 0;
        return Math.round(primaryDisplay.val / primaryDisplay.maxVal * 100);
    }

    readonly property color hoverFill: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.09)
    readonly property color hoverFillClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)
    readonly property color hoverBorder: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.18)
    readonly property color hoverBorderClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)

    // =========================================================================
    // Backends
    // =========================================================================
    PlasmaNM.Handler { id: nmHandler }
    PlasmaNM.EnabledConnections { id: enabledConnections }
    PlasmaNM.AvailableDevices { id: availableDevices }
    PlasmaNM.ConnectionIcon { id: connectionIcon }
    PlasmaNM.NetworkModel { id: nmSourceModel }
    PlasmaNM.AppletProxyModel {
        id: nmProxyModel
        sourceModel: nmSourceModel
    }

    Instantiator {
        id: nmActiveTracker
        model: nmProxyModel
        delegate: QtObject {
            readonly property bool isActivated: model.ConnectionState === PlasmaNM.Enums.Activated
            readonly property bool isWireless: model.Type === PlasmaNM.Enums.Wireless
            readonly property string connName: String(model.Name || model.Ssid || "")
            onIsActivatedChanged: root.refreshActiveWifiName()
        }
        onObjectAdded: root.refreshActiveWifiName()
        onObjectRemoved: root.refreshActiveWifiName()
    }

    BluezQt.DevicesModel { id: btDevicesModel }

    PlasmaVolume.SinkModel { id: sinkSourceModel }
    PlasmaVolume.PulseObjectFilterModel {
        id: sinkModel
        sourceModel: sinkSourceModel
        filterOutInactiveDevices: true
    }

    NotificationManager.Settings {
        id: notifSettings
        live: true
    }

    BatteryControl.BatteryControlModel {
        id: batteryModel
    }

    BrightnessPlugin.ScreenBrightnessControl {
        id: brightnessControl
    }

    Instantiator {
        id: brightnessDisplayTracker
        model: brightnessControl.displays
        delegate: QtObject {
            readonly property string displayName: String(model.displayName || "")
            readonly property string label: String(model.label || model.displayName || i18n("Display"))
            readonly property int val: Number(model.brightness || 0)
            readonly property int maxVal: Number(model.maxBrightness || 100)
        }
    }

    property int cmdSeq: 0

    Plasma5Support.DataSource {
        id: cmdRunner
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            const stdout = (data && data.stdout) ? String(data.stdout).trim() : "";
            disconnectSource(sourceName);
            if (sourceName.indexOf("#sysstate-read=") !== -1 && stdout.length > 0) {
                const lines = stdout.split("\n");
                if (lines.length >= 1 && lines[0].trim().length > 0) {
                    root.currentPowerProfile = lines[0].trim();
                }
                if (lines.length >= 2 && lines[1].trim().length > 0) {
                    const choices = lines[1].trim().split(",").filter(c => c.length > 0);
                    if (choices.length > 0) root.powerProfileChoices = choices;
                }
                if (lines.length >= 3 && lines[2].trim().length > 0) {
                    root.nightLightAvailable = lines[2].trim() === "true";
                }
                if (lines.length >= 4 && lines[3].trim().length > 0) {
                    root.nightLightEnabled = lines[3].trim() === "true";
                }
            }
        }
    }

    function runCmd(cmd, tag) {
        const suffix = tag ? (" #" + tag + "=" + (++root.cmdSeq)) : (" #cmd=" + (++root.cmdSeq));
        cmdRunner.connectSource(cmd + suffix);
    }

    function openSettings(kcm) {
        root.expanded = false;
        const cmd = (kcm && kcm.length > 0) ? ("systemsettings " + kcm) : "systemsettings";
        runCmd(cmd, "settings");
    }

    function refreshSystemState() {
        runCmd(
            "cur=$(qdbus-qt6 org.kde.Solid.PowerManagement /org/kde/Solid/PowerManagement/Actions/PowerProfile org.kde.Solid.PowerManagement.Actions.PowerProfile.currentProfile 2>/dev/null); " +
            "chs=$(qdbus-qt6 org.kde.Solid.PowerManagement /org/kde/Solid/PowerManagement/Actions/PowerProfile org.kde.Solid.PowerManagement.Actions.PowerProfile.profileChoices 2>/dev/null | paste -sd, -); " +
            "nl_avail=$(qdbus-qt6 org.kde.KWin /org/kde/KWin/NightLight org.freedesktop.DBus.Properties.Get org.kde.KWin.NightLight available 2>/dev/null); " +
            "nl_en=$(qdbus-qt6 org.kde.KWin /org/kde/KWin/NightLight org.freedesktop.DBus.Properties.Get org.kde.KWin.NightLight enabled 2>/dev/null); " +
            "printf '%s\\n%s\\n%s\\n%s\\n' \"$cur\" \"$chs\" \"$nl_avail\" \"$nl_en\"",
            "sysstate-read"
        );
    }

    function cyclePowerProfile() {
        const choices = (root.powerProfileChoices && root.powerProfileChoices.length > 0)
                        ? root.powerProfileChoices
                        : ["power-saver", "balanced", "performance"];
        const idx = choices.indexOf(root.currentPowerProfile);
        const next = choices[(idx + 1) % choices.length];
        root.currentPowerProfile = next;
        runCmd(
            "qdbus-qt6 org.kde.Solid.PowerManagement /org/kde/Solid/PowerManagement/Actions/PowerProfile org.kde.Solid.PowerManagement.Actions.PowerProfile.setProfile " + next,
            "powerprofile-set"
        );
    }

    function toggleNightLight() {
        if (BrightnessPlugin.NightLightInhibitor.inhibited) {
            BrightnessPlugin.NightLightInhibitor.toggleInhibition();
            return;
        }
        const next = !root.nightLightEnabled;
        root.nightLightEnabled = next;
        runCmd(
            "kwriteconfig6 --file kwinrc --group NightColor --key Active " + (next ? "true" : "false") +
            " && qdbus-qt6 org.kde.KWin /KWin org.kde.KWin.reconfigure",
            "nightlight"
        );
    }

    function toggleAirplaneMode() {
        const next = !root.airplaneModeActive;
        root.airplaneModeActive = next;
        nmHandler.enableAirplaneMode(next);
        if (btAdapter) {
            btAdapter.powered = !next;
        }
    }

    function setDisplayBrightnessPercent(displayObj, pct) {
        if (!displayObj || displayObj.maxVal <= 0) return;
        const clamped = Math.max(5, Math.min(100, Math.round(pct)));
        const raw = Math.round(clamped / 100 * displayObj.maxVal);
        brightnessControl.setBrightness(displayObj.displayName, raw);
    }

    function setVolumePercent(pct) {
        if (!defaultSink) return;
        const clamped = Math.max(0, Math.min(100, Math.round(pct)));
        defaultSink.volume = Math.round(clamped / 100 * normalVolume);
        if (clamped > 0 && defaultSink.muted) {
            defaultSink.muted = false;
        }
    }

    function adjustVolume(deltaPercent) {
        if (!defaultSink) return;
        setVolumePercent(volumePercent + deltaPercent);
    }

    function toggleMute() {
        if (!defaultSink) return;
        defaultSink.muted = !defaultSink.muted;
    }

    function toggleDnd() {
        const next = !root.dndActive;
        root.dndActive = next;
        if (!next) {
            notifSettings.notificationsInhibitedUntil = new Date(NaN);
        } else {
            const d = new Date();
            d.setFullYear(d.getFullYear() + 1);
            notifSettings.notificationsInhibitedUntil = d;
        }
        notifSettings.save();
    }

    function toggleBluetooth() {
        if (!btAdapter) return;
        btAdapter.powered = !btAdapter.powered;
    }

    function toggleWifi() {
        if (hasWireless) {
            nmHandler.enableWireless(!enabledConnections.wirelessEnabled);
        } else {
            nmHandler.enableNetworking(!enabledConnections.networkingEnabled);
        }
    }

    function batteryIconName() {
        const p = batteryModel.percent;
        const suffix = batteryModel.pluggedIn ? "-charging" : "";
        if (p >= 90) return "battery-100" + suffix;
        if (p >= 70) return "battery-080" + suffix;
        if (p >= 50) return "battery-060" + suffix;
        if (p >= 30) return "battery-040" + suffix;
        if (p >= 10) return "battery-020" + suffix;
        return "battery-000" + suffix;
    }

    // =========================================================================
    // Compact Representation: Unified Windows 11 Quick Settings Taskbar Pill
    // =========================================================================
    compactRepresentation: PlasmaCore.ToolTipArea {
        id: pillRoot

        Layout.preferredWidth: pillRow.implicitWidth + 16
        Layout.minimumWidth: Layout.preferredWidth
        Layout.preferredHeight: 32
        Layout.alignment: Qt.AlignVCenter

        mainText: i18n("Quick Settings")
        subText: {
            const parts = [];
            if (root.isWiredConnected) parts.push(i18n("Ethernet"));
            else if (root.activeWifiName.length > 0) parts.push(root.activeWifiName);
            parts.push(root.isMuted ? i18n("Muted") : i18n("Volume: %1%", root.volumePercent));
            if (root.hasBrightness) parts.push(i18n("Brightness: %1%", root.primaryBrightnessPercent));
            if (root.dndActive) parts.push(i18n("Do Not Disturb"));
            if (batteryModel.hasInternalBatteries) parts.push(i18n("Battery: %1%", batteryModel.percent));
            return parts.join("  •  ");
        }
        active: true

        Rectangle {
            anchors.fill: parent
            radius: 6
            color: (pillMouse.containsMouse || root.expanded) ? root.hoverFill : root.hoverFillClear
            border.width: 1
            border.color: (pillMouse.containsMouse || root.expanded) ? root.hoverBorder : root.hoverBorderClear

            Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
        }

        RowLayout {
            id: pillRow
            anchors.centerIn: parent
            spacing: 8

            Kirigami.Icon {
                width: 18
                height: 18
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
                source: root.pillNetworkIcon
                isMask: true
                color: Kirigami.Theme.textColor
                opacity: pillMouse.containsMouse || root.expanded ? 1.0 : 0.90
            }

            Kirigami.Icon {
                width: 18
                height: 18
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
                source: root.volumeSymbolicIcon
                isMask: true
                color: Kirigami.Theme.textColor
                opacity: pillMouse.containsMouse || root.expanded ? 1.0 : 0.90
            }

            Kirigami.Icon {
                visible: batteryModel.hasInternalBatteries
                width: 18
                height: 18
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
                source: root.batteryIconName()
                isMask: true
                color: Kirigami.Theme.textColor
                opacity: pillMouse.containsMouse || root.expanded ? 1.0 : 0.90
            }
        }

        MouseArea {
            id: pillMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton

            onClicked: mouse => {
                if (mouse.button === Qt.MiddleButton) {
                    root.toggleMute();
                } else {
                    root.expanded = !root.expanded;
                }
            }

            onWheel: wheel => {
                if (wheel.angleDelta.y > 0) {
                    root.adjustVolume(5);
                } else if (wheel.angleDelta.y < 0) {
                    root.adjustVolume(-5);
                }
            }
        }
    }

    // =========================================================================
    // Full Representation: Windows 11 Fluent Quick Settings Flyout
    // =========================================================================
    fullRepresentation: Item {
        id: flyoutRoot

        readonly property int flyoutWidth: 360
        Layout.preferredWidth: flyoutWidth
        Layout.minimumWidth: flyoutWidth
        Layout.maximumWidth: flyoutWidth
        Layout.preferredHeight: root.activeSubpage === ""
                                ? mainContent.implicitHeight + 28
                                : 330
        Layout.minimumHeight: Layout.preferredHeight
        Layout.maximumHeight: Layout.preferredHeight

        // ---------------------------------------------------------------------
        // MAIN QUICK SETTINGS VIEW
        // ---------------------------------------------------------------------
        ColumnLayout {
            id: mainContent
            visible: root.activeSubpage === ""
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 12

            // 2x3 Fluent Quick Toggle Grid (exact Windows 11 layout)
            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: 10
                rowSpacing: 12

                QuickTile {
                    label: root.hasWireless ? i18n("Wi-Fi") : i18n("Network")
                    sublabel: root.wifiTileSubtitle
                    iconName: root.hasWireless
                              ? (root.wifiEnabled ? "network-wireless-symbolic" : "network-wireless-disconnected-symbolic")
                              : "network-wired-activated-symbolic"
                    active: root.hasWireless ? root.wifiEnabled : root.networkingEnabled
                    hasSubpage: true
                    onToggled: root.toggleWifi()
                    onSubpageRequested: {
                        if (root.hasWireless) nmHandler.requestScan();
                        root.activeSubpage = "network";
                    }
                }

                QuickTile {
                    label: i18n("Bluetooth")
                    sublabel: root.btSubtitle
                    iconName: "network-bluetooth-symbolic"
                    active: root.btPowered
                    tileEnabled: root.btAvailable
                    hasSubpage: root.btAvailable
                    onToggled: root.toggleBluetooth()
                    onSubpageRequested: root.activeSubpage = "bluetooth"
                }

                QuickTile {
                    label: i18n("Airplane mode")
                    iconName: "transport-mode-flight"
                    active: root.airplaneModeActive
                    hasSubpage: false
                    onToggled: root.toggleAirplaneMode()
                }

                QuickTile {
                    label: i18n("Power mode")
                    sublabel: root.powerProfileLabel
                    iconName: root.powerProfileIcon
                    active: root.currentPowerProfile !== "balanced"
                    hasSubpage: false
                    onToggled: root.cyclePowerProfile()
                }

                QuickTile {
                    label: i18n("Night light")
                    iconName: root.nightLightActive ? "redshift-status-day-symbolic" : "redshift-status-off-symbolic"
                    active: root.nightLightActive
                    tileEnabled: root.nightLightAvailable
                    hasSubpage: false
                    onToggled: root.toggleNightLight()
                }

                QuickTile {
                    label: i18n("Do Not Disturb")
                    iconName: root.dndActive ? "notifications-disabled" : "notifications"
                    active: root.dndActive
                    hasSubpage: false
                    onToggled: root.toggleDnd()
                }
            }

            // Brightness Slider Row (auto-shown whenever laptop backlight or DDC/CI monitor is available)
            RowLayout {
                visible: root.hasBrightness
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 8

                Item {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: root.primaryBrightnessPercent <= 40 ? "brightness-low-symbolic" : "brightness-high-symbolic"
                        isMask: true
                        color: Kirigami.Theme.textColor
                        opacity: 0.90
                    }
                }

                PC3.Slider {
                    id: brightnessSlider
                    Layout.fillWidth: true
                    from: 5
                    to: 100
                    stepSize: 1
                    value: root.primaryBrightnessPercent
                    onMoved: root.setDisplayBrightnessPercent(root.primaryDisplay, value)
                }

                PC3.Label {
                    Layout.preferredWidth: 32
                    horizontalAlignment: Text.AlignRight
                    text: root.primaryBrightnessPercent + "%"
                    font.pixelSize: 11
                    opacity: 0.78
                }

                // Multi-display brightness chevron (shown if >1 controllable display, spacer otherwise to align with volume slider)
                Item {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32

                    Rectangle {
                        visible: brightnessDisplayTracker.count > 1
                        anchors.fill: parent
                        radius: 6
                        color: dispPickerMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                        border.width: 1
                        border.color: dispPickerMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    Kirigami.Icon {
                        visible: brightnessDisplayTracker.count > 1
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        source: "arrow-right"
                        isMask: true
                        color: Kirigami.Theme.textColor
                        opacity: 0.85
                    }

                    MouseArea {
                        id: dispPickerMouse
                        visible: brightnessDisplayTracker.count > 1
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.activeSubpage = "brightness"
                    }
                }
            }

            // Volume Slider + Audio Output Picker Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: muteMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                        border.width: 1
                        border.color: muteMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: root.volumeSymbolicIcon
                        isMask: true
                        color: Kirigami.Theme.textColor
                    }

                    MouseArea {
                        id: muteMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.toggleMute()
                    }
                }

                PC3.Slider {
                    id: volumeSlider
                    Layout.fillWidth: true
                    from: 0
                    to: 100
                    stepSize: 1
                    value: root.isMuted ? 0 : root.volumePercent
                    onMoved: root.setVolumePercent(value)
                }

                PC3.Label {
                    Layout.preferredWidth: 32
                    horizontalAlignment: Text.AlignRight
                    text: root.isMuted ? "0%" : (root.volumePercent + "%")
                    font.pixelSize: 11
                    opacity: 0.78
                }

                Item {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: audioPickerMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                        border.width: 1
                        border.color: audioPickerMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        source: "arrow-right"
                        isMask: true
                        color: Kirigami.Theme.textColor
                        opacity: 0.85
                    }

                    MouseArea {
                        id: audioPickerMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.activeSubpage = "audio"
                    }
                }
            }

            // Hairline separator
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)
            }

            // Footer Bar (Battery % on laptops / active output on desktop + Settings gear)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    visible: batteryModel.hasInternalBatteries
                    spacing: 6
                    Kirigami.Icon {
                        width: 16
                        height: 16
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        source: root.batteryIconName()
                        isMask: true
                        color: Kirigami.Theme.textColor
                    }
                    PC3.Label {
                        text: batteryModel.percent + "%"
                        font.pixelSize: 12
                        opacity: 0.85
                    }
                }

                PC3.Label {
                    visible: !batteryModel.hasInternalBatteries && root.defaultSink !== null
                    Layout.fillWidth: true
                    text: root.defaultSink ? (root.defaultSink.description || root.defaultSink.name || "") : ""
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    opacity: 0.65
                }

                Item {
                    visible: batteryModel.hasInternalBatteries || root.defaultSink === null
                    Layout.fillWidth: true
                }

                Item {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: gearMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                        border.width: 1
                        border.color: gearMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        source: "configure"
                        isMask: true
                        color: Kirigami.Theme.textColor
                        opacity: gearMouse.containsMouse ? 1.0 : 0.85
                    }

                    MouseArea {
                        id: gearMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.openSettings("")
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // SUBPAGES: NETWORK / BLUETOOTH / AUDIO OUTPUT / BRIGHTNESS
        // ---------------------------------------------------------------------
        ColumnLayout {
            visible: root.activeSubpage !== ""
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: backMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                        border.width: 1
                        border.color: backMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        source: "arrow-left"
                        isMask: true
                        color: Kirigami.Theme.textColor
                    }

                    MouseArea {
                        id: backMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.activeSubpage = ""
                    }
                }

                PC3.Label {
                    Layout.fillWidth: true
                    text: {
                        if (root.activeSubpage === "network") return root.hasWireless ? i18n("Wi-Fi & Network") : i18n("Network");
                        if (root.activeSubpage === "bluetooth") return i18n("Bluetooth");
                        if (root.activeSubpage === "audio") return i18n("Sound output");
                        if (root.activeSubpage === "brightness") return i18n("Display brightness");
                        return "";
                    }
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                PC3.Switch {
                    visible: root.activeSubpage === "network" && root.hasWireless
                    checked: enabledConnections.wirelessEnabled
                    onToggled: nmHandler.enableWireless(checked)
                }

                PC3.Switch {
                    visible: root.activeSubpage === "bluetooth" && root.btAvailable
                    checked: root.btPowered
                    onToggled: {
                        if (root.btAdapter) root.btAdapter.powered = checked;
                    }
                }
            }

            // Network List
            PC3.ScrollView {
                visible: root.activeSubpage === "network"
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    clip: true
                    spacing: 4
                    model: nmProxyModel

                    delegate: Item {
                        width: ListView.view.width - 6
                        height: 44

                        readonly property bool isConnected: model.ConnectionState === PlasmaNM.Enums.Activated
                        readonly property bool isConnecting: model.ConnectionState === PlasmaNM.Enums.Activating
                        readonly property bool isWifi: model.Type === PlasmaNM.Enums.Wireless

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: nmRowMouse.containsMouse
                                   ? root.hoverFill
                                   : (isConnected ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05) : root.hoverFillClear)
                            border.width: 1
                            border.color: nmRowMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                            Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                            Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10

                            Kirigami.Icon {
                                width: 18
                                height: 18
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                source: isWifi ? "network-wireless-symbolic" : "network-wired-activated-symbolic"
                                isMask: true
                                color: isConnected ? Kirigami.Theme.textColor : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.72)
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                PC3.Label {
                                    Layout.fillWidth: true
                                    text: model.Name || model.Ssid || ""
                                    font.pixelSize: 12
                                    font.weight: isConnected ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                }
                                PC3.Label {
                                    visible: isConnected || isConnecting
                                    text: isConnecting ? i18n("Connecting…") : i18n("Connected")
                                    font.pixelSize: 10
                                    color: Kirigami.Theme.textColor
                                    opacity: 0.72
                                }
                            }
                        }

                        MouseArea {
                            id: nmRowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                if (isConnected || isConnecting) {
                                    nmHandler.deactivateConnection(model.ConnectionPath, model.DevicePath);
                                } else if (model.ConnectionPath && model.ConnectionPath.length > 0) {
                                    nmHandler.activateConnection(model.ConnectionPath, model.DevicePath, model.SpecificPath);
                                } else {
                                    nmHandler.addAndActivateConnection(model.DevicePath, model.SpecificPath);
                                }
                            }
                        }
                    }
                }
            }

            // Bluetooth Devices List
            PC3.ScrollView {
                visible: root.activeSubpage === "bluetooth"
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    clip: true
                    spacing: 4
                    model: btDevicesModel

                    delegate: Item {
                        readonly property var dev: model.Device
                        readonly property bool showRow: dev !== null && dev !== undefined && dev.paired
                        visible: showRow
                        width: ListView.view.width - 6
                        height: showRow ? 44 : 0

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: btRowMouse.containsMouse
                                   ? root.hoverFill
                                   : ((dev && dev.connected) ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05) : root.hoverFillClear)
                            border.width: 1
                            border.color: btRowMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                            Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                            Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10

                            Kirigami.Icon {
                                width: 18
                                height: 18
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                source: (dev && dev.icon) ? dev.icon : "network-bluetooth-symbolic"
                                isMask: true
                                color: (dev && dev.connected) ? Kirigami.Theme.textColor : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.72)
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                PC3.Label {
                                    Layout.fillWidth: true
                                    text: dev ? (dev.friendlyName || dev.name || dev.address) : ""
                                    font.pixelSize: 12
                                    font.weight: (dev && dev.connected) ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                }
                                PC3.Label {
                                    text: {
                                        if (!dev) return "";
                                        if (dev.connected) {
                                            if (dev.battery && dev.battery.percentage > 0) {
                                                return i18n("Connected • %1%", dev.battery.percentage);
                                            }
                                            return i18n("Connected");
                                        }
                                        return i18n("Paired");
                                    }
                                    font.pixelSize: 10
                                    color: Kirigami.Theme.textColor
                                    opacity: (dev && dev.connected) ? 0.78 : 0.52
                                }
                            }
                        }

                        MouseArea {
                            id: btRowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                if (!dev) return;
                                if (dev.connected) {
                                    dev.disconnectFromDevice();
                                } else {
                                    dev.connectToDevice();
                                }
                            }
                        }
                    }
                }
            }

            // Audio Output Devices List
            PC3.ScrollView {
                visible: root.activeSubpage === "audio"
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    clip: true
                    spacing: 4
                    model: sinkModel

                    delegate: Item {
                        width: ListView.view.width - 6
                        height: 44

                        readonly property var sinkObj: model.PulseObject
                        readonly property bool isDefault: sinkObj ? sinkObj.default : false

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: sinkRowMouse.containsMouse
                                   ? root.hoverFill
                                   : (isDefault ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05) : root.hoverFillClear)
                            border.width: 1
                            border.color: sinkRowMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                            Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                            Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            visible: isDefault
                            anchors.left: parent.left
                            anchors.leftMargin: 3
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3
                            height: 18
                            radius: 2
                            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.85)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 10

                            Kirigami.Icon {
                                width: 18
                                height: 18
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                source: (sinkObj && sinkObj.iconName) ? sinkObj.iconName : "audio-speakers-symbolic"
                                isMask: true
                                color: isDefault ? Kirigami.Theme.textColor : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.72)
                            }

                            PC3.Label {
                                Layout.fillWidth: true
                                text: sinkObj ? (sinkObj.description || sinkObj.name || "") : ""
                                font.pixelSize: 12
                                font.weight: isDefault ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: sinkRowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                if (sinkObj) {
                                    sinkObj.default = true;
                                }
                            }
                        }
                    }
                }
            }

            // Multi-Display Brightness List
            PC3.ScrollView {
                visible: root.activeSubpage === "brightness"
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    clip: true
                    spacing: 10
                    model: brightnessControl.displays

                    delegate: ColumnLayout {
                        width: ListView.view.width - 8
                        spacing: 4

                        readonly property int pct: model.maxBrightness > 0 ? Math.round(model.brightness / model.maxBrightness * 100) : 0

                        RowLayout {
                            Layout.fillWidth: true
                            PC3.Label {
                                Layout.fillWidth: true
                                text: model.label || model.displayName || i18n("Display")
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            PC3.Label {
                                text: pct + "%"
                                font.pixelSize: 11
                                opacity: 0.78
                            }
                        }

                        PC3.Slider {
                            Layout.fillWidth: true
                            from: 5
                            to: 100
                            stepSize: 1
                            value: pct
                            onMoved: {
                                if (model.maxBrightness > 0) {
                                    brightnessControl.setBrightness(model.displayName, Math.round(value / 100 * model.maxBrightness));
                                }
                            }
                        }
                    }
                }
            }

            // Bottom "More settings" link
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 28

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: moreSettingsMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                    border.width: 1
                    border.color: moreSettingsMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                    Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                }

                PC3.Label {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    text: {
                        if (root.activeSubpage === "network") return i18n("More network settings");
                        if (root.activeSubpage === "bluetooth") return i18n("More Bluetooth settings");
                        if (root.activeSubpage === "audio") return i18n("More volume settings");
                        if (root.activeSubpage === "brightness") return i18n("More display settings");
                        return i18n("More settings");
                    }
                    font.pixelSize: 11
                    opacity: 0.85
                }

                MouseArea {
                    id: moreSettingsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.activeSubpage === "network") root.openSettings("kcm_networkmanagement");
                        else if (root.activeSubpage === "bluetooth") root.openSettings("kcm_bluetooth");
                        else if (root.activeSubpage === "audio") root.openSettings("kcm_pulseaudio");
                        else if (root.activeSubpage === "brightness") root.openSettings("kcm_kscreen");
                        else root.openSettings("");
                    }
                }
            }
        }
    }
}
