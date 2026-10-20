import QtQuick
import Quickshell
import Quickshell.Io
// import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Wayland

PanelWindow {
    id:root
    visible:false
    Colors {id:wal}
    BatteryInfo { id: battery }

    // 放电时只在跨过这些阈值时各弹一次（从高到低写）
    property var warnThresholds: [20, 10]
    // 已经弹过的阈值；电量充回最高阈值以上后自动复位，下次放电可以再提醒
    property var firedThresholds: []

    // 把已经弹过的阈值清空，只在真正充回阈值之上时才复位
    function _resetIfCharged(capacity) {
        let highest = 0
        for (let i = 0; i < warnThresholds.length; i++)
            highest = Math.max(highest, warnThresholds[i])
        if (capacity > highest && firedThresholds.length > 0)
            firedThresholds = []
    }

    // 容量变化时检查是否跨过了还没提醒过的阈值
    function _checkThresholds() {
        const capacity = battery.capacity
        root._resetIfCharged(capacity)

        const fired = firedThresholds.slice()
        let hit = false
        for (let i = 0; i < warnThresholds.length; i++) {
            const threshold = warnThresholds[i]
            if (capacity <= threshold && fired.indexOf(threshold) === -1) {
                fired.push(threshold)
                hit = true
            }
        }

        if (hit) {
            firedThresholds = fired
            root.visible = true
        }
    }

    anchors {
        top:true
        right:true
        bottom:true 
        left:true 
    }
    margins {
        left: 20
        right:20
        top:20
        bottom:20
    }
    color:"transparent"

    // 整屏覆盖的警告层，抓键盘焦点才能收到 ESC 和空格
    focusable: true
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // 电量掉到 20 / 10 时各弹一次，之后继续掉到更低也不会反复弹
    Connections {
        target: battery
        function onCapacityChanged() {
            root._checkThresholds()
        }
    }

    Rectangle {
        id:background
        anchors.fill:parent
        radius:20
        color:wal.background
        opacity:0.5
    }

    // 键盘焦点，ESC 或空格关闭
    Item {
        anchors.fill:parent
        focus:true
        Keys.onEscapePressed: root.visible = false
        Keys.onSpacePressed: root.visible = false
    }

    // 警告图标 + 当前电量 + 关闭按钮；放在半透明背景外面，否则会被一起压暗
    ColumnLayout {
        anchors.centerIn:parent
        spacing:16

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: "󰂃"
            font.family: "JetBrainsMono Nerd Font Mono"
            font.pixelSize: 160
            color: wal.color4
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: `当前电量 ${battery.capacity}%`
            font.family: "Noto Sans CJK SC"
            font.pixelSize: 42
            font.bold: true
            color: wal.foreground
        }

        Rectangle {
            id: closeButton
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 16
            implicitWidth: 220
            implicitHeight: 56
            radius: 12
            color: wal.color4

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: "white"
                opacity: closeArea.containsMouse ? 0.15 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }

            Text {
                anchors.centerIn: parent
                text: "关闭"
                color: wal.color0
                font.family: "Noto Sans CJK SC"
                font.pixelSize: 22
                font.bold: true
            }

            MouseArea {
                id: closeArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.visible = false
            }
        }
    }
    // MultiEffect {
    //     source:background
    //     anchors.fill:background
    //     blurEnabled:true
    //     blur:0.8
    //     blurMax:64
    // }
    
    IpcHandler {
        target: "lowbattery_warn"
        function visible(): void {
            root.visible = !root.visible;
        }
    }
}
