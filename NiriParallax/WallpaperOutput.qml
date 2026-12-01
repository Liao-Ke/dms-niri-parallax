pragma ComponentBehavior: Bound

import QtQuick

// 管理单屏的共享／独立背景寿命；不连接桌面，实际图层由后台注入。
Item {
    id: output

    required property var modelData
    required property Component layerComponent
    property var workspaces: []
    property var workspaceProgress: null
    property real sharedProgress: 0.5
    property bool currentWorkspaceOnly: false
    property bool drawAllowed: false
    property string wallpaperPath: ""
    property string fillMode: ""
    property bool isVideoSource: false

    readonly property string outputName: modelData?.name ?? ""
    readonly property bool activeWorkspaceOnly: _activeWorkspaceOnly
    readonly property var layers: Array.from(_layers.values())
    readonly property bool preflightReady: {
        const wanted = _wantedLayers();
        return wanted.length > 0 && wanted.every(spec => _layers.get(spec.key)?.preflightReady);
    }
    readonly property string preflightError: {
        if (_creationError)
            return _creationError;
        for (const spec of _wantedLayers()) {
            const error = _layers.get(spec.key)?.preflightError;
            if (error)
                return error;
        }
        return "";
    }
    // 视频始终请求单屏共享背景，保留已保存的工作区独立设置。
    readonly property bool _requestedWorkspaceOnly: currentWorkspaceOnly && !isVideoSource && workspaces.length > 0
    property bool _activeWorkspaceOnly: false
    property var _layers: new Map()
    property string _creationError: ""

    onCurrentWorkspaceOnlyChanged: Qt.callLater(output._syncLayers)
    onIsVideoSourceChanged: Qt.callLater(output._syncLayers)
    onWorkspacesChanged: Qt.callLater(output._syncLayers)
    onLayerComponentChanged: Qt.callLater(output._syncLayers)
    Component.onCompleted: Qt.callLater(output._syncLayers)

    function _wantedLayers(): list<var> {
        if (!output._requestedWorkspaceOnly)
            return [{ key: "shared", workspaceId: null, namespace: "dms-niri-parallax" }];
        return output.workspaces.map(workspace => ({
            key: workspace.background_namespace,
            workspaceId: workspace.id,
            namespace: workspace.background_namespace
        }));
    }

    // 同屏工作区列表发生变化时差量创建；焦点事件不重建已有图层或图片。
    function _syncLayers(): void {
        if (!output.layerComponent)
            return;
        const wanted = output._wantedLayers();
        const nextLayers = new Map(output._layers);
        output._creationError = "";
        for (const spec of wanted) {
            if (nextLayers.has(spec.key))
                continue;
            const layer = output.layerComponent.createObject(output, {
                wallpaperOutput: output,
                workspaceId: spec.workspaceId,
                layerNamespace: spec.namespace
            });
            if (!layer) {
                output._creationError = "无法创建壁纸图层";
                continue;
            }
            output._observeLayer(layer);
            nextLayers.set(spec.key, layer);
        }

        const ready = wanted.every(spec => nextLayers.get(spec.key)?.preflightReady);
        const nextScoped = output._requestedWorkspaceOnly;
        if (ready)
            output._activeWorkspaceOnly = nextScoped;

        const keep = new Set(wanted.map(spec => spec.key));
        // 目标预检失败时保留旧模式；已删除的工作区不再保留图片。
        if (!ready) {
            if (!output._activeWorkspaceOnly)
                keep.add("shared");
            else {
                const existingIds = new Set(output.workspaces.map(workspace => workspace.id));
                for (const [key, layer] of nextLayers) {
                    if (existingIds.has(layer.workspaceId))
                        keep.add(key);
                }
            }
        }
        for (const [key, layer] of Array.from(nextLayers)) {
            if (!keep.has(key)) {
                nextLayers.delete(key);
                layer.destroy();
            }
        }
        output._layers = nextLayers;
    }

    function _scheduleSync(): void {
        Qt.callLater(output._syncLayers);
    }

    function _observeLayer(layer: var): void {
        layer.preflightReadyChanged.connect(output._scheduleSync);
        layer.preflightErrorChanged.connect(output._scheduleSync);
    }
}
