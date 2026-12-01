import QtQuick
import QtTest
import "../NiriParallax/Parallax.js" as Parallax

TestCase {
    name: "Parallax"

    function workspace(id, output, activeWindowId, isActive = true) {
        return { id: id, output: output, active_window_id: activeWindowId, is_active: isActive };
    }

    function tile(id, workspaceId, column, row = 1) {
        return {
            id: id,
            workspace_id: workspaceId,
            is_floating: false,
            layout: { pos_in_scrolling_layout: [column, row] }
        };
    }

    function test_externalMode() {
        verify(Parallax.externalMode({ wallpaper: [] }));
        verify(!Parallax.externalMode({ wallpaper: ["all"] }));
        verify(!Parallax.externalMode({ wallpaper: ["DP-1"] }));
        verify(!Parallax.externalMode({ wallpaper: "" }));
        verify(!Parallax.externalMode({}));
    }

    function test_imageRequest() {
        const url = "file:///tmp/%E5%A3%81%E7%BA%B8%20%23%25%3F.png";
        compare(Parallax.imageRequest("/tmp/壁纸 #%?.png", "Fill").url, url);
        compare(Parallax.imageRequest(url, "Fill").url, url);
    }

    function test_unsupportedRequest_data() {
        return [
            { tag: "material", path: "", mode: "Fill" },
            { tag: "color", path: "#000000", mode: "Fill" },
            { tag: "relative", path: "photo.png", mode: "Fill" },
            { tag: "http", path: "https://example.com/photo.png", mode: "Fill" },
            { tag: "remote-file", path: "file://server/photo.png", mode: "Fill" },
            { tag: "extra-slash", path: "file:////server/photo.png", mode: "Fill" },
            { tag: "raw-fragment", path: "file:///tmp/photo.png#fragment", mode: "Fill" },
            { tag: "invalid-escape", path: "file:///tmp/%.png", mode: "Fill" },
            { tag: "embedded-null", path: "file:///tmp/%00.png", mode: "Fill" },
            { tag: "scrolling", path: "/tmp/photo.png", mode: "Scrolling" }
        ];
    }

    function test_unsupportedRequest(row) {
        const request = Parallax.imageRequest(row.path, row.mode);
        verify(request.error);
        compare(request.url, undefined);
    }

    function test_videoSourceIsRejectedBeforeDecode() {
        const request = Parallax.imageRequest("/tmp/video.mp4", "Fill", true);
        compare(request.error, "不支持视频壁纸");
        compare(request.url, undefined);
    }

    function test_localVideoPathUsesSameValidation() {
        compare(Parallax.localFileRequest("/tmp/视频 #%.mp4", "Fill").url,
            "file:///tmp/%E8%A7%86%E9%A2%91%20%23%25.mp4");
        for (const row of test_unsupportedRequest_data())
            verify(Parallax.localFileRequest(row.path, row.mode).error, row.tag);
    }

    function test_preflightRequiresEveryCurrentOutput() {
        const primary = { name: "DP-1" };
        const secondary = { name: "DP-2" };
        const first = { modelData: primary, preflightReady: true };
        const second = { modelData: secondary, preflightReady: false };
        const outputs = [primary, secondary];

        verify(!Parallax.checkPreflight([], []).allReady);
        const missing = Parallax.checkPreflight(outputs, { 0: first, length: 1 });
        verify(!missing.allReady);
        verify(missing.problems[0].startsWith("DP-2："));

        const pending = Parallax.checkPreflight(outputs, [first, second]);
        verify(!pending.allReady);
        compare(pending.problems.length, 0);

        second.preflightError = "图片无法读取或解码";
        const failed = Parallax.checkPreflight(outputs, [first, second]);
        verify(!failed.allReady);
        compare(failed.problems, ["DP-2：图片无法读取或解码"]);

        second.preflightReady = true;
        second.preflightError = "";
        verify(Parallax.checkPreflight(outputs, [first, second]).allReady);
        verify(Parallax.checkPreflight([primary], [first, second]).allReady);
    }

    function test_progressUsesEachOutputsActiveWindowAndDistinctColumns() {
        const windows = [
            tile(21, 20, 3), tile(11, 10, 5), tile(13, 10, 1), tile(12, 10, 5, 2),
            tile(22, 20, 7), tile(31, 30, 1)
        ];
        const workspaces = [
            workspace(10, "DP-1", 11), workspace(20, "DP-2", 21),
            workspace(30, "DP-2", 31, false)
        ];
        const history = new Map();
        let progress = Parallax.progressByOutput(workspaces, windows, history);
        compare(progress.get("DP-1"), 0.2);
        compare(progress.get("DP-2"), 0);

        workspaces[0].active_window_id = 12;
        workspaces[1].active_window_id = 22;
        progress = Parallax.progressByOutput(workspaces, windows, history);
        compare(progress.get("DP-1"), 0.2);
        compare(progress.get("DP-2"), 0.2);
    }

    function test_progressSaturatesAtSixthColumn() {
        const windows = Array.from({ length: 7 },
            (unused, index) => tile(index + 10, 1, index * 2 + 1));
        const history = new Map();
        compare(Parallax.progressByOutput([workspace(1, "DP-1", 14)], windows, history).get("DP-1"), 0.8);
        compare(Parallax.progressByOutput([workspace(1, "DP-1", 15)], windows, history).get("DP-1"), 1);
        compare(Parallax.progressByOutput([workspace(1, "DP-1", 16)], windows, history).get("DP-1"), 1);
    }

    function test_floatKeepsLastTiledColumnAndUsesNearestWhenRemoved() {
        const floating = { id: 14, workspace_id: 10, is_floating: true };
        const windows = [tile(11, 10, 1), tile(12, 10, 5), tile(13, 10, 7), floating];
        const history = new Map();
        const workspaces = [workspace(10, "DP-1", 14)];
        compare(Parallax.progressByOutput(workspaces, windows, history).get("DP-1"), 0);

        workspaces[0].active_window_id = 12;
        Parallax.progressByOutput(workspaces, windows, history);
        workspaces[0].active_window_id = 14;
        compare(Parallax.progressByOutput(workspaces, windows, history).get("DP-1"), 0.2);

        windows.splice(1, 1);
        compare(Parallax.progressByOutput(workspaces, windows, history).get("DP-1"), 0.2);
    }

    function test_historySurvivesWorkspaceSwitchButNotRemoval() {
        const history = new Map();
        const windows = [tile(11, 10, 1), tile(12, 10, 2)];
        Parallax.progressByOutput([workspace(10, "DP-1", 12)], windows, history);

        const switched = [workspace(10, "DP-1", null, false), workspace(20, "DP-1", null)];
        compare(Parallax.progressByOutput(switched, windows, history).get("DP-1"), 0.5);
        compare(Parallax.progressByOutput([workspace(10, "DP-1", null)], windows, history).get("DP-1"), 0.2);

        Parallax.progressByOutput([], [], history);
        compare(history.size, 0);
    }

    function test_removalClearsConsecutiveWorkspaceHistories() {
        const history = new Map([[10, 1], [20, 5], [30, 9]]);
        const scrolls = new Map([
            [10, { revision: 1, progress: 0 }],
            [20, { revision: 2, progress: 0.2 }],
            [30, { revision: 3, progress: 0.4 }]
        ]);
        Parallax.progressByOutput([], [], history, scrolls);
        compare(history.size, 0);
        compare(scrolls.size, 0);
    }

    function test_emptyAndInvalidLayoutCentersImage() {
        const workspaces = [workspace(10, "DP-1", 11)];
        const windows = [tile(11, 10, undefined), tile(12, 10, 0), tile(13, 10, 1.5)];
        compare(Parallax.progressByOutput(workspaces, windows, new Map()).get("DP-1"), 0.5);
        compare(Parallax.centerProgress, 0.5);
    }

    function test_coverScale_data() {
        return [
            { tag: "normal", width: 1600, height: 900, expectedScale: 1.12 },
            { tag: "portrait", width: 800, height: 1600, expectedScale: 2.24 },
            { tag: "panorama", width: 3200, height: 900, expectedScale: 1 },
            { tag: "threshold", width: 1760, height: 900, expectedScale: 1.12 },
            { tag: "not-loaded", width: 0, height: 0, expectedScale: 0 }
        ];
    }

    function test_coverScale(row) {
        fuzzyCompare(Parallax.coverScale(row.width, row.height, 1600, 900),
            row.expectedScale, 0.00001);
    }
}
