import QtQuick
import QtTest
import "../NiriParallax/Parallax.js" as Parallax

TestCase {
    name: "WorkspaceOnly"

    function workspace(id, output, activeWindowId, active = true) {
        return {
            id: id, output: output, active_window_id: activeWindowId, is_active: active,
            background_namespace: "dms-niri-parallax-workspace-" + id
        };
    }

    function windowsFor(workspaceId, revision = 0, target = 1) {
        return [1, 5, 9].map((column, index) => ({
            id: workspaceId + index, workspace_id: workspaceId, is_floating: false,
            layout: {
                pos_in_scrolling_layout: [column, 1],
                scrolling_view: { revision: revision, target_column: target }
            }
        }));
    }

    function test_capabilityRequiresExactNamespaces_data() {
        return [
            { tag: "missing", id: 10, namespace: undefined },
            { tag: "wrong-id", id: 10, namespace: "dms-niri-parallax-workspace-11" },
            { tag: "leading-zero", id: 10, namespace: "dms-niri-parallax-workspace-010" },
            { tag: "unsafe-id", id: 9007199254740992, namespace: "dms-niri-parallax-workspace-9007199254740992" },
            { tag: "negative", id: -1, namespace: "dms-niri-parallax-workspace--1" },
            { tag: "string-id", id: "10", namespace: "dms-niri-parallax-workspace-10" }
        ];
    }

    function test_capabilityRequiresExactNamespaces(row) {
        const invalid = workspace(row.id, "DP-1", null);
        invalid.background_namespace = row.namespace;
        verify(!Parallax.workspaceBackgroundsAvailable([workspace(20, "DP-2", null), invalid]));
    }

    function test_capabilityHandlesEmptyAndUnassignedWorkspaces() {
        verify(!Parallax.workspaceBackgroundsAvailable([]));
        verify(!Parallax.workspaceBackgroundsAvailable([workspace(10, null, null)]));
        verify(Parallax.workspaceBackgroundsAvailable([
            workspace(0, "DP-1", null), { id: 20, output: null }
        ]));
    }

    function test_onlyActiveWorkspaceChanges_data() {
        return [
            { tag: "focus-mode", scrollOnly: false },
            { tag: "scroll-mode", scrollOnly: true }
        ];
    }

    function test_onlyActiveWorkspaceChanges(row) {
        const workspaces = [workspace(10, "DP-1", 10), workspace(20, "DP-1", 21, false)];
        const columns = new Map();
        const scrolls = row.scrollOnly ? new Map() : null;
        const progress = new Map();
        let windows = windowsFor(10).concat(windowsFor(20));
        const first = Parallax.progressByOutput(workspaces, windows, columns, scrolls, progress);
        compare(first.get("DP-1"), 0);
        compare(progress.get(10), 0);
        compare(progress.get(20), 0.2);

        workspaces[0].active_window_id = 12;
        workspaces[1].active_window_id = 22;
        windows = windowsFor(10, 1, 9).concat(windowsFor(20, 1, 9));
        Parallax.progressByOutput(workspaces, windows, columns, scrolls, progress);
        compare(progress.get(10), 0.4);
        compare(progress.get(20), 0.2);

        workspaces[0].is_active = false;
        workspaces[1].is_active = true;
        const switched = Parallax.progressByOutput(workspaces, windows, columns, scrolls, progress);
        compare(switched.get("DP-1"), 0.4);
        compare(progress.get(10), 0.4);
        compare(progress.get(20), 0.4);
    }

    function test_scrollOnlyDoesNotMoveOnFocusChange() {
        const workspaces = [workspace(10, "DP-1", 10), workspace(20, "DP-1", 20, false)];
        const windows = windowsFor(10).concat(windowsFor(20));
        const columns = new Map();
        const scrolls = new Map();
        const progress = new Map();
        Parallax.progressByOutput(workspaces, windows, columns, scrolls, progress);
        workspaces[0].active_window_id = 12;
        Parallax.progressByOutput(workspaces, windows, columns, scrolls, progress);
        compare(progress.get(10), 0);
        compare(progress.get(20), 0);
    }

    function test_outputsDeletionAndEmptyWorkspace() {
        const workspaces = [workspace(10, "DP-1", 11), workspace(20, "DP-2", 22),
            workspace(30, "DP-1", null, false)];
        const columns = new Map();
        const progress = new Map();
        const windows = windowsFor(10).concat(windowsFor(20));
        let outputs = Parallax.progressByOutput(workspaces, windows, columns, null, progress);
        compare(outputs.get("DP-1"), 0.2);
        compare(outputs.get("DP-2"), 0.4);
        compare(progress.get(30), 0.5);
        workspaces[0].output = "DP-3";
        outputs = Parallax.progressByOutput([workspaces[0]], windows, columns, null, progress);
        compare(outputs.get("DP-3"), 0.2);
        verify(!outputs.has("DP-1"));
        compare(progress.size, 1);
        verify(!progress.has(20));
        Parallax.progressByOutput([], [], columns, null, progress);
        compare(progress.size, 0);
    }
}
