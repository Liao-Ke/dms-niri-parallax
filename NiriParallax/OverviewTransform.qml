pragma ComponentBehavior: Bound

import QtQuick
import "Parallax.js" as Parallax

Matrix4x4 {
    id: motion

    required property Item contentItem
    property bool updating: false
    property real horizontalTarget: Parallax.centerProgress
    property real verticalTarget: Parallax.centerProgress
    property real horizontalProgress: Parallax.centerProgress
    property real verticalProgress: Parallax.centerProgress
    readonly property bool animating: horizontalAnimation.running || verticalAnimation.running
    property bool _synchronized: false

    matrix: Qt.matrix4x4(
        Parallax.overscan, 0, 0, -contentItem.width * (Parallax.overscan - 1) * horizontalProgress,
        0, Parallax.overscan, 0, -contentItem.height * (Parallax.overscan - 1) * verticalProgress,
        0, 0, 1, 0,
        0, 0, 0, 1)

    onUpdatingChanged: {
        if (!updating) {
            horizontalAnimation.stop();
            verticalAnimation.stop();
            _synchronized = false;
        } else {
            Qt.callLater(motion._synchronize);
        }
    }
    onHorizontalTargetChanged: {
        if (updating)
            Qt.callLater(motion._synchronize);
    }
    onVerticalTargetChanged: {
        if (updating)
            Qt.callLater(motion._synchronize);
    }
    Component.onCompleted: {
        contentItem.transform.push(motion);
        Qt.callLater(motion._synchronize);
    }

    function _synchronize(): void {
        if (!motion.updating)
            return;

        const horizontal = Number.isFinite(horizontalTarget)
            ? Math.max(0, Math.min(horizontalTarget, 1)) : Parallax.centerProgress;
        const vertical = Number.isFinite(verticalTarget)
            ? Math.max(0, Math.min(verticalTarget, 1)) : Parallax.centerProgress;
        if (!motion._synchronized) {
            horizontalAnimation.to = horizontal;
            verticalAnimation.to = vertical;
            motion.horizontalProgress = horizontal;
            motion.verticalProgress = vertical;
            motion._synchronized = true;
            return;
        }

        if (horizontalAnimation.to !== horizontal) {
            horizontalAnimation.stop();
            horizontalAnimation.to = horizontal;
            if (motion.horizontalProgress !== horizontal)
                horizontalAnimation.start();
        }
        if (verticalAnimation.to !== vertical) {
            verticalAnimation.stop();
            verticalAnimation.to = vertical;
            if (motion.verticalProgress !== vertical)
                verticalAnimation.start();
        }
    }

    property NumberAnimation horizontalAnimation: NumberAnimation {
        target: motion
        property: "horizontalProgress"
        to: Parallax.centerProgress
        duration: 350
        easing.type: Easing.OutCubic
    }

    property NumberAnimation verticalAnimation: NumberAnimation {
        target: motion
        property: "verticalProgress"
        to: Parallax.centerProgress
        duration: 350
        easing.type: Easing.OutCubic
    }
}
