import QtQuick

// 测试媒体容器的状态与寿命，实际解码由独立的运行时测试覆盖。
Item {
    property url source: ""
    property bool shouldPlay: false
    property bool advanceOnEnd: false
    property bool frameReady: false
    property string errorString: ""
    readonly property bool playing: shouldPlay
    signal ended()
}
