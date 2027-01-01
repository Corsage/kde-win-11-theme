import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: configRoot

    property alias cfg_use24Hour: use24Check.checked
    property alias cfg_showSeconds: showSecCheck.checked
    property alias cfg_dateFormat: dateFormatField.text

    Kirigami.FormLayout {
        anchors.fill: parent

        QQC2.CheckBox {
            id: use24Check
            text: i18n("Use 24-hour clock")
        }

        QQC2.CheckBox {
            id: showSecCheck
            text: i18n("Show seconds on taskbar")
        }

        QQC2.TextField {
            id: dateFormatField
            Kirigami.FormData.label: i18n("Date format:")
            placeholderText: "ddd, MMMM d"
        }
    }
}
