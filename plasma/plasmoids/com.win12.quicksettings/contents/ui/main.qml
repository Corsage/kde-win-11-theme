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

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation
    switchWidth: Kirigami.Units.gridUnit * 20
    switchHeight: Kirigami.Units.gridUnit * 20
    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground | PlasmaCore.Types.ConfigurableBackground

    // Subpage state: "" (main), "network", "bluetooth", "audio"
    property string activeSubpage: ""

    onExpandedChanged: {
        if (!expanded) {
            activeSubpage = "";
        }
    }

    readonly property int normalVolume: 65536
    readonly property var defaultSink: PlasmaVolume.PreferredDevice.sink
    readonly property int volumePercent: {
        if (!defaultSink) return 0;
        return Math.round(defaultSink.volume / normalVolume * 100);
    }
    readonly property bool isMuted: defaultSink ? defaultSink.muted : true
    readonly property string volumeIconName: PlasmaVolume.AudioIcon.forVolume(volumePercent, isMuted, "audio-volume")

    readonly property var btAdapter: BluezQt.Manager.usableAdapter
    readonly property bool btAvailable: btAdapter !== null
    readonly property bool btPowered: btAdapter ? btAdapter.powered : false
    readonly property int btConnectedCount: BluezQt.Manager.connectedDevices ? BluezQt.Manager.connectedDevices.length : 0
    readonly property string btSubtitle: {
        if (!btAvailable) return i18n("Unavailable");
        if (!btPowered) return i18n("Bluetooth");
        if (btConnectedCount === 1) {
            const dev = BluezQt.Manager.connectedDevices[0];
            return (dev && dev.friendlyName) ? dev.friendlyName : i18n("Connected");
        }
        if (btConnectedCount > 1) return i18np("%1 connected", "%1 connected", btConnectedCount);
        return i18n("Bluetooth");
    }

    readonly property bool hasWireless: availableDevices.wirelessDeviceAvailable
    readonly property bool networkActive: hasWireless ? enabledConnections.wirelessEnabled : enabledConnections.networkingEnabled
    readonly property string networkIconName: connectionIcon.connectionIcon || "network-wired"

    readonly property bool dndActive: {
        const until = notifSettings.notificationsInhibitedUntil;
        return until !== undefined && until !== null && !isNaN(until.getTime()) && until.getTime() > Date.now();
    }

    readonly property color hoverFill: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.09)
    readonly property color hoverFillClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)
    readonly property color hoverBorder: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.18)
    readonly property color hoverBorderClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)

    // Backends
    PlasmaNM.Handler { id: nmHandler }
    PlasmaNM.EnabledConnections { id: enabledConnections }
    PlasmaNM.AvailableDevices { id: availableDevices }
    PlasmaNM.ConnectionIcon { id: connectionIcon }
    PlasmaNM.NetworkModel { id: nmSourceModel }
    PlasmaNM.AppletProxyModel {
        id: nmProxyModel
        sourceModel: nmSourceModel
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

    Plasma5Support.DataSource {
        id: cmdRunner
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName) {
            disconnectSource(sourceName);
        }
    }

    function openSettings(kcm) {
        root.expanded = false;
        const cmd = (kcm && kcm.length > 0) ? ("systemsettings " + kcm) : "systemsettings";
        cmdRunner.connectSource(cmd);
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
        if (root.dndActive) {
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

    function toggleNetwork() {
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
            parts.push(root.isMuted ? i18n("Muted") : i18n("Volume: %1%", root.volumePercent));
            if (root.btPowered && root.btConnectedCount > 0) {
                parts.push(i18n("Bluetooth: %1", root.btSubtitle));
            }
            if (root.dndActive) {
                parts.push(i18n("Do Not Disturb"));
            }
            if (batteryModel.hasInternalBatteries) {
                parts.push(i18n("Battery: %1%", batteryModel.percent));
            }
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
                width: 16
                height: 16
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                source: root.networkIconName
                isMask: true
                color: Kirigami.Theme.textColor
                opacity: pillMouse.containsMouse || root.expanded ? 1.0 : 0.90
            }

            Kirigami.Icon {
                width: 16
                height: 16
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                source: root.volumeIconName
                isMask: true
                color: Kirigami.Theme.textColor
                opacity: pillMouse.containsMouse || root.expanded ? 1.0 : 0.90
            }

            Kirigami.Icon {
                visible: batteryModel.hasInternalBatteries
                width: 16
                height: 16
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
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
                                : 320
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
            spacing: 14

            // 3-Column Fluent Quick Toggle Grid
            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: 10
                rowSpacing: 12

                QuickTile {
                    label: root.hasWireless ? i18n("Wi-Fi") : i18n("Network")
                    iconName: root.networkIconName
                    active: root.networkActive
                    hasSubpage: true
                    onToggled: root.toggleNetwork()
                    onSubpageRequested: {
                        if (root.hasWireless) nmHandler.requestScan();
                        root.activeSubpage = "network";
                    }
                }

                QuickTile {
                    label: i18n("Bluetooth")
                    sublabel: root.btSubtitle
                    iconName: root.btPowered ? "network-bluetooth-activated" : "network-bluetooth"
                    active: root.btPowered
                    tileEnabled: root.btAvailable
                    hasSubpage: root.btAvailable
                    onToggled: root.toggleBluetooth()
                    onSubpageRequested: root.activeSubpage = "bluetooth"
                }

                QuickTile {
                    label: i18n("Do Not Disturb")
                    iconName: root.dndActive ? "notifications-disabled" : "notifications"
                    active: root.dndActive
                    hasSubpage: false
                    onToggled: root.toggleDnd()
                }
            }

            // Volume Slider + Audio Output Picker Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                // Mute button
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
                        source: root.volumeIconName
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

                // Volume Slider
                PC3.Slider {
                    id: volumeSlider
                    Layout.fillWidth: true
                    from: 0
                    to: 100
                    stepSize: 1
                    value: root.isMuted ? 0 : root.volumePercent
                    onMoved: root.setVolumePercent(value)
                }

                // Volume Percentage
                PC3.Label {
                    Layout.preferredWidth: 32
                    horizontalAlignment: Text.AlignRight
                    text: root.isMuted ? "0%" : (root.volumePercent + "%")
                    font.pixelSize: 11
                    opacity: 0.78
                }

                // Output Device Picker Chevron (>)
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

                // Settings gear button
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
        // SUBPAGES: NETWORK / BLUETOOTH / AUDIO OUTPUT
        // ---------------------------------------------------------------------
        ColumnLayout {
            visible: root.activeSubpage !== ""
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10

            // Subpage Header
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
                                source: model.ConnectionIcon || "network-wired"
                                isMask: true
                                color: isConnected ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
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
                                    color: Kirigami.Theme.highlightColor
                                    opacity: 0.9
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
                                source: (dev && dev.icon) ? dev.icon : "network-bluetooth"
                                isMask: true
                                color: (dev && dev.connected) ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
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
                                    color: (dev && dev.connected) ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                                    opacity: (dev && dev.connected) ? 0.9 : 0.6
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

                        // Win11 left accent pill on active output device
                        Rectangle {
                            visible: isDefault
                            anchors.left: parent.left
                            anchors.leftMargin: 3
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3
                            height: 18
                            radius: 2
                            color: Kirigami.Theme.highlightColor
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
                                color: isDefault ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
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
                        else root.openSettings("");
                    }
                }
            }
        }
    }
}
