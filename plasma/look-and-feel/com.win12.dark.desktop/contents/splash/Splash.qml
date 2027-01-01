import QtQuick

Rectangle {
    id: root
    color: "#141414"

    property int stage

    Column {
        anchors.centerIn: parent
        spacing: 28

        // Theme logo (same artwork as the taskbar Start button)
        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            source: "images/logo.svg"
            width: 64
            height: 64
            sourceSize.width: 128
            sourceSize.height: 128
            fillMode: Image.PreserveAspectFit
            smooth: true
        }

        // Smooth Win11 frosted-white indeterminate ring
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 34
            height: 34

            Canvas {
                id: ring
                anchors.fill: parent
                renderStrategy: Canvas.Cooperative
                onPaint: {
                    var ctx = getContext("2d");
                    ctx.reset();
                    ctx.lineWidth = 2.5;
                    ctx.lineCap = "round";
                    ctx.strokeStyle = "#f3f3f3";
                    ctx.beginPath();
                    ctx.arc(width / 2, height / 2, 13, 0, Math.PI * 1.15);
                    ctx.stroke();
                }

                RotationAnimator on rotation {
                    from: 0
                    to: 360
                    duration: 900
                    loops: Animation.Infinite
                    running: true
                }
            }
        }
    }
}
