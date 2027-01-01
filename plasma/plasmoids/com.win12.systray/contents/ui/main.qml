import QtQuick
import QtQuick.Layouts
import QtQml.Models
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.systemtray as SystemTray

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation
    switchWidth: Kirigami.Units.gridUnit * 20
    switchHeight: Kirigami.Units.gridUnit * 20
    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground | PlasmaCore.Types.ConfigurableBackground

    readonly property var pinnedItems: Plasmoid.configuration.pinnedItems || []
    readonly property int overflowColumns: Math.max(2, Plasmoid.configuration.overflowColumns || 4)
    readonly property int taskbarIconSize: Math.max(14, Plasmoid.configuration.iconSize || 18)

    readonly property int pinnedCount: pinnedGroup.count
    readonly property int hiddenCount: hiddenGroup.count

    readonly property string helperPath: {
        const u = Qt.resolvedUrl("../scripts/sni_helper.py").toString();
        return u.startsWith("file://") ? decodeURIComponent(u.slice(7)) : u;
    }

    property int menuReqSeq: 0
    property var pendingMenuReq: null
    property var activeMenuObjects: []

    SystemTray.StatusNotifierModel {
        id: sniModel
    }

    function shellQuote(arg) {
        return "'" + String(arg).replace(/'/g, "'\\''") + "'";
    }

    function normalizeItemId(itemId, dataSource) {
        const id = String(itemId || "").trim();
        if (id.length > 0) return id;
        const src = String(dataSource || "").trim();
        const slash = src.indexOf("/");
        return slash >= 0 ? src.slice(slash) : src;
    }

    function isItemPinned(id) {
        const list = root.pinnedItems;
        for (let i = 0; i < list.length; ++i) {
            if (String(list[i]) === id) return true;
        }
        return false;
    }

    function setItemPinned(id, pinned) {
        if (!id || id.length === 0) return;
        const next = [];
        const current = root.pinnedItems;
        for (let i = 0; i < current.length; ++i) {
            const entry = String(current[i]);
            if (entry.length > 0 && entry !== id) {
                next.push(entry);
            }
        }
        if (pinned) {
            next.push(id);
        }
        Plasmoid.configuration.pinnedItems = next;
    }

    function syncGroup(dm, groupName, wantPinned) {
        const total = dm.items.count;
        for (let i = 0; i < total; ++i) {
            const entry = dm.items.get(i);
            if (!entry || !entry.model) continue;
            const id = root.normalizeItemId(entry.model.itemId, entry.model.DataEngineSource);
            const shouldShow = wantPinned ? root.isItemPinned(id) : !root.isItemPinned(id);
            if (shouldShow) {
                dm.items.addGroups(i, 1, [groupName]);
            } else {
                dm.items.removeGroups(i, 1, [groupName]);
            }
        }
    }

    function syncAllGroups() {
        syncGroup(pinnedDelegateModel, "pinned", true);
        syncGroup(hiddenDelegateModel, "hidden", false);
    }

    onPinnedItemsChanged: syncAllGroups()

    Component.onCompleted: syncAllGroups()

    // Executable runner for sni_helper.py (DBusMenu fetch & events + SNI activation)
    Plasma5Support.DataSource {
        id: helperRunner
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            const stdout = (data && data.stdout) ? String(data.stdout).trim() : "";
            disconnectSource(sourceName);

            if (root.pendingMenuReq && root.pendingMenuReq.cmd === sourceName) {
                const req = root.pendingMenuReq;
                root.pendingMenuReq = null;
                root.showBuiltMenu(req, stdout);
            }
        }
    }

    function runHelper(args) {
        const parts = ["python3", shellQuote(root.helperPath)];
        for (let i = 0; i < args.length; ++i) {
            parts.push(shellQuote(args[i]));
        }
        const cmd = parts.join(" ");
        helperRunner.connectSource(cmd);
        return cmd;
    }

    function activateItem(anchorItem, dataSource, isMenu, gx, gy) {
        if (isMenu) {
            openItemContextMenu(anchorItem, anchorItem.itemId, dataSource, anchorItem.isPinned);
            return;
        }
        root.expanded = false;
        runHelper(["activate", dataSource, String(Math.round(gx)), String(Math.round(gy))]);
    }

    function secondaryActivateItem(dataSource, gx, gy) {
        root.expanded = false;
        runHelper(["secondary", dataSource, String(Math.round(gx)), String(Math.round(gy))]);
    }

    function scrollItem(dataSource, delta, orientation) {
        runHelper(["scroll", dataSource, String(Math.round(delta)), orientation]);
    }

    function openItemContextMenu(anchorItem, itemId, dataSource, isPinned) {
        const reqId = ++root.menuReqSeq;
        const cmd = "python3 " + shellQuote(root.helperPath)
                  + " menu " + shellQuote(dataSource)
                  + " #req=" + reqId;
        root.pendingMenuReq = {
            reqId: reqId,
            cmd: cmd,
            anchorItem: anchorItem,
            itemId: itemId,
            dataSource: dataSource,
            isPinned: isPinned
        };
        helperRunner.connectSource(cmd);
    }

    function clearMenuObjects() {
        trayMenu.clearMenuItems();
        for (let i = 0; i < activeMenuObjects.length; ++i) {
            if (activeMenuObjects[i]) {
                activeMenuObjects[i].destroy();
            }
        }
        activeMenuObjects = [];
    }

    function showBuiltMenu(req, stdout) {
        if (!req || !req.anchorItem) return;

        clearMenuObjects();

        let parsed = null;
        if (stdout.length > 0) {
            try {
                parsed = JSON.parse(stdout);
            } catch (e) {
                parsed = null;
            }
        }

        const items = (parsed && parsed.ok && Array.isArray(parsed.items)) ? parsed.items : [];
        const service = (parsed && parsed.service) ? String(parsed.service) : "";
        const menuPath = (parsed && parsed.menuPath) ? String(parsed.menuPath) : "";

        for (let i = 0; i < items.length; ++i) {
            const entry = items[i];
            if (entry.type === "separator") {
                const sep = menuItemComponent.createObject(trayMenu, {
                    separator: true
                });
                activeMenuObjects.push(sep);
                trayMenu.addMenuItem(sep);
            } else {
                const mi = menuItemComponent.createObject(trayMenu, {
                    text: String(entry.label || ""),
                    enabled: entry.enabled !== false,
                    icon: entry.icon ? String(entry.icon) : "",
                    checkable: entry.checkable === true,
                    checked: entry.checked === true
                });
                const capturedId = entry.id;
                mi.clicked.connect(function() {
                    root.expanded = false;
                    root.runHelper(["event", service, menuPath, String(capturedId)]);
                });
                activeMenuObjects.push(mi);
                trayMenu.addMenuItem(mi);
            }
        }

        if (items.length > 0) {
            const div = menuItemComponent.createObject(trayMenu, {
                separator: true
            });
            activeMenuObjects.push(div);
            trayMenu.addMenuItem(div);
        }

        const togglePin = menuItemComponent.createObject(trayMenu, {
            text: req.isPinned ? i18n("Hide in overflow") : i18n("Pin to taskbar"),
            icon: req.isPinned ? "arrow-up" : "pin"
        });
        const capturedItemId = req.itemId;
        const capturedWasPinned = req.isPinned;
        togglePin.clicked.connect(function() {
            root.setItemPinned(capturedItemId, !capturedWasPinned);
            if (!capturedWasPinned && root.hiddenCount <= 1) {
                root.expanded = false;
            }
        });
        activeMenuObjects.push(togglePin);
        trayMenu.addMenuItem(togglePin);

        trayMenu.visualParent = req.anchorItem;
        trayMenu.placement = PlasmaExtras.Menu.TopPosedLeftAlignedPopup;
        trayMenu.openRelative();
    }

    Component {
        id: menuItemComponent
        PlasmaExtras.MenuItem {}
    }

    PlasmaExtras.Menu {
        id: trayMenu
        minimumWidth: Kirigami.Units.gridUnit * 10
    }

    DelegateModel {
        id: pinnedDelegateModel
        model: sniModel
        filterOnGroup: "pinned"
        groups: DelegateModelGroup {
            id: pinnedGroup
            name: "pinned"
            includeByDefault: false
        }
        items.onChanged: root.syncGroup(pinnedDelegateModel, "pinned", true)

        delegate: TrayIconDelegate {
            Layout.preferredWidth: 28
            Layout.preferredHeight: 32
            Layout.alignment: Qt.AlignVCenter
            iconSize: root.taskbarIconSize
            iconSource: model.decoration
            itemId: root.normalizeItemId(model.itemId, model.DataEngineSource)
            dataSource: String(model.DataEngineSource || "")
            displayTitle: String(model.display || model.displayText || "")
            toolTipTitle: String(model.ToolTipTitle || "")
            toolTipSubTitle: String(model.ToolTipSubTitle || "")
            itemIsMenu: model.ItemIsMenu === true
            isPinned: true

            onActivated: (anchor, src, isMenu, gx, gy) => root.activateItem(anchor, src, isMenu, gx, gy)
            onSecondaryActivated: (src, gx, gy) => root.secondaryActivateItem(src, gx, gy)
            onContextMenuRequested: (anchor, id, src, pinned) => root.openItemContextMenu(anchor, id, src, pinned)
            onScrolled: (src, delta, orient) => root.scrollItem(src, delta, orient)
        }
    }

    DelegateModel {
        id: hiddenDelegateModel
        model: sniModel
        filterOnGroup: "hidden"
        groups: DelegateModelGroup {
            id: hiddenGroup
            name: "hidden"
            includeByDefault: false
        }
        items.onChanged: root.syncGroup(hiddenDelegateModel, "hidden", false)

        delegate: TrayIconDelegate {
            width: 40
            height: 40
            iconSize: 20
            cornerRadius: 6
            iconSource: model.decoration
            itemId: root.normalizeItemId(model.itemId, model.DataEngineSource)
            dataSource: String(model.DataEngineSource || "")
            displayTitle: String(model.display || model.displayText || "")
            toolTipTitle: String(model.ToolTipTitle || "")
            toolTipSubTitle: String(model.ToolTipSubTitle || "")
            itemIsMenu: model.ItemIsMenu === true
            isPinned: false

            onActivated: (anchor, src, isMenu, gx, gy) => root.activateItem(anchor, src, isMenu, gx, gy)
            onSecondaryActivated: (src, gx, gy) => root.secondaryActivateItem(src, gx, gy)
            onContextMenuRequested: (anchor, id, src, pinned) => root.openItemContextMenu(anchor, id, src, pinned)
            onScrolled: (src, delta, orient) => root.scrollItem(src, delta, orient)
        }
    }

    compactRepresentation: RowLayout {
        id: compactRow
        spacing: 2
        Layout.fillHeight: true

        // Windows 11 left-aligned overflow chevron (^)
        PlasmaCore.ToolTipArea {
            id: chevronBtn
            visible: root.hiddenCount > 0 || root.pinnedCount === 0
            Layout.preferredWidth: 26
            Layout.preferredHeight: 32
            Layout.alignment: Qt.AlignVCenter
            mainText: root.expanded ? i18n("Hide hidden icons") : i18n("Show hidden icons")
            subText: root.hiddenCount > 0 ? i18np("%1 hidden app", "%1 hidden apps", root.hiddenCount) : ""
            active: true

            readonly property color hoverFill: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.09)
            readonly property color hoverFillClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)
            readonly property color hoverBorder: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.18)
            readonly property color hoverBorderClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)

            Rectangle {
                anchors.fill: parent
                radius: 6
                color: (chevronMouse.containsMouse || root.expanded) ? chevronBtn.hoverFill : chevronBtn.hoverFillClear
                border.width: 1
                border.color: (chevronMouse.containsMouse || root.expanded) ? chevronBtn.hoverBorder : chevronBtn.hoverBorderClear

                Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 14
                height: 14
                source: "arrow-up"
                isMask: true
                color: Kirigami.Theme.textColor
                opacity: chevronMouse.containsMouse || root.expanded ? 1.0 : 0.85
                rotation: root.expanded ? 180 : 0
                scale: chevronMouse.pressed ? 0.88 : 1.0

                Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                id: chevronMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.expanded = !root.expanded
            }
        }

        // Pinned app icons beside the chevron
        Repeater {
            model: pinnedDelegateModel
        }
    }

    fullRepresentation: Item {
        id: overflowPopup

        readonly property int tileSize: 40
        readonly property int tileSpacing: 4
        readonly property int pad: 8
        readonly property int cols: root.hiddenCount > 0
                                    ? Math.max(1, Math.min(root.overflowColumns, root.hiddenCount))
                                    : 1
        readonly property int rows: root.hiddenCount > 0
                                    ? Math.max(1, Math.ceil(root.hiddenCount / cols))
                                    : 1

        Layout.preferredWidth: root.hiddenCount > 0
                               ? (cols * tileSize) + ((cols - 1) * tileSpacing) + (pad * 2)
                               : 164
        Layout.preferredHeight: root.hiddenCount > 0
                                ? (rows * tileSize) + ((rows - 1) * tileSpacing) + (pad * 2)
                                : 44
        Layout.minimumWidth: Layout.preferredWidth
        Layout.minimumHeight: Layout.preferredHeight
        Layout.maximumWidth: Layout.preferredWidth
        Layout.maximumHeight: Layout.preferredHeight

        Grid {
            id: hiddenGrid
            anchors.centerIn: parent
            visible: root.hiddenCount > 0
            columns: overflowPopup.cols
            spacing: overflowPopup.tileSpacing

            Repeater {
                model: hiddenDelegateModel
            }
        }

        PC3.Label {
            anchors.centerIn: parent
            visible: root.hiddenCount === 0
            text: i18n("No hidden icons")
            font.pixelSize: 12
            opacity: 0.65
        }
    }
}
