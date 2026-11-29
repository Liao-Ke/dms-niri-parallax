import QtQuick
import QtTest
import "../NiriParallax/Parallax.js" as Parallax

// 仅用 IPC 快照验证公开函数，不启动 DMS 或连接桌面。
TestCase {
    name: "ScrollOnly"

    function workspace(id, output, activeWindowId, isActive = true) {
        return { id: id, output: output, active_window_id: activeWindowId, is_active: isActive };
    }

    // 同工作区窗口携带相同信号，列号允许稀疏及重复。
    function tile(id, workspaceId, column, revision = 0, targetColumn = 1, row = 1) {
        return {
            id: id,
            workspace_id: workspaceId,
            is_floating: false,
            layout: {
                pos_in_scrolling_layout: [column, row],
                scrolling_view: { revision: revision, target_column: targetColumn }
            }
        };
    }

    function setScroll(windows, revision, targetColumn) {
        for (const window of windows)
            window.layout.scrolling_view = { revision: revision, target_column: targetColumn };
    }

    function test_defaultAndNullKeepExistingBehavior_data() {
        return [
            { tag: "three-arguments", explicitNull: false },
            { tag: "explicit-null", explicitNull: true }
        ];
    }

    function test_defaultAndNullKeepExistingBehavior(row) {
        const workspaces = [workspace(10, "DP-1", 12)];
        const windows = [tile(11, 10, 1), tile(12, 10, 5), tile(13, 10, 9)];
        const lastColumns = new Map();
        const initial = row.explicitNull
            ? Parallax.progressByOutput(workspaces, windows, lastColumns, null)
            : Parallax.progressByOutput(workspaces, windows, lastColumns);
        compare(initial.get("DP-1"), 0.2);
        workspaces[0].active_window_id = 13;
        const changed = row.explicitNull
            ? Parallax.progressByOutput(workspaces, windows, lastColumns, null)
            : Parallax.progressByOutput(workspaces, windows, lastColumns);
        compare(changed.get("DP-1"), 0.4);
        compare(lastColumns.get(10), 9);
    }

    function test_unchangedRevisionKeepsProgressWhileTrackingFocus() {
        const workspaces = [workspace(10, "DP-1", 12)];
        const windows = [tile(11, 10, 1), tile(12, 10, 5), tile(13, 10, 9)];
        const lastColumns = new Map();
        const lastScrolls = new Map();

        // 首次取景依焦点建基线，即使信号目标是另一列也不回放旧滚动。
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);
        compare(lastScrolls.get(10), { revision: 0, progress: 0.2 });
        workspaces[0].active_window_id = 13;
        verify(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1") === 0.2);
        compare(lastColumns.get(10), 9);
        compare(lastScrolls.get(10), { revision: 0, progress: 0.2 });
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, null)
            .get("DP-1"), 0.4);
    }

    function test_revisionChangeUsesTargetDespiteEventOrder_data() {
        return [
            { tag: "focus-first", focusFirst: true },
            { tag: "scroll-first", focusFirst: false }
        ];
    }

    function test_revisionChangeUsesTargetDespiteEventOrder(row) {
        const workspaces = [workspace(10, "DP-1", 11)];
        const windows = [tile(11, 10, 1), tile(12, 10, 5), tile(13, 10, 9)];
        const lastColumns = new Map();
        const lastScrolls = new Map();
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0);

        // 焦点事件与布局事件的两种顺序，均不能改变信号指明的目标列。
        if (row.focusFirst) {
            workspaces[0].active_window_id = 13;
            compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
                .get("DP-1"), 0);
        }
        setScroll(windows, 1, 5);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);
        if (!row.focusFirst) {
            workspaces[0].active_window_id = 13;
            compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
                .get("DP-1"), 0.2);
        }
        compare(lastScrolls.get(10), { revision: 1, progress: 0.2 });
        compare(lastColumns.get(10), 9);
    }

    function test_pendingTargetDoesNotConsumeRevision() {
        const workspaces = [workspace(10, "DP-1", 12)];
        const windows = [tile(11, 10, 1), tile(12, 10, 5)];
        const lastColumns = new Map();
        const lastScrolls = new Map();
        Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls);

        // 滚动事件先到时，必须等目标列出现在快照中再使用同一个版本。
        setScroll(windows, 1, 9);
        workspaces[0].active_window_id = 11;
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);
        compare(lastScrolls.get(10), { revision: 0, progress: 0.2 });
        windows.push(tile(13, 10, 9, 1, 9));
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.4);
        compare(lastScrolls.get(10), { revision: 1, progress: 0.4 });
        compare(lastColumns.get(10), 1);
    }

    function test_firstValidSignalOnlyEstablishesBaseline() {
        const workspaces = [workspace(10, "DP-1", 12)];
        const windows = [tile(11, 10, 1), tile(12, 10, 5), tile(13, 10, 9)];
        const lastColumns = new Map();
        const lastScrolls = new Map();
        setScroll(windows, undefined, undefined);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);
        compare(lastScrolls.get(10), { revision: null, progress: 0.2 });
        workspaces[0].active_window_id = 13;
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);

        // 历史目标可能已删除；首次有效信号仍要建基线，但不移动取景。
        setScroll(windows, 12, 13);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);
        compare(lastScrolls.get(10), { revision: 12, progress: 0.2 });
        windows.push(tile(14, 10, 13, 12, 13));
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);
        compare(lastScrolls.get(10), { revision: 12, progress: 0.2 });
        setScroll(windows, 13, 13);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.6);
    }

    function test_deletedInitialTargetStillAllowsNextRealScroll() {
        const workspaces = [workspace(10, "DP-1", 12)];
        const windows = [tile(11, 10, 1, 1, 3), tile(12, 10, 2, 1, 3)];
        const lastColumns = new Map();
        const lastScrolls = new Map();

        // 首次历史目标列 3 已删除，下一次真实滚动到列 1 仍应生效。
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);
        compare(lastScrolls.get(10), { revision: 1, progress: 0.2 });
        setScroll(windows, 2, 1);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0);
        compare(lastScrolls.get(10), { revision: 2, progress: 0 });
    }

    function test_sameColumnScrollUsesRevisionEvenWithFloatingFocus() {
        const workspaces = [workspace(10, "DP-1", 12)];
        const windows = [tile(11, 10, 1, 7, 5), tile(12, 10, 5, 7, 5),
            tile(13, 10, 5, 7, 5, 2), tile(14, 10, 9, 7, 5)];
        const floating = tile(15, 10, 20, 999, 9);
        floating.is_floating = true;
        const lastColumns = new Map();
        const lastScrolls = new Map();
        Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls);

        // 在同一目标列内真正滚动仍要消费新版本，并按当前列排名计算进度。
        windows.push(tile(16, 10, 3, 8, 5), floating);
        workspaces[0].active_window_id = 15;
        for (const window of windows) {
            if (!window.is_floating)
                window.layout.scrolling_view = { revision: 8, target_column: 5 };
        }
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.4);
        compare(lastScrolls.get(10), { revision: 8, progress: 0.4 });
        compare(lastColumns.get(10), 5);
    }

    function test_columnsChangeWithoutScrollKeepsExactProgress() {
        const workspaces = [workspace(10, "DP-1", 12)];
        const windows = [tile(11, 10, 1), tile(12, 10, 5), tile(13, 10, 9)];
        const lastColumns = new Map();
        const lastScrolls = new Map();
        Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls);

        // 新增、删除、重排列以及 rev0 的目标变化都不能触发壁纸移动。
        windows.push(tile(14, 10, 3));
        setScroll(windows, 0, 9);
        verify(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1") === 0.2);
        windows[1].layout.pos_in_scrolling_layout = [13, 1];
        windows[2].layout.pos_in_scrolling_layout = [5, 1];
        verify(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1") === 0.2);
        windows.splice(0, 1);
        windows.splice(1, 1);
        setScroll(windows, 0, 3);
        verify(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1") === 0.2);
        compare(lastColumns.get(10), 13);
        compare(lastScrolls.get(10), { revision: 0, progress: 0.2 });
        setScroll(windows, 1, 3);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0);
    }

    function test_multipleOutputsKeepWorkspaceSignalsIndependent() {
        const workspaces = [workspace(10, "DP-1", 12), workspace(20, "DP-2", 21),
            workspace(30, "DP-1", 31, false)];
        const firstWindows = [tile(11, 10, 1), tile(12, 10, 5), tile(13, 10, 9)];
        const secondWindows = [tile(21, 20, 1, 40, 1), tile(22, 20, 7, 40, 1)];
        const windows = firstWindows.concat(secondWindows, [tile(31, 30, 1, 999, 1)]);
        const lastColumns = new Map();
        const lastScrolls = new Map();
        let progress = Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls);
        compare(progress.get("DP-1"), 0.2);
        compare(progress.get("DP-2"), 0);
        compare(progress.size, 2);

        setScroll(firstWindows, 1, 9);
        workspaces[0].active_window_id = 11;
        workspaces[1].active_window_id = 22;
        progress = Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls);
        compare(progress.get("DP-1"), 0.4);
        compare(progress.get("DP-2"), 0);
        compare(lastScrolls.get(10), { revision: 1, progress: 0.4 });
        compare(lastScrolls.get(20), { revision: 40, progress: 0 });
        verify(!lastScrolls.has(30));

        setScroll(secondWindows, 41, 7);
        progress = Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls);
        compare(progress.get("DP-1"), 0.4);
        compare(progress.get("DP-2"), 0.2);
        compare(lastScrolls.get(20), { revision: 41, progress: 0.2 });
    }

    function test_invalidSignalsFreezeAndRequireFreshBaseline_data() {
        return [
            { tag: "absent", signal: undefined },
            { tag: "null", signal: null },
            { tag: "primitive", signal: 1 },
            { tag: "empty", signal: {} },
            { tag: "no-revision", signal: { target_column: 9 } },
            { tag: "no-target", signal: { revision: 1 } },
            { tag: "null-revision", signal: { revision: null, target_column: 9 } },
            { tag: "string-revision", signal: { revision: "1", target_column: 9 } },
            { tag: "negative-revision", signal: { revision: -1, target_column: 9 } },
            { tag: "fractional-revision", signal: { revision: 1.5, target_column: 9 } },
            { tag: "unsafe-revision", signal: { revision: 9007199254740992, target_column: 9 } },
            { tag: "nan-revision", signal: { revision: NaN, target_column: 9 } },
            { tag: "infinite-revision", signal: { revision: Infinity, target_column: 9 } },
            { tag: "null-target", signal: { revision: 1, target_column: null } },
            { tag: "string-target", signal: { revision: 1, target_column: "9" } },
            { tag: "zero-target", signal: { revision: 1, target_column: 0 } },
            { tag: "negative-target", signal: { revision: 1, target_column: -9 } },
            { tag: "fractional-target", signal: { revision: 1, target_column: 1.5 } },
            { tag: "nan-target", signal: { revision: 1, target_column: NaN } },
            { tag: "infinite-target", signal: { revision: 1, target_column: Infinity } }
        ];
    }

    function test_invalidSignalsFreezeAndRequireFreshBaseline(row) {
        const workspaces = [workspace(10, "DP-1", 12)];
        const windows = [tile(11, 10, 1, 8, 1), tile(12, 10, 5, 8, 1),
            tile(13, 10, 9, 8, 1)];
        const lastColumns = new Map();
        const lastScrolls = new Map();
        Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls);

        // 信号失效必须可由 daemon 识别；恢复时不推测失联期间发生了滚动。
        for (const window of windows)
            window.layout.scrolling_view = row.signal;
        workspaces[0].active_window_id = 13;
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);
        compare(lastScrolls.get(10), { revision: null, progress: 0.2 });
        compare(lastColumns.get(10), 9);

        setScroll(windows, 5, 9);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);
        compare(lastScrolls.get(10), { revision: 5, progress: 0.2 });
        setScroll(windows, 6, 9);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.4);
        compare(lastScrolls.get(10), { revision: 6, progress: 0.4 });
    }

    function test_workspaceSwitchRestoresProgressAndRemovalClearsHistory() {
        const workspaces = [
            workspace(10, "DP-1", 12), workspace(20, "DP-1", 21, false)
        ];
        const firstWindows = [tile(11, 10, 1), tile(12, 10, 5), tile(13, 10, 9)];
        const secondWindows = [tile(21, 20, 1), tile(22, 20, 5)];
        const windows = firstWindows.concat(secondWindows);
        const lastColumns = new Map();
        const lastScrolls = new Map();
        Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls);
        setScroll(firstWindows, 1, 9);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.4);

        workspaces[0].is_active = false;
        workspaces[1].is_active = true;
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0);
        compare(lastScrolls.get(10), { revision: 1, progress: 0.4 });
        workspaces[0].is_active = true;
        workspaces[0].active_window_id = 11;
        workspaces[1].is_active = false;
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.4);
        compare(lastColumns.get(10), 1);

        workspaces[1].is_active = true;
        Parallax.progressByOutput([workspaces[1]], secondWindows, lastColumns, lastScrolls);
        verify(!lastScrolls.has(10));
        verify(!lastColumns.has(10));
        verify(lastScrolls.has(20));
        Parallax.progressByOutput([], [], lastColumns, lastScrolls);
        compare(lastScrolls.size, 0);
        compare(lastColumns.size, 0);
    }

    function test_emptyWorkspacesDropScrollHistory_data() {
        const floating = tile(11, 10, 1, 50, 1);
        floating.is_floating = true;
        return [
            { tag: "empty-active", isActive: true, windows: [] },
            { tag: "floating-only", isActive: true, windows: [floating] },
            { tag: "invalid-columns", isActive: true,
                windows: [tile(11, 10, undefined), tile(12, 10, 0), tile(13, 10, 1.5)] },
            { tag: "empty-inactive", isActive: false, windows: [] }
        ];
    }

    function test_emptyWorkspacesDropScrollHistory(row) {
        const workspaces = [workspace(10, "DP-1", 12)];
        const windows = [tile(11, 10, 1), tile(12, 10, 5)];
        const lastColumns = new Map();
        const lastScrolls = new Map();
        Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls);
        compare(lastScrolls.get(10), { revision: 0, progress: 0.2 });

        // 空工作区居中且丢弃门禁状态；非活动工作区变空也要及时清理。
        workspaces[0].is_active = row.isActive;
        const progress = Parallax.progressByOutput(workspaces, row.windows,
            lastColumns, lastScrolls);
        compare(progress.get("DP-1"), row.isActive ? 0.5 : undefined);
        verify(!lastScrolls.has(10));
        compare(lastColumns.get(10), 5);

        workspaces[0].is_active = true;
        workspaces[0].active_window_id = 11;
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0);
        compare(lastScrolls.get(10), { revision: 0, progress: 0 });
    }

    function test_lowerRevisionsAreIgnoredWithinValidSession() {
        const workspaces = [workspace(10, "DP-1", 12)];
        const windows = [tile(11, 10, 1, 8, 1), tile(12, 10, 5, 8, 1),
            tile(13, 10, 9, 8, 1)];
        const lastColumns = new Map();
        const lastScrolls = new Map();
        Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls);

        // 有效会话保留最高已消费版本，迟到旧版本不能降低基线。
        setScroll(windows, 0, 9);
        workspaces[0].active_window_id = 13;
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);
        compare(lastScrolls.get(10), { revision: 8, progress: 0.2 });
        setScroll(windows, 0, 1);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);
        setScroll(windows, 1, 9);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);
        compare(lastScrolls.get(10), { revision: 8, progress: 0.2 });
        setScroll(windows, 9, 9);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.4);
        compare(lastScrolls.get(10), { revision: 9, progress: 0.4 });
    }

    function test_lateRevisionsCannotReplayOldScrolls() {
        const workspaces = [workspace(10, "DP-1", 11)];
        const windows = [tile(11, 10, 1, 7, 1), tile(12, 10, 2, 7, 1),
            tile(13, 10, 3, 7, 1)];
        const lastColumns = new Map();
        const lastScrolls = new Map();
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0);
        setScroll(windows, 8, 3);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.4);

        // 精确回放 (7,1) → (8,3) → (4,1) → (5,2)，旧序号不能再触发移动。
        setScroll(windows, 4, 1);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.4);
        setScroll(windows, 5, 2);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.4);
        compare(lastScrolls.get(10), { revision: 8, progress: 0.4 });
    }

    function test_explicitClearAllowsNewRevisionBaseline() {
        const workspaces = [workspace(10, "DP-1", 12)];
        const windows = [tile(11, 10, 1, 8, 1), tile(12, 10, 2, 8, 1)];
        const lastColumns = new Map();
        const lastScrolls = new Map();
        Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls);

        // 开关切换或 daemon 重启显式清空状态后，允许从较低版本建立新基线。
        lastScrolls.clear();
        setScroll(windows, 0, 3);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0.2);
        compare(lastScrolls.get(10), { revision: 0, progress: 0.2 });
        setScroll(windows, 1, 1);
        compare(Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls)
            .get("DP-1"), 0);
        compare(lastScrolls.get(10), { revision: 1, progress: 0 });
    }

    function test_mixedSnapshotsPreferGreatestValidRevision_data() {
        return [
            { tag: "old-first", order: [0, 1, 2, 3] },
            { tag: "old-last", order: [2, 3, 1, 0] },
            { tag: "invalid-last", order: [0, 2, 3, 1] }
        ];
    }

    function test_mixedSnapshotsPreferGreatestValidRevision(row) {
        const workspaces = [workspace(10, "DP-1", 12)];
        const windows = [tile(11, 10, 1, 4, 1), tile(12, 10, 5, 4, 1),
            tile(13, 10, 9, 4, 1), tile(14, 10, 9, 4, 1, 2)];
        const lastColumns = new Map();
        const lastScrolls = new Map();
        Parallax.progressByOutput(workspaces, windows, lastColumns, lastScrolls);

        // 混合快照只能选有效最大版本；窗口遍历顺序不能导致回退或迟到旧值移动。
        windows[0].layout.scrolling_view = { revision: 3, target_column: 1 };
        windows[1].layout.scrolling_view = { revision: 99, target_column: 0 };
        windows[2].layout.scrolling_view = { revision: 5, target_column: 9 };
        windows[3].layout.scrolling_view = { revision: 4, target_column: 5 };
        const mixed = row.order.map(index => windows[index]);
        compare(Parallax.progressByOutput(workspaces, mixed, lastColumns, lastScrolls)
            .get("DP-1"), 0.4);
        compare(lastScrolls.get(10), { revision: 5, progress: 0.4 });
        mixed.reverse();
        workspaces[0].active_window_id = 11;
        compare(Parallax.progressByOutput(workspaces, mixed, lastColumns, lastScrolls)
            .get("DP-1"), 0.4);
        compare(lastScrolls.get(10), { revision: 5, progress: 0.4 });
    }
}
