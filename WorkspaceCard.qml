import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "WindowGeometry.js" as WindowGeometry
import "WindowModel.js" as WindowModel

BorderSurface {
  id: root

  required property int workspaceId
  property var workspace: null
  property var overview: null
  property bool focused: false
  property bool keyboardSelected: false
  property var draggedToplevel: null
  property bool livePreviews: false
  property int toplevelRevision: 0
  property bool isSpecial: false
  property bool overlayBadge: false
  property real previewInset: 4

  readonly property bool isScratchpad: root.isSpecial
    || WindowModel.isSpecialWorkspace(root.workspace)

  onDropHoveredChanged: {
    if (dropHovered && root.draggedToplevel && overview) {
      if (root.isScratchpad) {
        overview.showDemoHint("DRAG → SCRATCHPAD", true)
      } else {
        var wsLabel = (root.workspace && root.workspace.name) ? root.workspace.name : root.workspaceId
        overview.showDemoHint("DRAG → WS " + wsLabel, true)
      }
    }
  }

  readonly property var effectiveToplevels: {
    // `lastIpcObject` changes after refreshToplevels() completes. Reading this
    // revision makes that asynchronous, event-driven update invalidate the
    // effective array even though the ObjectModel membership did not change.
    var revision = root.toplevelRevision
    var activeAddr = Hyprland.activeToplevel ? Hyprland.activeToplevel.address : ""
    return WindowModel.resolveWorkspacePreviews(
      workspace ? workspace.toplevels.values : [], activeAddr)
  }
  readonly property var toplevelModel: effectiveToplevels
  readonly property int windowCount: effectiveToplevels.length
  readonly property bool occupied: windowCount > 0

  readonly property real previewSpacing: Math.max(1, Style.spacing.xs || 2)
  readonly property var workspaceMonitor: WindowGeometry.workspaceMonitor(
    workspace, Hyprland.monitors ? Hyprland.monitors.values : []) || Hyprland.focusedMonitor

  readonly property int draggedSourceWorkspaceId: draggedToplevel && draggedToplevel.workspace
    ? Number(draggedToplevel.workspace.id) : -1
  readonly property bool validDropTarget: draggedToplevel !== null
    && String(draggedToplevel.address || "") !== ""
    && ((workspaceId > 0 || root.isScratchpad) || root.workspace !== null)
    && draggedSourceWorkspaceId !== workspaceId
  readonly property bool dropHovered: validDropTarget && dropArea.containsDrag

  // Current active workspace in overview: selected via keyboard or initially focused.
  readonly property bool isCurrent: root.keyboardSelected
    || (root.focused && (root.overview ? root.overview.selectedCardIndex < 0 : true))
  readonly property bool cardHovered: cardMouseArea.containsMouse
  readonly property bool highlighted: cardHovered && !isCurrent

  // ── Border widths ─────────────────────────────────────────────────────────
  readonly property int activeBorderWidth: Math.max(Style.space(2), Style.focusBorderWidth)
  readonly property int normalBorderWidth: Math.max(1, Style.normalBorderWidth)

  // ── Border styling ────────────────────────────────────────────────────────
  readonly property color cardBorderColor: {
    if (dropHovered) return Commons.Color.accent
    if (validDropTarget) return Util.alpha(Commons.Color.accent, 0.65)
    if (isCurrent) return Commons.Color.accent
    if (highlighted) return Util.alpha(Commons.Color.menu.text, 0.70)
    return Commons.Color.menu.border
  }
  readonly property int cardBorderWidth: (dropHovered || isCurrent) ? activeBorderWidth : normalBorderWidth
  readonly property var cardBorderSpec: Border.flat(cardBorderColor, cardBorderWidth)

  // ── Workspace Card Opacity ────────────────────────────────────────────────
  // The active workspace is fully opaque (1.0). Inactive workspaces are slightly
  // dimmed (0.90) so their windows remain clearly visible while letting the user
  // instantly identify their current workspace.
  readonly property real cardOpacity: {
    if (root.dropHovered) return 1.0
    if (root.draggedToplevel !== null) {
      return root.validDropTarget ? 0.95 : 0.60
    }
    if (root.isCurrent) return 1.0
    if (root.cardHovered) return 0.95
    return 0.90
  }

  signal workspaceActivated(bool occupied)
  signal windowActivated(var toplevel)
  signal windowDragStarted(var toplevel)
  signal windowDragFinished(var toplevel)
  signal windowDropped(var toplevel)

  Connections {
    target: Hyprland
    function onActiveToplevelChanged() { root.toplevelRevision++ }
  }

  // Track the completion of Quickshell's compositor-data refresh for existing
  // clients. This creates no visual delegate or capture for hidden members.
  Repeater {
    model: root.workspace ? root.workspace.toplevels : []

    Item {
      required property var modelData

      Connections {
        target: modelData
        function onLastIpcObjectChanged() { root.toplevelRevision++ }
      }
    }
  }

  function screenForMonitor(monitor) {
    if (!monitor) return null
    var screens = Quickshell.screens || []
    for (var i = 0; i < screens.length; i++) {
      if (screens[i] && screens[i].name === monitor.name) return screens[i]
    }
    return null
  }

  radius: 0
  // Active and highlighted workspaces get full opaque background; resting gets near-opaque
  color: "transparent"
  borderSpec: Border.none()
  clip: false
  opacity: root.cardOpacity

  Behavior on opacity {
    NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
  }

  JiggleSurface {
    id: physics
    controller: root.overview ? root.overview.jiggleController : null
    workspace: String(root.workspaceId)
    active: root.livePreviews && root.visible
    validDropTarget: root.validDropTarget
    dropHovered: root.dropHovered
  }
  Rectangle {
    id: cardVisual
    anchors.fill: parent
    radius: root.radius
    color: (root.isCurrent || root.highlighted) ? Commons.Color.menu.background
      : (root.occupied ? Util.alpha(Commons.Color.menu.background, 0.96) : Util.alpha(Commons.Color.menu.background, 0.88))
    clip: true
    transform: Translate { x: physics.offsetX; y: physics.offsetY }
  }
  Item {
    id: visualCanvas
    parent: cardVisual
    x: previewArea.x; y: previewArea.y
    width: previewArea.width; height: previewArea.height
    z: 5
  }

  // Full-card click & hover tracking — sits below all interactive children.
  MouseArea {
    id: cardMouseArea
    anchors.fill: parent
    z: 1
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.workspaceActivated(root.occupied)
    onWheel: function(wheel) {
      var isTouchpadScroll = Boolean(wheel.pixelDelta && (wheel.pixelDelta.x !== 0 || wheel.pixelDelta.y !== 0))
      var isRailSecondary = Boolean(root.overview && root.overview.overviewMode === "focused" && !root.isPrimary)

      if (isRailSecondary && (isTouchpadScroll || (root.overview && root.overview.railScrollNeeded))) {
        if (root.overview && typeof root.overview.scrollRail === "function") {
          root.overview.scrollRail(wheel.angleDelta.y)
        }
      } else if (root.overview && typeof root.overview.handleCardWheel === "function") {
        root.overview.handleCardWheel(root.isPrimary, wheel.angleDelta.x, wheel.angleDelta.y)
      } else if (root.overview && typeof root.overview.scrollRail === "function") {
        root.overview.scrollRail(wheel.angleDelta.y)
      }
    }
  }

  // Drag/keyboard/active fill overlay — provides surface tint during drag,
  // hover elevation, keyboard navigation, or subtle active state sheen.
  Rectangle {
    parent: cardVisual
    anchors.fill: parent
    z: 2
    color: root.dropHovered
      ? Style.selectedFillFor(Commons.Color.menu.text, Commons.Color.accent)
      : (root.validDropTarget
        ? Style.hoverFillFor(Commons.Color.menu.text, Commons.Color.accent)
        : (root.isCurrent
          ? Util.alpha(Commons.Color.accent, 0.05)
          : (root.highlighted
            ? Util.alpha(Commons.Color.menu.text, 0.05)
            : Util.alpha(Commons.Color.menu.text, 0.02))))

    Behavior on color {
      ColorAnimation { duration: 100 }
    }
  }

  // ── Workspace Header ───────────────────────────────────────────────────────
  // KDE-style top area with prominent number badge.
  Item {
    id: cardHeader
    parent: cardVisual
    z: 30
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.topMargin: Style.spacing.sm
    anchors.leftMargin: Style.spacing.md
    height: Math.max(Style.space(22), badgeLabel.implicitHeight + Style.spacing.xs * 2)

    // Number badge
    Rectangle {
      id: badge
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      height: cardHeader.height
      width: Math.max(height, badgeLabel.implicitWidth + Style.spacing.md * 2)
      radius: Math.min(Style.cornerRadius, Style.space(6))
      color: root.isCurrent
        ? Commons.Color.accent
        : (root.overlayBadge ? Commons.Color.menu.background
          : (root.highlighted
            ? Util.alpha(Commons.Color.menu.text, 0.16)
            : Util.alpha(Commons.Color.menu.text, 0.10)))
      border.width: root.isCurrent ? 0 : 1
      border.color: root.isCurrent
        ? "transparent"
        : (root.highlighted
          ? Util.alpha(Commons.Color.menu.border, 0.60)
          : Util.alpha(Commons.Color.menu.border, 0.38))

      Behavior on color {
        ColorAnimation { duration: 100 }
      }

      Text {
        id: badgeLabel
        anchors.centerIn: parent
        text: (root.workspace && root.workspace.name && !root.isScratchpad && root.workspace.name !== String(root.workspaceId))
          ? (Number(root.workspace.name) === 10 ? "0" : root.workspace.name)
          : WindowModel.workspaceBadgeText(root.workspaceId, root.isScratchpad)
        font.family: Style.font.menuFamily
        font.pixelSize: Style.font.body
        font.bold: true
        color: root.isCurrent ? Commons.Color.menu.scrim : Commons.Color.menu.text
        opacity: root.isCurrent ? 1.0 : (root.highlighted ? 0.95 : 0.85)

        Behavior on opacity {
          NumberAnimation { duration: 100 }
        }
      }
    }
  }

  // ── Preview area ───────────────────────────────────────────────────────────
  Item {
    id: previewArea
    z: 5
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.topMargin: root.overlayBadge ? root.previewInset : cardHeader.y + cardHeader.height + Style.spacing.xs
    anchors.bottomMargin: root.overlayBadge ? root.previewInset : Style.spacing.sm
    anchors.leftMargin: root.overlayBadge ? root.previewInset : Style.spacing.sm
    anchors.rightMargin: root.overlayBadge ? root.previewInset : Style.spacing.sm

    // Empty hint: subtle centred dot.
    Text {
      parent: visualCanvas
      visible: !root.occupied
      anchors.centerIn: parent
      text: "·"
      color: Commons.Color.menu.text
      opacity: root.isCurrent ? 0.55 : (root.highlighted ? 0.40 : 0.25)
      font.family: Style.font.menuFamily
      font.pixelSize: Style.font.displayLarge
      verticalAlignment: Text.AlignVCenter
      horizontalAlignment: Text.AlignHCenter
    }

    Item {
      id: spatialPreview
      anchors.fill: parent

      readonly property real scrollingSpacing: Math.max(Style.space(8), root.previewSpacing)

      readonly property var scrollingGeometries: {
        var revision = root.toplevelRevision
        var tops = root.effectiveToplevels
        var ipcs = []
        for (var i = 0; i < tops.length; i++) {
          var p = tops[i]
          var top = (p && p.toplevel) ? p.toplevel : p
          ipcs.push((p && p.lastIpcObject) ? p.lastIpcObject : (top ? top.lastIpcObject : null))
        }
        var mon = root.workspaceMonitor || Hyprland.focusedMonitor
        return WindowGeometry.scrollingGridForWorkspace(
          root.workspace,
          ipcs,
          mon,
          root.screenForMonitor(mon),
          spatialPreview.width,
          spatialPreview.height,
          spatialPreview.scrollingSpacing)
      }

      property var previewMap: ({})

      function syncPreviews() {
        previewMap = WindowModel.syncPreviewDelegates(
          spatialPreview,
          previewMap,
          root.effectiveToplevels,
          windowPreviewComponent,
          {
            initialProps: function(p, i) {
              return {
                modelData: p,
                itemIndex: i,
                toplevel: (p && p.activeMember) ? p.activeMember : (p && p.toplevel ? p.toplevel : null)
              }
            },
            onUpdate: function(del, p, i) {
              del.itemIndex = i
              del.modelData = p
              var targetTop = (p && p.activeMember) ? p.activeMember : (p && p.toplevel ? p.toplevel : null)
              if (del.toplevel !== targetTop) {
                del.toplevel = targetTop
              }
            }
          }
        )
      }

      Component.onCompleted: syncPreviews()

      Connections {
        target: root
        function onEffectiveToplevelsChanged() {
          spatialPreview.syncPreviews()
        }
      }

      Component {
        id: windowPreviewComponent

        WindowPreview {
          id: previewItem
          visualParent: visualCanvas
          physicsOverview: root.overview
          required property var modelData
          property int itemIndex: 0

          readonly property var previewToplevel: modelData && modelData.toplevel ? modelData.toplevel : modelData
          readonly property var previewIpc: (modelData && modelData.lastIpcObject)
            ? modelData.lastIpcObject
            : (previewToplevel ? previewToplevel.lastIpcObject : null)

          readonly property var targetMonitor: root.workspaceMonitor || (previewToplevel && previewToplevel.monitor ? previewToplevel.monitor : Hyprland.focusedMonitor)
          readonly property var targetScreen: root.screenForMonitor(targetMonitor)

          readonly property var previewGeometry: WindowGeometry.previewGeometry(
            previewIpc,
            targetMonitor,
            targetScreen,
            spatialPreview.width,
            spatialPreview.height,
            Math.min(spatialPreview.width, Math.max(Style.space(56), spatialPreview.width * 0.15)),
            Math.min(spatialPreview.height, Math.max(Style.space(40), spatialPreview.height * 0.20)))
          readonly property var scrollingGeometry: spatialPreview.scrollingGeometries
            && itemIndex >= 0 && itemIndex < spatialPreview.scrollingGeometries.length
            ? spatialPreview.scrollingGeometries[itemIndex]
            : null
          readonly property var displayGeometry: scrollingGeometry
            ? scrollingGeometry
            : (previewGeometry.valid
              ? previewGeometry
              : WindowGeometry.fallbackGeometry(itemIndex, root.windowCount,
                spatialPreview.width, spatialPreview.height, root.previewSpacing))

          readonly property real dpr: root.overlayBadge && root.overview
            ? root.overview.gridDpr
            : ((targetMonitor && targetMonitor.scale > 0) ? targetMonitor.scale
              : ((targetScreen && targetScreen.devicePixelRatio) ? targetScreen.devicePixelRatio : 1.0))

          x: WindowGeometry.snapToDevicePixels(displayGeometry.x, dpr)
          y: WindowGeometry.snapToDevicePixels(displayGeometry.y, dpr)
          width: Math.max(1, WindowGeometry.snapToDevicePixels(displayGeometry.width, dpr))
          height: Math.max(1, WindowGeometry.snapToDevicePixels(displayGeometry.height, dpr))
          z: itemIndex + 1
          toplevel: previewToplevel
          workspaceHighlighted: root.isCurrent && root.windowCount > 1
          gridTile: Boolean(previewItem.scrollingGeometry)
          headerLeftInset: (previewItem.scrollingGeometry && root.overlayBadge
            && previewItem.x <= cardHeader.x + cardHeader.width
            && previewItem.y <= cardHeader.y + cardHeader.height)
            ? (cardHeader.x + cardHeader.width - previewItem.x + Style.spacing.sm) : 0
          isFocusedWindow: Boolean(previewItem.scrollingGeometry && Hyprland.activeToplevel
            && previewToplevel && previewToplevel.address === Hyprland.activeToplevel.address)
          isGroup: Boolean(modelData && modelData.isGroup)
          groupMembers: (modelData && modelData.members) ? modelData.members : []
          liveCaptureEnabled: root.livePreviews && root.visible && previewArea.visible
          onActivated: root.windowActivated(previewToplevel)
          onTabActivated: function(targetToplevel) { root.windowActivated(targetToplevel) }
          onDragStarted: root.windowDragStarted(previewToplevel)
          onDragFinished: root.windowDragFinished(previewToplevel)
        }
      }
    }
  }

  DropArea {
    id: dropArea
    anchors.fill: parent
    z: 20
    keys: ["omarchy-window"]
    enabled: root.validDropTarget

    onDropped: function(drop) {
      if (!root.validDropTarget || !drop.source || !drop.source.toplevel) {
        drop.accepted = false
        return
      }
      drop.acceptProposedAction()
      root.windowDropped(drop.source.toplevel)
    }
  }

  // ── Dedicated Topmost Border Overlay ────────────────────────────────────────
  // Topmost visual overlay (z: 100) ensuring the outer card border is rendered above
  // all preview canvases, screencopy buffers, tint overlays, and child chrome.
  Rectangle {
    id: borderOverlay
    parent: cardVisual
    anchors.fill: parent
    z: 100
    color: "transparent"
    radius: root.radius
    border.width: root.windowCount > 1 ? 0 : root.cardBorderWidth
    border.color: root.cardBorderColor
  }
}
