import QtQuick
import QtTest
import "../NiriParallax/Parallax.js" as Parallax

TestCase {
    name: "OverviewProgress"

    function workspace(id, output, index, active = false) {
        return { id: id, output: output, idx: index, is_active: active };
    }

    function test_progressUsesSortedRanksInsteadOfIds_data() {
        return [
            { tag: "first", activeIndex: 1, expected: 0 },
            { tag: "quarter", activeIndex: 3, expected: 0.25 },
            { tag: "middle", activeIndex: 8, expected: 0.5 },
            { tag: "three-quarters", activeIndex: 20, expected: 0.75 },
            { tag: "last", activeIndex: 100, expected: 1 }
        ];
    }

    function test_progressUsesSortedRanksInsteadOfIds(row) {
        const workspaces = [
            workspace(100, "DP-1", 20),
            workspace(900, "DP-1", 1),
            workspace(1, "DP-1", 100),
            workspace(500, "DP-1", 8),
            workspace(2, "DP-1", 3)
        ];
        for (const item of workspaces)
            item.is_active = item.idx === row.activeIndex;

        const progress = Parallax.verticalProgressByOutput(workspaces);
        compare(progress.size, 1);
        compare(progress.get("DP-1"), row.expected);
    }

    function test_outputsUseIndependentLocalRanks() {
        const progress = Parallax.verticalProgressByOutput([
            workspace(90, "DP-2", 3, true),
            workspace(40, "DP-1", 2),
            workspace(70, "HDMI-A-1", 1, true),
            workspace(20, "DP-2", 1),
            workspace(80, "DP-1", 1, true),
            workspace(50, "DP-2", 4),
            workspace(30, "DP-1", 3),
            workspace(10, "DP-2", 2)
        ]);

        compare(progress.size, 3);
        compare(progress.get("DP-1"), 0);
        compare(progress.get("DP-2"), 2 / 3);
        compare(progress.get("HDMI-A-1"), 0.5);
    }

    function test_singleWorkspaceAlwaysCenters_data() {
        return [
            { tag: "active", active: true },
            { tag: "inactive", active: false },
            { tag: "missing-active", active: undefined }
        ];
    }

    function test_singleWorkspaceAlwaysCenters(row) {
        const progress = Parallax.verticalProgressByOutput([
            { id: 999, output: "DP-1", idx: 7, is_active: row.active }
        ]);
        compare(progress.size, 1);
        compare(progress.get("DP-1"), 0.5);
    }

    function test_emptyOrInvalidListsReturnEmptyMap_data() {
        return [
            { tag: "empty", workspaces: [] },
            { tag: "missing", workspaces: undefined },
            { tag: "null", workspaces: null },
            { tag: "object", workspaces: {} },
            { tag: "string", workspaces: "DP-1" },
            { tag: "number", workspaces: 1 },
            { tag: "array-like", workspaces: { 0: workspace(1, "DP-1", 1, true), length: 1 } }
        ];
    }

    function test_emptyOrInvalidListsReturnEmptyMap(row) {
        const progress = Parallax.verticalProgressByOutput(row.workspaces);
        verify(progress instanceof Map);
        compare(progress.size, 0);
    }

    function test_invalidIndicesAreExcluded_data() {
        return [
            { tag: "missing", index: undefined },
            { tag: "null", index: null },
            { tag: "zero", index: 0 },
            { tag: "negative-zero", index: -0 },
            { tag: "negative", index: -1 },
            { tag: "fraction", index: 1.5 },
            { tag: "nan", index: NaN },
            { tag: "infinity", index: Infinity },
            { tag: "negative-infinity", index: -Infinity },
            { tag: "unsafe-integer", index: 9007199254740992 },
            { tag: "numeric-string", index: "2" },
            { tag: "boolean", index: true },
            { tag: "object", index: {} },
            { tag: "array", index: [2] }
        ];
    }

    function test_invalidIndicesAreExcluded(row) {
        const progress = Parallax.verticalProgressByOutput([
            workspace(1, "DP-1", 1),
            workspace(2, "DP-1", row.index, true),
            workspace(3, "DP-1", 3, true),
            workspace(4, "HDMI-A-1", row.index, true)
        ]);

        compare(progress.size, 1);
        compare(progress.get("DP-1"), 1);
        verify(!progress.has("HDMI-A-1"));
    }

    function test_largestSafeIndexUsesRank() {
        const progress = Parallax.verticalProgressByOutput([
            workspace(1, "DP-1", Number.MAX_SAFE_INTEGER, true),
            workspace(999, "DP-1", 1)
        ]);
        compare(progress.get("DP-1"), 1);
    }

    function test_invalidOutputsAreExcluded_data() {
        return [
            { tag: "missing", output: undefined },
            { tag: "null", output: null },
            { tag: "empty", output: "" },
            { tag: "whitespace", output: " \t\n" },
            { tag: "number", output: 1 },
            { tag: "boolean", output: true },
            { tag: "object", output: {} },
            { tag: "array", output: ["DP-1"] }
        ];
    }

    function test_invalidOutputsAreExcluded(row) {
        const progress = Parallax.verticalProgressByOutput([
            workspace(1, "DP-1", 1),
            workspace(2, row.output, 2, true),
            workspace(3, "DP-1", 3, true)
        ]);
        compare(progress.size, 1);
        compare(progress.get("DP-1"), 1);
    }

    function test_malformedWorkspaceEntriesAreSkipped() {
        const progress = Parallax.verticalProgressByOutput([
            null, undefined, false, 1, "", "DP-1", {}, [],
            workspace(1, "DP-1", 1),
            workspace(2, "DP-1", 2, true)
        ]);
        compare(progress.size, 1);
        compare(progress.get("DP-1"), 1);
    }

    function test_missingOrNonBooleanActiveCenters_data() {
        return [
            { tag: "missing", active: undefined },
            { tag: "null", active: null },
            { tag: "false", active: false },
            { tag: "zero", active: 0 },
            { tag: "one", active: 1 },
            { tag: "empty", active: "" },
            { tag: "string-false", active: "false" },
            { tag: "string-true", active: "true" },
            { tag: "object", active: {} },
            { tag: "array", active: [] }
        ];
    }

    function test_missingOrNonBooleanActiveCenters(row) {
        const progress = Parallax.verticalProgressByOutput([
            { id: 1, output: "DP-1", idx: 1, is_active: row.active },
            { id: 2, output: "DP-1", idx: 2 }
        ]);
        compare(progress.get("DP-1"), 0.5);
    }

    function test_multipleActiveWorkspacesCenterOnlyTheirOutput() {
        const progress = Parallax.verticalProgressByOutput([
            workspace(1, "DP-1", 1, true),
            workspace(2, "DP-2", 1),
            workspace(3, "DP-1", 2),
            workspace(4, "DP-2", 2, true),
            workspace(5, "DP-1", 3, true)
        ]);
        compare(progress.get("DP-1"), 0.5);
        compare(progress.get("DP-2"), 1);
    }

    function test_duplicateIndicesCenterRegardlessOfInputOrder_data() {
        return [
            { tag: "active-duplicate", indices: [1, 1, 3], activePosition: 0 },
            { tag: "inactive-duplicate", indices: [1, 1, 3], activePosition: 2 },
            { tag: "later-duplicate", indices: [1, 2, 3, 3], activePosition: 1 },
            { tag: "all-duplicates", indices: [1, 1, 1], activePosition: 0 }
        ];
    }

    function test_duplicateIndicesCenterRegardlessOfInputOrder(row) {
        const workspaces = row.indices.map((index, position) =>
            workspace(position + 1, "DP-1", index, position === row.activePosition));
        workspaces.push(workspace(10, "DP-2", 1), workspace(20, "DP-2", 2, true));

        const forward = Parallax.verticalProgressByOutput(workspaces);
        const reversed = Parallax.verticalProgressByOutput(workspaces.reverse());
        compare(forward.get("DP-1"), 0.5);
        compare(reversed.get("DP-1"), 0.5);
        compare(forward.get("DP-2"), 1);
        compare(reversed.get("DP-2"), 1);
    }

    function test_addingAndRemovingWorkspacesRecalculatesRanks() {
        const workspaces = [workspace(41, "DP-1", 1), workspace(99, "DP-1", 2, true)];
        compare(Parallax.verticalProgressByOutput(workspaces).get("DP-1"), 1);

        workspaces.push(workspace(17, "DP-1", 3));
        compare(Parallax.verticalProgressByOutput(workspaces).get("DP-1"), 0.5);
        workspaces.push(workspace(23, "DP-1", 4));
        compare(Parallax.verticalProgressByOutput(workspaces).get("DP-1"), 1 / 3);

        workspaces.shift();
        compare(Parallax.verticalProgressByOutput(workspaces).get("DP-1"), 0);
        workspaces.shift();
        compare(Parallax.verticalProgressByOutput(workspaces).get("DP-1"), 0.5);
        workspaces.pop();
        compare(Parallax.verticalProgressByOutput(workspaces).get("DP-1"), 0.5);
        workspaces.pop();
        compare(Parallax.verticalProgressByOutput(workspaces).size, 0);
    }

    function test_movingWorkspacesRecalculatesBothOutputsAndRemovesEmptyOutput() {
        const workspaces = [
            workspace(901, "DP-1", 1),
            workspace(4, "DP-1", 2, true),
            workspace(7, "DP-2", 1, true),
            workspace(8, "DP-2", 2)
        ];
        const original = Parallax.verticalProgressByOutput(workspaces);
        compare(original.get("DP-1"), 1);
        compare(original.get("DP-2"), 0);

        workspaces[0].output = "DP-2";
        workspaces[0].idx = 3;
        const movedInactive = Parallax.verticalProgressByOutput(workspaces);
        compare(movedInactive.get("DP-1"), 0.5);
        compare(movedInactive.get("DP-2"), 0);

        workspaces[1].output = "DP-2";
        workspaces[1].idx = 4;
        const movedActive = Parallax.verticalProgressByOutput(workspaces);
        verify(!movedActive.has("DP-1"));
        compare(movedActive.get("DP-2"), 0.5);

        workspaces[2].is_active = false;
        compare(Parallax.verticalProgressByOutput(workspaces).get("DP-2"), 1);
        compare(original.get("DP-1"), 1);
        compare(original.get("DP-2"), 0);
    }

    function test_sameOutputReorderingUsesUpdatedIndices() {
        const workspaces = [
            workspace(800, "DP-1", 1),
            workspace(2, "DP-1", 2, true),
            workspace(500, "DP-1", 3)
        ];
        compare(Parallax.verticalProgressByOutput(workspaces).get("DP-1"), 0.5);

        workspaces[0].idx = 2;
        workspaces[1].idx = 1;
        compare(Parallax.verticalProgressByOutput(workspaces).get("DP-1"), 0);

        workspaces[1].idx = 3;
        workspaces[2].idx = 1;
        compare(Parallax.verticalProgressByOutput(workspaces).get("DP-1"), 1);
        compare(Parallax.verticalProgressByOutput(workspaces.reverse()).get("DP-1"), 1);
    }

    function test_frozenInputRemainsUnchangedAndResultMapsAreIndependent() {
        const workspaces = Object.freeze([
            Object.freeze(workspace(10, "DP-1", 3, true)),
            Object.freeze(workspace(30, "DP-1", 1)),
            Object.freeze(workspace(20, "DP-1", 2))
        ]);
        const before = JSON.stringify(workspaces);
        const first = Parallax.verticalProgressByOutput(workspaces);
        const second = Parallax.verticalProgressByOutput(workspaces);

        compare(JSON.stringify(workspaces), before);
        compare(first.get("DP-1"), 1);
        verify(first !== second);
        first.set("DP-1", 0);
        compare(second.get("DP-1"), 1);
        compare(Parallax.verticalProgressByOutput(workspaces).get("DP-1"), 1);
    }
}
