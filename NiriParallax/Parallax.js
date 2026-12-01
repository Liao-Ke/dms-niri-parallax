.pragma library

const centerProgress = 0.5;
const columnIntervals = 5;
const panoramaRatio = 1.1;
const overscan = 1.12;

// 仅接受 DMS 关闭全部原生壁纸输出的状态，不把缺省值视为外部模式。
function externalMode(screenPreferences) {
    const outputs = screenPreferences?.wallpaper;
    return Array.isArray(outputs) && outputs.length === 0;
}

// 图片与视频只接受本地路径；所有播放器和封面预检共用相同的路径边界。
function localFileRequest(path, fillMode) {
    if (fillMode !== "Fill")
        return { error: "只支持 Fill（等比填满）模式" };

    const invalidPath = { error: "需要本地文件路径" };
    if (typeof path !== "string")
        return invalidPath;

    try {
        let localPath = path;
        if (path.startsWith("file:///") && !/[?#]/.test(path))
            localPath = decodeURIComponent(path.slice("file://".length));

        if (!localPath.startsWith("/") || localPath.startsWith("//") || localPath.includes("\0"))
            return invalidPath;

        const encodedPath = localPath.split("/").map(encodeURIComponent).join("/");
        return { url: "file://" + encodedPath };
    } catch (error) {
        return invalidPath;
    }
}

// 静态绘制组件不能直接加载视频，调用方须先提供对应的静态封面。
function imageRequest(path, fillMode, isVideo = false) {
    if (isVideo)
        return { error: "不支持视频壁纸" };
    return localFileRequest(path, fillMode);
}

// 首次接管须覆盖实际输出列表，不能只检查已经建好的图层。
function checkPreflight(outputs, layers) {
    const layersByOutput = new Map(Array.from(layers, layer => [layer.modelData, layer]));
    const problems = [];
    let allReady = outputs.length > 0;
    for (const output of outputs) {
        const layer = layersByOutput.get(output);
        if (!layer?.preflightReady)
            allReady = false;

        const error = layer ? layer.preflightError : "背景组件未能初始化";
        if (error)
            problems.push(output.name + "：" + error);
    }
    return { allReady: allReady, problems: problems };
}

// 输入为 DMS 的 niri IPC 快照；返回每屏进度，并清理已移除工作区的历史。
// workspaceProgress 仅在独立背景模式传入；非活动工作区只初始化一次，之后保持取景。
function progressByOutput(workspaces, windows, lastColumns, lastScrolls = null, workspaceProgress = null) {
    const scrollOnly = lastScrolls instanceof Map;
    const workspaceIds = new Set(workspaces.map(workspace => workspace.id));
    for (const workspaceId of Array.from(lastColumns.keys())) {
        if (!workspaceIds.has(workspaceId))
            lastColumns.delete(workspaceId);
    }
    if (workspaceProgress) {
        for (const workspaceId of Array.from(workspaceProgress.keys())) {
            if (!workspaceIds.has(workspaceId))
                workspaceProgress.delete(workspaceId);
        }
    }

    const activeWorkspaces = new Map();
    for (const workspace of workspaces) {
        if (workspace.output && (workspace.is_active
                || (workspaceProgress && !workspaceProgress.has(workspace.id)))) {
            activeWorkspaces.set(workspace.id, {
                workspace: workspace,
                columns: new Set(),
                focusedColumn: undefined,
                scrollingView: undefined
            });
        }
    }

    const tiledWorkspaceIds = scrollOnly ? new Set() : null;
    // 每个窗口只归组一次；同一列的多个窗口共用一个取景位置。
    for (const window of windows) {
        const state = activeWorkspaces.get(window.workspace_id);
        const column = window.layout?.pos_in_scrolling_layout?.[0];
        if (window.is_floating || !Number.isInteger(column) || column < 1)
            continue;
        if (scrollOnly)
            tiledWorkspaceIds.add(window.workspace_id);
        if (!state)
            continue;
        state.columns.add(column);
        if (window.id === state.workspace.active_window_id)
            state.focusedColumn = column;
        if (scrollOnly) {
            // 混合快照只选有效最大版本，避免窗口顺序引入旧滚动或反复回退。
            const scrollingView = window.layout.scrolling_view;
            if (Number.isSafeInteger(scrollingView?.revision) && scrollingView.revision >= 0
                    && Number.isInteger(scrollingView?.target_column)
                    && scrollingView.target_column > 0
                    && (!state.scrollingView
                        || scrollingView.revision > state.scrollingView.revision))
                state.scrollingView = scrollingView;
        }
    }

    // 非活动工作区也可能变空；只保留仍存在且有平铺列的工作区取景。
    if (scrollOnly) {
        for (const workspaceId of Array.from(lastScrolls.keys())) {
            if (!workspaceIds.has(workspaceId) || !tiledWorkspaceIds.has(workspaceId))
                lastScrolls.delete(workspaceId);
        }
    }

    const progress = new Map();
    for (const { workspace, columns, focusedColumn, scrollingView } of activeWorkspaces.values()) {
        const sortedColumns = Array.from(columns).sort((left, right) => left - right);
        if (sortedColumns.length === 0) {
            if (workspace.is_active)
                progress.set(workspace.output, centerProgress);
            if (workspaceProgress)
                workspaceProgress.set(workspace.id, centerProgress);
            continue;
        }

        // 浮动焦点、布局事件尚未到齐、原列消失时都不依赖全局焦点。
        if (focusedColumn !== undefined)
            lastColumns.set(workspace.id, focusedColumn);
        const rememberedColumn = lastColumns.get(workspace.id) ?? sortedColumns[0];
        const nearestColumn = sortedColumns.reduce((nearest, column) =>
            Math.abs(column - rememberedColumn) < Math.abs(nearest - rememberedColumn)
                ? column : nearest);
        const rank = sortedColumns.indexOf(nearestColumn);
        let outputProgress = Math.min(rank / columnIntervals, 1);
        if (scrollOnly) {
            // 门禁单独保存取景，焦点列历史仍持续更新以支持立即关闭模式。
            const previous = lastScrolls.get(workspace.id);
            outputProgress = previous?.progress ?? outputProgress;
            let revision = previous?.revision ?? null;
            // 缺失或非法信号清除版本基线；信号恢复时只重新建基线，不补猜滚动。
            if (!scrollingView) {
                revision = null;
            } else if (revision === null) {
                // 首次或恢复基线只记录版本，历史目标列已删除也不影响下次滚动。
                revision = scrollingView.revision;
            } else if (scrollingView.revision > revision
                    && columns.has(scrollingView.target_column)) {
                // 有效会话忽略旧版本；新目标未到齐时保留版本，等待后续快照兑现。
                const targetRank = sortedColumns.indexOf(scrollingView.target_column);
                outputProgress = Math.min(targetRank / columnIntervals, 1);
                revision = scrollingView.revision;
            }
            lastScrolls.set(workspace.id, {
                revision: revision,
                progress: outputProgress
            });
        }
        if (workspace.is_active)
            progress.set(workspace.output, outputProgress);
        if (workspaceProgress)
            workspaceProgress.set(workspace.id, outputProgress);
    }

    return progress;
}

function verticalProgressByOutput(workspaces) {
    const progress = new Map();
    if (!Array.isArray(workspaces))
        return progress;

    const workspacesByOutput = new Map();
    for (const workspace of workspaces) {
        if (!workspace || typeof workspace.output !== "string" || !workspace.output.trim()
                || !Number.isSafeInteger(workspace.idx) || workspace.idx <= 0)
            continue;

        if (!workspacesByOutput.has(workspace.output))
            workspacesByOutput.set(workspace.output, []);
        workspacesByOutput.get(workspace.output).push(workspace);
    }

    for (const [output, outputWorkspaces] of workspacesByOutput) {
        outputWorkspaces.sort((left, right) => left.idx - right.idx);
        const duplicateIndex = outputWorkspaces.some((workspace, index) =>
            index > 0 && workspace.idx === outputWorkspaces[index - 1].idx);
        const activeWorkspaces = outputWorkspaces.filter(workspace => workspace.is_active === true);
        const outputProgress = outputWorkspaces.length > 1
                && !duplicateIndex && activeWorkspaces.length === 1
            ? outputWorkspaces.indexOf(activeWorkspaces[0]) / (outputWorkspaces.length - 1)
            : centerProgress;
        progress.set(output, outputProgress);
    }

    return progress;
}

// 只有收到配套 niri 明确发布的命名空间才能创建专属层，避免旧版本将其复制到所有工作区。
function workspaceBackgroundsAvailable(workspaces) {
    const assigned = workspaces.filter(workspace => workspace.output);
    return assigned.length > 0 && assigned.every(workspace =>
        Number.isSafeInteger(workspace.id) && workspace.id >= 0
        && workspace.background_namespace === "dms-niri-parallax-workspace-" + workspace.id);
}

// 返回等比铺满需要的缩放倍数；启用余量时放大普通图，全景不再放大。
function coverScale(imageWidth, imageHeight, viewportWidth, viewportHeight, overscanEnabled = true) {
    if (imageWidth <= 0 || imageHeight <= 0 || viewportWidth <= 0 || viewportHeight <= 0)
        return 0;

    const cover = Math.max(viewportWidth / imageWidth, viewportHeight / imageHeight);
    const isPanorama = imageWidth / imageHeight > viewportWidth / viewportHeight * panoramaRatio;
    return cover * (overscanEnabled && !isPanorama ? overscan : 1);
}
