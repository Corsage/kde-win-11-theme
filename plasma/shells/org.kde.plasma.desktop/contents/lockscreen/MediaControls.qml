import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.mpris as Mpris

Item {
    id: mediaRoot

    signal interacted()

    readonly property bool hasMedia: repeater.count > 0
    visible: hasMedia
    implicitWidth: 320
    implicitHeight: hasMedia ? 64 : 0

    Repeater {
        id: repeater
        model: Mpris.MultiplexerModel {}

        Rectangle {
            id: card
            width: mediaRoot.implicitWidth
            height: 64
            radius: 10
            color: Qt.rgba(26 / 255, 26 / 255, 26 / 255, 0.78)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.14)
            enabled: model.canControl

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10

                // Rounded album art / fallback music badge
                Rectangle {
                    Layout.preferredWidth: 44
                    Layout.preferredHeight: 44
                    radius: 6
                    color: Qt.rgba(1, 1, 1, 0.08)
                    clip: true

                    Image {
                        id: albumArt
                        anchors.fill: parent
                        source: model.artUrl || ""
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 88
                        sourceSize.height: 88
                        visible: status === Image.Ready
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 20
                        height: 20
                        source: "audio-x-generic-symbolic"
                        color: Qt.rgba(1, 1, 1, 0.70)
                        isMask: true
                        visible: !albumArt.visible
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: model.track && model.track.length > 0
                            ? model.track
                            : (model.playbackStatus > Mpris.PlaybackStatus.Stopped
                                ? i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "No title")
                                : i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "No media playing"))
                        color: "#f5f5f5"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Text {
                        Layout.fillWidth: true
                        text: model.artist || model.identity || ""
                        color: Qt.rgba(1, 1, 1, 0.66)
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        visible: text.length > 0
                    }
                }

                // Previous
                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 6
                    visible: model.canGoPrevious || model.canGoNext
                    enabled: model.canGoPrevious
                    opacity: enabled ? 1.0 : 0.38
                    color: prevMouse.pressed
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : (prevMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent")

                    Behavior on color { ColorAnimation { duration: 110 } }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        source: "media-skip-backward-symbolic"
                        color: "#f3f3f3"
                        isMask: true
                    }

                    MouseArea {
                        id: prevMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            mediaRoot.interacted();
                            model.container.Previous();
                        }
                    }
                }

                // Play / Pause
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 16
                    color: playMouse.pressed
                        ? Qt.rgba(1, 1, 1, 0.28)
                        : (playMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.12))

                    Behavior on color { ColorAnimation { duration: 110 } }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        source: model.playbackStatus === Mpris.PlaybackStatus.Playing
                            ? "media-playback-pause-symbolic"
                            : "media-playback-start-symbolic"
                        color: "#ffffff"
                        isMask: true
                    }

                    MouseArea {
                        id: playMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            mediaRoot.interacted();
                            model.container.PlayPause();
                        }
                    }
                }

                // Next
                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 6
                    visible: model.canGoPrevious || model.canGoNext
                    enabled: model.canGoNext
                    opacity: enabled ? 1.0 : 0.38
                    color: nextMouse.pressed
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : (nextMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent")

                    Behavior on color { ColorAnimation { duration: 110 } }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        source: "media-skip-forward-symbolic"
                        color: "#f3f3f3"
                        isMask: true
                    }

                    MouseArea {
                        id: nextMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            mediaRoot.interacted();
                            model.container.Next();
                        }
                    }
                }
            }
        }
    }
}
