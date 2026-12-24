.pragma library

function finiteNumber(value) {
  var number = Number(value)
  return isFinite(number) ? number : NaN
}

function clamp(value, minimum, maximum) {
  return Math.max(minimum, Math.min(value, maximum))
}

// Snap a coordinate or dimension to the nearest physical device pixel to ensure
// crisp rendering and eliminate bilinear subpixel interpolation blur.
function snapToDevicePixels(value, dpr) {
  var num = finiteNumber(value)
  if (isNaN(num)) return 0
  var scale = (finiteNumber(dpr) > 0) ? Number(dpr) : 1.0
  return Math.round(num * scale) / scale
}

// Snap edges together so both boundaries land on physical pixels. Inward
// snapping is used for the safe viewport; children use nearest-edge snapping.
function snapRectToDevicePixels(rect, dpr, inward) {
  var ratio = finiteNumber(dpr) > 0 ? Number(dpr) : 1
  var left = inward ? Math.ceil(rect.x * ratio) / ratio : rect.x
  var top = inward ? Math.ceil(rect.y * ratio) / ratio : rect.y
  var right = inward ? Math.floor((rect.x + rect.width) * ratio) / ratio : rect.x + rect.width
  var bottom = inward ? Math.floor((rect.y + rect.height) * ratio) / ratio : rect.y + rect.height
  var x = snapToDevicePixels(left, ratio)
  var y = snapToDevicePixels(top, ratio)
  return {
    x: x, y: y,
    width: Math.max(0, snapToDevicePixels(right, ratio) - x),
    height: Math.max(0, snapToDevicePixels(bottom, ratio) - y)
  }
}

// Return a nearly edge-to-edge canvas without ever producing negative sizes
// on extremely small cards. Workspace badges and window title pills overlay
// this rectangle and therefore do not reduce it.
function insetGeometry(width, height, requestedInset) {
  var safeWidth = Math.max(1, finiteNumber(width) || 1)
  var safeHeight = Math.max(1, finiteNumber(height) || 1)
  var inset = Math.max(0, finiteNumber(requestedInset) || 0)
  var x = Math.min(inset, Math.max(0, (safeWidth - 1) / 2))
  var y = Math.min(inset, Math.max(0, (safeHeight - 1) / 2))

  return {
    x: x,
    y: y,
    width: Math.max(1, safeWidth - x * 2),
    height: Math.max(1, safeHeight - y * 2)
  }
}

// Compute the safe viewport geometry by subtracting the reserved bar area
// from the screen/monitor bounds for any bar position ('top', 'bottom', 'left', 'right').
// Guarantees that cards and chrome never overlap the bar region in any direction.
function safeAreaGeometry(screenWidth, screenHeight, barPosition, barSize, outerMargin, reservedStruts) {
  var safeW = Math.max(1, finiteNumber(screenWidth) || 1)
  var safeH = Math.max(1, finiteNumber(screenHeight) || 1)
  var pos = String(barPosition || "").toLowerCase().trim()
  var bSize = Math.max(0, Math.min(Math.min(safeW, safeH) / 2, finiteNumber(barSize) || 0))
  var margin = Math.max(0, finiteNumber(outerMargin) || 0)

  var safeLeft = 0
  var safeTop = 0
  var safeRight = safeW
  var safeBottom = safeH

  if (pos === "top") {
    safeTop = bSize
  } else if (pos === "bottom") {
    safeBottom = Math.max(safeTop, safeH - bSize)
  } else if (pos === "left") {
    safeLeft = bSize
  } else if (pos === "right") {
    safeRight = Math.max(safeLeft, safeW - bSize)
  }

  if (reservedStruts && reservedStruts.length >= 4) {
    var rL = Math.max(0, finiteNumber(reservedStruts[0]) || 0)
    var rT = Math.max(0, finiteNumber(reservedStruts[1]) || 0)
    var rR = Math.max(0, finiteNumber(reservedStruts[2]) || 0)
    var rB = Math.max(0, finiteNumber(reservedStruts[3]) || 0)
    if (rL > safeLeft) safeLeft = rL
    if (rT > safeTop) safeTop = rT
    if (safeW - rR < safeRight) safeRight = Math.max(safeLeft, safeW - rR)
    if (safeH - rB < safeBottom) safeBottom = Math.max(safeTop, safeH - rB)
  }

  var safeViewportWidth = Math.max(1, safeRight - safeLeft)
  var safeViewportHeight = Math.max(1, safeBottom - safeTop)

  // Usable area after applying breathing margin inside the safe viewport
  var usableX = safeLeft + margin
  var usableY = safeTop + margin
  var usableWidth = Math.max(1, safeViewportWidth - margin * 2)
  var usableHeight = Math.max(1, safeViewportHeight - margin * 2)

  return {
    screenWidth: safeW,
    screenHeight: safeH,
    barPosition: pos,
    barSize: bSize,
    outerMargin: margin,
    safeLeft: safeLeft,
    safeTop: safeTop,
    safeRight: safeRight,
    safeBottom: safeBottom,
    safeWidth: safeViewportWidth,
    safeHeight: safeViewportHeight,
    usableX: usableX,
    usableY: usableY,
    usableWidth: usableWidth,
    usableHeight: usableHeight
  }
}

// Equal-size overview cards. With previewInset, aspectRatio describes the
// inner desktop canvas, not the surrounding card. Legacy five/six-argument
// calls retain their original meaning (zero inset, optional width cap).
function overviewGridGeometry(count, areaWidth, areaHeight, aspectRatio,
                              maximumCardWidth, spacing, previewInset) {
  var effectiveSpacing = arguments.length === 5 ? maximumCardWidth : spacing
  var effectiveMaxWidth = arguments.length === 5 ? null : maximumCardWidth
  var safeCount = Math.max(0, Math.floor(finiteNumber(count) || 0))
  var safeWidth = Math.max(1, finiteNumber(areaWidth) || 1)
  var safeHeight = Math.max(1, finiteNumber(areaHeight) || 1)
  var safeAspect = Math.max(0.01, finiteNumber(aspectRatio) || 1)
  // Leave room for content even when the viewport is smaller than the gaps.
  var gap = Math.min(Math.max(0, finiteNumber(effectiveSpacing) || 0),
    Math.min(safeWidth, safeHeight) / (2 * Math.max(1, safeCount - 1)))
  var requestedInset = Math.max(0, finiteNumber(previewInset) || 0)
  var safeMaximumWidth = finiteNumber(effectiveMaxWidth) > 0
    ? Math.max(1, finiteNumber(effectiveMaxWidth)) : safeWidth

  if (safeCount === 0) {
    return {
      columns: 0, rows: 0, cardWidth: 0, cardHeight: 0,
      gridWidth: 0, gridHeight: 0, x: safeWidth / 2, y: safeHeight / 2,
      previewWidth: 0, previewHeight: 0, previewInset: 0, spacing: gap,
      rowDistribution: [], cards: []
    }
  }

  var best = null
  var targetAspect = safeWidth / safeHeight
  for (var R = 1; R <= safeCount; R++) {
    var Cmax = Math.ceil(safeCount / R)
    var maxW = Math.min(safeMaximumWidth, (safeWidth - gap * (Cmax - 1)) / Cmax)
    var maxH = (safeHeight - gap * (R - 1)) / R
    if (maxW <= 0 || maxH <= 0) continue

    // On tiny viewports reduce chrome before sacrificing the preview canvas.
    var inset = Math.min(requestedInset, maxW / 4, maxH / 4)
    var previewW = Math.min(maxW - 2 * inset, (maxH - 2 * inset) * safeAspect)
    var previewH = previewW / safeAspect
    var cardW = previewW + 2 * inset
    var cardH = previewH + 2 * inset
    var gridW = Cmax * cardW + gap * (Cmax - 1)
    var gridH = R * cardH + gap * (R - 1)
    var aspectDiff = Math.abs(gridW / gridH - targetAspect)
    var candidate = {
      columns: Cmax, rows: R, cardWidth: cardW, cardHeight: cardH,
      cardArea: cardW * cardH, gridWidth: gridW, gridHeight: gridH,
      x: (safeWidth - gridW) / 2, y: (safeHeight - gridH) / 2,
      previewWidth: previewW, previewHeight: previewH, previewInset: inset,
      spacing: gap, aspectDiff: aspectDiff
    }

    if (!best || previewW > best.previewWidth + 0.001
        || (Math.abs(previewW - best.previewWidth) <= 0.001
          && (aspectDiff < best.aspectDiff - 0.01
            || (Math.abs(aspectDiff - best.aspectDiff) <= 0.01 && R < best.rows)))) {
      best = candidate
    }
  }

  // Equivalent permutations have identical sizing. Build just the stable,
  // top-heavy distribution instead of enumerating exponentially many rows.
  var cards = []
  var distribution = []
  var curY = best.y
  var cardIdx = 0
  var base = Math.floor(safeCount / best.rows)
  var extra = safeCount % best.rows
  for (var r = 0; r < best.rows; r++) {
    var countInRow = base + (r < extra ? 1 : 0)
    distribution.push(countInRow)
    var rowW = countInRow * best.cardWidth + gap * (countInRow - 1)
    var rowX = (safeWidth - rowW) / 2
    for (var c = 0; c < countInRow; c++) {
      cards.push({
        index: cardIdx++, x: rowX + c * (best.cardWidth + gap), y: curY,
        width: best.cardWidth, height: best.cardHeight, row: r, col: c
      })
    }
    curY += best.cardHeight + gap
  }
  best.rowDistribution = distribution
  best.cards = cards
  return best
}

// Overview cards whose canvases follow each workspace's own monitor, so a
// portrait desktop previews as a portrait card beside landscape ones. Every
// canvas shares one height and keeps its monitor's aspect ratio; rows are
// contiguous runs in workspace order. Two row strategies are measured:
//   grouped - a monitor change always starts a new row, so each screen's
//             workspaces stay together;
//   flow    - rows break only where width runs out, then are rebalanced.
// Grouping is kept unless it costs more than groupTolerance of the canvas
// height, so numerically interleaved monitors (L P L P) flow instead of
// degenerating into one row per workspace. When all aspect ratios match, this
// is exactly overviewGridGeometry.
function overviewMonitorGridGeometry(aspectRatios, groupKeys, areaWidth, areaHeight,
                                     spacing, previewInset, groupTolerance) {
  var raw = aspectRatios || []
  var keys = groupKeys || []
  var fallbackAspect = 16 / 9
  for (var f = 0; f < raw.length; f++) {
    if (finiteNumber(raw[f]) > 0) { fallbackAspect = Number(raw[f]); break }
  }
  var aspects = []
  var uniform = true
  for (var i = 0; i < raw.length; i++) {
    var value = finiteNumber(raw[i]) > 0 ? Math.max(0.01, Number(raw[i])) : fallbackAspect
    aspects.push(value)
    if (Math.abs(value - aspects[0]) > 0.001) uniform = false
  }
  var count = aspects.length
  if (count === 0 || uniform) {
    return overviewGridGeometry(count, areaWidth, areaHeight,
      count > 0 ? aspects[0] : fallbackAspect, null, spacing, previewInset)
  }

  var safeWidth = Math.max(1, finiteNumber(areaWidth) || 1)
  var safeHeight = Math.max(1, finiteNumber(areaHeight) || 1)
  var gap = Math.min(Math.max(0, finiteNumber(spacing) || 0),
    Math.min(safeWidth, safeHeight) / (2 * Math.max(1, count - 1)))
  var inset = Math.min(Math.max(0, finiteNumber(previewInset) || 0),
    safeWidth / 8, safeHeight / 8)
  var tolerance = finiteNumber(groupTolerance)
  if (!isFinite(tolerance) || tolerance < 0) tolerance = 0.1

  // Width of cards [from, to) laid side by side at canvas height h.
  function runWidth(from, to, h) {
    var width = gap * (to - from - 1)
    for (var k = from; k < to; k++) width += h * aspects[k] + 2 * inset
    return width
  }

  // Minimal contiguous rows for a run at height h: greedy first-fit is optimal
  // for ordered bins. Returns null when a single card is wider than the area.
  function greedyBreaks(from, to, h) {
    var rows = []
    var rowStart = from
    for (var k = from; k < to; k++) {
      if (runWidth(k, k + 1, h) > safeWidth) return null
      if (k > rowStart && runWidth(rowStart, k + 1, h) > safeWidth) {
        rows.push({ start: rowStart, count: k - rowStart })
        rowStart = k
      }
    }
    rows.push({ start: rowStart, count: to - rowStart })
    return rows
  }

  // Split a run into exactly rowCount contiguous rows minimizing the widest
  // row, so a flowed layout does not leave a lone card on its last row.
  function balancedBreaks(from, to, rowCount, h) {
    var n = to - from
    if (rowCount >= n) {
      var singles = []
      for (var q = from; q < to; q++) singles.push({ start: q, count: 1 })
      return singles
    }
    var best = []
    var cut = []
    for (var r = 0; r <= rowCount; r++) {
      best.push([])
      cut.push([])
      for (var c = 0; c <= n; c++) { best[r].push(Infinity); cut[r].push(-1) }
    }
    best[0][0] = 0
    for (r = 1; r <= rowCount; r++) {
      for (c = r; c <= n; c++) {
        for (var p = r - 1; p < c; p++) {
          if (!isFinite(best[r - 1][p])) continue
          var cost = Math.max(best[r - 1][p], runWidth(from + p, from + c, h))
          if (cost < best[r][c]) { best[r][c] = cost; cut[r][c] = p }
        }
      }
    }
    var rows = []
    var end = n
    for (r = rowCount; r >= 1; r--) {
      var begin = cut[r][end]
      rows.unshift({ start: from + begin, count: end - begin })
      end = begin
    }
    return rows
  }

  // Runs that must start a new row: one per monitor change when grouping,
  // otherwise the whole sequence.
  function runsFor(grouped) {
    var runs = []
    for (var k = 0; k < count; k++) {
      var key = keys[k] !== undefined && keys[k] !== null ? String(keys[k]) : aspects[k].toFixed(3)
      var last = runs.length > 0 ? runs[runs.length - 1] : null
      if (!last || (grouped && last.key !== key)) {
        last = { key: key, start: k, end: k }
        runs.push(last)
      }
      last.end = k + 1
    }
    return runs
  }

  function rowsAt(runs, h) {
    var rows = []
    for (var k = 0; k < runs.length; k++) {
      var runRows = greedyBreaks(runs[k].start, runs[k].end, h)
      if (!runRows) return null
      rows = rows.concat(runRows)
    }
    return rows
  }

  function fits(runs, h) {
    var rows = rowsAt(runs, h)
    return rows !== null && rows.length * (h + 2 * inset) + gap * (rows.length - 1) <= safeHeight
  }

  // Row counts only grow with the canvas height, so the largest height that
  // still fits can be found by bisection.
  function largestHeight(runs) {
    var lo = 0
    var hi = safeHeight
    for (var iter = 0; iter < 48; iter++) {
      var mid = (lo + hi) / 2
      if (fits(runs, mid)) lo = mid
      else hi = mid
    }
    return lo
  }

  function layout(grouped) {
    var runs = runsFor(grouped)
    var h = largestHeight(runs)
    var rows = []
    for (var k = 0; k < runs.length; k++) {
      var greedy = greedyBreaks(runs[k].start, runs[k].end, h) || []
      rows = rows.concat(balancedBreaks(runs[k].start, runs[k].end,
        Math.max(1, greedy.length), h))
    }
    return { previewHeight: h, rows: rows, grouped: grouped }
  }

  var groupedLayout = layout(true)
  var flowLayout = layout(false)
  var chosen = groupedLayout.previewHeight >= flowLayout.previewHeight * (1 - tolerance)
    ? groupedLayout : flowLayout
  var previewH = chosen.previewHeight
  var rowSpecs = chosen.rows

  var cardH = previewH + 2 * inset
  var gridH = rowSpecs.length * cardH + gap * (rowSpecs.length - 1)
  var gridY = (safeHeight - gridH) / 2
  var cards = []
  var distribution = []
  var gridX = safeWidth
  var gridW = 0
  var maxColumns = 0
  for (var r = 0; r < rowSpecs.length; r++) {
    var spec = rowSpecs[r]
    var rowW = runWidth(spec.start, spec.start + spec.count, previewH)
    var cardX = (safeWidth - rowW) / 2
    gridX = Math.min(gridX, cardX)
    gridW = Math.max(gridW, rowW)
    maxColumns = Math.max(maxColumns, spec.count)
    distribution.push(spec.count)
    for (var c = 0; c < spec.count; c++) {
      var previewW = previewH * aspects[spec.start + c]
      cards.push({
        index: spec.start + c, x: cardX, y: gridY + r * (cardH + gap),
        width: previewW + 2 * inset, height: cardH, row: r, col: c,
        previewWidth: previewW, previewHeight: previewH
      })
      cardX += previewW + 2 * inset + gap
    }
  }

  return {
    columns: maxColumns, rows: rowSpecs.length,
    cardWidth: cards[0].width, cardHeight: cardH,
    gridWidth: gridW, gridHeight: gridH, x: gridX, y: gridY,
    previewWidth: cards[0].previewWidth, previewHeight: previewH, previewInset: inset,
    spacing: gap, rowDistribution: distribution, grouped: chosen.grouped, cards: cards
  }
}

// Fit a carousel hero with neighboring cards and a compact indicator strip.
// Optional enlargement trades neighbor visibility for preview size while keeping
// the hero inside the viewport. All dimensions are logical; callers snap edges on
// the destination display. Preview proportions exclude the symmetric border inset.
function carouselGeometry(areaWidth, areaHeight, aspectRatio, options) {
  var opts = options || {}
  var width = Math.max(1, finiteNumber(areaWidth) || 1)
  var height = Math.max(1, finiteNumber(areaHeight) || 1)
  var aspect = finiteNumber(aspectRatio) > 0 ? Number(aspectRatio) : 16 / 9
  var multiple = finiteNumber(opts.count) > 1
  var spacing = multiple ? Math.min(Math.max(0, finiteNumber(opts.spacing) || 0), width / 10) : 0
  var sideScale = finiteNumber(opts.sideScale) > 0 ? clamp(Number(opts.sideScale), 0.1, 1) : 0.68
  var sideVisibility = multiple
    ? (isFinite(finiteNumber(opts.sideVisibility)) ? clamp(Number(opts.sideVisibility), 0, 1) : 0.8) : 0
  var indicatorHeight = multiple ? Math.min(Math.max(0, finiteNumber(opts.indicatorHeight) || 0), height / 4) : 0
  var indicatorSpacing = indicatorHeight > 0
    ? Math.min(Math.max(0, finiteNumber(opts.indicatorSpacing) || 0), height / 8) : 0
  var contentHeight = height - indicatorHeight - indicatorSpacing
  var inset = Math.min(Math.max(0, finiteNumber(opts.previewInset) || 0),
    (width - 2 * spacing) / (4 * (1 + 2 * sideVisibility)), contentHeight / 4)
  // Fit the hero plus two gaps and the requested visible fraction of each
  // neighbor. Their canvas widths are sideScale * previewWidth; all cards
  // retain the same unscaled border inset.
  var maxPreviewWidth = (width - 2 * spacing - 2 * inset * (1 + 2 * sideVisibility))
    / (1 + 2 * sideVisibility * sideScale)
  var heightLimitedWidth = (contentHeight - inset * 2) * aspect
  var sizeMultiplier = finiteNumber(opts.previewSizeMultiplier) > 0 ? Number(opts.previewSizeMultiplier) : 1
  var previewWidth = Math.min(Math.min(maxPreviewWidth, heightLimitedWidth) * sizeMultiplier,
    width - inset * 2, heightLimitedWidth)
  var previewHeight = previewWidth / aspect
  var cardWidth = previewWidth + inset * 2
  var cardHeight = previewHeight + inset * 2
  var sideCardWidth = previewWidth * sideScale + inset * 2
  var peek = multiple ? Math.min(sideCardWidth, Math.max(0, (width - cardWidth) / 2 - spacing)) : 0
  return {
    width: width, contentHeight: contentHeight,
    previewWidth: previewWidth, previewHeight: previewHeight, previewInset: inset,
    cardWidth: cardWidth, cardHeight: cardHeight, sideScale: sideScale,
    centerX: width / 2, centerY: contentHeight / 2,
    spacing: spacing, peekWidth: peek,
    slotDistance: (cardWidth + sideCardWidth) / 2 + spacing,
    indicatorY: height - indicatorHeight, indicatorHeight: indicatorHeight
  }
}

// Resize actual preview canvases during scrolling instead of transforming live
// screencopy textures. Linear interpolation keeps adjacent cards separated.
function carouselSlotGeometry(layout, offset) {
  var distance = finiteNumber(offset) || 0
  var norm = Math.abs(distance) / layout.slotDistance
  var factor = norm <= 1
    ? 1 - norm * (1 - layout.sideScale)
    : Math.max(0.50, layout.sideScale - (norm - 1) * 0.18)
  var width = layout.previewWidth * factor + layout.previewInset * 2
  var height = layout.previewHeight * factor + layout.previewInset * 2
  return {
    x: layout.centerX + distance - width / 2,
    y: layout.centerY - height / 2,
    width: width, height: height
  }
}

// Fit a focused workspace layout where the primary selected workspace occupies
// the majority of the screen (65-75% area), and remaining workspaces form an
// adaptive secondary rail/grid on the right.
function focusedOverviewGeometry(count, primaryIndex, areaWidth, areaHeight,
                                 aspectRatio, spacing) {
  var safeCount = Math.max(0, Math.floor(finiteNumber(count) || 0))
  var safeWidth = Math.max(1, finiteNumber(areaWidth) || 1)
  var safeHeight = Math.max(1, finiteNumber(areaHeight) || 1)
  var safeAspect = Math.max(0.01, finiteNumber(aspectRatio) || 1)
  var gap = Math.max(0, finiteNumber(spacing) || 0)
  var primIdx = safeCount > 0 ? Math.max(0, Math.min(safeCount - 1, Math.floor(finiteNumber(primaryIndex) || 0))) : 0

  if (safeCount === 0) {
    return { primaryIndex: -1, cards: [] }
  }

  if (safeCount === 1) {
    var singleW = Math.min(safeWidth, safeHeight * safeAspect)
    var singleH = singleW / safeAspect
    return {
      primaryIndex: 0,
      cards: [{
        index: 0,
        isPrimary: true,
        x: (safeWidth - singleW) / 2,
        y: (safeHeight - singleH) / 2,
        width: singleW,
        height: singleH
      }]
    }
  }

  var secCount = safeCount - 1
  // Single vertical rail layout:
  // Primary card targets 72-76% of usable width (capped by aspect ratio & safeHeight).
  // The secondary rail occupies the remaining horizontal width as a single column.
  var primRatio = 0.74
  var primW = Math.min(safeWidth * primRatio, safeHeight * safeAspect)
  var primH = primW / safeAspect
  if (primH > safeHeight) {
    primH = safeHeight
    primW = primH * safeAspect
  }

  var secAvailW = safeWidth - primW - gap
  // Enforce sensible minimum secondary card width/height
  var minSecW = Math.min(220, safeWidth * 0.22)
  if (secAvailW < minSecW && safeWidth > minSecW + 200) {
    secAvailW = minSecW
    primW = Math.min(safeWidth - secAvailW - gap, safeHeight * safeAspect)
    primH = primW / safeAspect
  }

  var secCardW = Math.max(1, secAvailW)
  var secCardH = Math.max(1, secCardW / safeAspect)

  var totalW = primW + gap + secCardW
  var startX = (safeWidth - totalW) / 2
  var primY = (safeHeight - primH) / 2

  var secXStart = startX + primW + gap

  // Total content height of the secondary column
  var totalSecContentH = secCount > 0 ? (secCardH * secCount + gap * (secCount - 1)) : 0
  var railVisibleH = safeHeight

  // If content fits within safeHeight, center it vertically in the rail;
  // otherwise, start at 0 so it scrolls downward.
  var secContentStartY = totalSecContentH <= safeHeight ? (safeHeight - totalSecContentH) / 2 : 0

  var cards = []
  for (var i = 0; i < safeCount; i++) {
    cards.push(null)
  }

  cards[primIdx] = {
    index: primIdx,
    isPrimary: true,
    x: startX,
    y: primY,
    width: primW,
    height: primH,
    railContentY: 0
  }

  var secIdx = 0
  for (var j = 0; j < safeCount; j++) {
    if (j === primIdx) continue
    var contentY = secContentStartY + secIdx * (secCardH + gap)
    cards[j] = {
      index: j,
      isPrimary: false,
      x: secXStart,
      y: contentY,
      width: secCardW,
      height: secCardH,
      railIndex: secIdx,
      railContentY: contentY
    }
    secIdx++
  }

  return {
    primaryIndex: primIdx,
    cards: cards,
    primaryCard: cards[primIdx],
    rail: {
      x: secXStart,
      y: 0,
      width: secCardW,
      height: railVisibleH,
      contentHeight: totalSecContentH,
      scrollNeeded: totalSecContentH > railVisibleH
    }
  }
}

// Hyprland reports client positions in global compositor coordinates. Monitor
// x/y share that coordinate space, while the monitor mode dimensions need to
// be converted to logical dimensions on scaled outputs. A matching QScreen is
// preferred for the logical extent because it also accounts for transforms;
// without one, the mode is swapped for 90/270-degree transforms by hand.
function logicalMonitorGeometry(monitor, screen) {
  if (!monitor) return null

  var x = finiteNumber(monitor.x)
  var y = finiteNumber(monitor.y)
  var width
  var height
  if (screen && screen.name === monitor.name) {
    width = finiteNumber(screen.width)
    height = finiteNumber(screen.height)
  } else {
    var scale = finiteNumber(monitor.scale)
    var modeWidth = finiteNumber(monitor.width) / (scale > 0 ? scale : 1)
    var modeHeight = finiteNumber(monitor.height) / (scale > 0 ? scale : 1)
    var rotated = monitorTransform(monitor) % 2 === 1
    width = rotated ? modeHeight : modeWidth
    height = rotated ? modeWidth : modeHeight
  }

  if (!isFinite(x) || !isFinite(y) || !isFinite(width) || !isFinite(height)
      || width <= 0 || height <= 0)
    return null

  return { x: x, y: y, width: width, height: height }
}

function clientGeometry(ipcObject) {
  if (!ipcObject || !ipcObject.at || !ipcObject.size
      || ipcObject.at.length < 2 || ipcObject.size.length < 2)
    return null

  var x = finiteNumber(ipcObject.at[0])
  var y = finiteNumber(ipcObject.at[1])
  var width = finiteNumber(ipcObject.size[0])
  var height = finiteNumber(ipcObject.size[1])
  if (!isFinite(x) || !isFinite(y) || !isFinite(width) || !isFinite(height)
      || width <= 0 || height <= 0)
    return null

  return { x: x, y: y, width: width, height: height }
}

// Extract monitor reserved insets [left, top, right, bottom]
function monitorReservedInsets(monitor) {
  if (!monitor) return { left: 0, top: 0, right: 0, bottom: 0 }
  var res = monitor.reserved || (monitor.lastIpcObject ? monitor.lastIpcObject.reserved : null)
  if (res && typeof res.length === "number") {
    return {
      left: Math.max(0, finiteNumber(res[0]) || 0),
      top: Math.max(0, finiteNumber(res[1]) || 0),
      right: Math.max(0, finiteNumber(res[2]) || 0),
      bottom: Math.max(0, finiteNumber(res[3]) || 0)
    }
  }
  if (res) {
    return {
      left: Math.max(0, finiteNumber(res.left) || 0),
      top: Math.max(0, finiteNumber(res.top) || 0),
      right: Math.max(0, finiteNumber(res.right) || 0),
      bottom: Math.max(0, finiteNumber(res.bottom) || 0)
    }
  }
  return { left: 0, top: 0, right: 0, bottom: 0 }
}

// Logical monitor extent minus reserved margins (e.g. status bar).
function usableMonitorGeometry(monitor, screen) {
  var logical = logicalMonitorGeometry(monitor, screen)
  if (!logical) return null

  var reserved = monitorReservedInsets(monitor)
  var x = logical.x + reserved.left
  var y = logical.y + reserved.top
  var width = Math.max(1, logical.width - reserved.left - reserved.right)
  var height = Math.max(1, logical.height - reserved.top - reserved.bottom)

  return {
    x: x,
    y: y,
    width: width,
    height: height,
    logicalWidth: logical.width,
    logicalHeight: logical.height,
    reserved: reserved
  }
}

// Hyprland's wl_output transform (0-7); odd values are rotated 90 or 270 degrees.
function monitorTransform(monitor) {
  if (!monitor) return 0
  var value = finiteNumber(monitor.transform)
  if (!isFinite(value) && monitor.lastIpcObject)
    value = finiteNumber(monitor.lastIpcObject.transform)
  return isFinite(value) ? Math.max(0, Math.round(value)) : 0
}

// Resolve the monitor that currently owns a workspace. Quickshell's
// workspace.monitor is the primary, reactive link (moveworkspacev2 updates it
// in place); when it is unset, fall back to the owner named by the last
// j/workspaces IPC object and finally to the monitor showing the workspace.
// Every input is a notifying property, so bindings follow ownership changes.
function workspaceMonitor(workspace, monitors) {
  if (!workspace) return null
  if (workspace.monitor) return workspace.monitor

  var list = monitors || []
  var ipc = workspace.lastIpcObject || null
  var ownerName = ipc && ipc.monitor ? String(ipc.monitor) : ""
  var ownerId = ipc ? finiteNumber(ipc.monitorID) : NaN
  var i
  var monitor

  if (ownerName) {
    for (i = 0; i < list.length; i++) {
      monitor = list[i]
      if (monitor && monitor.name === ownerName) return monitor
    }
  }
  if (isFinite(ownerId) && ownerId >= 0) {
    for (i = 0; i < list.length; i++) {
      monitor = list[i]
      if (monitor && finiteNumber(monitor.id) === ownerId) return monitor
    }
  }
  for (i = 0; i < list.length; i++) {
    monitor = list[i]
    if (!monitor) continue
    var active = monitor.activeWorkspace
    if (active && (active === workspace || active.id === workspace.id)) return monitor
    var activeIpc = monitor.lastIpcObject ? monitor.lastIpcObject.activeWorkspace : null
    if (activeIpc && finiteNumber(activeIpc.id) === finiteNumber(workspace.id)) return monitor
  }
  return null
}

// Normal overview canvas proportions follow the actual desktop, including
// reserved areas and QScreen's transformed logical monitor dimensions.
function workspaceAspectRatio(monitor, screen) {
  var usable = usableMonitorGeometry(monitor, screen)
  if (usable) return usable.width / usable.height
  var width = screen ? finiteNumber(screen.width) : 0
  var height = screen ? finiteNumber(screen.height) : 0
  return width > 0 && height > 0 ? width / height : 16 / 9
}

// Compute the shared uniform scale and centering offsets for a workspace.
function workspaceTransform(monitor, screen, areaWidth, areaHeight) {
  var usable = usableMonitorGeometry(monitor, screen)
  var targetWidth = finiteNumber(areaWidth)
  var targetHeight = finiteNumber(areaHeight)
  if (!usable || !isFinite(targetWidth) || !isFinite(targetHeight)
      || targetWidth <= 0 || targetHeight <= 0)
    return null

  var scale = Math.min(targetWidth / usable.width, targetHeight / usable.height)
  if (!isFinite(scale) || scale <= 0) return null

  var renderedWidth = usable.width * scale
  var renderedHeight = usable.height * scale
  var offsetX = (targetWidth - renderedWidth) / 2
  var offsetY = (targetHeight - renderedHeight) / 2

  return {
    scale: scale,
    originX: usable.x,
    originY: usable.y,
    usableWidth: usable.width,
    usableHeight: usable.height,
    renderedWidth: renderedWidth,
    renderedHeight: renderedHeight,
    offsetX: offsetX,
    offsetY: offsetY,
    canvasWidth: targetWidth,
    canvasHeight: targetHeight
  }
}

// Project a client into the shared preview canvas using uniform aspect-ratio
// scaling and the monitor's usable workspace coordinates. Minimum sizing expands
// around the window center without altering the global transform.
function previewGeometry(ipcObject, monitor, screen, areaWidth, areaHeight,
                         minimumWidth, minimumHeight) {
  var client = clientGeometry(ipcObject)
  var transform = workspaceTransform(monitor, screen, areaWidth, areaHeight)
  if (!client || !transform)
    return { valid: false, x: 0, y: 0, width: 0, height: 0 }

  var clientLeft = client.x
  var clientTop = client.y
  var clientRight = client.x + client.width
  var clientBottom = client.y + client.height

  var workspaceLeft = transform.originX
  var workspaceTop = transform.originY
  var workspaceRight = transform.originX + transform.usableWidth
  var workspaceBottom = transform.originY + transform.usableHeight

  var left = clamp(clientLeft, workspaceLeft, workspaceRight)
  var top = clamp(clientTop, workspaceTop, workspaceBottom)
  var right = clamp(clientRight, workspaceLeft, workspaceRight)
  var bottom = clamp(clientBottom, workspaceTop, workspaceBottom)
  if (right <= left || bottom <= top)
    return { valid: false, x: 0, y: 0, width: 0, height: 0 }

  var relativeX = left - transform.originX
  var relativeY = top - transform.originY
  var relativeWidth = right - left
  var relativeHeight = bottom - top

  var rawX = transform.offsetX + relativeX * transform.scale
  var rawY = transform.offsetY + relativeY * transform.scale
  var rawWidth = relativeWidth * transform.scale
  var rawHeight = relativeHeight * transform.scale

  var minW = finiteNumber(minimumWidth) || 0
  var minH = finiteNumber(minimumHeight) || 0
  var displayWidth = Math.min(transform.canvasWidth, Math.max(minW, rawWidth))
  var displayHeight = Math.min(transform.canvasHeight, Math.max(minH, rawHeight))

  var x = clamp(rawX + (rawWidth - displayWidth) / 2, 0, transform.canvasWidth - displayWidth)
  var y = clamp(rawY + (rawHeight - displayHeight) / 2, 0, transform.canvasHeight - displayHeight)

  return {
    valid: true,
    x: x,
    y: y,
    width: displayWidth,
    height: displayHeight,
    rawX: rawX,
    rawY: rawY,
    rawWidth: rawWidth,
    rawHeight: rawHeight,
    scale: transform.scale,
    offsetX: transform.offsetX,
    offsetY: transform.offsetY
  }
}

// Detect whether a workspace should use the wrapped scrolling-order grid instead
// of clamped spatial projection. Triggers when a non-floating window extends
// past the monitor's usable bounds (scrolling ribbon overflow). Explicit
// Hyprland scrolling workspaces use a tight tolerance; other layouts require a
// clear overflow so minor border/gap rounding never shifts normal tiling.
function isScrollingLayout(workspace, ipcList, monitor, screen) {
  if (!ipcList || ipcList.length === 0) return false
  var usable = usableMonitorGeometry(monitor, screen)
  if (!usable) return false

  var wsIpc = workspace && workspace.lastIpcObject ? workspace.lastIpcObject : null
  var layoutName = String(
    (wsIpc && (wsIpc.tiledLayout || wsIpc.layout))
    || (workspace && workspace.tiledLayout)
    || ""
  ).toLowerCase().trim()
  var explicitScrolling = layoutName === "scrolling"
  var tolerance = explicitScrolling ? 2 : 24

  var minX = usable.x - tolerance
  var minY = usable.y - tolerance
  var maxX = usable.x + usable.width + tolerance
  var maxY = usable.y + usable.height + tolerance

  for (var i = 0; i < ipcList.length; i++) {
    var ipc = ipcList[i]
    if (!ipc || ipc.floating) continue
    var client = clientGeometry(ipc)
    if (!client) continue
    if (client.x < minX || client.y < minY
        || client.x + client.width > maxX || client.y + client.height > maxY) {
      return true
    }
  }
  return false
}

// Arrange all windows of a scrolling-layout workspace into a wrapped grid that
// preserves left-to-right column order (top-to-bottom within a stacked column).
// Chooses the row count maximizing total fitted window area while keeping each
// window's natural aspect ratio, so every app stays large and readable.
// Returns an array indexed identically to ipcList.
function scrollingGridGeometries(ipcList, areaWidth, areaHeight, spacing) {
  var count = ipcList ? ipcList.length : 0
  if (count === 0) return []

  var safeW = Math.max(1, finiteNumber(areaWidth) || 1)
  var safeH = Math.max(1, finiteNumber(areaHeight) || 1)
  var gap = Math.max(0, finiteNumber(spacing) || 0)

  var entries = []
  for (var i = 0; i < count; i++) {
    var geom = clientGeometry(ipcList[i])
    var aspect = (geom && geom.width > 0 && geom.height > 0)
      ? Math.max(0.1, Math.min(10, geom.width / geom.height))
      : 16 / 9
    entries.push({
      originalIndex: i,
      geom: geom,
      aspect: aspect
    })
  }

  entries.sort(function(a, b) {
    if (a.geom && !b.geom) return -1
    if (!a.geom && b.geom) return 1
    if (a.geom && b.geom) {
      if (Math.abs(a.geom.x - b.geom.x) > 4) return a.geom.x - b.geom.x
      if (Math.abs(a.geom.y - b.geom.y) > 4) return a.geom.y - b.geom.y
    }
    return a.originalIndex - b.originalIndex
  })

  // Clamp gap so cells always keep positive size even on tiny cards.
  var maxGap = Math.min(safeW, safeH) / (2 * Math.max(1, count))
  gap = Math.min(gap, maxGap)

  var targetAspect = safeW / safeH
  var best = null
  for (var R = 1; R <= count; R++) {
    var C = Math.ceil(count / R)
    var cellW = (safeW - gap * (C - 1)) / C
    var cellH = (safeH - gap * (R - 1)) / R
    if (cellW <= 0 || cellH <= 0) continue

    var totalArea = 0
    for (var k = 0; k < count; k++) {
      var fitW = Math.min(cellW, cellH * entries[k].aspect)
      var fitH = fitW / entries[k].aspect
      totalArea += fitW * fitH
    }
    var gridAspectDiff = Math.abs((C * cellW) / (R * cellH) - targetAspect)
    if (!best
        || totalArea > best.totalArea + 0.5
        || (Math.abs(totalArea - best.totalArea) <= 0.5
          && (gridAspectDiff < best.gridAspectDiff - 0.01
            || (Math.abs(gridAspectDiff - best.gridAspectDiff) <= 0.01 && R < best.rows)))) {
      best = {
        rows: R,
        cols: C,
        cellW: cellW,
        cellH: cellH,
        totalArea: totalArea,
        gridAspectDiff: gridAspectDiff
      }
    }
  }

  var results = new Array(count)
  var base = Math.floor(count / best.rows)
  var extra = count % best.rows
  var idx = 0

  for (var r = 0; r < best.rows; r++) {
    var inRow = base + (r < extra ? 1 : 0)
    // Stretch partial bottom rows evenly to avoid dead side space when rows differ
    var tileW = inRow === best.cols ? best.cellW : (safeW - gap * Math.max(0, inRow - 1)) / inRow
    var cursorX = 0
    var rowY = r * (best.cellH + gap)

    for (var c = 0; c < inRow; c++) {
      var entry = entries[idx++]
      results[entry.originalIndex] = {
        valid: true,
        gridLayout: true,
        x: cursorX,
        y: rowY,
        width: tileW,
        height: best.cellH
      }
      cursorX += tileW + gap
    }
  }

  return results
}

// Return wrapped scrolling-order grid geometries when a workspace overflows
// horizontally/vertically in scrolling layout; otherwise return null so callers
// keep normal spatial projection.
function scrollingGridForWorkspace(workspace, ipcList, monitor, screen,
                                   areaWidth, areaHeight, spacing) {
  if (!isScrollingLayout(workspace, ipcList, monitor, screen)) return null
  return scrollingGridGeometries(ipcList, areaWidth, areaHeight, spacing)
}

// Malformed/unavailable IPC geometry must not make a window disappear. Keep
// such clients in a compact bottom-right grid without affecting valid clients.
function fallbackGeometry(index, count, areaWidth, areaHeight, spacing) {
  var safeCount = Math.max(1, Number(count) || 1)
  var columns = Math.max(1, Math.ceil(Math.sqrt(safeCount)))
  var rows = Math.max(1, Math.ceil(safeCount / columns))
  var gap = Math.max(0, finiteNumber(spacing) || 0)
  var regionWidth = Math.max(1, finiteNumber(areaWidth) * 0.42)
  var regionHeight = Math.max(1, finiteNumber(areaHeight) * 0.42)
  var width = Math.max(1, (regionWidth - gap * (columns - 1)) / columns)
  var height = Math.max(1, (regionHeight - gap * (rows - 1)) / rows)
  var column = Math.max(0, Number(index) || 0) % columns
  var row = Math.floor(Math.max(0, Number(index) || 0) / columns)

  return {
    valid: false,
    x: Math.max(0, finiteNumber(areaWidth) - regionWidth) + column * (width + gap),
    y: Math.max(0, finiteNumber(areaHeight) - regionHeight) + row * (height + gap),
    width: width,
    height: height
  }
}

// ── Cyclic 2D Workspace Navigation ──────────────────────────────────────────
// Computes next selected workspace index using rendered 2D geometry with wrap-around.
//
// Rules:
// - Left / Right = one continuous global cycle across all visual rows:
//   Workspaces are ordered in visual reading order (top row left-to-right, then second row left-to-right, etc.).
//   Right advances to the next workspace in the global visual sequence; from the very last workspace, wraps to the very first.
//   Left moves to the previous workspace in the global visual sequence; from the very first workspace, wraps to the very last.
//   Left / Right do NOT wrap inside the current row.
// - Up / Down = spatial row navigation:
//   Moves between visual rows (dy > 0 next row down, dy < 0 next row up).
//   Up from top row wraps to bottom row; Down from bottom row wraps to top row.
//   Chooses the workspace in the target row whose horizontal center (centerX) is closest to the current workspace's horizontal center.
// - Operates purely on rendered geometry (x, y, width, height, centerX, centerY),
//   never on workspace IDs.
// - Ignores insertion cards (isInsertion === true) and non-workspace elements.
// - Correctly handles ragged rows and single-workspace rows.
function cyclicCardMove(items, currentIndex, dx, dy) {
  if (!items || items.length === 0) return -1

  var validItems = []
  for (var i = 0; i < items.length; i++) {
    var it = items[i]
    if (!it || it.isInsertion) continue
    var x = finiteNumber(it.x)
    var y = finiteNumber(it.y)
    var w = finiteNumber(it.width) || 0
    var h = finiteNumber(it.height) || 0
    if (isNaN(x) || isNaN(y)) continue

    var cx = (it.centerX !== undefined && !isNaN(finiteNumber(it.centerX)))
      ? finiteNumber(it.centerX) : (x + w / 2)
    var cy = (it.centerY !== undefined && !isNaN(finiteNumber(it.centerY)))
      ? finiteNumber(it.centerY) : (y + h / 2)

    var visualOrder = it.visualOrder !== undefined ? finiteNumber(it.visualOrder) : NaN
    var isPrimary = Boolean(it.isPrimary)

    validItems.push({
      item: it,
      index: it.index !== undefined ? it.index : i,
      x: x,
      y: y,
      width: w,
      height: h,
      centerX: cx,
      centerY: cy,
      visualOrder: isNaN(visualOrder) ? null : visualOrder,
      isPrimary: isPrimary
    })
  }

  if (validItems.length === 0) return -1
  if (validItems.length === 1) return validItems[0].index
  if (dx === 0 && dy === 0) return currentIndex

  var currentItem = null
  for (var i = 0; i < validItems.length; i++) {
    if (validItems[i].index === currentIndex) {
      currentItem = validItems[i]
      break
    }
  }
  if (!currentItem) {
    currentItem = validItems[0]
  }

  // 1. Horizontal navigation: one continuous global cycle
  // If items provide explicit visualOrder, respect it for the global reading cycle.
  if (dx !== 0) {
    var hasExplicitOrder = true
    for (var i = 0; i < validItems.length; i++) {
      if (validItems[i].visualOrder === null) {
        hasExplicitOrder = false
        break
      }
    }

    var orderedItems = []
    if (hasExplicitOrder) {
      orderedItems = validItems.slice().sort(function(a, b) {
        return a.visualOrder - b.visualOrder
      })
    } else {
      // Sort primarily top-to-bottom, secondarily left-to-right
      var geomSorted = validItems.slice().sort(function(a, b) {
        if (Math.abs(a.centerY - b.centerY) > 1) return a.centerY - b.centerY
        return a.centerX - b.centerX
      })

      var rGroup = []
      for (var i = 0; i < geomSorted.length; i++) {
        var itm = geomSorted[i]
        var added = false
        for (var r = 0; r < rGroup.length; r++) {
          var rCy = rGroup[r].centerY
          var rH = rGroup[r].height || itm.height || 1
          if (Math.abs(itm.centerY - rCy) < rH * 0.5) {
            rGroup[r].items.push(itm)
            var sumY = 0
            for (var k = 0; k < rGroup[r].items.length; k++) sumY += rGroup[r].items[k].centerY
            rGroup[r].centerY = sumY / rGroup[r].items.length
            added = true
            break
          }
        }
        if (!added) {
          rGroup.push({ centerY: itm.centerY, height: itm.height, items: [itm] })
        }
      }
      rGroup.sort(function(a, b) { return a.centerY - b.centerY })
      for (var r = 0; r < rGroup.length; r++) {
        rGroup[r].items.sort(function(a, b) { return a.centerX - b.centerX })
        for (var c = 0; c < rGroup[r].items.length; c++) {
          orderedItems.push(rGroup[r].items[c])
        }
      }
    }

    var currentGlobalIndex = -1
    for (var i = 0; i < orderedItems.length; i++) {
      if (orderedItems[i].index === currentItem.index) {
        currentGlobalIndex = i
        break
      }
    }
    if (currentGlobalIndex === -1) currentGlobalIndex = 0

    var total = orderedItems.length
    if (total <= 1) return orderedItems[0].index

    var nextGlobalIndex = currentGlobalIndex
    if (dx > 0) {
      nextGlobalIndex = (currentGlobalIndex + 1) % total
    } else if (dx < 0) {
      nextGlobalIndex = (currentGlobalIndex - 1 + total) % total
    }
    return orderedItems[nextGlobalIndex].index
  }

  // 2. Vertical navigation: spatial row navigation with wrapping
  if (dy !== 0) {
    // If a primary card exists alongside secondary cards (focused layout)
    var primaryItem = null
    var secondaryItems = []
    for (var i = 0; i < validItems.length; i++) {
      if (validItems[i].isPrimary) primaryItem = validItems[i]
      else secondaryItems.push(validItems[i])
    }

    if (primaryItem && secondaryItems.length > 0) {
      // In focused mode with single vertical rail, navigation moves up/down the global workspace sequence
      var hasExplicitOrder = true
      for (var i = 0; i < validItems.length; i++) {
        if (validItems[i].visualOrder === undefined || validItems[i].visualOrder === null) {
          hasExplicitOrder = false
          break
        }
      }

      var orderedItems = []
      if (hasExplicitOrder) {
        orderedItems = validItems.slice().sort(function(a, b) {
          return a.visualOrder - b.visualOrder
        })
      } else {
        orderedItems = validItems.slice().sort(function(a, b) {
          return a.index - b.index
        })
      }

      var currentGlobalIndex = -1
      for (var i = 0; i < orderedItems.length; i++) {
        if (orderedItems[i].index === currentItem.index) {
          currentGlobalIndex = i
          break
        }
      }
      if (currentGlobalIndex === -1) currentGlobalIndex = 0

      var total = orderedItems.length
      if (total <= 1) return orderedItems[0].index

      var nextGlobalIndex = currentGlobalIndex
      if (dy > 0) {
        nextGlobalIndex = (currentGlobalIndex + 1) % total
      } else if (dy < 0) {
        nextGlobalIndex = (currentGlobalIndex - 1 + total) % total
      }
      return orderedItems[nextGlobalIndex].index
    }

    // Default uniform row grouping for normal overview mode
    var geomSorted = validItems.slice().sort(function(a, b) {
      if (Math.abs(a.centerY - b.centerY) > 1) return a.centerY - b.centerY
      return a.centerX - b.centerX
    })

    var rows = []
    for (var i = 0; i < geomSorted.length; i++) {
      var item = geomSorted[i]
      var added = false
      for (var r = 0; r < rows.length; r++) {
        var rowCenterY = rows[r].centerY
        var rowHeight = rows[r].height || item.height || 1
        if (Math.abs(item.centerY - rowCenterY) < rowHeight * 0.5) {
          rows[r].items.push(item)
          var sumY = 0
          for (var k = 0; k < rows[r].items.length; k++) sumY += rows[r].items[k].centerY
          rows[r].centerY = sumY / rows[r].items.length
          added = true
          break
        }
      }
      if (!added) {
        rows.push({
          centerY: item.centerY,
          height: item.height,
          items: [item]
        })
      }
    }

    rows.sort(function(a, b) { return a.centerY - b.centerY })
    for (var r = 0; r < rows.length; r++) {
      rows[r].items.sort(function(a, b) { return a.centerX - b.centerX })
    }

    var currentRowIndex = -1
    for (var r = 0; r < rows.length; r++) {
      for (var c = 0; c < rows[r].items.length; c++) {
        if (rows[r].items[c].index === currentItem.index) {
          currentRowIndex = r
          break
        }
      }
      if (currentRowIndex !== -1) break
    }
    if (currentRowIndex === -1) currentRowIndex = 0

    var numRows = rows.length
    if (numRows <= 1) return currentItem.index

    var targetRowIndex = currentRowIndex
    if (dy < 0) {
      targetRowIndex = (currentRowIndex - 1 + numRows) % numRows
    } else if (dy > 0) {
      targetRowIndex = (currentRowIndex + 1) % numRows
    }

    var targetRowItems = rows[targetRowIndex].items
    if (targetRowItems.length === 0) return currentItem.index

    var currentCx = currentItem.centerX
    var bestItem = targetRowItems[0]
    var bestDiff = Math.abs(bestItem.centerX - currentCx)

    for (var i = 1; i < targetRowItems.length; i++) {
      var cand = targetRowItems[i]
      var diff = Math.abs(cand.centerX - currentCx)
      if (diff < bestDiff) {
        bestDiff = diff
        bestItem = cand
      }
    }
    return bestItem.index
  }

  return currentIndex
}
