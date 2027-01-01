import QtQuick
import QtQuick.Layouts
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami

PlasmaCore.ToolTipArea {
    id: tile

    property var iconSource: null
    property string itemId: ""
    property string dataSource: ""
    property string displayTitle: ""
    property string toolTipTitle: ""
    property string toolTipSubTitle: ""
    property bool itemIsMenu: false
    property bool isPinned: false
    property int iconSize: 18
    property int cornerRadius: 6

    signal activated(Item anchorItem, string dataSource, bool isMenu, real x, real y)
    signal secondaryActivated(string dataSource, real x, real y)
    signal contextMenuRequested(Item anchorItem, string itemId, string dataSource, bool isPinned)
    signal scrolled(string dataSource, int delta, string orientation)

    readonly property color hoverFill: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.09)
    readonly property color hoverFillClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)
    readonly property color hoverBorder: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.18)
    readonly property color hoverBorderClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)

    readonly property string tipMain: toolTipTitle.length > 0 ? toolTipTitle : (displayTitle.length > 0 ? displayTitle : itemId)
    readonly property string tipSub: (toolTipSubTitle.length > 0 && toolTipSubTitle !== tipMain) ? toolTipSubTitle : ""

    mainText: tipMain
    subText: tipSub
    active: tipMain.length > 0
    mainItem: tipLoader.item

    Loader {
        id: tipLoader
        visible: false
        sourceComponent: Item {
            implicitWidth: tipCol.implicitWidth + 4
            implicitHeight: tipCol.implicitHeight

            ColumnLayout {
                id: tipCol
                anchors.centerIn: parent
                spacing: 1

                PC3.Label {
                    Layout.maximumWidth: 220
                    text: tile.tipMain
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    visible: text.length > 0
                }

                PC3.Label {
                    Layout.maximumWidth: 220
                    text: tile.tipSub
                    font.pixelSize: 10
                    opacity: 0.72
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    visible: text.length > 0
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: tile.cornerRadius
        color: mouseArea.containsMouse ? tile.hoverFill : tile.hoverFillClear
        border.width: 1
        border.color: mouseArea.containsMouse ? tile.hoverBorder : tile.hoverBorderClear

        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
    }

    Kirigami.Icon {
        anchors.centerIn: parent
        width: tile.iconSize
        height: tile.iconSize
        source: tile.iconSource
        roundToIconSize: false
        active: mouseArea.containsMouse
        scale: mouseArea.pressed ? 0.90 : 1.0

        Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

        onClicked: mouse => {
            const pt = tile.mapToGlobal(mouse.x, mouse.y);
            if (mouse.button === Qt.RightButton) {
                tile.contextMenuRequested(tile, tile.itemId, tile.dataSource, tile.isPinned);
            } else if (mouse.button === Qt.MiddleButton) {
                tile.secondaryActivated(tile.dataSource, pt.x, pt.y);
            } else if (mouse.button === Qt.LeftButton) {
                tile.activated(tile, tile.dataSource, tile.itemIsMenu, pt.x, pt.y);
            }
        }

        onWheel: wheel => {
            if (wheel.angleDelta.y !== 0) {
                tile.scrolled(tile.dataSource, wheel.angleDelta.y, "vertical");
            } else if (wheel.angleDelta.x !== 0) {
                tile.scrolled(tile.dataSource, wheel.angleDelta.x, "horizontal");
            }
        }
    }
}
