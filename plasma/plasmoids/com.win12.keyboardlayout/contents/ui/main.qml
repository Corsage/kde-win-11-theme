import QtQuick
import QtQuick.Layouts
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami
import org.kde.plasma.workspace.keyboardlayout

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation
    switchWidth: Kirigami.Units.gridUnit * 20
    switchHeight: Kirigami.Units.gridUnit * 20
    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground | PlasmaCore.Types.ConfigurableBackground

    KeyboardLayout {
        id: kbLayout
    }

    property int cmdSeq: 0

    Plasma5Support.DataSource {
        id: cmdRunner
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName) {
            disconnectSource(sourceName);
        }
    }

    readonly property var currentEntry: {
        const list = kbLayout.layoutsList;
        if (!list || list.length === 0) return { shortName: "US", displayName: "US", longName: "English (US)" };
        const idx = Math.max(0, Math.min(kbLayout.layout, list.length - 1));
        return list[idx];
    }

    readonly property string badgeText: {
        const raw = (currentEntry.displayName || currentEntry.shortName || "US").trim();
        return raw.toUpperCase();
    }

    readonly property color hoverFill: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.09)
    readonly property color hoverFillClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)
    readonly property color hoverBorder: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.18)
    readonly property color hoverBorderClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)

    compactRepresentation: PlasmaCore.ToolTipArea {
        id: badgeRoot

        Layout.preferredWidth: Math.max(30, badgeLabel.implicitWidth + 14)
        Layout.minimumWidth: Layout.preferredWidth
        Layout.preferredHeight: 32
        Layout.alignment: Qt.AlignVCenter

        mainText: i18n("Keyboard Layout")
        subText: root.currentEntry.longName || root.badgeText
        active: true

        Rectangle {
            anchors.fill: parent
            radius: 6
            color: (badgeMouse.containsMouse || root.expanded) ? root.hoverFill : root.hoverFillClear
            border.width: 1
            border.color: (badgeMouse.containsMouse || root.expanded) ? root.hoverBorder : root.hoverBorderClear

            Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
        }

        PC3.Label {
            id: badgeLabel
            anchors.centerIn: parent
            text: root.badgeText
            font.pixelSize: 12
            font.weight: Font.Medium
            opacity: badgeMouse.containsMouse || root.expanded ? 1.0 : 0.90
        }

        MouseArea {
            id: badgeMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton

            onClicked: mouse => {
                if (mouse.button === Qt.MiddleButton) {
                    kbLayout.switchToNextLayout();
                } else {
                    root.expanded = !root.expanded;
                }
            }

            onWheel: wheel => {
                if (wheel.angleDelta.y > 0) {
                    kbLayout.switchToPreviousLayout();
                } else if (wheel.angleDelta.y < 0) {
                    kbLayout.switchToNextLayout();
                }
            }
        }
    }

    fullRepresentation: Item {
        id: popupRoot

        readonly property int layoutCount: kbLayout.layoutsList ? kbLayout.layoutsList.length : 0

        Layout.preferredWidth: 230
        Layout.minimumWidth: 230
        Layout.maximumWidth: 230
        Layout.preferredHeight: popupCol.implicitHeight + 20
        Layout.minimumHeight: Layout.preferredHeight
        Layout.maximumHeight: Layout.preferredHeight

        ColumnLayout {
            id: popupCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 6

            PC3.Label {
                Layout.fillWidth: true
                Layout.leftMargin: 6
                text: i18n("Keyboard layout")
                font.pixelSize: 12
                font.weight: Font.DemiBold
                opacity: 0.88
            }

            Repeater {
                model: kbLayout.layoutsList

                delegate: Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36

                    readonly property bool isSelected: index === kbLayout.layout

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: rowMouse.containsMouse
                               ? root.hoverFill
                               : (isSelected ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05) : root.hoverFillClear)
                        border.width: 1
                        border.color: rowMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    Rectangle {
                        visible: isSelected
                        anchors.left: parent.left
                        anchors.leftMargin: 3
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: 16
                        radius: 2
                        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.85)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 10

                        PC3.Label {
                            Layout.preferredWidth: 28
                            text: String(modelData.displayName || modelData.shortName || "").toUpperCase()
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: Kirigami.Theme.textColor
                            opacity: isSelected ? 1.0 : 0.72
                        }

                        PC3.Label {
                            Layout.fillWidth: true
                            text: modelData.longName || modelData.shortName || ""
                            font.pixelSize: 12
                            font.weight: isSelected ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            kbLayout.layout = index;
                            root.expanded = false;
                        }
                    }
                }
            }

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
                    color: cfgMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                    border.width: 1
                    border.color: cfgMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                    Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                }

                PC3.Label {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    text: i18n("More keyboard settings")
                    font.pixelSize: 11
                    opacity: 0.85
                }

                MouseArea {
                    id: cfgMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.expanded = false;
                        cmdRunner.connectSource("systemsettings kcm_keyboard #kcm=" + (++root.cmdSeq));
                    }
                }
            }
        }
    }
}
