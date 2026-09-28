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

    // 电量低于等于该值时自动弹出
    property int lowThreshold: 20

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

    // 整屏覆盖的警告层，抓键盘焦点才能收到 ESC
    focusable: true
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // 电量掉到阈值以下自动弹出（capacity 只在数值真正变化时才会通知）
    Connections {
        target: battery
        function onCapacityChanged() {
            if (battery.capacity <= root.lowThreshold)
                root.visible = true
        }
    }

    Rectangle {
        id:background
        anchors.fill:parent
        radius:20
        color:wal.background
        opacity:0.5
    }

    // 键盘焦点，ESC 关闭
    Item {
        anchors.fill:parent
        focus:true
        Keys.onEscapePressed: root.visible = false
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
