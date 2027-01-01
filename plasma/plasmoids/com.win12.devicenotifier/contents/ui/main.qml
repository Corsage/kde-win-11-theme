import QtQuick
import QtQuick.Layouts
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation
    switchWidth: Kirigami.Units.gridUnit * 20
    switchHeight: Kirigami.Units.gridUnit * 20
    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground | PlasmaCore.Types.ConfigurableBackground

    property var devices: []
    property string statusMessage: ""
    property int cmdSeq: 0
    property bool refreshInFlight: false

    readonly property color hoverFill: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.09)
    readonly property color hoverFillClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)
    readonly property color hoverBorder: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.18)
    readonly property color hoverBorderClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)

    onExpandedChanged: {
        if (expanded) {
            statusMessage = "";
            refreshDevices();
        }
    }

    Component.onCompleted: Qt.callLater(root.refreshDevices)

    // Event-driven Solid/udev hotplug watcher: zero background polling when idle
    Plasma5Support.DataSource {
        id: hotplugSource
        engine: "hotplug"
        onSourceAdded: refreshDelay.restart()
        onSourceRemoved: refreshDelay.restart()
    }

    function shellQuote(arg) {
        return "'" + String(arg).replace(/'/g, "'\\''") + "'";
    }

    Plasma5Support.DataSource {
        id: cmdRunner
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            const stdout = (data && data.stdout) ? String(data.stdout).trim() : "";
            const stderr = (data && data.stderr) ? String(data.stderr).trim() : "";
            const exitCode = (data && data["exit code"] !== undefined) ? Number(data["exit code"]) : 0;
            disconnectSource(sourceName);

            if (sourceName.indexOf("#lsblk=") !== -1) {
                root.refreshInFlight = false;
                root.parseLsblk(stdout);
            } else if (sourceName.indexOf("#action=") !== -1) {
                if (exitCode !== 0 && stderr.length > 0) {
                    root.statusMessage = stderr.split("\n")[0];
                } else {
                    root.statusMessage = "";
                }
                refreshDelay.restart();
            }
        }
    }

    Timer {
        id: refreshDelay
        interval: 350
        repeat: false
        onTriggered: root.refreshDevices()
    }

    function runCmd(cmd, tag) {
        cmdRunner.connectSource(cmd + " #" + tag + "=" + (++root.cmdSeq));
    }

    function refreshDevices() {
        if (root.refreshInFlight) return;
        root.refreshInFlight = true;
        runCmd("lsblk -J -o NAME,LABEL,SIZE,MOUNTPOINT,RM,TRAN,TYPE,MODEL,PKNAME 2>/dev/null", "lsblk");
    }

    function parseLsblk(jsonText) {
        if (!jsonText || jsonText.length === 0) {
            devices = [];
            return;
        }
        let parsed = null;
        try {
            parsed = JSON.parse(jsonText);
        } catch (e) {
            return;
        }
        const blockdevices = (parsed && Array.isArray(parsed.blockdevices)) ? parsed.blockdevices : [];
        const found = [];

        for (let i = 0; i < blockdevices.length; ++i) {
            const disk = blockdevices[i];
            const isRemovable = disk.rm === true || disk.rm === 1 || disk.rm === "1" || disk.tran === "usb";
            if (!isRemovable) continue;
            if (disk.type === "loop" || disk.type === "zram") continue;

            const diskModel = String(disk.model || "").trim();
            const children = Array.isArray(disk.children) ? disk.children : [];

            if (children.length > 0) {
                for (let j = 0; j < children.length; ++j) {
                    const part = children[j];
                    const mp = String(part.mountpoint || "");
                    if (mp === "/" || mp.startsWith("/boot") || mp === "[SWAP]") continue;
                    const lbl = String(part.label || "").trim();
                    found.push({
                        name: String(part.name || ""),
                        parentDisk: String(disk.name || ""),
                        title: lbl.length > 0 ? lbl : (diskModel.length > 0 ? diskModel : String(part.name || "")),
                        size: String(part.size || ""),
                        mountpoint: mp,
                        mounted: mp.length > 0,
                        isUsb: disk.tran === "usb"
                    });
                }
            } else {
                const mp = String(disk.mountpoint || "");
                const lbl = String(disk.label || "").trim();
                found.push({
                    name: String(disk.name || ""),
                    parentDisk: String(disk.name || ""),
                    title: lbl.length > 0 ? lbl : (diskModel.length > 0 ? diskModel : String(disk.name || "")),
                    size: String(disk.size || ""),
                    mountpoint: mp,
                    mounted: mp.length > 0,
                    isUsb: disk.tran === "usb"
                });
            }
        }
        devices = found;
    }

    function openDevice(dev) {
        if (!dev) return;
        if (dev.mounted && dev.mountpoint.length > 0) {
            root.expanded = false;
            runCmd("xdg-open " + shellQuote(dev.mountpoint), "open");
        } else {
            root.statusMessage = i18n("Mounting…");
            runCmd(
                "out=$(udisksctl mount -b " + shellQuote("/dev/" + dev.name) + " 2>&1) && " +
                "mp=$(lsblk -no MOUNTPOINT " + shellQuote("/dev/" + dev.name) + " | head -n1); " +
                "[ -n \"$mp\" ] && xdg-open \"$mp\"",
                "action"
            );
        }
    }

    function ejectDevice(dev) {
        if (!dev) return;
        root.statusMessage = i18n("Ejecting %1…", dev.title);
        const devNode = shellQuote("/dev/" + dev.name);
        const parentNode = shellQuote("/dev/" + dev.parentDisk);
        const cmd = dev.mounted
            ? ("udisksctl unmount -b " + devNode + " && udisksctl power-off -b " + parentNode)
            : ("udisksctl power-off -b " + parentNode);
        runCmd(cmd, "action");
    }

    // =========================================================================
    // Compact Representation: Crisp 18px Win11 USB Icon Pill
    // =========================================================================
    compactRepresentation: PlasmaCore.ToolTipArea {
        id: pillRoot

        Layout.preferredWidth: 30
        Layout.minimumWidth: 30
        Layout.preferredHeight: 32
        Layout.alignment: Qt.AlignVCenter

        mainText: i18n("Disks & Devices")
        subText: root.devices.length > 0
                 ? i18np("%1 connected", "%1 connected", root.devices.length)
                 : i18n("No removable drives")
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

        Kirigami.Icon {
            anchors.centerIn: parent
            width: 18
            height: 18
            source: "drive-removable-media-usb-symbolic"
            isMask: true
            color: Kirigami.Theme.textColor
            opacity: root.devices.length > 0
                     ? 0.95
                     : ((pillMouse.containsMouse || root.expanded) ? 0.90 : 0.65)
            scale: pillMouse.pressed ? 0.90 : 1.0
            Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
        }

        // Subtle presence indicator dot when a USB drive is attached
        Rectangle {
            visible: root.devices.length > 0
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 5
            anchors.bottomMargin: 5
            width: 5
            height: 5
            radius: 3
            color: Kirigami.Theme.textColor
        }

        MouseArea {
            id: pillMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.expanded = !root.expanded
        }
    }

    // =========================================================================
    // Full Representation: Win11 Glass USB & Removable Devices Flyout
    // =========================================================================
    fullRepresentation: Item {
        id: flyoutRoot

        Layout.preferredWidth: 310
        Layout.minimumWidth: 310
        Layout.maximumWidth: 310
        Layout.preferredHeight: Math.min(340, flyoutCol.implicitHeight + 24)
        Layout.minimumHeight: Layout.preferredHeight
        Layout.maximumHeight: Layout.preferredHeight

        ColumnLayout {
            id: flyoutCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                PC3.Label {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    text: i18n("Disks & Devices")
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Item {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: refreshMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                        border.width: 1
                        border.color: refreshMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        source: "view-refresh-symbolic"
                        isMask: true
                        color: Kirigami.Theme.textColor
                        opacity: 0.85
                    }

                    MouseArea {
                        id: refreshMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.refreshDevices()
                    }
                }
            }

            PC3.Label {
                visible: root.statusMessage.length > 0
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: root.statusMessage
                font.pixelSize: 11
                opacity: 0.78
                elide: Text.ElideRight
            }

            // Empty state
            Item {
                visible: root.devices.length === 0
                Layout.fillWidth: true
                Layout.preferredHeight: 64

                PC3.Label {
                    anchors.centerIn: parent
                    text: i18n("No removable drives connected")
                    font.pixelSize: 12
                    opacity: 0.62
                }
            }

            // Connected devices list
            Repeater {
                model: root.devices

                delegate: Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 52

                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: rowMouse.containsMouse
                               ? root.hoverFill
                               : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05)
                        border.width: 1
                        border.color: rowMouse.containsMouse
                                      ? root.hoverBorder
                                      : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.openDevice(modelData)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 10

                        Kirigami.Icon {
                            width: 20
                            height: 20
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                            source: "drive-removable-media-usb-symbolic"
                            isMask: true
                            color: Kirigami.Theme.textColor
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            PC3.Label {
                                Layout.fillWidth: true
                                text: modelData.title
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            PC3.Label {
                                Layout.fillWidth: true
                                text: modelData.size + "  •  " + (modelData.mounted ? i18n("Mounted") : i18n("Click to mount"))
                                font.pixelSize: 10
                                opacity: 0.68
                                elide: Text.ElideRight
                            }
                        }

                        // Safe eject button
                        Item {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30

                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                color: ejectMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                                border.width: 1
                                border.color: ejectMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                                Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                            }

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 15
                                height: 15
                                source: "media-eject-symbolic"
                                isMask: true
                                color: Kirigami.Theme.textColor
                            }

                            MouseArea {
                                id: ejectMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.ejectDevice(modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
