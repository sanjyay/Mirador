import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "WindowGeometry.js" as WindowGeometry
import "WindowModel.js" as WindowModel

Item {
  id: root

  required property var overview
  property bool livePreviews: false
  property int toplevelRevision: 0

  readonly property var cardModel: overview ? overview.overviewCardModel : []
  readonly property int cardCount: cardModel.length
  readonly property int currentIndex: overview ? overview.selectedCardIndex : 0

  // The same safe monitor rectangle and desktop proportions used by the grid.
  readonly property real dpr: overview ? overview.gridDpr : 1
  readonly property var viewport: overview ? overview.gridViewport
    : WindowGeometry.snapRectToDevicePixels({ x: 0, y: 0, width: width, height: height }, dpr, true)
  readonly property real monitorAspect: WindowGeometry.workspaceAspectRatio(
    overview ? overview.targetMonitor : null, overview ? overview.targetScreen : null)
  readonly property real sideScale: 0.68
  readonly property real sideOpacity: 0.58
  readonly property var layoutGeometry: WindowGeometry.carouselGeometry(
    viewport.width, viewport.height, monitorAspect, {
      count: cardCount, spacing: Style.space(24), sideVisibility: 0.8, previewSizeMultiplier: 1.32,
      previewInset: overview ? overview.gridPreviewInset : 4,
      indicatorHeight: Style.space(26), indicatorSpacing: Style.space(12), sideScale: sideScale
    })
  readonly property real centerPreviewWidth: layoutGeometry.previewWidth
  readonly property real centerPreviewHeight: layoutGeometry.previewHeight
  readonly property real previewInset: WindowGeometry.snapToDevicePixels(layoutGeometry.previewInset, dpr)
  readonly property real slotDistance: layoutGeometry.slotDistance
  readonly property real screenCenterX: layoutGeometry.centerX
  readonly property var indicatorGeometry: WindowGeometry.snapRectToDevicePixels({
    x: 0, y: layoutGeometry.indicatorY,
    width: viewport.width, height: layoutGeometry.indicatorHeight
  }, dpr)

  onSlotDistanceChanged: resetTo(currentIndex)
  onCurrentIndexChanged: {
    rememberSelectedWorkspace()
    Qt.callLater(ensureIndicatorVisible)
  }
  onCardCountChanged: Qt.callLater(ensureIndicatorVisible)
  onCardModelChanged: rebaseTrack()

  function ensureIndicatorVisible() {
    var pill = indicatorRepeater.itemAt(currentIndex)
    if (!pill) return
    var target = indicatorRow.x + pill.x + pill.width / 2 - indicatorFlick.width / 2
    indicatorFlick.contentX = Math.max(0, Math.min(target, indicatorFlick.contentWidth - indicatorFlick.width))
  }

  // ── Animated Scrolling for Available Workspaces Strip ──────────────────────
  property string trackModelKey: ""
  property string selectedWorkspaceKey: ""
  readonly property real targetOffset: currentIndex >= 0 ? currentIndex * slotDistance : 0
  property real trackOffset: targetOffset
  property bool animatingEnabled: false

  onTargetOffsetChanged: {
    trackOffset = targetOffset
  }

  Behavior on trackOffset {
    enabled: root.animatingEnabled
    NumberAnimation {
      duration: 150
      easing.type: Easing.OutCubic
    }
  }

  function resetTo(index) {
    animatingEnabled = false
    var idx = index >= 0 ? index : 0
    trackOffset = idx * slotDistance
    Qt.callLater(function() {
      root.animatingEnabled = true
    })
  }

  function workspaceKey(card) {
    return typeof card === "object" ? (card.isScratchpad ? "scratchpad" : String(card.workspaceId)) : String(card)
  }
  function modelKey() {
    var keys = []
    for (var i = 0; i < cardModel.length; i++) keys.push(workspaceKey(cardModel[i]))
    return keys.join(",")
  }
  function rememberSelectedWorkspace() {
    // A count clamp can notify before the model-change handler. Do not replace
    // the previous workspace identity with the card at a transient new index.
    if (modelKey() !== trackModelKey) return
    selectedWorkspaceKey = currentIndex >= 0 && currentIndex < cardModel.length
      ? workspaceKey(cardModel[currentIndex]) : ""
  }
  function rebaseTrack() {
    var nextKey = modelKey()
    if (nextKey === trackModelKey) return
    animatingEnabled = false
    trackModelKey = nextKey
    var preservedIndex = -1
    for (var i = 0; i < cardModel.length; i++) {
      if (workspaceKey(cardModel[i]) === selectedWorkspaceKey) { preservedIndex = i; break }
    }
    if (overview && preservedIndex >= 0 && preservedIndex !== currentIndex)
      overview.selectedCardIndex = preservedIndex
    rememberSelectedWorkspace()
    trackOffset = targetOffset
    // All index/focus bindings now refer to the same surviving workspace.
    Qt.callLater(function() { root.resetTo(root.currentIndex) })
  }

  function step(delta) {
    // Selection state is driven by overview.selectedCardIndex which binds to targetOffset
  }

  function moveWindowSelection(dx, dy) {
    if (!overview || currentIndex < 0) return false
    var slot = workspaceRepeater.itemAt(currentIndex)
    if (!slot) return false
    var items = slot.windowNavigationItems()
    if (!items || items.length === 0) {
      overview.selectedWindowAddress = ""
      return true
    }

    var currentWindowIndex = -1
    for (var i = 0; i < items.length; i++) {
      if (items[i].address === overview.selectedWindowAddress) {
        currentWindowIndex = items[i].index
        break
      }
    }

    if (items.length === 1) {
      overview.selectedWindowAddress = items[0].address
      return true
    }

    var nextIndex = WindowGeometry.cyclicCardMove(items, currentWindowIndex, dx, dy)
    for (var n = 0; n < items.length; n++) {
      if (items[n].index === nextIndex) {
        overview.selectedWindowAddress = items[n].address
        return true
      }
    }
    return true
  }

  Connections {
    target: Hyprland
    function onActiveToplevelChanged() { root.toplevelRevision++ }
  }

  // If a close request is refused, let the existing 1500ms close marker expire
  // and restore its preview without polling or another compositor refresh.
  Connections {
    target: root.overview
    function onClosingWindowAddressesChanged() {
      if (root.overview && Object.keys(root.overview.closingWindowAddresses).length)
        closingPreviewExpiry.restart()
    }
  }
  Timer { id: closingPreviewExpiry; interval: 1500; onTriggered: root.toplevelRevision++ }
  onVisibleChanged: if (!visible) closingPreviewExpiry.stop()

  function screenForMonitor(monitor) {
    if (!monitor) return null
    var screens = Quickshell.screens || []
    for (var i = 0; i < screens.length; i++) {
      if (screens[i] && screens[i].name === monitor.name) return screens[i]
    }
    return null
  }

  // Dismiss when clicking outside cards on the backdrop
  MouseArea {
    anchors.fill: parent
    z: 0
    onClicked: {
      if (overview) overview.dismiss()
    }
  }

  // ── Horizontal Strip: Exactly One Card Per Available Workspace ────────────
  Item {
    id: carouselTrack
    x: root.viewport.x
    y: root.viewport.y
    width: root.viewport.width
    height: WindowGeometry.snapToDevicePixels(root.layoutGeometry.contentHeight, root.dpr)
    clip: true
    z: 10

    Repeater {
      id: workspaceRepeater
      model: root.cardModel

      Item {
        id: slotItem
        required property var modelData
        required property int index

        readonly property int workspaceId: typeof modelData === "object" ? modelData.workspaceId : modelData
        readonly property bool isScratchpad: typeof modelData === "object" && Boolean(modelData.isScratchpad)

        readonly property var workspace: root.overview ? root.overview.workspaceById(workspaceId) : null
        readonly property var wsMonitor: WindowGeometry.workspaceMonitor(
          workspace, Hyprland.monitors ? Hyprland.monitors.values : []) || Hyprland.focusedMonitor

        // Toplevel preview model resolution
        readonly property var effectiveToplevels: {
          var rev = root.toplevelRevision
          var activeAddr = Hyprland.activeToplevel ? Hyprland.activeToplevel.address : ""
          var clients = workspace ? workspace.toplevels.values : []
          var closing = root.overview ? root.overview.recentClosingWindowAddresses() : ({})
          return WindowModel.resolveWorkspacePreviews(clients, activeAddr, closing)
        }
        readonly property int windowCount: effectiveToplevels.length
        readonly property bool occupied: windowCount > 0

        readonly property var scrollingGeometries: {
          var revision = slotItem.toplevelRevision
          var tops = slotItem.effectiveToplevels
          var ipcs = []
          for (var i = 0; i < tops.length; i++) {
            var p = tops[i]
            var top = (p && p.toplevel) ? p.toplevel : p
            ipcs.push((p && p.lastIpcObject) ? p.lastIpcObject : (top ? top.lastIpcObject : null))
          }
          var mon = slotItem.wsMonitor || Hyprland.focusedMonitor
          return WindowGeometry.scrollingGridForWorkspace(
            slotItem.workspace,
            ipcs,
            mon,
            root.screenForMonitor(mon),
            previewBox.width,
            previewBox.height,
            Math.max(Style.space(8), Style.spacing.xs))
        }

        function windowNavigationItems() {
          var items = []
          var scrolling = slotItem.scrollingGeometries
          for (var i = 0; i < effectiveToplevels.length; i++) {
            var previewModel = effectiveToplevels[i]
            var previewTop = previewModel && previewModel.activeMember
              ? previewModel.activeMember
              : (previewModel && previewModel.toplevel ? previewModel.toplevel : previewModel)
            var previewIpc = previewModel && previewModel.lastIpcObject
              ? previewModel.lastIpcObject
              : (previewTop ? previewTop.lastIpcObject : null)
            var geometry = (scrolling && i < scrolling.length && scrolling[i])
              ? scrolling[i]
              : WindowGeometry.previewGeometry(
                previewIpc,
                wsMonitor || Hyprland.focusedMonitor,
                root.screenForMonitor(wsMonitor || Hyprland.focusedMonitor),
                previewBox.width,
                previewBox.height,
                Math.min(previewBox.width, Math.max(Style.space(48), previewBox.width * 0.15)),
                Math.min(previewBox.height, Math.max(Style.space(36), previewBox.height * 0.20)))
            if (!geometry.valid) {
              geometry = WindowGeometry.fallbackGeometry(
                i, windowCount, previewBox.width, previewBox.height, Style.spacing.xs)
            }
            geometry = WindowGeometry.snapRectToDevicePixels(geometry, root.dpr)
            var address = WindowModel.normalizedAddress(
              (previewTop && previewTop.address)
                || (previewTop && previewTop.lastIpcObject && previewTop.lastIpcObject.address))
            if (!address) continue
            items.push({
              index: i,
              address: address,
              x: geometry.x,
              y: geometry.y,
              width: geometry.width,
              height: geometry.height,
              centerX: geometry.x + geometry.width / 2,
              centerY: geometry.y + geometry.height / 2,
              isInsertion: false
            })
          }
          return items
        }

        // Spatial Positioning on Linear Strip
        readonly property real cardCenterX: root.screenCenterX + (index * root.slotDistance - root.trackOffset)
        readonly property real pixelDist: Math.abs(root.screenCenterX - cardCenterX)
        readonly property real normDist: pixelDist / root.slotDistance

        readonly property real itemOpacity: normDist <= 1.0
          ? (1.0 - normDist * (1.0 - root.sideOpacity))
          : Math.max(0.15, root.sideOpacity * (1.0 - (normDist - 1.0) * 0.5))

        readonly property bool isHero: index === root.currentIndex

        readonly property var cardGeometry: WindowGeometry.snapRectToDevicePixels(
          WindowGeometry.carouselSlotGeometry(root.layoutGeometry,
            index * root.slotDistance - root.trackOffset), root.dpr)
        width: cardGeometry.width
        height: cardGeometry.height
        x: cardGeometry.x
        y: cardGeometry.y
        opacity: itemOpacity
        visible: normDist < 2.5 && itemOpacity > 0.05
        z: isHero ? 30 : Math.max(1, 20 - Math.round(normDist))

        readonly property bool validDropTarget: root.overview && root.overview.draggedToplevel
          && String(root.overview.draggedToplevel.address || "") !== ""
          && root.overview.sourceWorkspaceId(root.overview.draggedToplevel) !== slotItem.workspaceId
          && (slotItem.workspace !== null || slotItem.workspaceId > 0 || slotItem.isScratchpad)
        JiggleSurface {
          id: physics
          controller: root.overview ? root.overview.jiggleController : null
          workspace: String(slotItem.workspaceId)
          presentation: "carousel"
          active: root.livePreviews && root.visible && slotItem.visible
            && slotItem.x < carouselTrack.width && slotItem.x + slotItem.width > 0
            && slotItem.y < carouselTrack.height && slotItem.y + slotItem.height > 0
          validDropTarget: slotItem.validDropTarget
          dropHovered: carouselDrop.containsDrag && slotItem.validDropTarget
        }
        DropArea {
          id: carouselDrop
          anchors.fill: parent
          z: 100
          keys: ["omarchy-window"]
          enabled: slotItem.validDropTarget
          onDropped: function(drop) {
            if (!slotItem.validDropTarget || !drop.source || !drop.source.toplevel) {
              drop.accepted = false
              return
            }
            drop.acceptProposedAction()
            root.overview.moveWindowToWorkspace(drop.source.toplevel, slotItem.workspaceId)
          }
        }

        // ── Card Surface ────────────────────────────────────────────────────
        Rectangle {
          id: cardSurface
          transform: Translate { x: physics.offsetX; y: physics.offsetY }
          anchors.fill: parent
          radius: 0
          color: Commons.Color.menu.background
          clip: true

          MouseArea {
            parent: slotItem
            anchors.fill: parent
            z: 1
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              if (slotItem.isHero) {
                if (root.overview) root.overview.activateWorkspace(slotItem.workspace, slotItem.workspaceId, slotItem.occupied)
              } else {
                if (root.overview) root.overview.selectedCardIndex = slotItem.index
              }
            }
          }

          Item {
            anchors.fill: parent
            anchors.margins: root.previewInset
            z: 2

            // Overlay the badge instead of reserving a full-width header.
            Row {
              id: carouselBadgeRow
              x: WindowGeometry.snapToDevicePixels(Style.spacing.xs, root.dpr)
              y: x
              spacing: Style.spacing.sm
              z: 110

              Rectangle {
                height: Style.space(26)
                width: Math.max(height, badgeLabel.implicitWidth + Style.spacing.md)
                radius: Math.min(Style.cornerRadius, Style.space(6))
                color: slotItem.isHero ? Commons.Color.accent : Commons.Color.menu.background
                border.width: slotItem.isHero ? 0 : 1
                border.color: Commons.Color.menu.border

                Text {
                  id: badgeLabel
                  anchors.centerIn: parent
                  text: WindowModel.workspaceBadgeText(slotItem.workspaceId, slotItem.isScratchpad, slotItem.workspace ? slotItem.workspace.name : "")
                  font.family: Style.font.menuFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  color: slotItem.isHero ? Commons.Color.menu.scrim : Commons.Color.menu.text
                }
              }

            }

            // ── Center: Workspace Preview Canvas ────────────────────────────
            Rectangle {
              id: previewBox
              anchors.fill: parent
              radius: cardSurface.radius
              color: Util.alpha(Commons.Color.menu.background, 0.75)
              clip: true

              // Empty state cue
              Item {
                anchors.fill: parent
                visible: !slotItem.occupied

                Column {
                  anchors.centerIn: parent
                  spacing: Style.spacing.xs

                  Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "·"
                    color: Commons.Color.menu.text
                    opacity: 0.35
                    font.family: Style.font.menuFamily
                    font.pixelSize: Style.font.displayLarge
                  }

                  Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Empty Workspace"
                    font.family: Style.font.menuFamily
                    font.pixelSize: Style.font.bodySmall
                    color: Util.alpha(Commons.Color.menu.text, 0.40)
                  }
                }
              }

              // Live Spatial Window Previews
              Item {
                id: spatialPreview
                parent: slotItem
                z: 5
                anchors.fill: parent
                anchors.margins: root.previewInset
                visible: slotItem.occupied

                property var previewMap: ({})

                function syncPreviews() {
                  previewMap = WindowModel.syncPreviewDelegates(
                    spatialPreview,
                    previewMap,
                    slotItem.effectiveToplevels,
                    windowPreviewComponent,
                    {
                      initialProps: function(p, i) {
                        return {
                          itemIndex: i,
                          modelData: p,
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
                  target: slotItem
                  function onEffectiveToplevelsChanged() {
                    spatialPreview.syncPreviews()
                  }
                }

                Component {
                  id: windowPreviewComponent

                  WindowPreview {
                    id: previewItem
                    visualParent: previewBox
                    physicsOverview: root.overview
                    animatedAffordances: false
                    onDragStarted: function(top) { if (root.overview) root.overview.beginWindowDrag(top) }
                    onDragFinished: function(top) { if (root.overview) root.overview.endWindowDrag(top) }
                    required property var modelData
                    property int itemIndex: 0

                    readonly property var previewToplevel: (modelData && modelData.toplevel) ? modelData.toplevel : modelData
                    readonly property var previewIpc: (modelData && modelData.lastIpcObject)
                      ? modelData.lastIpcObject
                      : (previewToplevel ? previewToplevel.lastIpcObject : null)

                    readonly property var targetMon: slotItem.wsMonitor || Hyprland.focusedMonitor
                    readonly property var targetScr: root.screenForMonitor(targetMon)

                    readonly property var previewGeometry: WindowGeometry.previewGeometry(
                      previewIpc,
                      targetMon,
                      targetScr,
                      spatialPreview.width,
                      spatialPreview.height,
                      Math.min(spatialPreview.width, Math.max(Style.space(48), spatialPreview.width * 0.15)),
                      Math.min(spatialPreview.height, Math.max(Style.space(36), spatialPreview.height * 0.20)))

                    readonly property var scrollingGeometry: slotItem.scrollingGeometries
                      && itemIndex >= 0 && itemIndex < slotItem.scrollingGeometries.length
                      ? slotItem.scrollingGeometries[itemIndex]
                      : null
                    readonly property var displayGeometry: scrollingGeometry
                      ? scrollingGeometry
                      : (previewGeometry.valid
                        ? previewGeometry
                        : WindowGeometry.fallbackGeometry(itemIndex, slotItem.windowCount,
                            spatialPreview.width, spatialPreview.height, Style.spacing.xs))

                    readonly property var renderGeometry: WindowGeometry.snapRectToDevicePixels(displayGeometry, root.dpr)
                    x: renderGeometry.x
                    y: renderGeometry.y
                    width: Math.max(1 / root.dpr, renderGeometry.width)
                    height: Math.max(1 / root.dpr, renderGeometry.height)
                    keyboardSelected: slotItem.isHero
                      && root.overview && root.overview.isSelectedWindow(previewToplevel)
                    // A single preview uses the workspace outline. Keep an
                    // individual selection outline when choosing among windows.
                    showSelectionBorder: slotItem.windowCount > 1

                    z: keyboardSelected ? 90 : itemIndex + 1

                    toplevel: previewToplevel
                    gridTile: Boolean(previewItem.scrollingGeometry)
                    headerLeftInset: (previewItem.scrollingGeometry
                      && previewItem.x <= carouselBadgeRow.x + carouselBadgeRow.width
                      && previewItem.y <= carouselBadgeRow.y + carouselBadgeRow.height)
                      ? (carouselBadgeRow.x + carouselBadgeRow.width - previewItem.x + Style.spacing.sm) : 0
                    isFocusedWindow: Boolean(previewItem.scrollingGeometry && Hyprland.activeToplevel
                      && previewToplevel && previewToplevel.address === Hyprland.activeToplevel.address)
                    isGroup: Boolean(modelData && modelData.isGroup)
                    groupMembers: (modelData && modelData.members) ? modelData.members : []
                    liveCaptureEnabled: root.livePreviews && root.visible && slotItem.visible && previewItem.visible && previewBox.visible && slotItem.normDist < 1.6
                    showLabel: keyboardSelected

                    onActivated: {
                      if (root.overview) root.overview.activateWindow(previewToplevel)
                    }
                    onTabActivated: function(targetToplevel) {
                      if (root.overview) root.overview.activateWindow(targetToplevel)
                    }
                  }
                }
              }

            }
          }

          Rectangle {
            id: workspaceOutline
            anchors.fill: parent
            z: 100
            color: "transparent"
            radius: cardSurface.radius
            border.width: slotItem.windowCount > 1 ? 0
              : physics.dropHovered ? Math.max(1, Style.focusBorderWidth)
              : (slotItem.isHero ? Math.max(2, Style.normalBorderWidth * 2) : 0)
            border.color: Commons.Color.accent
          }

          // Subtle dimming overlay for non-hero cards
          Rectangle {
            anchors.fill: parent
            z: 50
            color: "#000000"
            opacity: Math.min(0.28, slotItem.normDist * 0.28)
            radius: cardSurface.radius
          }
        }
      }
    }
  }

  // ── Bottom: Workspace Indicator Strip (1  [2]  3  4  S) ───────────────────
  Item {
    id: bottomIndicatorArea
    x: root.viewport.x
    y: root.viewport.y + root.indicatorGeometry.y
    width: root.viewport.width
    height: root.indicatorGeometry.height
    z: 100
    visible: root.cardCount > 1

    Flickable {
      id: indicatorFlick
      anchors.fill: parent
      contentWidth: Math.max(width, indicatorRow.width)
      contentHeight: height
      flickableDirection: Flickable.HorizontalFlick
      boundsBehavior: Flickable.StopAtBounds
      clip: true
      onWidthChanged: Qt.callLater(root.ensureIndicatorVisible)

      Row {
        id: indicatorRow
        x: WindowGeometry.snapToDevicePixels(Math.max(0, (indicatorFlick.width - width) / 2), root.dpr)
        y: WindowGeometry.snapToDevicePixels((indicatorFlick.height - height) / 2, root.dpr)
        spacing: Style.spacing.sm
        onWidthChanged: Qt.callLater(root.ensureIndicatorVisible)

        Repeater {
          id: indicatorRepeater
          model: root.cardModel

          Rectangle {
            required property var modelData
            required property int index

            readonly property int itemWsId: typeof modelData === "object" ? modelData.workspaceId : modelData
            readonly property bool itemIsScratch: typeof modelData === "object" && Boolean(modelData.isScratchpad)
            readonly property bool isCurrentPill: index === root.currentIndex
            readonly property var itemWs: root.overview ? root.overview.workspaceById(itemWsId) : null
            readonly property bool isOccupied: {
              if (!itemWs) return false
              var tops = itemWs.toplevels
              return tops ? (tops.values ? tops.values.length > 0 : tops.length > 0) : false
            }

            height: Style.space(26)
            width: Math.max(height, pillLabel.implicitWidth + Style.spacing.md)
            radius: Math.min(Style.cornerRadius, Style.space(6))
            color: isCurrentPill
              ? Commons.Color.accent
              : (isOccupied ? Util.alpha(Commons.Color.menu.text, 0.16) : Util.alpha(Commons.Color.menu.text, 0.07))
            border.width: isCurrentPill ? 0 : 1
            border.color: isCurrentPill
              ? "transparent"
              : (isOccupied ? Util.alpha(Commons.Color.menu.border, 0.45) : Util.alpha(Commons.Color.menu.border, 0.20))

            Behavior on color {
              ColorAnimation { duration: 120 }
            }

            Text {
              id: pillLabel
              anchors.centerIn: parent
              text: WindowModel.workspaceBadgeText(itemWsId, itemIsScratch)
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.bodySmall
              font.bold: isCurrentPill
              color: isCurrentPill
                ? Commons.Color.menu.scrim
                : (isOccupied ? Commons.Color.menu.text : Util.alpha(Commons.Color.menu.text, 0.45))
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (root.overview) {
                  root.overview.selectedCardIndex = index
                }
              }
            }
          }
        }
      }
    }
  }
}
