pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import "Parallax.js" as Parallax

Item {
    id: content

    required property string wallpaperPath
    required property string fillMode
    property bool isVideoSource: false
    property bool overscanEnabled: true
    property bool blurEnabled: false
    required property real targetProgress
    required property bool animate

    readonly property bool hasWallpaper: _displayedImage !== null
    readonly property string displayedPath: _displayedImage ? String(_displayedImage.source) : ""
    readonly property rect imageRect: _displayedImage
        ? Qt.rect(_displayedImage.x, _displayedImage.y, _displayedImage.width, _displayedImage.height)
        : Qt.rect(0, 0, 0, 0)
    readonly property bool preflightReady: _readyRequest === _request
    readonly property string preflightError: _request.error ?? _currentLoadError

    readonly property var _request: Parallax.imageRequest(wallpaperPath, fillMode, isVideoSource)
    readonly property string _currentLoadError: _startedRequest === _request ? _loadError : ""
    property var _startedRequest: null
    property var _readyRequest: null
    property string _loadError: ""
    property Image _candidateImage: null
    property Image _displayedImage: null
    property real _displayProgress: targetProgress

    clip: true
    layer.enabled: blurEnabled && hasWallpaper && visible
    layer.effect: layer.enabled ? blurEffect : null

    Component {
        id: blurEffect

        MultiEffect {
            blurEnabled: true
            blur: 0.8
            blurMax: 75
            autoPaddingEnabled: false
        }
    }

    // 只动画化列进度，换图和输出尺寸变化直接按当前进度重新取景。
    Behavior on _displayProgress {
        enabled: content.animate && content.overscanEnabled
        NumberAnimation {
            duration: 350
            easing.type: Easing.OutCubic
        }
    }

    // 延迟任务由内容持有，Loader 卸载时一并失效，避免在无效上下文创建图片。
    Timer {
        id: startLoadTimer

        interval: 0
        repeat: false
        onTriggered: content._startLoad()
    }

    Timer {
        id: finishLoadTimer

        interval: 0
        repeat: false
        onTriggered: content._finishLoad()
    }

    on_RequestChanged: startLoadTimer.restart()
    Component.onCompleted: startLoadTimer.restart()

    // 每次请求独占一个候选图，过期结果永远不能替换已显示的图。
    function _startLoad(): void {
        const request = content._request;
        if (content._startedRequest === request)
            return;

        content._loadError = "";
        content._startedRequest = request;
        if (content._candidateImage) {
            const outdated = content._candidateImage;
            content._candidateImage = null;
            outdated.destroy();
        }
        if (!request.url)
            return;

        content._candidateImage = imageComponent.createObject(content, {
            source: request.url
        });
        if (!content._candidateImage)
            content._loadError = "无法创建图片加载组件";
        else
            finishLoadTimer.restart();
    }

    // Qt 在 statusChanged 后更新帧数；合并到下一轮再读取完整解码结果。
    function _finishLoad(): void {
        const candidate = content._candidateImage;
        if (!candidate || content._startedRequest !== content._request)
            return;
        if (candidate.status !== Image.Ready && candidate.status !== Image.Error)
            return;

        content._candidateImage = null;
        const isMultiFrame = candidate.frameCount > 1;
        const hasSize = candidate.sourceSize.width > 0 && candidate.sourceSize.height > 0;
        if (candidate.status === Image.Error || !hasSize || isMultiFrame) {
            content._loadError = isMultiFrame ? "不支持多帧图片" : "图片无法读取或解码";
            candidate.destroy();
            return;
        }

        const previous = content._displayedImage;
        content._displayedImage = candidate;
        content._readyRequest = content._startedRequest;
        if (previous)
            previous.destroy();
    }

    Component {
        id: imageComponent

        Image {
            id: wallpaper

            readonly property real coverScale: {
                const size = sourceSize;
                return Parallax.coverScale(size.width, size.height,
                    content.width, content.height, content.overscanEnabled);
            }

            asynchronous: true
            autoTransform: true
            cache: false
            // fix: 缩放会重载同一张图，保留旧像素以免取景绑定停在临时的零尺寸。
            retainWhileLoading: true
            visible: content._displayedImage === wallpaper
            width: sourceSize.width * coverScale
            height: sourceSize.height * coverScale
            x: -Math.max(0, width - content.width)
                * (content.overscanEnabled ? content._displayProgress : Parallax.centerProgress)
            y: (content.height - height) / 2

            onStatusChanged: finishLoadTimer.restart()
        }
    }
}
