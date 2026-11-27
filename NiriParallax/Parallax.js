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
function progressByOutput(workspaces, windows, lastColumns) {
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
                focusedColumn: undefined
            });
        }
    }

    // 每个窗口只归组一次；同一列的多个窗口共用一个取景位置。
    for (const window of windows) {
        const state = activeWorkspaces.get(window.workspace_id);
        const column = window.layout?.pos_in_scrolling_layout?.[0];
        if (!state || window.is_floating || !Number.isInteger(column) || column < 1)
            continue;
        state.columns.add(column);
        if (window.id === state.workspace.active_window_id)
            state.focusedColumn = column;
    }

    const progress = new Map();
    for (const { workspace, columns, focusedColumn } of activeWorkspaces.values()) {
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
        progress.set(workspace.output, Math.min(rank / columnIntervals, 1));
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
