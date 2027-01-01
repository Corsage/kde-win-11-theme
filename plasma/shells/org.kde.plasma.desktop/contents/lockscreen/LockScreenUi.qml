pragma ComponentBehavior: Bound

import QtQml
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kde.kscreenlocker as ScreenLocker
import org.kde.plasma.clock as PlasmaClock
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.private.accessibility
import org.kde.plasma.private.battery
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator
import org.kde.plasma.private.sessions
import org.kde.plasma.workspace.components as PW
import org.kde.plasma.workspace.keyboardlayout as Keyboards

Item {
    id: lockScreenUi

    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software
    property bool expectingPrompt: true
    property bool showPrompt: false
    property bool passwordInputVisible: true
    property bool showPassword: false
    property bool authErrorActive: false
    property bool passwordlessDone: false
    property string pendingPassword: ""

    readonly property string displayName: typeof kscreenlocker_userName !== "undefined" ? kscreenlocker_userName : ""
    readonly property string avatarUrl: (typeof kscreenlocker_userImage !== "undefined" && kscreenlocker_userImage !== "")
        ? "file://" + kscreenlocker_userImage.split("/").map(encodeURIComponent).join("/")
        : ""
    readonly property string userInitials: {
        const clean = displayName.trim();
        if (!clean) return "";
        const parts = clean.split(/\s+/);
        if (parts.length >= 2) return (parts[0][0] + parts[parts.length - 1][0]).toUpperCase();
        return clean.slice(0, 2).toUpperCase();
    }

    readonly property string statusMessage: {
        const parts = [];
        if (capsLockState.locked) {
            parts.push(i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Caps Lock is on"));
        }
        if (accessibilityStatus.slowKeysEnabled) {
            parts.push(i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Slow Keys are enabled"));
        }
        if (root.notification) {
            parts.push(root.notification);
        }
        return parts.join(" • ");
    }

    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Complementary

    function handleMessage(msg) {
        if (!msg) return;
        if (!root.notification) {
            root.notification = msg;
        } else if (root.notification.includes(msg)) {
            root.notificationRepeated();
        } else {
            root.notification += "\n" + msg;
        }
        lockScreenRoot.uiVisible = true;
    }

    function submitPassword() {
        if (!passwordInputVisible || !signInContainer.enabled) return;
        const pwd = passwordInput.text;
        // Move focus away briefly to avoid QTBUG-55460 on immediate unlock
        submitBtn.forceActiveFocus();
        lockScreenUi.showPassword = false;
        if (authenticator.pamTimeout) {
            lockScreenUi.pendingPassword = pwd;
            signInContainer.enabled = false;
        } else {
            authenticator.respond(pwd);
        }
    }

    // ── Plasma 6.8 PAM / Authenticator Bridge ───────────────────────────
    Connections {
        target: authenticator
        ignoreUnknownSignals: true

        function onFailed(kind) {
            if (kind !== 0) return;
            const msg = i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Unlocking failed");
            lockScreenUi.authErrorActive = true;
            lockScreenUi.handleMessage(msg);
            root.clearPassword();
            authenticator.startAuthenticating();
            notificationRemoveTimer.restart();
            rejectShake.restart();
        }

        function onSucceeded() {
            authenticator.stopAuthenticating();
            if (!lockScreenUi.expectingPrompt || authenticator.hadPrompt) {
                Qt.quit();
            } else {
                lockScreenUi.passwordlessDone = true;
            }
        }

        function onInfoMessageChanged() {
            lockScreenUi.handleMessage(authenticator.infoMessage);
        }

        function onErrorMessageChanged() {
            lockScreenUi.authErrorActive = true;
            lockScreenUi.handleMessage(authenticator.errorMessage);
            notificationRemoveTimer.restart();
        }

        function onPromptChanged() {
            lockScreenUi.handleMessage(authenticator.prompt);
        }

        function onPromptForSecretChanged() {
            lockScreenUi.showPassword = false;
            passwordInput.forceActiveFocus();
            if (lockScreenUi.showPrompt) {
                lockScreenUi.handleMessage(authenticator.promptForSecret);
            }
        }

        function onPamTimeoutChanged() {
            if (!authenticator.pamTimeout && lockScreenUi.pendingPassword.length > 0) {
                authenticator.respond(lockScreenUi.pendingPassword);
                lockScreenUi.pendingPassword = "";
                signInContainer.enabled = true;
            }
        }
    }

    Connections {
        target: root
        function onClearPassword() {
            passwordInput.forceActiveFocus();
            passwordInput.text = "";
            passwordInput.text = Qt.binding(() => PasswordSync.password);
        }
        function onNotificationRepeated() {
            rejectShake.restart();
        }
    }

    SessionManagement {
        id: sessionManagement
        onAboutToSuspend: root.clearPassword()
    }

    AccessibilityStatus {
        id: accessibilityStatus
    }

    KeyboardIndicator.KeyState {
        id: capsLockState
        key: Qt.Key_CapsLock
    }

    BatteryControlModel {
        id: batteryControl
    }

    PlasmaClock.Clock {
        id: timeSource
        trackSeconds: false
    }

    // ── Main Interactive Lock Surface ───────────────────────────────────
    MouseArea {
        id: lockScreenRoot

        property bool uiVisible: false
        property bool powerMenuOpen: false
        property real blurFactor: uiVisible ? 1.0 : 0.0
        property real pressStartY: 0
        property bool draggingCurtain: false

        readonly property bool blockFadeout: powerMenuOpen
            || passwordInput.text.length > 0
            || Keyboards.KWinVirtualKeyboard.visible
            || lockScreenUi.passwordlessDone

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: uiVisible ? Qt.ArrowCursor : Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        Behavior on blurFactor {
            NumberAnimation {
                duration: 300
                easing.type: Easing.OutCubic
            }
        }

        onPressed: mouse => {
            if (powerMenuOpen) {
                powerMenuOpen = false;
                return;
            }
            if (!uiVisible) {
                pressStartY = mouse.y;
                draggingCurtain = true;
            } else {
                fadeoutTimer.restart();
                if (lockScreenUi.passwordInputVisible && !lockScreenUi.passwordlessDone) {
                    passwordInput.forceActiveFocus();
                }
            }
        }

        onPositionChanged: mouse => {
            if (draggingCurtain && !uiVisible && (pressStartY - mouse.y) > 48) {
                draggingCurtain = false;
                uiVisible = true;
            } else if (uiVisible && !blockFadeout) {
                fadeoutTimer.restart();
            }
        }

        onReleased: {
            if (draggingCurtain && !uiVisible) {
                draggingCurtain = false;
                uiVisible = true;
            }
        }

        onUiVisibleChanged: {
            if (uiVisible) {
                if (Window.window) Window.window.requestActivate();
                authenticator.startAuthenticating();
                passwordInput.forceActiveFocus();
                if (!blockFadeout) fadeoutTimer.restart();
            } else {
                powerMenuOpen = false;
                fadeoutTimer.stop();
                authenticator.stopAuthenticating();
            }
        }

        onBlockFadeoutChanged: {
            if (blockFadeout) {
                fadeoutTimer.stop();
                if (passwordInput.text.length > 0 || Keyboards.KWinVirtualKeyboard.visible) {
                    uiVisible = true;
                }
            } else if (uiVisible) {
                fadeoutTimer.restart();
            }
        }

        // Keep PAM authenticator alive while sign-in screen is visible
        Timer {
            interval: 1000
            running: !authenticator.unlocked && lockScreenRoot.uiVisible
            repeat: true
            onTriggered: authenticator.startAuthenticating()
        }

        // Multi-monitor active screen coordination
        ScreenLocker.ActiveScreenMonitor {
            lockscreenState: ScreenLocker.LockscreenState
            window: lockScreenRoot.Window.window
            onActiveChanged: {
                if (!active) {
                    lockScreenRoot.uiVisible = false;
                }
            }
        }

        Timer {
            id: fadeoutTimer
            interval: 20000
            onTriggered: {
                if (!lockScreenRoot.blockFadeout) {
                    lockScreenUi.showPassword = false;
                    lockScreenRoot.uiVisible = false;
                }
            }
        }

        Timer {
            id: notificationRemoveTimer
            interval: 3500
            onTriggered: {
                root.notification = "";
                lockScreenUi.authErrorActive = false;
            }
        }

        // Smooth launch fade-in
        opacity: 0
        Component.onCompleted: launchAnim.start()
        NumberAnimation {
            id: launchAnim
            target: lockScreenRoot
            property: "opacity"
            from: 0
            to: 1
            duration: 320
            easing.type: Easing.OutCubic
        }

        // Keyboard wake & Escape back to curtain
        Keys.onEscapePressed: event => {
            if (powerMenuOpen) {
                powerMenuOpen = false;
                event.accepted = true;
                return;
            }
            if (uiVisible) {
                uiVisible = false;
                if (Keyboards.KWinVirtualKeyboard.visible) {
                    Keyboards.KWinVirtualKeyboard.active = false;
                }
                root.clearPassword();
                event.accepted = true;
            }
        }

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) return;
            if (!uiVisible) {
                uiVisible = true;
                // Consume Space/Enter/Return on curtain so they don't submit an empty password
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    event.accepted = true;
                    return;
                }
            }
            event.accepted = false;
        }

        // ── Lazy Blurred Wallpaper Backdrop (0 FBO VRAM while idle) ────
        Loader {
            id: blurLoader
            anchors.fill: parent
            active: !lockScreenUi.softwareRendering && lockScreenRoot.blurFactor > 0.005
            sourceComponent: Item {
                anchors.fill: parent

                ShaderEffectSource {
                    id: wallpaperSource
                    anchors.fill: parent
                    sourceItem: typeof wallpaper !== "undefined" ? wallpaper : null
                    live: true
                    hideSource: false
                    visible: false
                }

                MultiEffect {
                    anchors.fill: parent
                    source: wallpaperSource
                    autoPaddingEnabled: false
                    blurEnabled: true
                    blurMax: 64
                    blur: lockScreenRoot.blurFactor * 0.92
                    brightness: -0.08 * lockScreenRoot.blurFactor
                    saturation: 0.06 * lockScreenRoot.blurFactor
                }
            }
        }

        // Neutral dark frosted scrim (subtle top vignette on curtain, deeper frosted dim on sign-in)
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(8 / 255, 8 / 255, 8 / 255, 0.14 + 0.34 * lockScreenRoot.blurFactor)
        }

        // ── STAGE 1: Windows 11 Lock Curtain (Upper-Third Clock) ───────
        Item {
            id: curtainLayer
            anchors.fill: parent
            readonly property bool showClock: (typeof config === "undefined" || config.alwaysShowClock)
                && (typeof config === "undefined" || !config.hideClockWhenIdle || lockScreenRoot.uiVisible)
            opacity: lockScreenRoot.uiVisible ? 0.0 : 1.0
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
            }

            Column {
                id: clockColumn
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(parent.height * 0.13) - (lockScreenRoot.uiVisible ? 48 : 0)
                spacing: 4
                visible: curtainLayer.showClock

                Behavior on y {
                    NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
                }

                Text {
                    id: curtainTime
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(timeSource.dateTime, Qt.locale(), Locale.ShortFormat)
                    color: "#ffffff"
                    font.pixelSize: Math.max(64, Math.min(104, Math.round(lockScreenRoot.height * 0.115)))
                    font.weight: Font.DemiBold
                    font.letterSpacing: -2.0
                    font.features: ({ "tnum": 1 })
                    renderType: Text.NativeRendering
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.42)
                }

                Text {
                    id: curtainDate
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDate(timeSource.dateTime, "dddd, MMMM d")
                    color: Qt.rgba(1, 1, 1, 0.94)
                    font.pixelSize: Math.max(18, Math.min(26, Math.round(lockScreenRoot.height * 0.026)))
                    font.weight: Font.Medium
                    renderType: Text.NativeRendering
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.40)
                }
            }

            // Quiet bottom-right status indicators on the curtain (battery / Caps Lock)
            Row {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: 32
                anchors.bottomMargin: 28
                spacing: 14

                Row {
                    spacing: 6
                    visible: batteryControl.hasInternalBatteries
                    anchors.verticalCenter: parent.verticalCenter

                    PW.BatteryIcon {
                        width: 20
                        height: 20
                        pluggedIn: batteryControl.pluggedIn
                        hasBattery: batteryControl.hasCumulative
                        percent: batteryControl.percent
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: batteryControl.percent + "%"
                        color: "#f5f5f5"
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        style: Text.Raised
                        styleColor: Qt.rgba(0, 0, 0, 0.45)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }

        // ── STAGE 2: Windows 11 Centered Sign-In View ──────────────────
        Item {
            id: signInLayer
            anchors.fill: parent
            opacity: lockScreenRoot.uiVisible ? 1.0 : 0.0
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
            }

            // Optional NoPasswordUnlock fallback when PAM succeeds without a prompt
            Loader {
                anchors.centerIn: parent
                active: lockScreenUi.passwordlessDone
                sourceComponent: NoPasswordUnlock {
                    displayName: lockScreenUi.displayName
                }
            }

            ColumnLayout {
                id: signInContainer
                visible: !lockScreenUi.passwordlessDone
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -24
                spacing: 14
                scale: lockScreenRoot.uiVisible ? 1.0 : 0.96

                Behavior on scale {
                    NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
                }

                // ── Circular User Avatar (136×136) ─────────────────────
                Item {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 136
                    Layout.preferredHeight: 136

                    // Frosted glass circle backing
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: Qt.rgba(1, 1, 1, 0.14)
                    }

                    // Fallback monogram / person icon when no user image
                    Text {
                        anchors.centerIn: parent
                        visible: avatarImg.status !== Image.Ready && lockScreenUi.userInitials.length > 0
                        text: lockScreenUi.userInitials
                        color: "#f0f0f0"
                        font.pixelSize: 44
                        font.weight: Font.DemiBold
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 58
                        height: 58
                        source: "user-identity"
                        color: Qt.rgba(1, 1, 1, 0.82)
                        isMask: true
                        visible: avatarImg.status !== Image.Ready && lockScreenUi.userInitials.length === 0
                    }

                    // Source image + circular mask via Qt 6 MultiEffect
                    Image {
                        id: avatarImg
                        anchors.fill: parent
                        source: lockScreenUi.avatarUrl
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

                    // Subtle frosted ring border
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: "transparent"
                        border.width: 1.5
                        border.color: Qt.rgba(1, 1, 1, 0.24)
                    }
                }

                // ── User Display Name ──────────────────────────────────
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 2
                    text: lockScreenUi.displayName
                    color: "#ffffff"
                    font.pixelSize: 24
                    font.weight: Font.DemiBold
                    renderType: Text.NativeRendering
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.45)
                }

                // ── Authenticator Switcher (only if >1 PAM method) ─────
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8
                    visible: authTypeRepeater.count > 1

                    Repeater {
                        id: authTypeRepeater
                        model: ScreenLocker.AuthenticatorModel

                        delegate: Rectangle {
                            id: authPill
                            required property int type
                            required property string iconName
                            required property bool passwordField
                            required property bool expectingPrompt
                            required property string tooltip
                            required property bool showPrompt
                            required property bool functional

                            readonly property bool isCurrent: authenticator.authenticator === type

                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            radius: 8
                            opacity: functional ? 1.0 : 0.45
                            color: isCurrent
                                ? Qt.rgba(1, 1, 1, 0.20)
                                : (authPillMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(28 / 255, 28 / 255, 28 / 255, 0.65))
                            border.width: 1
                            border.color: isCurrent ? Qt.rgba(1, 1, 1, 0.36) : Qt.rgba(1, 1, 1, 0.12)

                            function selectMethod() {
                                if (!functional) return;
                                authenticator.authenticator = type;
                                root.notification = "";
                                lockScreenUi.passwordInputVisible = passwordField;
                                lockScreenUi.expectingPrompt = expectingPrompt;
                                lockScreenUi.showPrompt = showPrompt;
                            }

                            onFunctionalChanged: {
                                if (!functional) {
                                    root.notification = "";
                                    lockScreenUi.passwordInputVisible = false;
                                    lockScreenUi.handleMessage(i18ndc(
                                        "plasma_shell_org.kde.plasma.desktop",
                                        "@info:status",
                                        "This authentication method is not functioning correctly."));
                                }
                            }

                            Component.onCompleted: {
                                if (isCurrent) selectMethod();
                            }

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 18
                                height: 18
                                source: authPill.iconName
                                color: authPill.functional ? "#f5f5f5" : "#ff6b6b"
                                isMask: true
                            }

                            MouseArea {
                                id: authPillMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: authPill.functional
                                cursorShape: Qt.PointingHandCursor
                                onClicked: authPill.selectMethod()
                            }

                            QQC2.ToolTip.visible: authPillMouse.containsMouse && authPill.tooltip.length > 0
                            QQC2.ToolTip.text: authPill.tooltip
                            QQC2.ToolTip.delay: 400
                        }
                    }
                }

                // ── Win11 Frosted Password Input Box ───────────────────
                Item {
                    id: passwordShakeWrap
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 4
                    Layout.preferredWidth: 296
                    Layout.preferredHeight: 38
                    visible: lockScreenUi.passwordInputVisible

                    SequentialAnimation {
                        id: rejectShake
                        NumberAnimation { target: passwordFieldRect; property: "x"; to: -10; duration: 48; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: passwordFieldRect; property: "x"; to: 10; duration: 64; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: passwordFieldRect; property: "x"; to: -7; duration: 58; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: passwordFieldRect; property: "x"; to: 7; duration: 58; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: passwordFieldRect; property: "x"; to: -3; duration: 48; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: passwordFieldRect; property: "x"; to: 0; duration: 44; easing.type: Easing.OutQuad }
                    }

                    Rectangle {
                        id: passwordFieldRect
                        x: 0
                        y: 0
                        width: parent.width
                        height: parent.height
                        radius: 8
                        clip: true
                        color: passwordInput.activeFocus
                            ? Qt.rgba(1, 1, 1, 0.20)
                            : (passwordHover.containsMouse
                                ? Qt.rgba(1, 1, 1, 0.17)
                                : Qt.rgba(1, 1, 1, 0.13))
                        border.width: 1
                        border.color: lockScreenUi.authErrorActive
                            ? Qt.rgba(1, 0.45, 0.45, 0.75)
                            : (passwordInput.activeFocus
                                ? Qt.rgba(1, 1, 1, 0.42)
                                : Qt.rgba(1, 1, 1, 0.24))

                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        MouseArea {
                            id: passwordHover
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.NoButton
                        }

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
                                    text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:placeholder in text field", "Password")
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
                                    text: PasswordSync.password
                                    echoMode: lockScreenUi.showPassword ? TextInput.Normal : TextInput.Password
                                    passwordCharacter: "\u2022"
                                    color: "#ffffff"
                                    selectionColor: Qt.rgba(1, 1, 1, 0.30)
                                    selectedTextColor: "#ffffff"
                                    font.pixelSize: 13
                                    clip: true
                                    // Avoid idle cursor blink renders while curtain is down
                                    cursorVisible: lockScreenRoot.uiVisible && activeFocus

                                    onTextEdited: {
                                        lockScreenUi.authErrorActive = false;
                                        if (!lockScreenRoot.uiVisible && text.length > 0) {
                                            lockScreenRoot.uiVisible = true;
                                        }
                                    }

                                    onAccepted: {
                                        if (lockScreenRoot.uiVisible) {
                                            lockScreenUi.submitPassword();
                                        }
                                    }
                                }

                                Binding {
                                    target: PasswordSync
                                    property: "password"
                                    value: passwordInput.text
                                }
                            }

                            // Inline show/hide password eye button
                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                radius: 6
                                visible: passwordInput.text.length > 0
                                color: eyeMouse.pressed
                                    ? Qt.rgba(1, 1, 1, 0.24)
                                    : (eyeMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent")

                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: 15
                                    height: 15
                                    source: lockScreenUi.showPassword ? "password-show-off" : "password-show-on"
                                    color: Qt.rgba(1, 1, 1, 0.88)
                                    isMask: true
                                }

                                MouseArea {
                                    id: eyeMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        lockScreenUi.showPassword = !lockScreenUi.showPassword;
                                        passwordInput.forceActiveFocus();
                                    }
                                }
                            }

                            // Inline frosted submit arrow button
                            Rectangle {
                                id: submitBtn
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30
                                radius: 6
                                color: submitMouse.pressed
                                    ? Qt.rgba(1, 1, 1, 0.28)
                                    : (submitMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : "transparent")

                                Behavior on color { ColorAnimation { duration: 110 } }

                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: 15
                                    height: 15
                                    source: LayoutMirroring.enabled ? "go-previous-symbolic" : "go-next-symbolic"
                                    color: "#ffffff"
                                    isMask: true
                                }

                                MouseArea {
                                    id: submitMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: lockScreenUi.submitPassword()
                                }

                                Keys.onReturnPressed: lockScreenUi.submitPassword()
                                Keys.onEnterPressed: lockScreenUi.submitPassword()
                            }
                        }
                    }
                }

                // ── Biometric / Smartcard Hints ────────────────────────
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    visible: (authenticator.authenticatorTypes & ScreenLocker.Authenticator.Fingerprint) !== 0
                    text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:usagetip", "or scan your fingerprint")
                    color: Qt.rgba(1, 1, 1, 0.78)
                    font.pixelSize: 12
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    visible: (authenticator.authenticatorTypes & ScreenLocker.Authenticator.Smartcard) !== 0
                    text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:usagetip", "or insert your smartcard")
                    color: Qt.rgba(1, 1, 1, 0.78)
                    font.pixelSize: 12
                }

                // ── Status / Error / Caps Lock Feedback ────────────────
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    visible: lockScreenUi.statusMessage.length > 0
                    implicitWidth: Math.min(340, statusText.implicitWidth + 24)
                    implicitHeight: statusText.implicitHeight + 12
                    radius: 6
                    color: lockScreenUi.authErrorActive
                        ? Qt.rgba(120 / 255, 28 / 255, 28 / 255, 0.72)
                        : Qt.rgba(24 / 255, 24 / 255, 24 / 255, 0.72)
                    border.width: 1
                    border.color: lockScreenUi.authErrorActive
                        ? Qt.rgba(1, 0.48, 0.48, 0.45)
                        : Qt.rgba(1, 1, 1, 0.14)

                    Text {
                        id: statusText
                        anchors.centerIn: parent
                        width: Math.min(316, implicitWidth)
                        text: lockScreenUi.statusMessage
                        color: "#ffffff"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // ── Bottom-Right Win11 Utility Bar ─────────────────────────
            RowLayout {
                id: utilityBar
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: 28
                anchors.bottomMargin: 24
                spacing: 6

                // Battery readout (laptops only)
                RowLayout {
                    visible: batteryControl.hasInternalBatteries
                    spacing: 5
                    Layout.rightMargin: 6

                    PW.BatteryIcon {
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        pluggedIn: batteryControl.pluggedIn
                        hasBattery: batteryControl.hasCumulative
                        percent: batteryControl.percent
                    }

                    Text {
                        text: batteryControl.percent + "%"
                        color: "#f2f2f2"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }
                }

                // Keyboard layout pill (only when multiple layouts configured)
                Rectangle {
                    id: layoutBtn
                    visible: keyboardLayoutSwitcher.hasMultipleKeyboardLayouts
                    Layout.preferredHeight: 36
                    Layout.preferredWidth: Math.max(40, layoutText.implicitWidth + 20)
                    radius: 8
                    color: layoutMouse.pressed
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : (layoutMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent")

                    Behavior on color { ColorAnimation { duration: 110 } }

                    PW.KeyboardLayoutSwitcher {
                        id: keyboardLayoutSwitcher
                        anchors.fill: parent
                        acceptedButtons: Qt.NoButton
                    }

                    Text {
                        id: layoutText
                        anchors.centerIn: parent
                        text: (keyboardLayoutSwitcher.layoutNames.shortName || "").toUpperCase()
                        color: "#f5f5f5"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        id: layoutMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            fadeoutTimer.restart();
                            keyboardLayoutSwitcher.keyboardLayout.switchToNextLayout();
                        }
                    }

                    QQC2.ToolTip.visible: layoutMouse.containsMouse
                    QQC2.ToolTip.text: keyboardLayoutSwitcher.layoutNames.longName
                    QQC2.ToolTip.delay: 400
                }

                // Virtual Keyboard toggle
                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 8
                    visible: Keyboards.KWinVirtualKeyboard.available
                    color: vkbMouse.pressed
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : (vkbMouse.containsMouse || Keyboards.KWinVirtualKeyboard.visible
                            ? Qt.rgba(1, 1, 1, 0.14) : "transparent")

                    Behavior on color { ColorAnimation { duration: 110 } }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: "input-keyboard-virtual-symbolic"
                        color: "#f5f5f5"
                        isMask: true
                    }

                    MouseArea {
                        id: vkbMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (Keyboards.KWinVirtualKeyboard.visible) {
                                Keyboards.KWinVirtualKeyboard.active = false;
                            } else {
                                passwordInput.forceActiveFocus();
                                Keyboards.KWinVirtualKeyboard.forceActivate();
                            }
                        }
                    }

                    QQC2.ToolTip.visible: vkbMouse.containsMouse
                    QQC2.ToolTip.text: i18ndc("plasma_shell_org.kde.plasma.desktop", "Button to show/hide virtual keyboard", "Virtual Keyboard")
                    QQC2.ToolTip.delay: 400
                }

                // Switch User button
                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 8
                    visible: sessionManagement.canSwitchUser
                    color: switchMouse.pressed
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : (switchMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent")

                    Behavior on color { ColorAnimation { duration: 110 } }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: "system-switch-user"
                        color: "#f5f5f5"
                        isMask: true
                    }

                    MouseArea {
                        id: switchMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sessionManagement.switchUser()
                    }

                    QQC2.ToolTip.visible: switchMouse.containsMouse
                    QQC2.ToolTip.text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button", "Switch User")
                    QQC2.ToolTip.delay: 400
                }

                // Power menu trigger button
                Rectangle {
                    id: powerTrigger
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 8
                    visible: sessionManagement.canSuspend
                        || sessionManagement.canHibernate
                        || sessionManagement.canReboot
                        || sessionManagement.canShutdown
                    color: powerMouse.pressed || lockScreenRoot.powerMenuOpen
                        ? Qt.rgba(1, 1, 1, 0.20)
                        : (powerMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent")

                    Behavior on color { ColorAnimation { duration: 110 } }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: "system-shutdown-symbolic"
                        color: "#f5f5f5"
                        isMask: true
                    }

                    MouseArea {
                        id: powerMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: lockScreenRoot.powerMenuOpen = !lockScreenRoot.powerMenuOpen
                    }

                    QQC2.ToolTip.visible: powerMouse.containsMouse && !lockScreenRoot.powerMenuOpen
                    QQC2.ToolTip.text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button", "Power")
                    QQC2.ToolTip.delay: 400
                }
            }

            // ── Compact Frosted Win11 Power Popup Menu ─────────────────
            Rectangle {
                id: powerPopup
                visible: lockScreenRoot.powerMenuOpen
                anchors.right: utilityBar.right
                anchors.bottom: utilityBar.top
                anchors.bottomMargin: 8
                width: 164
                height: powerCol.implicitHeight + 12
                radius: 10
                color: Qt.rgba(30 / 255, 30 / 255, 30 / 255, 0.92)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.14)
                z: 10

                ColumnLayout {
                    id: powerCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: 6
                    spacing: 2

                    component PowerRow: Rectangle {
                        id: pRow
                        required property string label
                        required property string iconName
                        signal triggered()

                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 6
                        color: pMouse.pressed
                            ? Qt.rgba(1, 1, 1, 0.18)
                            : (pMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent")

                        Behavior on color { ColorAnimation { duration: 100 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10

                            Kirigami.Icon {
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                source: pRow.iconName
                                color: "#f3f3f3"
                                isMask: true
                            }

                            Text {
                                Layout.fillWidth: true
                                text: pRow.label
                                color: "#f3f3f3"
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: pMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                lockScreenRoot.powerMenuOpen = false;
                                pRow.triggered();
                            }
                        }
                    }

                    PowerRow {
                        visible: sessionManagement.canSuspend
                        label: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button", "Sleep")
                        iconName: "system-suspend-symbolic"
                        onTriggered: sessionManagement.suspend()
                    }

                    PowerRow {
                        visible: sessionManagement.canHibernate
                        label: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button", "Hibernate")
                        iconName: "system-suspend-hibernate-symbolic"
                        onTriggered: sessionManagement.hibernate()
                    }

                    PowerRow {
                        visible: sessionManagement.canReboot
                        label: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button", "Restart")
                        iconName: "system-reboot-symbolic"
                        onTriggered: sessionManagement.requestReboot(SessionManagement.Skip)
                    }

                    PowerRow {
                        visible: sessionManagement.canShutdown
                        label: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button", "Shut down")
                        iconName: "system-shutdown-symbolic"
                        onTriggered: sessionManagement.requestShutdown(SessionManagement.Skip)
                    }
                }
            }
        }

        // ── Frosted Media Pill (shown when media is playing) ───────────
        Loader {
            id: mediaLoader
            active: typeof config === "undefined" || config.showMediaControls
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: lockScreenRoot.uiVisible ? 84 : 44
            source: "MediaControls.qml"

            Behavior on anchors.bottomMargin {
                NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
            }

            Connections {
                target: mediaLoader.item
                function onInteracted() {
                    fadeoutTimer.restart();
                }
            }
        }

        // ── Volume / Brightness OSD while locked ───────────────────────
        Loader {
            z: 20
            active: root.viewVisible
            source: "LockOsd.qml"
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 28
            }
        }
    }
}
