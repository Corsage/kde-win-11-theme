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

    readonly property bool use24Hour: Plasmoid.configuration.use24Hour === true
    readonly property bool showSeconds: Plasmoid.configuration.showSeconds === true
    readonly property string dateFormat: (Plasmoid.configuration.dateFormat && Plasmoid.configuration.dateFormat.length > 0)
                                         ? Plasmoid.configuration.dateFormat
                                         : "ddd, MMMM d"

    property var now: new Date()
    property int viewYear: now.getFullYear()
    property int viewMonth: now.getMonth() // 0..11
    // 0 = Days, 1 = Months, 2 = Years
    property int viewMode: 0
    property int selectedYear: now.getFullYear()
    property int selectedMonth: now.getMonth()
    property int selectedDay: now.getDate()

    readonly property bool isViewingCurrentMonth: viewMode === 0
                                                  && viewYear === now.getFullYear()
                                                  && viewMonth === now.getMonth()

    readonly property color hoverFill: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.09)
    readonly property color hoverFillClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)
    readonly property color hoverBorder: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.18)
    readonly property color hoverBorderClear: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.0)

    readonly property var monthNames: [
        i18n("January"), i18n("February"), i18n("March"), i18n("April"),
        i18n("May"), i18n("June"), i18n("July"), i18n("August"),
        i18n("September"), i18n("October"), i18n("November"), i18n("December")
    ]
    readonly property var shortMonthNames: [
        i18n("Jan"), i18n("Feb"), i18n("Mar"), i18n("Apr"),
        i18n("May"), i18n("Jun"), i18n("Jul"), i18n("Aug"),
        i18n("Sep"), i18n("Oct"), i18n("Nov"), i18n("Dec")
    ]
    readonly property var weekdayNames: [
        i18n("Su"), i18n("Mo"), i18n("Tu"), i18n("We"), i18n("Th"), i18n("Fr"), i18n("Sa")
    ]

    property var dayCells: []
    property bool pillHovered: false
    property int cmdSeq: 0
    readonly property bool needsSecondTick: root.showSeconds || root.expanded || root.pillHovered

    function scheduleNextTick() {
        const d = new Date();
        const ms = root.needsSecondTick
            ? Math.max(50, 1000 - d.getMilliseconds() + 20)
            : Math.max(250, (60 - d.getSeconds()) * 1000 - d.getMilliseconds() + 50);
        clockTimer.interval = ms;
        clockTimer.restart();
    }

    onNeedsSecondTickChanged: {
        const prevDay = root.now.getDate();
        root.now = new Date();
        if (root.expanded && root.now.getDate() !== prevDay) {
            root.rebuildDayCells();
        }
        scheduleNextTick();
    }

    Timer {
        id: clockTimer
        interval: 1000
        running: false
        repeat: false
        onTriggered: {
            const prevDay = root.now.getDate();
            root.now = new Date();
            if (root.expanded && root.now.getDate() !== prevDay) {
                root.rebuildDayCells();
            }
            root.scheduleNextTick();
        }
    }

    Plasma5Support.DataSource {
        id: cmdRunner
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName) {
            disconnectSource(sourceName);
        }
    }

    onExpandedChanged: {
        if (expanded) {
            jumpToToday();
        }
    }

    Component.onCompleted: scheduleNextTick()

    function formatTaskbarTime(dt) {
        if (root.use24Hour) {
            return Qt.formatTime(dt, root.showSeconds ? "HH:mm:ss" : "HH:mm");
        }
        return Qt.formatTime(dt, root.showSeconds ? "h:mm:ss AP" : "h:mm AP");
    }

    function formatLiveTime(dt) {
        return Qt.formatTime(dt, root.use24Hour ? "HH:mm:ss" : "h:mm:ss AP");
    }

    function jumpToToday() {
        const d = new Date();
        root.now = d;
        root.viewYear = d.getFullYear();
        root.viewMonth = d.getMonth();
        root.selectedYear = d.getFullYear();
        root.selectedMonth = d.getMonth();
        root.selectedDay = d.getDate();
        root.viewMode = 0;
        rebuildDayCells();
    }

    function stepView(delta) {
        if (viewMode === 0) {
            let m = viewMonth + delta;
            let y = viewYear;
            while (m < 0) { m += 12; y -= 1; }
            while (m > 11) { m -= 12; y += 1; }
            viewYear = y;
            viewMonth = m;
            rebuildDayCells();
        } else if (viewMode === 1) {
            viewYear += delta;
        } else {
            viewYear += delta * 12;
        }
    }

    function rebuildDayCells() {
        const y = root.viewYear;
        const m = root.viewMonth;
        const firstDow = new Date(y, m, 1).getDay(); // 0=Sun..6=Sat
        const daysInMonth = new Date(y, m + 1, 0).getDate();
        const prevMonthDays = new Date(y, m, 0).getDate();

        const todayY = root.now.getFullYear();
        const todayM = root.now.getMonth();
        const todayD = root.now.getDate();

        const cells = [];
        // Leading days from previous month
        const prevY = (m === 0) ? (y - 1) : y;
        const prevM = (m === 0) ? 11 : (m - 1);
        for (let i = firstDow - 1; i >= 0; --i) {
            const d = prevMonthDays - i;
            cells.push({
                year: prevY,
                month: prevM,
                day: d,
                inMonth: false,
                isToday: prevY === todayY && prevM === todayM && d === todayD
            });
        }
        // Current month days
        for (let d = 1; d <= daysInMonth; ++d) {
            cells.push({
                year: y,
                month: m,
                day: d,
                inMonth: true,
                isToday: y === todayY && m === todayM && d === todayD
            });
        }
        // Trailing days from next month to fill 42 cells (6 rows)
        const nextY = (m === 11) ? (y + 1) : y;
        const nextM = (m === 11) ? 0 : (m + 1);
        let nextD = 1;
        while (cells.length < 42) {
            cells.push({
                year: nextY,
                month: nextM,
                day: nextD,
                inMonth: false,
                isToday: nextY === todayY && nextM === todayM && nextD === todayD
            });
            nextD += 1;
        }
        root.dayCells = cells;
    }

    // =========================================================================
    // Compact Representation: Stacked Win11 Clock & Date Pill
    // =========================================================================
    compactRepresentation: PlasmaCore.ToolTipArea {
        id: clockPill

        Layout.preferredWidth: Math.max(timeLbl.implicitWidth, dateLbl.implicitWidth) + 16
        Layout.minimumWidth: Layout.preferredWidth
        Layout.preferredHeight: 36
        Layout.alignment: Qt.AlignVCenter

        mainText: Qt.formatDate(root.now, "dddd, MMMM d, yyyy")
        subText: root.formatLiveTime(root.now)
        active: true

        Rectangle {
            anchors.fill: parent
            radius: 6
            color: (clockMouse.containsMouse || root.expanded) ? root.hoverFill : root.hoverFillClear
            border.width: 1
            border.color: (clockMouse.containsMouse || root.expanded) ? root.hoverBorder : root.hoverBorderClear

            Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
        }

        Column {
            anchors.centerIn: parent
            spacing: 0

            PC3.Label {
                id: timeLbl
                anchors.right: parent.right
                text: root.formatTaskbarTime(root.now)
                font.family: "Noto Sans"
                font.pixelSize: 12
                font.weight: Font.Normal
                opacity: clockMouse.containsMouse || root.expanded ? 1.0 : 0.94
            }

            PC3.Label {
                id: dateLbl
                anchors.right: parent.right
                text: Qt.formatDate(root.now, root.dateFormat)
                font.family: "Noto Sans"
                font.pixelSize: 11
                font.weight: Font.Normal
                opacity: clockMouse.containsMouse || root.expanded ? 0.92 : 0.80
            }
        }

        MouseArea {
            id: clockMouse
            anchors.fill: parent
            hoverEnabled: true
            onContainsMouseChanged: root.pillHovered = containsMouse
            onClicked: root.expanded = !root.expanded
        }
    }

    // =========================================================================
    // Full Representation: Compact Win11 Calendar Flyout (320 x ~356px)
    // =========================================================================
    fullRepresentation: Item {
        id: calendarRoot

        Layout.preferredWidth: 320
        Layout.minimumWidth: 320
        Layout.maximumWidth: 320
        Layout.preferredHeight: mainCol.implicitHeight + 28
        Layout.minimumHeight: Layout.preferredHeight
        Layout.maximumHeight: Layout.preferredHeight

        readonly property int decadeStart: Math.floor(root.viewYear / 12) * 12

        ColumnLayout {
            id: mainCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 10

            // Top Date Header (click to jump back to Today)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: todayHeaderMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                        border.width: 1
                        border.color: todayHeaderMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    PC3.Label {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 6
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        text: Qt.formatDate(root.now, "dddd, MMMM d")
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: todayHeaderMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.jumpToToday()
                    }
                }

                PC3.Label {
                    text: root.formatLiveTime(root.now)
                    font.pixelSize: 11
                    opacity: 0.65
                }
            }

            // Hairline divider
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)
            }

            // Month / Year Navigation Header (no Breeze tabbar!)
            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Item {
                    Layout.preferredWidth: navTitleLabel.implicitWidth + 14
                    Layout.preferredHeight: 28

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: navTitleMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                        border.width: 1
                        border.color: navTitleMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    PC3.Label {
                        id: navTitleLabel
                        anchors.centerIn: parent
                        text: {
                            if (root.viewMode === 0) return root.monthNames[root.viewMonth] + " " + root.viewYear;
                            if (root.viewMode === 1) return String(root.viewYear);
                            return calendarRoot.decadeStart + " – " + (calendarRoot.decadeStart + 11);
                        }
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        id: navTitleMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            if (root.viewMode < 2) root.viewMode += 1;
                            else root.viewMode = 0;
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                // Jump to Today chip when browsing another month/year
                Item {
                    visible: !root.isViewingCurrentMonth
                    Layout.preferredWidth: todayChipLbl.implicitWidth + 14
                    Layout.preferredHeight: 26

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: todayChipMouse.containsMouse ? root.hoverFill : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05)
                        border.width: 1
                        border.color: todayChipMouse.containsMouse ? root.hoverBorder : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    PC3.Label {
                        id: todayChipLbl
                        anchors.centerIn: parent
                        text: i18n("Today")
                        font.pixelSize: 11
                        opacity: 0.88
                    }

                    MouseArea {
                        id: todayChipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.jumpToToday()
                    }
                }

                // Previous month/year/decade (▲)
                Item {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: prevMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                        border.width: 1
                        border.color: prevMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 13
                        height: 13
                        source: "arrow-up"
                        isMask: true
                        color: Kirigami.Theme.textColor
                        opacity: 0.85
                    }

                    MouseArea {
                        id: prevMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.stepView(-1)
                    }
                }

                // Next month/year/decade (▼)
                Item {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: nextMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                        border.width: 1
                        border.color: nextMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 13
                        height: 13
                        source: "arrow-down"
                        isMask: true
                        color: Kirigami.Theme.textColor
                        opacity: 0.85
                    }

                    MouseArea {
                        id: nextMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.stepView(1)
                    }
                }
            }

            // =================================================================
            // DAYS VIEW (viewMode === 0)
            // =================================================================
            Item {
                visible: root.viewMode === 0
                Layout.fillWidth: true
                Layout.preferredHeight: 228

                WheelHandler {
                    onWheel: event => {
                        if (event.angleDelta.y > 0) root.stepView(-1);
                        else if (event.angleDelta.y < 0) root.stepView(1);
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 4

                    // Weekday row
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 7
                        columnSpacing: 2

                        Repeater {
                            model: root.weekdayNames
                            delegate: PC3.Label {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 22
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: modelData
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                opacity: 0.58
                            }
                        }
                    }

                    // 6x7 day cells
                    GridLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 7
                        columnSpacing: 2
                        rowSpacing: 2

                        Repeater {
                            model: root.dayCells

                            delegate: Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32

                                readonly property bool isSelected: modelData.year === root.selectedYear
                                                                   && modelData.month === root.selectedMonth
                                                                   && modelData.day === root.selectedDay

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 30
                                    height: 30
                                    radius: 15
                                    color: {
                                        if (modelData.isToday) {
                                            return Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, dayMouse.containsMouse ? 0.96 : 0.88);
                                        }
                                        if (dayMouse.containsMouse) return root.hoverFill;
                                        if (isSelected) return Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12);
                                        return root.hoverFillClear;
                                    }
                                    border.width: 1
                                    border.color: {
                                        if (modelData.isToday) return "transparent";
                                        if (isSelected) return Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.45);
                                        if (dayMouse.containsMouse) return root.hoverBorder;
                                        return root.hoverBorderClear;
                                    }

                                    Behavior on color { ColorAnimation { duration: 100; easing.type: Easing.OutCubic } }
                                    Behavior on border.color { ColorAnimation { duration: 100; easing.type: Easing.OutCubic } }
                                }

                                PC3.Label {
                                    anchors.centerIn: parent
                                    text: String(modelData.day)
                                    font.pixelSize: 12
                                    font.weight: modelData.isToday ? Font.DemiBold : Font.Normal
                                    color: modelData.isToday ? Kirigami.Theme.backgroundColor : Kirigami.Theme.textColor
                                    opacity: modelData.isToday ? 1.0 : (modelData.inMonth ? 0.92 : 0.30)
                                }

                                MouseArea {
                                    id: dayMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: {
                                        root.selectedYear = modelData.year;
                                        root.selectedMonth = modelData.month;
                                        root.selectedDay = modelData.day;
                                        if (!modelData.inMonth) {
                                            root.viewYear = modelData.year;
                                            root.viewMonth = modelData.month;
                                            root.rebuildDayCells();
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // =================================================================
            // MONTHS VIEW (viewMode === 1, lazily instantiated)
            // =================================================================
            Loader {
                visible: root.viewMode === 1
                active: root.viewMode === 1
                Layout.fillWidth: true
                Layout.preferredHeight: 228

                sourceComponent: GridLayout {
                    columns: 4
                    columnSpacing: 6
                    rowSpacing: 8

                    Repeater {
                        model: 12

                        delegate: Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            readonly property bool isCurMonth: root.viewYear === root.now.getFullYear() && index === root.now.getMonth()

                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.min(parent.width, 62)
                                height: 44
                                radius: 8
                                color: {
                                    if (isCurMonth) return Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, monthMouse.containsMouse ? 0.96 : 0.88);
                                    return monthMouse.containsMouse ? root.hoverFill : root.hoverFillClear;
                                }
                                border.width: 1
                                border.color: isCurMonth ? "transparent" : (monthMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear)
                                Behavior on color { ColorAnimation { duration: 100; easing.type: Easing.OutCubic } }
                                Behavior on border.color { ColorAnimation { duration: 100; easing.type: Easing.OutCubic } }
                            }

                            PC3.Label {
                                anchors.centerIn: parent
                                text: root.shortMonthNames[index]
                                font.pixelSize: 12
                                font.weight: isCurMonth ? Font.DemiBold : Font.Normal
                                color: isCurMonth ? Kirigami.Theme.backgroundColor : Kirigami.Theme.textColor
                            }

                            MouseArea {
                                id: monthMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    root.viewMonth = index;
                                    root.viewMode = 0;
                                    root.rebuildDayCells();
                                }
                            }
                        }
                    }
                }
            }

            // =================================================================
            // YEARS VIEW (viewMode === 2, lazily instantiated)
            // =================================================================
            Loader {
                visible: root.viewMode === 2
                active: root.viewMode === 2
                Layout.fillWidth: true
                Layout.preferredHeight: 228

                sourceComponent: GridLayout {
                    columns: 4
                    columnSpacing: 6
                    rowSpacing: 8

                    Repeater {
                        model: 12

                        delegate: Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            readonly property int yr: calendarRoot.decadeStart + index
                            readonly property bool isCurYear: yr === root.now.getFullYear()

                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.min(parent.width, 62)
                                height: 44
                                radius: 8
                                color: {
                                    if (isCurYear) return Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, yearMouse.containsMouse ? 0.96 : 0.88);
                                    return yearMouse.containsMouse ? root.hoverFill : root.hoverFillClear;
                                }
                                border.width: 1
                                border.color: isCurYear ? "transparent" : (yearMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear)
                                Behavior on color { ColorAnimation { duration: 100; easing.type: Easing.OutCubic } }
                                Behavior on border.color { ColorAnimation { duration: 100; easing.type: Easing.OutCubic } }
                            }

                            PC3.Label {
                                anchors.centerIn: parent
                                text: String(yr)
                                font.pixelSize: 12
                                font.weight: isCurYear ? Font.DemiBold : Font.Normal
                                color: isCurYear ? Kirigami.Theme.backgroundColor : Kirigami.Theme.textColor
                            }

                            MouseArea {
                                id: yearMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    root.viewYear = yr;
                                    root.viewMode = 1;
                                }
                            }
                        }
                    }
                }
            }

            // Footer: Date & time settings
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
                    color: dtCfgMouse.containsMouse ? root.hoverFill : root.hoverFillClear
                    border.width: 1
                    border.color: dtCfgMouse.containsMouse ? root.hoverBorder : root.hoverBorderClear
                    Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                }

                PC3.Label {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    text: i18n("Date & time settings")
                    font.pixelSize: 11
                    opacity: 0.85
                }

                MouseArea {
                    id: dtCfgMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.expanded = false;
                        cmdRunner.connectSource("systemsettings kcm_clock #clock=" + (++root.cmdSeq));
                    }
                }
            }
        }
    }
}
