import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: unlockRoot
    focus: true

    property string displayName: ""

    ColumnLayout {
        anchors.centerIn: parent
        spacing: 16

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: unlockRoot.displayName
            visible: text.length > 0
            color: "#ffffff"
            font.pixelSize: 24
            font.weight: Font.DemiBold
        }

        Rectangle {
            id: unlockBtn
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 160
            implicitHeight: 38
            radius: 6
            color: unlockMouse.pressed
                ? Qt.rgba(1, 1, 1, 0.26)
                : (unlockMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.14))
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.28)

            Behavior on color { ColorAnimation { duration: 110 } }

            RowLayout {
                anchors.centerIn: parent
                spacing: 8

                Kirigami.Icon {
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    source: "unlock-symbolic"
                    color: "#ffffff"
                    isMask: true
                }

                Text {
                    text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button no-password unlock", "Sign in")
                    color: "#ffffff"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }
            }

            MouseArea {
                id: unlockMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Qt.quit()
            }
        }
    }

    Keys.onReturnPressed: Qt.quit()
    Keys.onEnterPressed: Qt.quit()
    Keys.onSpacePressed: Qt.quit()

    Component.onCompleted: forceActiveFocus()
}
