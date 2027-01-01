import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami
import org.kde.plasma.networkmanagement as PlasmaNM
import org.kde.bluezqt 1.0 as BluezQt
import org.kde.plasma.private.volume as PlasmaVolume

ColumnLayout {
    id: subpageRoot

    required property var qsRoot
    required property var nmHandler
    required property var enabledConnections
    required property var brightnessControl

    anchors.fill: parent
    anchors.margins: 12
    spacing: 10

    readonly property string activeSubpage: qsRoot.activeSubpage

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Item {
            Layout.preferredWidth: 28
            Layout.preferredHeight: 28

            Rectangle {
                anchors.fill: parent
                radius: 6
                color: backMouse.containsMouse ? subpageRoot.qsRoot.hoverFill : subpageRoot.qsRoot.hoverFillClear
                border.width: 1
                border.color: backMouse.containsMouse ? subpageRoot.qsRoot.hoverBorder : subpageRoot.qsRoot.hoverBorderClear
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
                onClicked: subpageRoot.qsRoot.activeSubpage = ""
            }
        }

        PC3.Label {
            Layout.fillWidth: true
            text: {
                if (subpageRoot.activeSubpage === "network") return subpageRoot.qsRoot.hasWireless ? i18n("Wi-Fi & Network") : i18n("Network");
                if (subpageRoot.activeSubpage === "bluetooth") return i18n("Bluetooth");
                if (subpageRoot.activeSubpage === "audio") return i18n("Sound output");
                if (subpageRoot.activeSubpage === "brightness") return i18n("Display brightness");
                return "";
            }
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }

        PC3.Switch {
            visible: subpageRoot.activeSubpage === "network" && subpageRoot.qsRoot.hasWireless
            checked: subpageRoot.enabledConnections.wirelessEnabled
            onToggled: subpageRoot.nmHandler.enableWireless(checked)
        }

        PC3.Switch {
            visible: subpageRoot.activeSubpage === "bluetooth" && subpageRoot.qsRoot.btAvailable
            checked: subpageRoot.qsRoot.btPowered
            onToggled: {
                if (subpageRoot.qsRoot.btAdapter) subpageRoot.qsRoot.btAdapter.powered = checked;
            }
        }
    }

    // Lazily instantiate only the active subpage and its backend model
    Loader {
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: {
            if (subpageRoot.activeSubpage === "network") return networkComponent;
            if (subpageRoot.activeSubpage === "bluetooth") return bluetoothComponent;
            if (subpageRoot.activeSubpage === "audio") return audioComponent;
            if (subpageRoot.activeSubpage === "brightness") return brightnessComponent;
            return null;
        }
    }

    Component {
        id: networkComponent

        PC3.ScrollView {
            PlasmaNM.NetworkModel { id: nmSourceModel }
            PlasmaNM.AppletProxyModel {
                id: nmProxyModel
                sourceModel: nmSourceModel
            }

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
                               ? subpageRoot.qsRoot.hoverFill
                               : (isConnected ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05) : subpageRoot.qsRoot.hoverFillClear)
                        border.width: 1
                        border.color: nmRowMouse.containsMouse ? subpageRoot.qsRoot.hoverBorder : subpageRoot.qsRoot.hoverBorderClear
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
                                subpageRoot.nmHandler.deactivateConnection(model.ConnectionPath, model.DevicePath);
                            } else if (model.ConnectionPath && model.ConnectionPath.length > 0) {
                                subpageRoot.nmHandler.activateConnection(model.ConnectionPath, model.DevicePath, model.SpecificPath);
                            } else {
                                subpageRoot.nmHandler.addAndActivateConnection(model.DevicePath, model.SpecificPath);
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: bluetoothComponent

        PC3.ScrollView {
            BluezQt.DevicesModel { id: btDevicesModel }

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
                               ? subpageRoot.qsRoot.hoverFill
                               : ((dev && dev.connected) ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05) : subpageRoot.qsRoot.hoverFillClear)
                        border.width: 1
                        border.color: btRowMouse.containsMouse ? subpageRoot.qsRoot.hoverBorder : subpageRoot.qsRoot.hoverBorderClear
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
    }

    Component {
        id: audioComponent

        PC3.ScrollView {
            PlasmaVolume.SinkModel { id: sinkSourceModel }
            PlasmaVolume.PulseObjectFilterModel {
                id: sinkModel
                sourceModel: sinkSourceModel
                filterOutInactiveDevices: true
            }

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
                               ? subpageRoot.qsRoot.hoverFill
                               : (isDefault ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05) : subpageRoot.qsRoot.hoverFillClear)
                        border.width: 1
                        border.color: sinkRowMouse.containsMouse ? subpageRoot.qsRoot.hoverBorder : subpageRoot.qsRoot.hoverBorderClear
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
    }

    Component {
        id: brightnessComponent

        PC3.ScrollView {
            ListView {
                clip: true
                spacing: 10
                model: subpageRoot.brightnessControl.displays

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
                                subpageRoot.brightnessControl.setBrightness(model.displayName, Math.round(value / 100 * model.maxBrightness));
                            }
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
            color: moreSettingsMouse.containsMouse ? subpageRoot.qsRoot.hoverFill : subpageRoot.qsRoot.hoverFillClear
            border.width: 1
            border.color: moreSettingsMouse.containsMouse ? subpageRoot.qsRoot.hoverBorder : subpageRoot.qsRoot.hoverBorderClear
            Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
        }

        PC3.Label {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 8
            text: {
                if (subpageRoot.activeSubpage === "network") return i18n("More network settings");
                if (subpageRoot.activeSubpage === "bluetooth") return i18n("More Bluetooth settings");
                if (subpageRoot.activeSubpage === "audio") return i18n("More volume settings");
                if (subpageRoot.activeSubpage === "brightness") return i18n("More display settings");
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
                if (subpageRoot.activeSubpage === "network") subpageRoot.qsRoot.openSettings("kcm_networkmanagement");
                else if (subpageRoot.activeSubpage === "bluetooth") subpageRoot.qsRoot.openSettings("kcm_bluetooth");
                else if (subpageRoot.activeSubpage === "audio") subpageRoot.qsRoot.openSettings("kcm_pulseaudio");
                else if (subpageRoot.activeSubpage === "brightness") subpageRoot.qsRoot.openSettings("kcm_kscreen");
                else subpageRoot.qsRoot.openSettings("");
            }
        }
    }
}
