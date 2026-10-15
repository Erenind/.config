import QtQuick
import Quickshell
import Quickshell.Hyprland
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Wayland

Item {
    id: root

    Colors { id: wal }

    readonly property int resolusion_width: 1920
    readonly property int resolusion_height: 1080
    readonly property real scaling: 0.173
    readonly property int gap: 10

    // 每个面板显示几个工作区，以及左右面板各自起始的工作区 id
    readonly property int workspacePerPanel: 5
    readonly property int leftFirstWorkspace: 1
    readonly property int rightFirstWorkspace: 6

    readonly property real workspaceWidth: resolusion_width * scaling
    readonly property real workspaceHeight: resolusion_height * scaling

    // 出现动画参数
    readonly property int slideDuration: 420        // 单个工作区滑入耗时
    readonly property int staggerMs: 60             // 上下相邻两行之间的错开时间
    readonly property real slideDistance: workspaceWidth + gap  // 起始位置完全在屏幕外

    // 退出动画参数
    readonly property int exitDuration: 300         // 单个工作区滑出耗时
    readonly property int exitStaggerMs: 40         // 退出时相邻两行的错开时间
    readonly property bool exitReverseOrder: true   // 退出时从下往上依次滑出
    readonly property int hideSlack: 60             // 退出动画播完到真正隐藏窗口的余量

    // 按工作区 id 查找，还没创建的返回 null（面板里留空）
    function workspaceById(id) {
        const values = Hyprland.workspaces.values
        for (let i = 0; i < values.length; i++) {
            if (values[i].id === id)
                return values[i]
        }
        return null
    }

    function hidePanels() {
        panel_left.hide()
        panel_right.hide()
    }

    // 一个工作区总览面板；左右两侧各放一个，右侧的 mirrored 为 true
    component WorkspacePanel: PanelWindow {
        id: panel

        required property int firstWorkspaceId
        // 右侧面板为 true：窗口的 x 坐标左右镜像，面板贴右上角
        property bool mirrored: false
        // 是否在显示时抢占键盘焦点；两个面板只让其中一个抓，避免互相争抢
        property bool capturesKeyboard: false
        // 出现动画开关：true 时各行从上到下依次滑入
        property bool revealed: false

        // 退出动画总共需要的时间，播完再真正隐藏窗口，
        // 否则面板一隐藏 Wayland 表面就没了，动画会被直接掐掉
        readonly property int exitTotalMs: root.exitDuration
                                           + (root.workspacePerPanel - 1) * root.exitStaggerMs
                                           + root.hideSlack

        function show() {
            hideTimer.stop()
            visible = true
            revealed = true
        }

        function hide() {
            if (!visible) {
                revealed = false
                return
            }
            revealed = false
            hideTimer.restart()
        }

        Timer {
            id: hideTimer
            interval: panel.exitTotalMs
            onTriggered: panel.visible = false
        }

        visible: false
        color: "transparent"

        focusable: panel.capturesKeyboard
        WlrLayershell.keyboardFocus: panel.capturesKeyboard ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        anchors {
            top: true
            left: !panel.mirrored
            right: panel.mirrored
        }

        margins {
            top: root.gap
            // 贴住屏幕左右边缘，多出来的 gap 留在窗口外侧，
            // 这样行滑入时是被屏幕边缘裁切，像是从两侧滑进来
            left: 0
            right: 0
        }

        // 面板尺寸等于内容再加上屏幕边缘那一段 gap，留白交给内容的 x 偏移
        implicitWidth: root.workspaceWidth + root.gap
        implicitHeight: root.workspaceHeight * root.workspacePerPanel + (root.workspacePerPanel - 1) * root.gap

        // 接收键盘输入用，ESC 收起
        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: root.hidePanels()
        }

        ColumnLayout {
            // 让内容相对窗口向内侧偏移 gap，窗口最外侧那一条就被屏幕边缘裁掉
            x: root.gap
            spacing: root.gap

            Repeater {
                model: root.workspacePerPanel

                Rectangle {
                    id: workspace_rect
                    required property int index

                    // 出现动画进度：0 = 停在屏幕外，1 = 完全就位
                    property real entrance: 0

                    // 左侧面板从左边滑入，镜像的右侧面板从右边滑入
                    transform: Translate {
                        x: (1 - workspace_rect.entrance) * root.slideDistance * (panel.mirrored ? 1 : -1)
                    }
                    opacity: workspace_rect.entrance

                    // 面板显示时，每行按 index 依次延迟启动滑入
                    SequentialAnimation {
                        id: entranceAnim

                        PauseAnimation { duration: workspace_rect.index * root.staggerMs }

                        NumberAnimation {
                            target: workspace_rect
                            property: "entrance"
                            from: 0
                            to: 1
                            duration: root.slideDuration
                            easing.type: Easing.OutCubic
                        }
                    }

                    // 面板收起时反向滑出，默认从下往上一行行退场
                    SequentialAnimation {
                        id: exitAnim

                        PauseAnimation {
                            duration: (root.exitReverseOrder
                                       ? root.workspacePerPanel - 1 - workspace_rect.index
                                       : workspace_rect.index) * root.exitStaggerMs
                        }

                        // 不写 from，动画中途被打断也能从当前进度接着滑出
                        NumberAnimation {
                            target: workspace_rect
                            property: "entrance"
                            to: 0
                            duration: root.exitDuration
                            easing.type: Easing.InCubic
                        }
                    }

                    Connections {
                        target: panel

                        function onRevealedChanged() {
                            if (panel.revealed) {
                                exitAnim.stop()
                                // 先复位再重启，避免上一轮的残值让行直接闪现在位
                                workspace_rect.entrance = 0
                                entranceAnim.restart()
                            } else {
                                entranceAnim.stop()
                                if (panel.visible)
                                    exitAnim.restart()
                                else {
                                    exitAnim.stop()
                                    workspace_rect.entrance = 0
                                }
                            }
                        }
                    }

                    // 万一面板内容是在显示之后才创建的，这里补一次启动
                    Component.onCompleted: {
                        if (panel.visible && panel.revealed)
                            entranceAnim.restart()
                    }

                    readonly property int workspaceId: panel.firstWorkspaceId + workspace_rect.index
                    readonly property var workspace: root.workspaceById(workspace_rect.workspaceId)

                    implicitWidth: root.workspaceWidth
                    implicitHeight: root.workspaceHeight
                    color: wal.background
                    radius: 10

                    Repeater {
                        model: workspace_rect.workspace ? workspace_rect.workspace.toplevels.values.length : 0

                        Rectangle {
                            id: tile
                            required property int index

                            // 该工作区里对应的窗口（不存在时为 null）
                            readonly property var toplevel: {
                                const ws = workspace_rect.workspace
                                if (!ws) return null
                                const tl = ws.toplevels.values[index]
                                return tl ? tl : null
                            }

                            // 窗口的 IPC 数据
                            readonly property var ipc: tile.toplevel ? tile.toplevel.lastIpcObject : null

                            // 用于匹配图标与桌面条目的窗口标识（优先 initialClass，而不是直接显示 class）
                            readonly property string appId: tile.ipc ? (tile.ipc.initialClass || tile.ipc.class || "") : ""

                            // 匹配到的 .desktop 桌面条目，匹配不到时为 null
                            readonly property var desktopEntry: tile.appId !== "" ? DesktopEntries.heuristicLookup(tile.appId) : null

                            // 方块中间的图标路径
                            readonly property string iconSource: {
                                const iconName = tile.desktopEntry && tile.desktopEntry.icon !== "" ? tile.desktopEntry.icon : tile.appId
                                if (iconName === "") return ""
                                return Quickshell.iconPath(iconName, true)
                            }

                            // 图标下方的应用名（桌面条目的正式名称，找不到时回退窗口标题）
                            readonly property string appName: {
                                if (tile.desktopEntry && tile.desktopEntry.name !== "") return tile.desktopEntry.name
                                return tile.toplevel ? tile.toplevel.title : ""
                            }

                            readonly property real iconSize: Math.max(12, Math.min(tile.height * 0.4, 64))
                            readonly property real labelSize: Math.max(9, Math.min(tile.height * 0.12, 15))

                            implicitWidth: tile.ipc ? tile.ipc.size[0] * root.scaling : 0
                            implicitHeight: tile.ipc ? tile.ipc.size[1] * root.scaling : 0
                            x: tile.ipc ? (panel.mirrored ? root.resolusion_width - tile.ipc.at[0] - tile.ipc.size[0] : tile.ipc.at[0]) * root.scaling : 0
                            y: tile.ipc ? tile.ipc.at[1] * root.scaling : 0
                            radius: 8
                            color: wal.foreground

                            ColumnLayout {
                                anchors.centerIn: parent
                                width: Math.max(0, tile.width * 0.9)
                                spacing: 4

                                IconImage {
                                    Layout.alignment: Qt.AlignHCenter
                                    visible: tile.iconSource !== ""
                                    implicitSize: tile.iconSize
                                    source: tile.iconSource
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: tile.appName
                                    color: wal.background
                                    font.pixelSize: tile.labelSize
                                    font.bold: true
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    WorkspacePanel {
        id: panel_left
        firstWorkspaceId: root.leftFirstWorkspace
        mirrored: false
        capturesKeyboard: true
    }

    WorkspacePanel {
        id: panel_right
        firstWorkspaceId: root.rightFirstWorkspace
        mirrored: true
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        onTriggered: {
            Hyprland.refreshToplevels()
        }
    }

    IpcHandler {
        target: "workspace_view"

        // hyprland 绑定触发（Super + B）显示，ESC 或再按一次收起
        function workspace_view():void {
            // 用 revealed 而不是 visible 判断开关：
            // 退出动画期间窗口还是 visible 的，用 visible 判断会连按两次都变成收起
            const shown = !panel_left.revealed
            if (shown) {
                panel_left.show()
                panel_right.show()
            } else {
                panel_left.hide()
                panel_right.hide()
            }
        }
    }
}
