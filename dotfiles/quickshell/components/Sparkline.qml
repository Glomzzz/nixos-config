import QtQuick
import ".."

Item {
    id: root

    property var values: []
    property var secondaryValues: []
    property real maxValue: 100
    property color lineColor: Theme.blue
    property color secondaryColor: Theme.teal
    property real fillOpacity: 0.20
    property real lineWidth: 2.0

    implicitWidth: 160
    implicitHeight: 48

    // Never repaint while hidden (eliminates continuous background Canvas work)
    function repaint() {
        if (!root.visible || width <= 2 || height <= 2)
            return;
        canvas.requestPaint();
    }

    onVisibleChanged: {
        if (visible)
            repaint();
    }
    onValuesChanged: repaint()
    onSecondaryValuesChanged: repaint()
    onMaxValueChanged: repaint()
    onWidthChanged: repaint()
    onHeightChanged: repaint()
    onLineColorChanged: repaint()
    onSecondaryColorChanged: repaint()
    onFillOpacityChanged: repaint()
    onLineWidthChanged: repaint()
    Component.onCompleted: repaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true

        function rgbaStr(c, alpha) {
            const r = Math.round(Math.max(0, Math.min(1, c.r)) * 255);
            const g = Math.round(Math.max(0, Math.min(1, c.g)) * 255);
            const b = Math.round(Math.max(0, Math.min(1, c.b)) * 255);
            const a = Math.max(0, Math.min(1, alpha));
            return "rgba(" + r + "," + g + "," + b + "," + a + ")";
        }

        function computeScaleMax(primary, secondary) {
            if (root.maxValue > 0)
                return root.maxValue;
            let dataMax = 0;
            const scan = arr => {
                if (!arr || !arr.length)
                    return;
                for (let i = 0; i < arr.length; i++) {
                    const v = Number(arr[i]);
                    if (isFinite(v) && v > dataMax)
                        dataMax = v;
                }
            };
            scan(primary);
            scan(secondary);
            return Math.max(1.0, dataMax * 1.15);
        }

        function buildPoints(arr, scaleMax, w, h, padTop, padBottom, padRight) {
            const usableW = Math.max(1, w - padRight);
            const usableH = Math.max(1, h - padTop - padBottom);
            const n = arr.length;
            const pts = [];
            for (let i = 0; i < n; i++) {
                const raw = Number(arr[i]);
                const val = isFinite(raw) ? Math.max(0, Math.min(scaleMax, raw)) : 0;
                const x = n === 1 ? usableW : (i / (n - 1)) * usableW;
                const y = padTop + usableH * (1.0 - val / scaleMax);
                pts.push({ x: x, y: y });
            }
            return pts;
        }

        function traceSmoothLine(ctx, pts) {
            ctx.moveTo(pts[0].x, pts[0].y);
            if (pts.length === 2) {
                ctx.lineTo(pts[1].x, pts[1].y);
                return;
            }
            for (let i = 1; i < pts.length - 1; i++) {
                const midX = (pts[i].x + pts[i + 1].x) * 0.5;
                const midY = (pts[i].y + pts[i + 1].y) * 0.5;
                ctx.quadraticCurveTo(pts[i].x, pts[i].y, midX, midY);
            }
            const last = pts[pts.length - 1];
            ctx.lineTo(last.x, last.y);
        }

        function drawSeries(ctx, arr, color, fillAlpha, scaleMax, w, h, padTop, padBottom, padRight, showLiveDot) {
            if (!arr || arr.length === 0)
                return;
            const baselineY = h - padBottom;
            if (arr.length === 1) {
                const singlePts = buildPoints(arr, scaleMax, w, h, padTop, padBottom, padRight);
                const y = singlePts[0].y;
                ctx.beginPath();
                ctx.moveTo(0, y);
                ctx.lineTo(w - padRight, y);
                ctx.strokeStyle = rgbaStr(color, 0.9);
                ctx.lineWidth = root.lineWidth;
                ctx.lineCap = "round";
                ctx.stroke();
                return;
            }

            const pts = buildPoints(arr, scaleMax, w, h, padTop, padBottom, padRight);

            if (fillAlpha > 0) {
                const grad = ctx.createLinearGradient(0, padTop, 0, baselineY);
                grad.addColorStop(0.0, rgbaStr(color, fillAlpha));
                grad.addColorStop(1.0, rgbaStr(color, 0.0));
                ctx.beginPath();
                traceSmoothLine(ctx, pts);
                ctx.lineTo(pts[pts.length - 1].x, baselineY);
                ctx.lineTo(pts[0].x, baselineY);
                ctx.closePath();
                ctx.fillStyle = grad;
                ctx.fill();
            }

            ctx.beginPath();
            traceSmoothLine(ctx, pts);
            ctx.strokeStyle = rgbaStr(color, 0.96);
            ctx.lineWidth = root.lineWidth;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.stroke();

            if (showLiveDot) {
                const last = pts[pts.length - 1];
                ctx.beginPath();
                ctx.arc(last.x, last.y, 4.5, 0, Math.PI * 2);
                ctx.fillStyle = rgbaStr(color, 0.28);
                ctx.fill();

                ctx.beginPath();
                ctx.arc(last.x, last.y, 2.2, 0, Math.PI * 2);
                ctx.fillStyle = rgbaStr(color, 1.0);
                ctx.fill();
            }
        }

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, w, h);
            if (w <= 2 || h <= 2)
                return;

            const padTop = Math.max(4, root.lineWidth + 2);
            const padBottom = Math.max(2, root.lineWidth * 0.6);
            const padRight = 5;
            const usableH = Math.max(1, h - padTop - padBottom);
            const primary = root.values || [];
            const secondary = root.secondaryValues || [];
            const scaleMax = computeScaleMax(primary, secondary);

            // Subtle horizontal reference gridlines (50% & baseline)
            ctx.strokeStyle = rgbaStr(Theme.overlay0, 0.16);
            ctx.lineWidth = 1;
            const midY = Math.round(padTop + usableH * 0.5) + 0.5;
            ctx.beginPath();
            ctx.moveTo(0, midY);
            ctx.lineTo(w - padRight, midY);
            ctx.stroke();

            ctx.strokeStyle = rgbaStr(Theme.overlay0, 0.26);
            ctx.beginPath();
            ctx.moveTo(0, h - padBottom);
            ctx.lineTo(w - padRight, h - padBottom);
            ctx.stroke();

            if (secondary.length > 0)
                drawSeries(ctx, secondary, root.secondaryColor, root.fillOpacity * 0.58, scaleMax, w, h, padTop, padBottom, padRight, false);
            if (primary.length > 0)
                drawSeries(ctx, primary, root.lineColor, root.fillOpacity, scaleMax, w, h, padTop, padBottom, padRight, true);
        }
    }
}
