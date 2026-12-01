pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import "../NiriParallax" as Plugin

TestCase {
    id: suite

    name: "OverviewTransform"
    when: windowShown
    width: 400
    height: 240
    visible: true

    Component {
        id: sceneComponent

        Item {
            id: scene

            width: 320
            height: 180
            clip: true
            property alias content: pixels
            property real originalShift: 3

            Item {
                id: pixels

                anchors.fill: parent
                transform: Translate { x: scene.originalShift }

                Rectangle {
                    anchors.fill: parent
                    color: "red"
                }
                Rectangle {
                    width: parent.width / 2
                    height: parent.height
                    x: width
                    color: "blue"
                }
            }
        }
    }

    Component {
        id: motionComponent

        Plugin.OverviewTransform {}
    }

    function init() {
        failOnWarning(/ReferenceError|TypeError|Binding loop|Unable to assign|Cannot assign/);
    }

    function makeScene() {
        const scene = createTemporaryObject(sceneComponent, suite);
        verify(scene);
        return scene;
    }

    function makeMotion(scene, properties = {}) {
        const motion = createTemporaryObject(motionComponent, scene,
            Object.assign({ contentItem: scene.content, updating: true }, properties));
        verify(motion);
        tryCompare(motion, "_synchronized", motion.updating);
        return motion;
    }

    function test_appendAndDestroyPreserveExistingTransformAndBinding() {
        const scene = makeScene();
        const original = scene.content.transform[0];
        const motion = makeMotion(scene);
        compare(scene.content.transform.length, 2);
        compare(scene.content.transform[0], original);
        scene.originalShift = 17;
        compare(original.x, 17);
        motion.destroy();
        tryVerify(() => scene.content.transform.length === 1);
        compare(scene.content.transform[0], original);
        scene.originalShift = 23;
        compare(original.x, 23);
        compare(scene.content.mapToItem(scene, 0, 0).x, 23);
    }

    function test_progressCornersCoverViewport_data() {
        return [
            { tag: "top-left", horizontal: 0, vertical: 0 },
            { tag: "top-right", horizontal: 1, vertical: 0 },
            { tag: "bottom-left", horizontal: 0, vertical: 1 },
            { tag: "bottom-right", horizontal: 1, vertical: 1 },
            { tag: "center", horizontal: 0.5, vertical: 0.5 }
        ];
    }

    function test_progressCornersCoverViewport(row) {
        const scene = makeScene();
        scene.originalShift = 0;
        const motion = makeMotion(scene, {
            horizontalTarget: row.horizontal,
            verticalTarget: row.vertical
        });
        const topLeft = scene.content.mapToItem(scene, 0, 0);
        const bottomRight = scene.content.mapToItem(scene, scene.width, scene.height);
        verify(topLeft.x <= 0.001);
        verify(topLeft.y <= 0.001);
        verify(bottomRight.x >= scene.width - 0.001);
        verify(bottomRight.y >= scene.height - 0.001);
        fuzzyCompare(bottomRight.x - topLeft.x, scene.width * 1.12, 0.001);
        fuzzyCompare(bottomRight.y - topLeft.y, scene.height * 1.12, 0.001);
        verify(waitForRendering(scene));
        const pixels = grabImage(scene);
        for (const corner of [[0, 0], [319, 0], [0, 179], [319, 179]])
            compare(pixels.alpha(corner[0], corner[1]), 255);
        compare(motion.animating, false);
    }

    function test_sizeChangeUsesLogicalDimensions() {
        const scene = makeScene();
        scene.originalShift = 0;
        const motion = makeMotion(scene, {
            horizontalTarget: 1,
            verticalTarget: 0.5
        });
        for (const dimensions of [[160, 90], [300, 200], [200, 300]]) {
            scene.width = dimensions[0];
            scene.height = dimensions[1];
            const topLeft = scene.content.mapToItem(scene, 0, 0);
            fuzzyCompare(topLeft.x, -scene.width * 0.12, 0.001);
            fuzzyCompare(topLeft.y, -scene.height * 0.06, 0.001);
            compare(motion.animating, false);
        }
    }

    function test_pauseStopsAnimationAndResumeSynchronizesWithoutReplay() {
        const scene = makeScene();
        const motion = makeMotion(scene, { horizontalTarget: 0, verticalTarget: 0 });
        motion.horizontalTarget = 1;
        motion.verticalTarget = 1;
        tryCompare(motion, "animating", true);
        tryVerify(() => motion.horizontalProgress > 0 && motion.horizontalProgress < 1);
        motion.updating = false;
        compare(motion.animating, false);
        const horizontal = motion.horizontalProgress;
        const vertical = motion.verticalProgress;
        motion.horizontalTarget = 0.25;
        motion.verticalTarget = 0.75;
        wait(400);
        compare(motion.horizontalProgress, horizontal);
        compare(motion.verticalProgress, vertical);
        motion.updating = true;
        tryCompare(motion, "horizontalProgress", 0.25);
        compare(motion.verticalProgress, 0.75);
        compare(motion.animating, false);
        motion.horizontalTarget = 0.9;
        tryCompare(motion, "animating", true);
        tryCompare(motion, "horizontalProgress", 0.9);
        tryCompare(motion, "animating", false);
    }

    function test_rapidTargetsFinishAtLatestPosition() {
        const scene = makeScene();
        const motion = makeMotion(scene, { horizontalTarget: 0, verticalTarget: 0 });
        motion.horizontalTarget = 1;
        motion.verticalTarget = 1;
        tryCompare(motion, "animating", true);
        motion.horizontalTarget = 0.3;
        motion.verticalTarget = 0.6;
        tryCompare(motion, "horizontalProgress", 0.3);
        tryCompare(motion, "verticalProgress", 0.6);
        tryCompare(motion, "animating", false);
    }

    function test_returnToDefaultAfterInitialSyncAndResume() {
        const scene = makeScene();
        const motion = makeMotion(scene, { horizontalTarget: 0, verticalTarget: 1 });
        motion.horizontalTarget = 0.5;
        motion.verticalTarget = 0.5;
        tryCompare(motion, "horizontalProgress", 0.5);
        tryCompare(motion, "verticalProgress", 0.5);
        motion.updating = false;
        motion.horizontalTarget = 1;
        motion.verticalTarget = 0;
        motion.updating = true;
        tryCompare(motion, "horizontalProgress", 1);
        compare(motion.verticalProgress, 0);
        motion.horizontalTarget = 0.5;
        motion.verticalTarget = 0.5;
        tryCompare(motion, "horizontalProgress", 0.5);
        tryCompare(motion, "verticalProgress", 0.5);
    }

    function test_pausedCreationDoesNotAnimateOrTrackTargets() {
        const scene = makeScene();
        const motion = makeMotion(scene, {
            updating: false,
            horizontalTarget: 0,
            verticalTarget: 1
        });
        compare(motion.horizontalProgress, 0.5);
        compare(motion.verticalProgress, 0.5);
        motion.horizontalTarget = 1;
        motion.verticalTarget = 0;
        wait(0);
        compare(motion.animating, false);
        compare(motion.horizontalProgress, 0.5);
        compare(motion.verticalProgress, 0.5);
        motion.updating = true;
        tryCompare(motion, "horizontalProgress", 1);
        compare(motion.verticalProgress, 0);
        compare(motion.animating, false);
    }

    function test_targetsClampToCoveredArea_data() {
        return [
            { tag: "negative", value: -10, expected: 0 },
            { tag: "large", value: 10, expected: 1 },
            { tag: "nan", value: NaN, expected: 0.5 },
            { tag: "infinity", value: Infinity, expected: 0.5 }
        ];
    }

    function test_targetsClampToCoveredArea(row) {
        const scene = makeScene();
        const motion = makeMotion(scene, {
            horizontalTarget: row.value,
            verticalTarget: row.value
        });
        compare(motion.horizontalProgress, row.expected);
        compare(motion.verticalProgress, row.expected);
    }
}
