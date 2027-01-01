import QtQuick
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami

PC3.Menu {
    id: menuRoot

    property var startRoot
    property int pinnedCount: 0
    property bool glassMode: true

    property string targetPinId: ""
    property var targetModel: null
    property int targetRow: -1
    property var targetTaskbarModel: null
    property int targetTaskbarRow: -1
    property var targetTaskbarAction: null
    property string targetTaskbarLauncher: ""
    property bool fromPinnedGrid: false

    readonly property int menuPadding: 4
    margins: menuPadding
    topPadding: menuPadding
    bottomPadding: menuPadding
    leftPadding: menuPadding
    rightPadding: menuPadding
    implicitHeight: (contentItem ? contentItem.implicitHeight : 0) + topPadding + bottomPadding

    // Override PC3.Menu's opaque solid/widgets/tooltip background (which looks flat black
    // over the frosted glass start menu and forces a 2-row minimum implicitHeight).
    background: Rectangle {
        readonly property var margins: ({
            top: menuRoot.menuPadding,
            bottom: menuRoot.menuPadding,
            left: menuRoot.menuPadding,
            right: menuRoot.menuPadding
        })
        implicitWidth: Kirigami.Units.gridUnit * 8 + menuRoot.leftPadding + menuRoot.rightPadding
        implicitHeight: 0
        radius: 8
        color: menuRoot.glassMode
               ? Qt.rgba(
                     Math.min(1, Kirigami.Theme.backgroundColor.r + 0.08),
                     Math.min(1, Kirigami.Theme.backgroundColor.g + 0.08),
                     Math.min(1, Kirigami.Theme.backgroundColor.b + 0.08),
                     0.88)
               : Qt.rgba(
                     Math.min(1, Kirigami.Theme.backgroundColor.r + 0.06),
                     Math.min(1, Kirigami.Theme.backgroundColor.g + 0.06),
                     Math.min(1, Kirigami.Theme.backgroundColor.b + 0.06),
                     0.96)
        border.width: 1
        border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14)
    }

    readonly property bool hasPinDesktopId: targetPinId.length > 0 && targetPinId.endsWith(".desktop")

    function openFor(anchorItem, pinId, srcModel, rowIdx, actionList, isFromPinned) {
        targetPinId = pinId;
        targetModel = srcModel;
        targetRow = rowIdx;
        targetTaskbarLauncher = startRoot.findPinnedTaskbarLauncher(pinId);
        if (targetTaskbarLauncher.length === 0) {
            const tb = startRoot.resolveTaskbarTarget(pinId, srcModel, rowIdx, actionList);
            targetTaskbarModel = tb ? tb.model : null;
            targetTaskbarRow = tb ? tb.row : -1;
            targetTaskbarAction = tb ? tb.action : null;
        } else {
            targetTaskbarModel = null;
            targetTaskbarRow = -1;
            targetTaskbarAction = null;
        }
        fromPinnedGrid = isFromPinned;
        const pinnedToStart = isFromPinned || (pinId.length > 0 && startRoot.isPinned(pinId));
        const canPinStart = !isFromPinned && pinId.length > 0 && !startRoot.isPinned(pinId);
        const canPinTaskbar = targetTaskbarLauncher.length === 0
                              && (hasPinDesktopId || (targetTaskbarAction !== null && targetTaskbarModel !== null));
        const canUnpinTaskbar = targetTaskbarLauncher.length > 0;
        const canMove = isFromPinned && ((rowIdx > 0) || (rowIdx >= 0 && rowIdx < pinnedCount - 1));
        if (pinnedToStart || canPinStart || canPinTaskbar || canUnpinTaskbar || canMove) {
            popup(anchorItem);
        }
    }

    PC3.MenuItem {
        visible: !menuRoot.fromPinnedGrid && menuRoot.targetPinId.length > 0 && !menuRoot.startRoot.isPinned(menuRoot.targetPinId)
        height: visible ? implicitHeight : 0
        topPadding: 3
        bottomPadding: 3
        text: i18n("Pin to Start")
        icon.name: "pin"
        onTriggered: menuRoot.startRoot.pinApp(menuRoot.targetPinId)
    }

    PC3.MenuItem {
        visible: menuRoot.fromPinnedGrid || (menuRoot.targetPinId.length > 0 && menuRoot.startRoot.isPinned(menuRoot.targetPinId))
        height: visible ? implicitHeight : 0
        topPadding: 3
        bottomPadding: 3
        text: i18n("Unpin from Start")
        icon.name: "window-unpin"
        onTriggered: menuRoot.startRoot.unpinApp(menuRoot.targetPinId, menuRoot.fromPinnedGrid ? menuRoot.targetRow : -1)
    }

    PC3.MenuItem {
        visible: menuRoot.targetTaskbarLauncher.length === 0
                 && (menuRoot.hasPinDesktopId || (menuRoot.targetTaskbarAction !== null && menuRoot.targetTaskbarModel !== null))
        height: visible ? implicitHeight : 0
        topPadding: 3
        bottomPadding: 3
        text: i18n("Pin to Taskbar")
        icon.name: "window-pin"
        onTriggered: {
            if (menuRoot.targetPinId.length > 0) {
                menuRoot.startRoot.pinToTaskbar(menuRoot.targetPinId);
            } else if (menuRoot.targetTaskbarModel && menuRoot.targetTaskbarAction) {
                menuRoot.targetTaskbarModel.trigger(
                    menuRoot.targetTaskbarRow,
                    menuRoot.targetTaskbarAction.actionId,
                    menuRoot.targetTaskbarAction.actionArgument
                );
                menuRoot.startRoot.scheduleTaskbarRefresh();
            }
        }
    }

    PC3.MenuItem {
        visible: menuRoot.targetTaskbarLauncher.length > 0
        height: visible ? implicitHeight : 0
        topPadding: 3
        bottomPadding: 3
        text: i18n("Unpin from Taskbar")
        icon.name: "window-unpin"
        onTriggered: menuRoot.startRoot.unpinFromTaskbar(menuRoot.targetTaskbarLauncher)
    }

    PC3.MenuItem {
        visible: menuRoot.fromPinnedGrid && menuRoot.targetRow > 0
        height: visible ? implicitHeight : 0
        topPadding: 3
        bottomPadding: 3
        text: i18n("Move Left")
        icon.name: "go-previous"
        onTriggered: menuRoot.startRoot.movePin(menuRoot.targetPinId, -1, menuRoot.targetRow)
    }

    PC3.MenuItem {
        visible: menuRoot.fromPinnedGrid && menuRoot.targetRow >= 0 && menuRoot.targetRow < menuRoot.pinnedCount - 1
        height: visible ? implicitHeight : 0
        topPadding: 3
        bottomPadding: 3
        text: i18n("Move Right")
        icon.name: "go-next"
        onTriggered: menuRoot.startRoot.movePin(menuRoot.targetPinId, 1, menuRoot.targetRow)
    }
}
