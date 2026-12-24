import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "WindowModel.js" as WindowModel

Rectangle {
  id: root

  required property var toplevel
  property Item visualParent: null
  property var physicsOverview: null
  property int hoveredTabIndex: -1
  property bool isGroup: false
  property var groupMembers: []

  readonly property var waylandToplevel: toplevel ? toplevel.wayland : null
  readonly property bool activatable: waylandToplevel !== null || (toplevel && String(toplevel.address || "") !== "")
  readonly property bool movable: toplevel !== null && String(toplevel.address || "") !== ""
  readonly property bool dragging: dragProxy.dragSessionActive
  readonly property string appId: root.appIdFor(toplevel)
  readonly property string title: root.titleFor(toplevel)
  readonly property string iconSource: root.iconFor(toplevel)

  readonly property real pillVerticalPadding: Math.max(2,
    Math.min(Style.spacing.xs, Style.spacing.controlPaddingY))
  readonly property real pillEdgeInset: Math.max(2, Style.spacing.xs)
  readonly property real pillIconSize: Math.min(Style.font.icon,
    Style.font.bodySmall * 1.25)
  readonly property real naturalPillHeight: Math.max(
    titleMetrics.height, iconSource !== "" ? pillIconSize : 0)
    + pillVerticalPadding * 2

  readonly property bool showGroupTabs: root.showLabel
    && root.isGroup
    && root.groupMembers
    && root.groupMembers.length > 1
    && width >= Style.space(60)
    && height >= naturalPillHeight * 1.8

  property bool liveCaptureEnabled: false

  // Hyprland 0.56 segfaults in CScreenshareSession::init() (it reads the scale of a
  // null monitor) when a toplevel capture starts for a window whose monitor is gone.
  // An unplugged monitor leaves such windows behind: moveWorkspaceToMonitor skips
  // pinned windows, so they keep the dead monitor until something moves them.
  // So: capture only a window that sits on a monitor Hyprland still has, and hold
  // every capture for a moment after any monitor is removed, until the toplevel
  // list has been refreshed. A preview that has just been created (or re-pointed at
  // another window) also waits a moment before its first capture: during an unplug
  // Hyprland posts the workspace/window events that rebuild the cards BEFORE it posts
  // monitorremoved, so a delegate born from those events would otherwise capture a
  // stranded window before the hold can start.
  property bool monitorRemovalHold: false
  property bool captureSettled: false
  // The pin state from the last Hyprland "pin" event for this window, or null when
  // none has arrived since the preview was pointed at it.
  property var pinOverride: null
  readonly property bool monitorAlive: {
    if (!toplevel) return false
    var ipc = toplevel.lastIpcObject
    if (ipc && ipc.monitor !== undefined && Number(ipc.monitor) < 0) return false
    // Pinned windows are exactly the ones an unplug strands, and a LIVE view of one
    // re-requests its next frame from C++ the moment its session is stopped, before
    // any QML here can react. So pinned windows are never captured; the card shows
    // their icon instead. lastIpcObject can lag a pin, so a pin event for this
    // window (pinOverride) decides first.
    if (WindowModel.previewWindowPinned(ipc, root.pinOverride)) return false
    var mon = toplevel.monitor || (toplevel.workspace ? toplevel.workspace.monitor : null)
    if (!mon) return false
    var mons = Hyprland.monitors.values
    for (var i = 0; i < mons.length; i++) {
      if (mons[i] === mon) return true
    }
    return false
  }
  readonly property bool captureAllowed: root.liveCaptureEnabled && root.captureSettled
    && root.monitorAlive && !root.monitorRemovalHold

  Timer {
    id: captureSettleTimer
    interval: 400
    running: true
    onTriggered: root.captureSettled = true
  }

  Timer {
    id: monitorRemovalHoldTimer
    interval: 1500
    onTriggered: {
      Hyprland.refreshMonitors()
      Hyprland.refreshToplevels()
      root.monitorRemovalHold = false
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event || !event.name) return
      var name = String(event.name)
      if (name === "monitorremoved" || name === "monitorremovedv2") {
        root.monitorRemovalHold = true
        monitorRemovalHoldTimer.restart()
        return
      }
      if (name === "pin") {
        var pinned = WindowModel.pinEventState(name, event.data, WindowModel.toplevelAddress(root.toplevel))
        if (pinned === null) return
        // Pinning drops the capture source at once, through monitorAlive, and forgets
        // the last frame so the card shows the app icon. Unpinning waits one settle
        // interval before the preview captures again.
        root.pinOverride = pinned
        if (pinned) {
          root.hasReceivedFrame = false
        } else {
          root.captureSettled = false
          captureSettleTimer.restart()
        }
        Hyprland.refreshToplevels()
      }
    }
  }
  property bool animatedAffordances: true
  property bool showLabel: true      // controls interactive grouped-window tabs
  property bool keyboardSelected: false
  property bool showSelectionBorder: true
  property bool workspaceHighlighted: false
  property bool gridTile: false
  property bool isFocusedWindow: false
  property real headerLeftInset: 0
  readonly property bool showTileHeader: root.gridTile && root.width >= Style.space(70) && root.height >= Style.space(52)

  signal activated()
  signal tabActivated(var targetToplevel)
  signal dragStarted(var toplevel)
  signal dragFinished(var toplevel)

  function appIdFor(top) {
    if (!top) return ""
    var wayland = top.wayland
    if (wayland && wayland.appId) return String(wayland.appId)
    var ipc = top.lastIpcObject
    if (ipc && ipc.initialClass) return String(ipc.initialClass)
    if (ipc && ipc.class) return String(ipc.class)
    return ""
  }

  function titleFor(top) {
    if (!top) return "Window"
    if (top.title) return String(top.title)
    var ipc = top.lastIpcObject
    if (ipc && ipc.title) return String(ipc.title)
    var id = appIdFor(top)
    return id || "Window"
  }

  function iconFor(top) {
    var id = appIdFor(top)
    if (!id) return ""
    var entry = DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(id)
    if (!entry || !entry.icon) return ""
    return Quickshell.iconPath(entry.icon, true)
  }

  function isSameToplevel(a, b) {
    if (!a || !b) return false
    if (a === b) return true
    var addrA = WindowModel.normalizedAddress((a && a.address) || (a.lastIpcObject && a.lastIpcObject.address))
    var addrB = WindowModel.normalizedAddress((b && b.address) || (b.lastIpcObject && b.lastIpcObject.address))
    return addrA !== "" && addrA === addrB
  }

  TextMetrics {
    id: titleMetrics
    text: root.title
    font.family: Style.font.menuFamily
    font.pixelSize: Style.font.bodySmall
  }

  property bool hasReceivedFrame: false

  Connections {
    target: preview
    function onHasContentChanged() {
      if (preview.hasContent) root.hasReceivedFrame = true
    }
  }

  onToplevelChanged: {
    root.hasReceivedFrame = false
    root.pinOverride = null
    root.captureSettled = false
    captureSettleTimer.restart()
  }

  onLiveCaptureEnabledChanged: {
    if (!root.liveCaptureEnabled) {
      root.hasReceivedFrame = false
    }
  }

  radius: Style.cornerRadius
  color: "transparent"
  clip: false

  Rectangle {
    id: visualSurface
    parent: root.visualParent || root
    x: root.visualParent ? root.x : 0
    y: root.visualParent ? root.y : 0
    width: root.width
    height: root.height
    z: root.z
    visible: root.visible
    radius: root.gridTile ? Math.max(Style.cornerRadius, Style.space(6)) : root.radius
    color: root.gridTile
      ? Qt.tint(Commons.Color.background, Util.alpha(Commons.Color.menu.text,
          (previewHover.hovered || root.isFocusedWindow) ? 0.05 : 0.025))
      : Util.alpha(Commons.Color.background, 0.52)
    clip: true
    opacity: root.dragging ? 0.58
      : ((root.gridTile && !previewHover.hovered && !root.isFocusedWindow) ? 0.92 : 1)
    Behavior on opacity { enabled: root.animatedAffordances; NumberAnimation { duration: 90 } }
  }

  // Persistent mini header bar for scrolling grid tiles (identifies dark/empty terminals)
  Rectangle {
    id: tileHeader
    parent: visualSurface
    visible: root.showTileHeader
    z: 8
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    height: visible ? Math.min(Style.space(28), Math.max(Style.space(22), root.height * 0.14)) : 0
    color: (root.isFocusedWindow || previewHover.hovered)
      ? Util.alpha(Commons.Color.accent, 0.20)
      : Util.alpha(Commons.Color.menu.text, 0.08)

    Rectangle {
      visible: root.isFocusedWindow || previewHover.hovered
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      height: Math.max(2, Style.space(2))
      color: Commons.Color.accent
    }

    Rectangle {
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      height: 1
      color: Util.alpha(Commons.Color.menu.text, 0.14)
    }

    Row {
      anchors.fill: parent
      anchors.leftMargin: Math.max(Style.spacing.sm, root.headerLeftInset)
      anchors.rightMargin: Style.spacing.sm
      spacing: Style.spacing.xs

      Image {
        id: headerIcon
        visible: root.iconSource !== ""
        anchors.verticalCenter: parent.verticalCenter
        width: visible ? Math.min(Style.space(14), tileHeader.height - 8) : 0
        height: width
        source: root.iconSource
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true
      }

      Text {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(1, parent.width
          - (headerIcon.visible ? headerIcon.width + parent.spacing : 0)
          - (activeDot.visible ? activeDot.width + parent.spacing : 0))
        text: root.title
        textFormat: Text.PlainText
        color: (root.isFocusedWindow || previewHover.hovered)
          ? Commons.Color.menu.text
          : Util.alpha(Commons.Color.menu.text, 0.88)
        font.family: Style.font.menuFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: root.isFocusedWindow || previewHover.hovered
        elide: Text.ElideRight
        maximumLineCount: 1
        verticalAlignment: Text.AlignVCenter
      }

      Rectangle {
        id: activeDot
        visible: root.isFocusedWindow
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(6, Style.space(7))
        height: width
        radius: width / 2
        color: Commons.Color.accent
      }
    }
  }

  Item {
    id: imageArea
    parent: visualSurface
    clip: true
    anchors.top: tileHeader.visible ? tileHeader.bottom : visualSurface.top
    anchors.bottom: visualSurface.bottom
    anchors.left: visualSurface.left
    anchors.right: visualSurface.right

    readonly property bool useCoverCrop: root.gridTile
      && preview.sourceSize.width > 0 && preview.sourceSize.height > 0
      && imageArea.width > 0 && imageArea.height > 0
    readonly property real coverScale: useCoverCrop
      ? Math.max(imageArea.width / preview.sourceSize.width,
                 imageArea.height / preview.sourceSize.height)
      : 1
    readonly property real coverW: useCoverCrop
      ? preview.sourceSize.width * coverScale : imageArea.width
    readonly property real coverH: useCoverCrop
      ? preview.sourceSize.height * coverScale : imageArea.height

    ScreencopyView {
      id: preview
      x: 0
      y: 0
      width: imageArea.coverW
      height: imageArea.coverH
      captureSource: root.captureAllowed ? root.waylandToplevel : null
      live: root.liveCaptureEnabled
      paintCursor: false
      visible: hasContent || root.hasReceivedFrame
    }

    Column {
      visible: !root.hasReceivedFrame && !preview.hasContent
      anchors.centerIn: parent
      spacing: Style.spacing.xs

      Image {
        visible: root.iconSource !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(imageArea.width, imageArea.height) * 0.30
        height: width
        source: root.iconSource
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true
        opacity: 0.85
      }

      Text {
        visible: root.gridTile && imageArea.height >= Style.space(90)
        anchors.horizontalCenter: parent.horizontalCenter
        text: "Off-screen"
        textFormat: Text.PlainText
        color: Util.alpha(Commons.Color.menu.text, 0.50)
        font.family: Style.font.menuFamily
        font.pixelSize: Style.font.bodySmall
      }
    }
  }

  // Interaction chrome
  Rectangle {
    parent: visualSurface
    anchors.fill: parent
    z: 10
    color: "transparent"
    border.width: root.keyboardSelected
      ? (root.showSelectionBorder ? Math.max(2, Style.normalBorderWidth * 2) : 0)
      : (root.gridTile
        ? ((root.isFocusedWindow || previewHover.hovered || root.dragging)
          ? Math.max(2, Style.normalBorderWidth * 2) : Math.max(1, Style.normalBorderWidth))
        : (root.workspaceHighlighted || previewHover.hovered || root.dragging ? Math.max(1, Style.normalBorderWidth) : 0))
    border.color: root.gridTile
      ? ((root.isFocusedWindow || previewHover.hovered || root.keyboardSelected || root.dragging)
        ? Commons.Color.accent
        : Util.alpha(Commons.Color.menu.text, 0.30))
      : ((root.workspaceHighlighted || root.keyboardSelected || root.dragging)
        ? Commons.Color.accent
        : Util.alpha(Commons.Color.menu.text, 0.58))
    radius: visualSurface.radius
  }

  // ── Group Tab Strip ────────────────────────────────────────────────────────
  Rectangle {
    id: groupTabBar
    parent: visualSurface
    visible: root.showGroupTabs
    z: 10
    anchors.top: tileHeader.visible ? tileHeader.bottom : parent.top
    anchors.topMargin: root.pillEdgeInset
    anchors.horizontalCenter: parent.horizontalCenter
    width: Math.min(
      tabRow.implicitWidth + root.pillEdgeInset * 2,
      Math.max(1, root.width - root.pillEdgeInset * 2))
    height: root.naturalPillHeight + 2
    radius: Math.max(3, Style.cornerRadiusSmall || (height / 4))
    color: Util.alpha(Commons.Color.menu.background, 0.88)
    border.width: 1
    border.color: Util.alpha(Commons.Color.menu.border, 0.15)
    clip: true

    Row {
      id: tabRow
      anchors.fill: parent
      anchors.margins: 1
      spacing: 1

      Repeater {
        model: root.groupMembers

        Rectangle {
          required property var modelData
          required property int index

          readonly property bool isCurrentTab: root.isSameToplevel(modelData, root.toplevel)
          readonly property string tabTitle: root.titleFor(modelData)
          readonly property string tabIcon: root.iconFor(modelData)

          width: Math.max(1, Math.floor((tabRow.width - (root.groupMembers.length - 1) * tabRow.spacing) / Math.max(1, root.groupMembers.length)))
          height: parent.height
          radius: Math.max(2, (Style.cornerRadiusSmall || 4) - 1)
          color: isCurrentTab
            ? Util.alpha(Commons.Color.accent, 0.32)
            : (root.hoveredTabIndex === index ? Util.alpha(Commons.Color.menu.text, 0.08) : "transparent")

          border.width: isCurrentTab ? 1 : 0
          border.color: Util.alpha(Commons.Color.accent, 0.6)

          Row {
            anchors.centerIn: parent
            width: Math.min(parent.width - Style.spacing.xs * 2, implicitWidth)
            spacing: Style.spacing.xs

            Image {
              id: tabAppIcon
              visible: tabIcon !== ""
              anchors.verticalCenter: parent.verticalCenter
              width: visible ? root.pillIconSize : 0
              height: width
              source: tabIcon
              fillMode: Image.PreserveAspectFit
              asynchronous: true
              smooth: true
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              width: Math.max(1, parent.parent.width - Style.spacing.xs * 2
                - (tabAppIcon.visible ? tabAppIcon.width + parent.spacing : 0))
              text: tabTitle
              textFormat: Text.PlainText
              color: isCurrentTab ? Commons.Color.menu.text : Util.alpha(Commons.Color.menu.text, 0.72)
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.bodySmall
              font.bold: isCurrentTab
              elide: Text.ElideRight
              maximumLineCount: 1
              verticalAlignment: Text.AlignVCenter
            }
          }
        }
      }
    }
  }

  // Group tab input stays on the logical preview, even while its artwork moves.
  Row {
    x: groupTabBar.x + 1
    y: groupTabBar.y + 1
    width: groupTabBar.width - 2
    height: groupTabBar.height - 2
    spacing: 1
    clip: true
    visible: root.showGroupTabs
    z: 10
    Repeater {
      model: root.groupMembers
      Item {
        required property var modelData
        required property int index
        width: Math.max(1, Math.floor((parent.width - (root.groupMembers.length - 1)) / Math.max(1, root.groupMembers.length)))
        height: parent.height
        HoverHandler {
          cursorShape: Qt.PointingHandCursor
          onHoveredChanged: root.hoveredTabIndex = hovered ? index : -1
        }
        TapHandler {
          acceptedButtons: Qt.LeftButton
          onTapped: {
            if (!root.isSameToplevel(modelData, root.toplevel)) root.tabActivated(modelData)
            else root.activated()
          }
        }
      }
    }
  }

  HoverHandler {
    id: previewHover
    cursorShape: root.dragging ? Qt.ClosedHandCursor
      : (root.activatable || root.movable ? Qt.PointingHandCursor : Qt.ArrowCursor)
  }

  TapHandler {
    acceptedButtons: Qt.LeftButton
    enabled: root.activatable
    onTapped: root.activated()
  }

  DragHandler {
    id: previewDrag
    acceptedButtons: Qt.LeftButton
    enabled: root.movable
    target: null
    dragThreshold: Style.space(6)

    onCentroidChanged: {
      if (active && root.physicsOverview) {
        var p = root.mapToItem(root.physicsOverview.jiggleScene, centroid.position.x, centroid.position.y)
        root.physicsOverview.jiggleController.pointer(p.x, p.y, root.toplevel.address,
          root.toplevel.workspace ? root.toplevel.workspace.id : "")
      }
    }
    onActiveChanged: {
      if (active) {
        dragProxy.dragSessionActive = true
        root.dragStarted(root.toplevel)
      } else if (dragProxy.dragSessionActive) {
        dragProxy.Drag.drop()
        dragProxy.dragSessionActive = false
        root.dragFinished(root.toplevel)
      }
    }
  }

  Item {
    id: dragProxy
    property bool dragSessionActive: false
    property real lastX: 0
    property real lastY: 0

    x: previewDrag.active ? previewDrag.centroid.position.x : lastX
    y: previewDrag.active ? previewDrag.centroid.position.y : lastY
    width: 1
    height: 1
    onXChanged: if (previewDrag.active) lastX = x
    onYChanged: if (previewDrag.active) lastY = y
    Drag.active: dragSessionActive
    Drag.source: root
    Drag.keys: ["omarchy-window"]
    Drag.supportedActions: Qt.MoveAction
    Drag.proposedAction: Qt.MoveAction
  }
}
