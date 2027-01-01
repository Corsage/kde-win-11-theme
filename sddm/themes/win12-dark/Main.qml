import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts

Item {
    id: root
    width: 1920
    height: 1080

    readonly property bool curtainEnabled: config.boolValue("enableCurtain") !== false
    readonly property real dimOpacity: {
        const v = Number(config.stringValue("dimOpacity"));
        return isNaN(v) ? 0.36 : Math.max(0.0, Math.min(0.8, v));
    }

    property bool uiVisible: !curtainEnabled
    property bool powerMenuOpen: false
    property bool sessionMenuOpen: false
    property bool showPassword: false
    property bool authErrorActive: false
    property string errorMessage: ""

    property int currentUserIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property int currentSessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0

    readonly property var currentUser: userModel.count > 0 ? userModel.data(userModel.index(currentUserIndex, 0), Qt.UserRole + 1) : null
    property string selectedUserName: userModel.lastUser || ""
    property string selectedRealName: userModel.lastUser || ""
    property string selectedUserIcon: ""

    property real blurFactor: uiVisible ? 1.0 : 0.0
    Behavior on blurFactor {
        NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
    }

    property date now: new Date()

    function syncSelectedUser() {
        if (userRepeater.count <= 0) return;
        const idx = Math.max(0, Math.min(currentUserIndex, userRepeater.count - 1));
        const item = userRepeater.itemAt(idx);
        if (item) {
            selectedUserName = item.userName;
            selectedRealName = item.realName || item.userName;
            selectedUserIcon = item.userIcon || "";
        }
    }

    function initialsFor(name) {
        const clean = (name || "").trim();
        if (!clean) return "";
        const parts = clean.split(/\s+/);
        if (parts.length >= 2) return (parts[0][0] + parts[parts.length - 1][0]).toUpperCase();
        return clean.slice(0, 2).toUpperCase();
    }

    function scheduleNextMinute() {
        const d = new Date();
        now = d;
        clockTimer.interval = Math.max(1000, (60 - d.getSeconds()) * 1000 - d.getMilliseconds() + 50);
        clockTimer.restart();
    }

    function attemptLogin() {
        if (!selectedUserName) return;
        authErrorActive = false;
        errorMessage = "";
        powerMenuOpen = false;
        sessionMenuOpen = false;
        sddm.login(selectedUserName, passwordInput.text, currentSessionIndex);
    }

    Timer {
        id: clockTimer
        repeat: false
        onTriggered: root.scheduleNextMinute()
    }

    Timer {
        id: errorClearTimer
        interval: 4000
        onTriggered: {
            root.errorMessage = "";
            root.authErrorActive = false;
        }
    }

    Timer {
        id: fadeoutTimer
        interval: 30000
        onTriggered: {
            if (root.curtainEnabled && passwordInput.text.length === 0 && !root.powerMenuOpen && !root.sessionMenuOpen) {
                root.showPassword = false;
                root.uiVisible = false;
            }
        }
    }

    // Hidden data mirror to read userModel roles cleanly across SDDM Qt6 builds
    Repeater {
        id: userRepeater
        model: userModel
        delegate: Item {
            visible: false
            property string userName: model.name || ""
            property string realName: model.realName || model.name || ""
            property string userIcon: model.icon || ""
            Component.onCompleted: {
                if (index === root.currentUserIndex) root.syncSelectedUser();
            }
        }
        onCountChanged: root.syncSelectedUser()
    }

    Repeater {
        id: sessionRepeater
        model: sessionModel
        delegate: Item {
            visible: false
            property string sessionName: model.name || ""
        }
    }

    Connections {
        target: sddm

        function onLoginFailed() {
            root.authErrorActive = true;
            root.errorMessage = textConstants.loginFailed || "Incorrect password. Please try again.";
            passwordInput.text = "";
            passwordInput.forceActiveFocus();
            rejectShake.restart();
            errorClearTimer.restart();
        }

        function onLoginSucceeded() {
            root.errorMessage = "";
            root.authErrorActive = false;
        }
    }

    Component.onCompleted: {
        scheduleNextMinute();
        syncSelectedUser();
        if (uiVisible) {
            passwordInput.forceActiveFocus();
        }
    }

    // ── Backdrop Wallpaper + Lazy GPU Blur ─────────────────────────────
    Rectangle {
        anchors.fill: parent
        color: "#141414"
    }

    Image {
        id: wallpaperImage
        anchors.fill: parent
        source: config.stringValue("background") || ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        visible: status === Image.Ready
    }

    Loader {
        anchors.fill: parent
        active: wallpaperImage.status === Image.Ready && root.blurFactor > 0.005
        sourceComponent: MultiEffect {
            anchors.fill: parent
            source: wallpaperImage
            autoPaddingEnabled: false
            blurEnabled: true
            blurMax: 64
            blur: root.blurFactor * 0.92
            brightness: -0.08 * root.blurFactor
            saturation: 0.06 * root.blurFactor
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(8 / 255, 8 / 255, 8 / 255, 0.14 + root.dimOpacity * root.blurFactor)
    }

    // ── Root Interaction Layer ─────────────────────────────────────────
    MouseArea {
        id: interactionArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.uiVisible ? Qt.ArrowCursor : Qt.PointingHandCursor
        property real pressStartY: 0
        property bool dragging: false

        onPressed: mouse => {
            if (root.powerMenuOpen || root.sessionMenuOpen) {
                root.powerMenuOpen = false;
                root.sessionMenuOpen = false;
                return;
            }
            if (!root.uiVisible) {
                pressStartY = mouse.y;
                dragging = true;
            } else {
                fadeoutTimer.restart();
                passwordInput.forceActiveFocus();
            }
        }

        onPositionChanged: mouse => {
            if (dragging && !root.uiVisible && (pressStartY - mouse.y) > 48) {
                dragging = false;
                root.uiVisible = true;
                passwordInput.forceActiveFocus();
                fadeoutTimer.restart();
            } else if (root.uiVisible) {
                fadeoutTimer.restart();
            }
        }

        onReleased: {
            if (dragging && !root.uiVisible) {
                dragging = false;
                root.uiVisible = true;
                passwordInput.forceActiveFocus();
                fadeoutTimer.restart();
            }
        }
    }

    Keys.onEscapePressed: event => {
        if (root.powerMenuOpen || root.sessionMenuOpen) {
            root.powerMenuOpen = false;
            root.sessionMenuOpen = false;
            event.accepted = true;
            return;
        }
        if (root.curtainEnabled && root.uiVisible) {
            passwordInput.text = "";
            root.uiVisible = false;
            event.accepted = true;
        }
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) return;
        if (!root.uiVisible) {
            root.uiVisible = true;
            passwordInput.forceActiveFocus();
            fadeoutTimer.restart();
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                event.accepted = true;
                return;
            }
        }
        event.accepted = false;
    }

    // ── STAGE 1: Win11 Lock Curtain Clock ──────────────────────────────
    Item {
        anchors.fill: parent
        opacity: root.uiVisible ? 0.0 : 1.0
        visible: opacity > 0.01

        Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.13) - (root.uiVisible ? 48 : 0)
            spacing: 4

            Behavior on y { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: {
                    const fmt = config.stringValue("timeFormat");
                    return fmt ? Qt.formatTime(root.now, fmt) : Qt.formatTime(root.now, Qt.locale(), Locale.ShortFormat);
                }
                color: "#ffffff"
                font.pixelSize: Math.max(64, Math.min(104, Math.round(root.height * 0.115)))
                font.weight: Font.DemiBold
                font.letterSpacing: -2.0
                font.features: ({ "tnum": 1 })
                renderType: Text.NativeRendering
                style: Text.Raised
                styleColor: Qt.rgba(0, 0, 0, 0.42)
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(root.now, config.stringValue("dateFormat") || "dddd, MMMM d")
                color: Qt.rgba(1, 1, 1, 0.94)
                font.pixelSize: Math.max(18, Math.min(26, Math.round(root.height * 0.026)))
                font.weight: Font.Medium
                renderType: Text.NativeRendering
                style: Text.Raised
                styleColor: Qt.rgba(0, 0, 0, 0.40)
            }
        }
    }

    // ── STAGE 2: Win11 Centered Sign-In View ───────────────────────────
    Item {
        anchors.fill: parent
        opacity: root.uiVisible ? 1.0 : 0.0
        visible: opacity > 0.01

        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

        ColumnLayout {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -24
            spacing: 14
            scale: root.uiVisible ? 1.0 : 0.96

            Behavior on scale { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

            // Circular Avatar (136x136)
            Item {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 136
                Layout.preferredHeight: 136

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: Qt.rgba(1, 1, 1, 0.14)
                }

                Text {
                    anchors.centerIn: parent
                    visible: avatarImg.status !== Image.Ready
                    text: root.initialsFor(root.selectedRealName) || "U"
                    color: "#f0f0f0"
                    font.pixelSize: 44
                    font.weight: Font.DemiBold
                }

                Image {
                    id: avatarImg
                    anchors.fill: parent
                    source: root.selectedUserIcon
                    sourceSize.width: 272
                    sourceSize.height: 272
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: false
                }

                Rectangle {
                    id: avatarMask
                    anchors.fill: parent
                    radius: width / 2
                    color: "#ffffff"
                    visible: false
                    layer.enabled: true
                }

                MultiEffect {
                    anchors.fill: parent
                    source: avatarImg
                    maskEnabled: true
                    maskSource: avatarMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                    visible: avatarImg.status === Image.Ready
                }

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    border.width: 1.5
                    border.color: Qt.rgba(1, 1, 1, 0.24)
                }
            }

            // User Name
            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 2
                text: root.selectedRealName
                color: "#ffffff"
                font.pixelSize: 24
                font.weight: Font.DemiBold
                renderType: Text.NativeRendering
                style: Text.Raised
                styleColor: Qt.rgba(0, 0, 0, 0.45)
            }

            // Win11 Frosted Password Field
            Item {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 4
                Layout.preferredWidth: 296
                Layout.preferredHeight: 38

                SequentialAnimation {
                    id: rejectShake
                    NumberAnimation { target: passwordRect; property: "x"; to: -10; duration: 48; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: passwordRect; property: "x"; to: 10; duration: 64; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: passwordRect; property: "x"; to: -7; duration: 58; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: passwordRect; property: "x"; to: 7; duration: 58; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: passwordRect; property: "x"; to: -3; duration: 48; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: passwordRect; property: "x"; to: 0; duration: 44; easing.type: Easing.OutQuad }
                }

                Rectangle {
                    id: passwordRect
                    width: parent.width
                    height: parent.height
                    radius: 8
                    clip: true
                    color: passwordInput.activeFocus
                        ? Qt.rgba(1, 1, 1, 0.20)
                        : Qt.rgba(1, 1, 1, 0.13)
                    border.width: 1
                    border.color: root.authErrorActive
                        ? Qt.rgba(1, 0.45, 0.45, 0.75)
                        : (passwordInput.activeFocus
                            ? Qt.rgba(1, 1, 1, 0.42)
                            : Qt.rgba(1, 1, 1, 0.24))

                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 4
                        spacing: 4

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                text: textConstants.password || "Password"
                                color: Qt.rgba(1, 1, 1, 0.65)
                                font.pixelSize: 13
                                visible: passwordInput.text.length === 0
                                elide: Text.ElideRight
                            }

                            TextInput {
                                id: passwordInput
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                focus: true
                                echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                                passwordCharacter: "\u2022"
                                color: "#ffffff"
                                selectionColor: Qt.rgba(1, 1, 1, 0.30)
                                selectedTextColor: "#ffffff"
                                font.pixelSize: 13
                                clip: true
                                cursorVisible: root.uiVisible && activeFocus

                                onTextEdited: {
                                    root.authErrorActive = false;
                                    if (!root.uiVisible && text.length > 0) root.uiVisible = true;
                                }

                                onAccepted: {
                                    if (root.uiVisible) root.attemptLogin();
                                }
                            }
                        }

                        // Reveal password toggle
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 6
                            visible: passwordInput.text.length > 0
                            color: eyeMouse.pressed
                                ? Qt.rgba(1, 1, 1, 0.24)
                                : (eyeMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent")

                            Text {
                                anchors.centerIn: parent
                                text: root.showPassword ? "\u25C9" : "\u25CE"
                                color: Qt.rgba(1, 1, 1, 0.88)
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: eyeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.showPassword = !root.showPassword;
                                    passwordInput.forceActiveFocus();
                                }
                            }
                        }

                        // Inline frosted submit arrow button
                        Rectangle {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 6
                            color: submitMouse.pressed
                                ? Qt.rgba(1, 1, 1, 0.28)
                                : (submitMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : "transparent")

                            Behavior on color { ColorAnimation { duration: 110 } }

                            Text {
                                anchors.centerIn: parent
                                text: "\u2192"
                                color: "#ffffff"
                                font.pixelSize: 15
                                font.weight: Font.Medium
                            }

                            MouseArea {
                                id: submitMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.attemptLogin()
                            }
                        }
                    }
                }
            }

            // Caps Lock / Error feedback
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                readonly property string statusMsg: {
                    const parts = [];
                    if (keyboard && keyboard.capsLock) parts.push(textConstants.capslockWarning || "Caps Lock is on");
                    if (root.errorMessage) parts.push(root.errorMessage);
                    return parts.join(" • ");
                }
                visible: statusMsg.length > 0
                implicitWidth: Math.min(340, sddmStatusText.implicitWidth + 24)
                implicitHeight: sddmStatusText.implicitHeight + 12
                radius: 6
                color: root.authErrorActive
                    ? Qt.rgba(120 / 255, 28 / 255, 28 / 255, 0.72)
                    : Qt.rgba(24 / 255, 24 / 255, 24 / 255, 0.72)
                border.width: 1
                border.color: root.authErrorActive
                    ? Qt.rgba(1, 0.48, 0.48, 0.45)
                    : Qt.rgba(1, 1, 1, 0.14)

                Text {
                    id: sddmStatusText
                    anchors.centerIn: parent
                    width: Math.min(316, implicitWidth)
                    text: parent.statusMsg
                    color: "#ffffff"
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                }
            }
        }

        // ── Bottom-Left User Switcher (only when >1 user) ──────────────
        ColumnLayout {
            visible: userModel.count > 1
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: 28
            anchors.bottomMargin: 24
            spacing: 4

            Repeater {
                model: userModel

                delegate: Rectangle {
                    readonly property bool isCurrent: index === root.currentUserIndex
                    Layout.preferredWidth: 196
                    Layout.preferredHeight: 40
                    radius: 8
                    color: isCurrent
                        ? Qt.rgba(1, 1, 1, 0.18)
                        : (uMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(24 / 255, 24 / 255, 24 / 255, 0.48))
                    border.width: isCurrent ? 1 : 0
                    border.color: Qt.rgba(1, 1, 1, 0.24)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 10
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            radius: 13
                            color: Qt.rgba(1, 1, 1, 0.14)

                            Text {
                                anchors.centerIn: parent
                                text: root.initialsFor(model.realName || model.name)
                                color: "#ffffff"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: model.realName || model.name || ""
                            color: "#f5f5f5"
                            font.pixelSize: 13
                            font.weight: isCurrent ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: uMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.currentUserIndex = index;
                            root.syncSelectedUser();
                            passwordInput.text = "";
                            passwordInput.forceActiveFocus();
                        }
                    }
                }
            }
        }

        // ── Bottom-Right Win11 Utility Bar ─────────────────────────────
        RowLayout {
            id: sddmUtilityBar
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 28
            anchors.bottomMargin: 24
            spacing: 6

            // Session selector pill
            Rectangle {
                visible: sessionModel.count > 1
                Layout.preferredHeight: 36
                Layout.preferredWidth: Math.min(200, sessionLabel.implicitWidth + 24)
                radius: 8
                color: root.sessionMenuOpen
                    ? Qt.rgba(1, 1, 1, 0.20)
                    : (sessMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent")

                Behavior on color { ColorAnimation { duration: 110 } }

                Text {
                    id: sessionLabel
                    anchors.centerIn: parent
                    width: parent.width - 20
                    text: {
                        const it = sessionRepeater.itemAt(root.currentSessionIndex);
                        return it ? it.sessionName : "Session";
                    }
                    color: "#f5f5f5"
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                }

                MouseArea {
                    id: sessMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.powerMenuOpen = false;
                        root.sessionMenuOpen = !root.sessionMenuOpen;
                    }
                }
            }

            // Keyboard layout pill
            Rectangle {
                visible: keyboard && keyboard.layouts && keyboard.layouts.length > 1
                Layout.preferredHeight: 36
                Layout.preferredWidth: Math.max(40, kbText.implicitWidth + 20)
                radius: 8
                color: kbMouse.pressed
                    ? Qt.rgba(1, 1, 1, 0.22)
                    : (kbMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent")

                Behavior on color { ColorAnimation { duration: 110 } }

                Text {
                    id: kbText
                    anchors.centerIn: parent
                    text: (keyboard && keyboard.layouts && keyboard.layouts[keyboard.currentLayout])
                        ? keyboard.layouts[keyboard.currentLayout].shortName.toUpperCase()
                        : ""
                    color: "#f5f5f5"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    id: kbMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (keyboard && keyboard.layouts && keyboard.layouts.length > 1) {
                            keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length;
                        }
                    }
                }
            }

            // Power trigger button
            Rectangle {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                radius: 8
                visible: sddm.canSuspend || sddm.canHibernate || sddm.canReboot || sddm.canPowerOff
                color: root.powerMenuOpen
                    ? Qt.rgba(1, 1, 1, 0.20)
                    : (pwrMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent")

                Behavior on color { ColorAnimation { duration: 110 } }

                Text {
                    anchors.centerIn: parent
                    text: "\u23FB"
                    color: "#f5f5f5"
                    font.pixelSize: 17
                }

                MouseArea {
                    id: pwrMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.sessionMenuOpen = false;
                        root.powerMenuOpen = !root.powerMenuOpen;
                    }
                }
            }
        }

        // ── Frosted Session Popup Menu ─────────────────────────────────
        Rectangle {
            visible: root.sessionMenuOpen
            anchors.right: sddmUtilityBar.right
            anchors.bottom: sddmUtilityBar.top
            anchors.bottomMargin: 8
            width: 210
            height: sessionCol.implicitHeight + 12
            radius: 10
            color: Qt.rgba(30 / 255, 30 / 255, 30 / 255, 0.92)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.14)
            z: 10

            ColumnLayout {
                id: sessionCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 6
                spacing: 2

                Repeater {
                    model: sessionModel
                    delegate: Rectangle {
                        readonly property bool activeSess: index === root.currentSessionIndex
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 6
                        color: activeSess
                            ? Qt.rgba(1, 1, 1, 0.16)
                            : (sRowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent")

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            text: model.name || ""
                            color: "#f3f3f3"
                            font.pixelSize: 13
                            font.weight: activeSess ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }

                        MouseArea {
                            id: sRowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.currentSessionIndex = index;
                                root.sessionMenuOpen = false;
                                passwordInput.forceActiveFocus();
                            }
                        }
                    }
                }
            }
        }

        // ── Frosted Power Popup Menu ───────────────────────────────────
        Rectangle {
            visible: root.powerMenuOpen
            anchors.right: sddmUtilityBar.right
            anchors.bottom: sddmUtilityBar.top
            anchors.bottomMargin: 8
            width: 164
            height: sddmPowerCol.implicitHeight + 12
            radius: 10
            color: Qt.rgba(30 / 255, 30 / 255, 30 / 255, 0.92)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.14)
            z: 10

            ColumnLayout {
                id: sddmPowerCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 6
                spacing: 2

                component SddmPowerRow: Rectangle {
                    id: spRow
                    required property string label
                    signal triggered()

                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 6
                    color: spMouse.pressed
                        ? Qt.rgba(1, 1, 1, 0.18)
                        : (spMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent")

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        text: spRow.label
                        color: "#f3f3f3"
                        font.pixelSize: 13
                    }

                    MouseArea {
                        id: spMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.powerMenuOpen = false;
                            spRow.triggered();
                        }
                    }
                }

                SddmPowerRow {
                    visible: sddm.canSuspend
                    label: textConstants.suspend || "Sleep"
                    onTriggered: sddm.suspend()
                }
                SddmPowerRow {
                    visible: sddm.canHibernate
                    label: textConstants.hibernate || "Hibernate"
                    onTriggered: sddm.hibernate()
                }
                SddmPowerRow {
                    visible: sddm.canReboot
                    label: textConstants.reboot || "Restart"
                    onTriggered: sddm.reboot()
                }
                SddmPowerRow {
                    visible: sddm.canPowerOff
                    label: textConstants.shutdown || "Shut down"
                    onTriggered: sddm.powerOff()
                }
            }
        }
    }
}
