import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: configRoot

    property var cfg_pinnedItems: []
    property alias cfg_overflowColumns: columnsSpin.value
    property alias cfg_iconSize: iconSizeSpin.value

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        Kirigami.FormLayout {
            Layout.fillWidth: true

            QQC2.SpinBox {
                id: columnsSpin
                Kirigami.FormData.label: i18n("Overflow grid columns:")
                from: 2
                to: 6
            }

            QQC2.SpinBox {
                id: iconSizeSpin
                Kirigami.FormData.label: i18n("Taskbar icon size (px):")
                from: 14
                to: 24
            }
        }

        Kirigami.Separator {
            Layout.fillWidth: true
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: i18n("Pinned taskbar icons (right-click any tray icon to pin or move back to overflow):")
            opacity: 0.85
        }

        QQC2.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 160

            ListView {
                id: pinnedList
                clip: true
                spacing: 4
                model: configRoot.cfg_pinnedItems

                delegate: QQC2.ItemDelegate {
                    width: pinnedList.width - 12
                    contentItem: RowLayout {
                        spacing: 8
                        QQC2.Label {
                            Layout.fillWidth: true
                            text: modelData
                            elide: Text.ElideRight
                        }
                        QQC2.ToolButton {
                            icon.name: "list-remove"
                            QQC2.ToolTip.visible: hovered
                            QQC2.ToolTip.text: i18n("Hide in overflow")
                            onClicked: {
                                const list = Array.from(configRoot.cfg_pinnedItems);
                                list.splice(index, 1);
                                configRoot.cfg_pinnedItems = list;
                            }
                        }
                    }
                }
            }
        }
    }
}
