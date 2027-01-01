import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: tileRoot

    property string label: ""
    property string sublabel: ""
    property string iconName: ""
    property bool active: false
    property bool tileEnabled: true
    property bool hasSubpage: false

    signal toggled()
    signal subpageRequested()

    spacing: 5
    Layout.fillWidth: true

    readonly property color idleFill: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.06)
    readonly property color idleHoverFill: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.11)
    readonly property color idleBorder: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)
    readonly property color idleHoverBorder: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.22)
    // Win11 neutral monochrome frosted-white active tile (no Breeze blue)
    readonly property color activeFill: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.86)
    readonly property color activeHoverFill: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.96)
    readonly property color activeBorder: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.95)
    readonly property color activeIconColor: Kirigami.Theme.backgroundColor

    Rectangle {
        id: pill
        Layout.fillWidth: true
        Layout.preferredHeight: 46
        radius: 6
        opacity: tileRoot.tileEnabled ? 1.0 : 0.45
        color: {
            if (tileRoot.active) {
                return (leftMouse.containsMouse || rightMouse.containsMouse) ? tileRoot.activeHoverFill : tileRoot.activeFill;
            }
            return (leftMouse.containsMouse || rightMouse.containsMouse) ? tileRoot.idleHoverFill : tileRoot.idleFill;
        }
        border.width: 1
        border.color: {
            if (tileRoot.active) {
                return tileRoot.activeBorder;
            }
            return (leftMouse.containsMouse || rightMouse.containsMouse) ? tileRoot.idleHoverBorder : tileRoot.idleBorder;
        }

        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // Primary toggle half (or full tile when !hasSubpage)
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: tileRoot.iconName
                    isMask: true
                    color: tileRoot.active ? tileRoot.activeIconColor : Kirigami.Theme.textColor
                    scale: leftMouse.pressed ? 0.90 : 1.0
                    Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    id: leftMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: tileRoot.tileEnabled
                    onClicked: tileRoot.toggled()
                }
            }

            // Hairline split divider
            Rectangle {
                visible: tileRoot.hasSubpage
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                Layout.topMargin: 8
                Layout.bottomMargin: 8
                color: tileRoot.active
                       ? Qt.rgba(tileRoot.activeIconColor.r, tileRoot.activeIconColor.g, tileRoot.activeIconColor.b, 0.28)
                       : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14)
            }

            // Right chevron half for opening subpage
            Item {
                visible: tileRoot.hasSubpage
                Layout.preferredWidth: 34
                Layout.fillHeight: true

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    source: "arrow-right"
                    isMask: true
                    color: tileRoot.active ? tileRoot.activeIconColor : Kirigami.Theme.textColor
                    opacity: rightMouse.containsMouse ? 1.0 : 0.8
                    scale: rightMouse.pressed ? 0.88 : 1.0
                    Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    id: rightMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: tileRoot.tileEnabled
                    onClicked: tileRoot.subpageRequested()
                }
            }
        }
    }

    PC3.Label {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        text: tileRoot.sublabel.length > 0 ? tileRoot.sublabel : tileRoot.label
        font.pixelSize: 11
        elide: Text.ElideRight
        opacity: tileRoot.tileEnabled ? 0.92 : 0.5
    }
}
