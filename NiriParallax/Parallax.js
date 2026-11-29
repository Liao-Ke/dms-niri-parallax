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

// 把本地路径转成安全的文件 URL；实际格式和帧数交给 Qt 解码器判断。
function imageRequest(path, fillMode, isVideo = false) {
    if (fillMode !== "Fill")
        return { error: "只支持 Fill（等比填满）模式" };
    if (isVideo)
        return { error: "不支持视频壁纸" };

    const invalidPath = { error: "需要本地静态图片路径" };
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
// lastScrolls 传入 Map 时启用滚动门禁；缺省或 null 保持常规焦点行为。
function progressByOutput(workspaces, windows, lastColumns, lastScrolls = null) {
    const scrollOnly = lastScrolls instanceof Map;
    const workspaceIds = new Set(workspaces.map(workspace => workspace.id));
    for (const workspaceId of lastColumns.keys()) {
        if (!workspaceIds.has(workspaceId))
            lastColumns.delete(workspaceId);
    }

    const activeWorkspaces = new Map();
    for (const workspace of workspaces) {
        if (workspace.is_active && workspace.output) {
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
        for (const workspaceId of lastScrolls.keys()) {
            if (!workspaceIds.has(workspaceId) || !tiledWorkspaceIds.has(workspaceId))
                lastScrolls.delete(workspaceId);
        }
    }

    const progress = new Map();
    for (const { workspace, columns, focusedColumn, scrollingView } of activeWorkspaces.values()) {
        const sortedColumns = Array.from(columns).sort((left, right) => left - right);
        if (sortedColumns.length === 0) {
            progress.set(workspace.output, centerProgress);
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
        progress.set(workspace.output, outputProgress);
    }

    return progress;
}

// 返回等比铺满需要的缩放倍数；普通图留出视差余量，全景不再放大。
function coverScale(imageWidth, imageHeight, viewportWidth, viewportHeight) {
    if (imageWidth <= 0 || imageHeight <= 0 || viewportWidth <= 0 || viewportHeight <= 0)
        return 0;

    const cover = Math.max(viewportWidth / imageWidth, viewportHeight / imageHeight);
    const isPanorama = imageWidth / imageHeight > viewportWidth / viewportHeight * panoramaRatio;
    return cover * (isPanorama ? 1 : overscan);
}
