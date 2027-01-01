import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as NotificationManager
import org.kde.layershell 1.0 as LayerShell

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation
    switchWidth: Kirigami.Units.gridUnit * 20
    switchHeight: Kirigami.Units.gridUnit * 20
    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground | PlasmaCore.Types.ConfigurableBackground

    readonly property bool dndFromSettings: {
        const until = notifSettings.notificationsInhibitedUntil;
        return until !== undefined && until !== null && !isNaN(until.getTime()) && until.getTime() > Date.now();
    }
    property bool dndActive: dndFromSettings
    onDndFromSettingsChanged: dndActive = dndFromSettings

    readonly property int unreadCount: historyModel.unreadNotificationsCount || 0

    readonly property color hoverFill: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.09)
    readonly property color hoverFillClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)
    readonly property color hoverBorder: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.18)
    readonly property color hoverBorderClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)

    NotificationManager.Settings {
        id: notifSettings
        live: true
    }

    // Notification Center history model
    NotificationManager.Notifications {
        id: historyModel
        showExpired: true
        showDismissed: false
        showNotifications: true
        showJobs: true
        blacklistedDesktopEntries: notifSettings.historyBlacklistedApplications
        blacklistedNotifyRcNames: notifSettings.historyBlacklistedServices
        urgencies: NotificationManager.Notifications.LowUrgency
                   | NotificationManager.Notifications.NormalUrgency
                   | NotificationManager.Notifications.CriticalUrgency
    }

    // Active toast popups model (unexpired incoming notifications)
    NotificationManager.Notifications {
        id: popupModel
        limit: 3
        showExpired: false
        showDismissed: false
        showNotifications: true
        showJobs: true
        blacklistedDesktopEntries: notifSettings.popupBlacklistedApplications
        blacklistedNotifyRcNames: notifSettings.popupBlacklistedServices
        urgencies: root.dndActive
                   ? NotificationManager.Notifications.CriticalUrgency
                   : (NotificationManager.Notifications.LowUrgency
                      | NotificationManager.Notifications.NormalUrgency
                      | NotificationManager.Notifications.CriticalUrgency)
    }

    onExpandedChanged: {
        if (expanded) {
            historyModel.lastRead = new Date();
        }
    }

    function setDnd(enabled) {
        root.dndActive = enabled;
        if (enabled) {
            const d = new Date();
            d.setFullYear(d.getFullYear() + 1);
            notifSettings.notificationsInhibitedUntil = d;
        } else {
            notifSettings.notificationsInhibitedUntil = new Date(NaN);
        }
        notifSettings.save();
    }

    function toggleDnd() {
        setDnd(!root.dndActive);
    }

    function clearAll() {
        historyModel.clear(NotificationManager.Notifications.ClearExpired);
        for (let i = historyModel.count - 1; i >= 0; --i) {
            const idx = historyModel.index(i, 0);
            historyModel.close(idx);
        }
    }

    function formatTime(dt) {
        if (!dt || isNaN(dt.getTime())) return "";
        const diffSec = Math.max(0, Math.floor((Date.now() - dt.getTime()) / 1000));
        if (diffSec < 60) return i18n("Just now");
        const diffMin = Math.floor(diffSec / 60);
        if (diffMin < 60) return i18np("%1m ago", "%1m ago", diffMin);
        const diffHr = Math.floor(diffMin / 60);
        if (diffHr < 24) return i18np("%1h ago", "%1h ago", diffHr);
        return Qt.formatDate(dt, "MMM d");
    }

    // =========================================================================
    // Floating Win11 Glass Desktop Toast Popups (bottom-right via LayerShell)
    // Lazily instantiated only while active toasts exist so zero LayerShell
    // dialog surface is allocated at idle.
    // =========================================================================
    Loader {
        id: toastWindowLoader
        active: popupModel.count > 0 && !root.expanded
        sourceComponent: PlasmaCore.Dialog {
            id: toastWindow
            visible: true
            type: PlasmaCore.Dialog.Notification
            location: PlasmaCore.Types.Floating
            backgroundHints: PlasmaCore.Types.NoBackground
            flags: Qt.WindowStaysOnTopHint | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus

            LayerShell.Window.anchors: LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorRight
            LayerShell.Window.layer: LayerShell.Window.LayerOverlay
            LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
            LayerShell.Window.exclusionZone: 0
            LayerShell.Window.margins.bottom: 60
            LayerShell.Window.margins.right: 14

            mainItem: ColumnLayout {
                width: 340
                spacing: 8

                Repeater {
                    model: popupModel

                    delegate: Rectangle {
                        id: toastCard
                        Layout.fillWidth: true
                        implicitHeight: toastCol.implicitHeight + 22
                        radius: 10
                        color: Qt.rgba(
                            Math.min(1, Kirigami.Theme.backgroundColor.r + 0.06),
                            Math.min(1, Kirigami.Theme.backgroundColor.g + 0.06),
                            Math.min(1, Kirigami.Theme.backgroundColor.b + 0.06),
                            0.92
                        )
                        border.width: 1
                        border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.16)

                        Timer {
                            id: toastExpireTimer
                            interval: (model.timeout && model.timeout > 0) ? model.timeout : 5000
                            running: !toastMouse.containsMouse && model.type !== NotificationManager.Notifications.JobType
                            repeat: false
                            onTriggered: {
                                const idx = popupModel.index(index, 0);
                                popupModel.expire(idx);
                            }
                        }

                        MouseArea {
                            id: toastMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                const idx = popupModel.index(index, 0);
                                if (model.hasDefaultAction) {
                                    popupModel.invokeDefaultAction(idx);
                                } else {
                                    popupModel.expire(idx);
                                }
                            }
                        }

                        ColumnLayout {
                            id: toastCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 11
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Kirigami.Icon {
                                    width: 16
                                    height: 16
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16
                                    source: model.applicationIconName || model.iconName || "notifications-symbolic"
                                }

                                PC3.Label {
                                    Layout.fillWidth: true
                                    text: model.applicationName || i18n("Notification")
                                    font.pixelSize: 11
                                    opacity: 0.72
                                    elide: Text.ElideRight
                                }

                                Item {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 4
                                        color: toastCloseMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                                    }

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        width: 12
                                        height: 12
                                        source: "window-close-symbolic"
                                        isMask: true
                                        color: Kirigami.Theme.textColor
                                        opacity: 0.75
                                    }

                                    MouseArea {
                                        id: toastCloseMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: {
                                            const idx = popupModel.index(index, 0);
                                            popupModel.close(idx);
                                        }
                                    }
                                }
                            }

                            PC3.Label {
                                visible: text.length > 0
                                Layout.fillWidth: true
                                text: model.summary || ""
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                maximumLineCount: 2
                                wrapMode: Text.Wrap
                            }

                            PC3.Label {
                                visible: text.length > 0
                                Layout.fillWidth: true
                                text: model.body || ""
                                font.pixelSize: 11
                                opacity: 0.82
                                elide: Text.ElideRight
                                maximumLineCount: 3
                                wrapMode: Text.Wrap
                            }

                            PC3.ProgressBar {
                                visible: model.type === NotificationManager.Notifications.JobType
                                Layout.fillWidth: true
                                from: 0
                                to: 100
                                value: model.percentage || 0
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // Compact Representation: Crisp 18px Win11 Notification Bell Pill
    // =========================================================================
    compactRepresentation: PlasmaCore.ToolTipArea {
        id: bellRoot

        Layout.preferredWidth: 30
        Layout.minimumWidth: 30
        Layout.preferredHeight: 32
        Layout.alignment: Qt.AlignVCenter

        mainText: i18n("Notifications")
        subText: root.dndActive
                 ? i18n("Do Not Disturb")
                 : (historyModel.count > 0
                    ? i18np("%1 notification", "%1 notifications", historyModel.count)
                    : i18n("No new notifications"))
        active: true

        Rectangle {
            anchors.fill: parent
            radius: 6
            color: (bellMouse.containsMouse || root.expanded) ? root.hoverFill : root.hoverFillClear
            border.width: 1
            border.color: (bellMouse.containsMouse || root.expanded) ? root.hoverBorder : root.hoverBorderClear

            Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
        }

        Kirigami.Icon {
            anchors.centerIn: parent
            width: 18
            height: 18
            source: root.dndActive ? "notifications-disabled-symbolic" : "notifications-symbolic"
            isMask: true
            color: Kirigami.Theme.textColor
            opacity: bellMouse.containsMouse || root.expanded ? 1.0 : 0.90
            scale: bellMouse.pressed ? 0.90 : 1.0
            Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
        }

        // Unread notification indicator dot
        Rectangle {
            visible: !root.dndActive && root.unreadCount > 0
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: 5
            anchors.topMargin: 5
            width: 6
            height: 6
            radius: 3
            color: Kirigami.Theme.textColor
        }

        MouseArea {
            id: bellMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onClicked: mouse => {
                if (mouse.button === Qt.MiddleButton) {
                    root.toggleDnd();
                } else {
                    root.expanded = !root.expanded;
                }
            }
        }
    }

    // =========================================================================
    // Full Representation: Win11 Notification Center Flyout (1-Click DND Switch)
    // =========================================================================
    fullRepresentation: Item {
        id: flyoutRoot

        Layout.preferredWidth: 344
        Layout.minimumWidth: 344
        Layout.maximumWidth: 344
        Layout.preferredHeight: historyModel.count > 0 ? 380 : 156
        Layout.minimumHeight: Layout.preferredHeight
        Layout.maximumHeight: Layout.preferredHeight

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10

            // Header: Title + Clear All
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                PC3.Label {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    text: i18n("Notifications")
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Item {
                    visible: historyModel.count > 0
                    Layout.preferredWidth: clearLabel.implicitWidth + 16
                    Layout.preferredHeight: 26

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: clearMouse.containsMouse ? root.hoverFill : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05)
                        border.width: 1
                        border.color: clearMouse.containsMouse ? root.hoverBorder : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    PC3.Label {
                        id: clearLabel
                        anchors.centerIn: parent
                        text: i18n("Clear all")
                        font.pixelSize: 11
                        opacity: 0.9
                    }

                    MouseArea {
                        id: clearMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.clearAll()
                    }
                }
            }

            // Instant 1-Click Do Not Disturb Toggle Row (NO dropdown menu!)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                radius: 8
                color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05)
                border.width: 1
                border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    Kirigami.Icon {
                        width: 16
                        height: 16
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        source: root.dndActive ? "notifications-disabled-symbolic" : "notifications-symbolic"
                        isMask: true
                        color: Kirigami.Theme.textColor
                        opacity: 0.88
                    }

                    PC3.Label {
                        Layout.fillWidth: true
                        text: i18n("Do Not Disturb")
                        font.pixelSize: 12
                    }

                    PC3.Switch {
                        checked: root.dndActive
                        onToggled: root.setDnd(checked)
                    }
                }
            }

            // Empty State
            Item {
                visible: historyModel.count === 0
                Layout.fillWidth: true
                Layout.fillHeight: true

                PC3.Label {
                    anchors.centerIn: parent
                    text: root.dndActive ? i18n("Do Not Disturb is on") : i18n("No new notifications")
                    font.pixelSize: 12
                    opacity: 0.60
                }
            }

            // Notifications History List
            PC3.ScrollView {
                visible: historyModel.count > 0
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    clip: true
                    spacing: 6
                    model: historyModel

                    delegate: Rectangle {
                        width: ListView.view.width - 6
                        implicitHeight: cardCol.implicitHeight + 18
                        radius: 8
                        color: cardMouse.containsMouse
                               ? root.hoverFill
                               : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05)
                        border.width: 1
                        border.color: cardMouse.containsMouse
                                      ? root.hoverBorder
                                      : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)

                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }

                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                const idx = historyModel.index(index, 0);
                                if (model.hasDefaultAction) {
                                    historyModel.invokeDefaultAction(idx);
                                    root.expanded = false;
                                }
                            }
                        }

                        ColumnLayout {
                            id: cardCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 9
                            spacing: 3

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Kirigami.Icon {
                                    width: 15
                                    height: 15
                                    Layout.preferredWidth: 15
                                    Layout.preferredHeight: 15
                                    source: model.applicationIconName || model.iconName || "notifications-symbolic"
                                }

                                PC3.Label {
                                    Layout.fillWidth: true
                                    text: model.applicationName || i18n("Notification")
                                    font.pixelSize: 11
                                    opacity: 0.68
                                    elide: Text.ElideRight
                                }

                                PC3.Label {
                                    text: root.formatTime(model.updated || model.created)
                                    font.pixelSize: 10
                                    opacity: 0.55
                                }

                                Item {
                                    Layout.preferredWidth: 20
                                    Layout.preferredHeight: 20

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 4
                                        color: dismissMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                                    }

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        width: 11
                                        height: 11
                                        source: "window-close-symbolic"
                                        isMask: true
                                        color: Kirigami.Theme.textColor
                                        opacity: 0.72
                                    }

                                    MouseArea {
                                        id: dismissMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: {
                                            const idx = historyModel.index(index, 0);
                                            historyModel.close(idx);
                                        }
                                    }
                                }
                            }

                            PC3.Label {
                                visible: text.length > 0
                                Layout.fillWidth: true
                                text: model.summary || ""
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                maximumLineCount: 2
                                wrapMode: Text.Wrap
                            }

                            PC3.Label {
                                visible: text.length > 0
                                Layout.fillWidth: true
                                text: model.body || ""
                                font.pixelSize: 11
                                opacity: 0.80
                                elide: Text.ElideRight
                                maximumLineCount: 3
                                wrapMode: Text.Wrap
                            }

                            PC3.ProgressBar {
                                visible: model.type === NotificationManager.Notifications.JobType
                                Layout.fillWidth: true
                                from: 0
                                to: 100
                                value: model.percentage || 0
                            }
                        }
                    }
                }
            }
        }
    }
}
