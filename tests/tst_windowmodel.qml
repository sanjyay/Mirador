import QtQuick 2.15
import QtTest 1.3
import "../WindowModel.js" as WindowModel

TestCase {
  name: "WindowModel"

  function test_restoreWorkspaceTargetPreservesNamedWorkspace() {
    compare(WindowModel.restoreWorkspaceTarget({ id: -1337, name: "Web" }), "name:Web")
    compare(WindowModel.restoreWorkspaceTarget({ id: -1338, name: "DP-1:2" }), "name:DP-1:2")
    compare(WindowModel.restoreWorkspaceTarget({ id: -1339, name: "name:code" }), "name:code")
    compare(WindowModel.restoreWorkspaceTarget({ id: 3, name: "3" }), 3)
    compare(WindowModel.restoreWorkspaceTarget({ id: -99, name: "special:terminal" }), 1)
  }

  function client(address, grouped, acceptsInput, focusHistoryID, extra) {
    var ipc = {
      address: address,
      grouped: grouped || [],
      hidden: false,
      visible: acceptsInput === true,
      acceptsInput: acceptsInput === true,
      focusHistoryID: isFinite(focusHistoryID) ? focusHistoryID : (acceptsInput === true ? 0 : 5),
      at: [12, 47],
      size: [900, 1000],
      floating: false
    }
    extra = extra || {}
    for (var key in extra) ipc[key] = extra[key]
    return { address: address, title: extra.title || address, lastIpcObject: ipc }
  }

  function addresses(clients) {
    return clients.map(function(value) { return value.address })
  }

  function test_twoNormalWindowsRemainVisible() {
    var values = [client("0x1", [], true, 0), client("0x2", [], true, 1)]
    compare(addresses(WindowModel.visibleWorkspaceWindows(values)), ["0x1", "0x2"])
  }

  function test_twoMemberGroupUsesActiveMember() {
    var group = ["0x1", "0x2"]
    var values = [client("0x1", group, false, 2), client("0x2", group, true, 0)]
    compare(addresses(WindowModel.visibleWorkspaceWindows(values)), ["0x2"])
  }

  function test_switchingGroupMemberSwitchesResult() {
    var group = ["0x1", "0x2"]
    var first = client("0x1", group, true, 0)
    var second = client("0x2", group, false, 1)
    compare(addresses(WindowModel.visibleWorkspaceWindows([first, second])), ["0x1"])

    first.lastIpcObject.acceptsInput = false
    first.lastIpcObject.focusHistoryID = 1
    second.lastIpcObject.acceptsInput = true
    second.lastIpcObject.focusHistoryID = 0
    compare(addresses(WindowModel.visibleWorkspaceWindows([first, second])), ["0x2"])
  }

  function test_hiddenStateDeprioritizesMinimizedGroupMember() {
    var group = ["0x1", "0x2"]
    var first = client("0x1", group, true, 0, { hidden: true })
    var second = client("0x2", group, false, 2, { hidden: false })
    compare(addresses(WindowModel.visibleWorkspaceWindows([first, second])), ["0x2"])
  }

  function test_activeWindowAddressWinsOverStaleFlags() {
    var group = ["0x1", "0x2"]
    var first = client("0x1", group, true, 0)
    var second = client("0x2", group, false, 1)
    compare(addresses(WindowModel.visibleWorkspaceWindows([first, second], "0x2")), ["0x2"])
  }

  function test_threeMemberGroupIncludesExactlyOne() {
    var group = ["0x1", "0x2", "0x3"]
    var result = WindowModel.visibleWorkspaceWindows([
      client("0x1", group, false, 3),
      client("0x2", group, true, 0),
      client("0x3", group, false, 5)
    ])
    compare(addresses(result), ["0x2"])
  }

  function test_twoIndependentGroups() {
    var one = ["0x1", "0x2"]
    var two = ["0x3", "0x4"]
    var result = WindowModel.visibleWorkspaceWindows([
      client("0x1", one, true, 0), client("0x2", one, false, 2),
      client("0x3", two, false, 3), client("0x4", two, true, 1)
    ])
    compare(addresses(result), ["0x1", "0x4"])
  }

  function test_groupAndNormalWindow() {
    var group = ["0x1", "0x2"]
    var result = WindowModel.visibleWorkspaceWindows([
      client("0x1", group, false, 2),
      client("0x2", group, true, 0),
      client("0x3", [], true, 1)
    ])
    compare(addresses(result), ["0x2", "0x3"])
  }

  function test_unrelatedNormalWindowsWithIdenticalGeometryAreNotDeduplicated() {
    var first = client("0x1", [], true, 0, { at: [0, 0], size: [1920, 1080] })
    var second = client("0x2", [], true, 1, { at: [0, 0], size: [1920, 1080] })
    var result = WindowModel.visibleWorkspaceWindows([first, second])
    compare(addresses(result), ["0x1", "0x2"])
  }

  function test_identicalGeometryGroupedMembersDoNotCover() {
    var group = ["0x1", "0x2"]
    var result = WindowModel.visibleWorkspaceWindows([
      client("0x1", group, false, 1), client("0x2", group, true, 0)
    ])
    compare(result.length, 1)
    compare(result[0].address, "0x2")
    compare(result[0].lastIpcObject.at, [12, 47])
    compare(result[0].lastIpcObject.size, [900, 1000])
  }

  function test_activeMemberCloses() {
    var staleGroup = ["0x1", "0x2"]
    var remaining = client("0x1", staleGroup, true, 0)
    compare(addresses(WindowModel.visibleWorkspaceWindows([remaining])), ["0x1"])
  }

  function test_selectCloseTargetSkipsAlreadyClosingWindow() {
    var first = client("0x1", [], true, 0)
    var second = client("0x2", [], false, 1)

    compare(WindowModel.selectCloseTarget([first, second], "0x1", {}), first)
    compare(WindowModel.selectCloseTarget([first, second], "0x1", { "0x1": true }), second)
  }

  function test_selectCloseTargetUsesActiveGroupMember() {
    var group = ["0x1", "0x2"]
    var first = client("0x1", group, false, 2)
    var second = client("0x2", group, true, 0)

    compare(WindowModel.selectCloseTarget([first, second], "", {}), second)
  }

  function test_selectCloseTargetHonorsExplicitPreviewSelection() {
    var first = client("0x1", [], true, 0)
    var second = client("0x2", [], false, 1)

    compare(WindowModel.selectCloseTarget([first, second], "0x1", {}, "0x2"), second)
  }

  function test_selectCloseTargetReturnsNullWhenAllWindowsAreClosing() {
    var only = client("0x1", [], true, 0)
    compare(WindowModel.selectCloseTarget([only], "", { "0x1": true }), null)
  }

  function test_dissolvedGroupRestoresNormalWindows() {
    var values = [client("0x1", [], true, 0), client("0x2", [], true, 1)]
    compare(addresses(WindowModel.visibleWorkspaceWindows(values)), ["0x1", "0x2"])
  }

  function test_malformedMetadataDoesNotCrash() {
    var malformed = [
      { address: "not-an-address", lastIpcObject: { grouped: null } },
      { address: "0x2", lastIpcObject: { grouped: [null, "bad"] } },
      { address: "0x3" },
      null
    ]
    compare(WindowModel.visibleWorkspaceWindows(malformed).length, 4)
  }

  function test_qtVariantStyleGroupedListIsRecognized() {
    var grouped = { 0: "0x1", 1: "0x2", length: 2 }
    var values = [client("0x1", [], false, 1), client("0x2", [], true, 0)]
    values[0].lastIpcObject.grouped = grouped
    values[1].lastIpcObject.grouped = grouped
    compare(addresses(WindowModel.visibleWorkspaceWindows(values)), ["0x2"])
  }

  function test_missingInputFlagUsesFocusHistoryID() {
    var group = ["0x1", "0x2"]
    var first = client("0x1", group, false, 5, { acceptsInput: undefined })
    var second = client("0x2", group, false, 1, { acceptsInput: undefined })
    compare(addresses(WindowModel.visibleWorkspaceWindows([first, second])), ["0x2"])
  }

  function test_floatingGroupPreservesClientAndGeometry() {
    var group = ["0x1", "0x2"]
    var visible = client("0x2", group, true, 0, {
      floating: true, at: [400, 225], size: [800, 450]
    })
    var result = WindowModel.visibleWorkspaceWindows([
      client("0x1", group, false, 2), visible
    ])
    compare(result.length, 1)
    verify(result[0] === visible)
    compare(result[0].lastIpcObject.at, [400, 225])
    compare(result[0].lastIpcObject.size, [800, 450])
    compare(result[0].lastIpcObject.floating, true)
  }

  function test_partialOverlappingMetadataStillFormsOneGroup() {
    var first = client("0x1", ["0x1", "0x2"], false, 3)
    var second = client("0x2", ["0x1", "0x2", "0x3"], false, 2)
    var third = client("0x3", ["0x2", "0x3"], true, 0)
    compare(addresses(WindowModel.visibleWorkspaceWindows([first, second, third])), ["0x3"])
  }

  function test_addressNormalizationMatchesWithOrWithoutHexPrefix() {
    var group = ["564bf618b650", "0x564bff177040"]
    var first = client("564bf618b650", group, false, 2)
    var second = client("564bff177040", group, true, 0)
    compare(addresses(WindowModel.visibleWorkspaceWindows([first, second], "564bff177040")), ["564bff177040"])
  }

  // ── Structured preview descriptor tests (resolveWorkspacePreviews) ──────────

  function test_resolveGroupModelRetainsEveryMember() {
    var group = ["0x1", "0x2"]
    var brave = client("0x1", group, false, 2, { title: "Brave" })
    var foot = client("0x2", group, true, 0, { title: "foot" })

    var previews = WindowModel.resolveWorkspacePreviews([brave, foot])
    compare(previews.length, 1)
    verify(previews[0].isGroup === true)
    verify(previews[0].type === "group")
    compare(previews[0].activeMember, foot)
    compare(previews[0].toplevel, foot)
    compare(previews[0].members.length, 2)
    compare(previews[0].members[0].title, "Brave")
    compare(previews[0].members[1].title, "foot")
  }

  function test_resolveGroupActiveMemberSwitching() {
    var group = ["0x1", "0x2"]
    var brave = client("0x1", group, false, 2, { title: "Brave" })
    var foot = client("0x2", group, true, 0, { title: "foot" })

    var previews1 = WindowModel.resolveWorkspacePreviews([brave, foot])
    compare(previews1[0].activeMember, foot)

    // Switch active tab to Brave
    brave.lastIpcObject.acceptsInput = true
    brave.lastIpcObject.focusHistoryID = 0
    foot.lastIpcObject.acceptsInput = false
    foot.lastIpcObject.focusHistoryID = 1

    var previews2 = WindowModel.resolveWorkspacePreviews([brave, foot])
    compare(previews2.length, 1)
    verify(previews2[0].isGroup === true)
    compare(previews2[0].activeMember, brave)
    compare(previews2[0].toplevel, brave)
    compare(previews2[0].members.length, 2)
  }

  function test_resolveThreeMemberGroup() {
    var group = ["0x1", "0x2", "0x3"]
    var brave = client("0x1", group, false, 3, { title: "Brave" })
    var foot = client("0x2", group, true, 0, { title: "foot" })
    var ghostty = client("0x3", group, false, 4, { title: "Ghostty" })

    var previews = WindowModel.resolveWorkspacePreviews([brave, foot, ghostty])
    compare(previews.length, 1)
    verify(previews[0].isGroup === true)
    compare(previews[0].activeMember, foot)
    compare(previews[0].members.length, 3)
  }

  function test_resolveMixedWorkspaceNormalAndGroup() {
    var group = ["0x1", "0x2"]
    var brave = client("0x1", group, false, 2, { title: "Brave" })
    var foot = client("0x2", group, true, 0, { title: "foot" })
    var ghostty = client("0x3", [], true, 1, { title: "Ghostty" })
    var files = client("0x4", [], true, 3, { title: "Files" })

    var previews = WindowModel.resolveWorkspacePreviews([brave, foot, ghostty, files])
    // 4 clients total, 1 group + 2 normal = 3 spatial previews
    compare(previews.length, 3)
    verify(previews[0].isGroup === true)
    compare(previews[0].members.length, 2)
    verify(previews[1].isGroup === false)
    compare(previews[1].toplevel, ghostty)
    verify(previews[2].isGroup === false)
    compare(previews[2].toplevel, files)
  }

  function test_resolveGroupCollapsingFromTwoToOne() {
    // When one member of a 2-member group closes, remaining member becomes normal window
    var single = client("0x1", ["0x1"], true, 0, { title: "Remaining" })
    var previews = WindowModel.resolveWorkspacePreviews([single])
    compare(previews.length, 1)
    verify(previews[0].isGroup === false)
    verify(previews[0].type === "window")
    compare(previews[0].toplevel, single)
  }

  function test_resolveGroupDissolution() {
    var brave = client("0x1", [], true, 0, { title: "Brave" })
    var foot = client("0x2", [], true, 1, { title: "foot" })

    var previews = WindowModel.resolveWorkspacePreviews([brave, foot])
    compare(previews.length, 2)
    verify(previews[0].isGroup === false)
    verify(previews[1].isGroup === false)
  }

  function test_resolveTwoIndependentGroups() {
    var group1 = ["0x1", "0x2"]
    var group2 = ["0x3", "0x4"]
    var a = client("0x1", group1, true, 0)
    var b = client("0x2", group1, false, 2)
    var c = client("0x3", group2, false, 3)
    var d = client("0x4", group2, true, 1)

    var previews = WindowModel.resolveWorkspacePreviews([a, b, c, d])
    compare(previews.length, 2)
    verify(previews[0].isGroup === true)
    compare(previews[0].activeMember, a)
    compare(previews[0].members.length, 2)
    verify(previews[1].isGroup === true)
    compare(previews[1].activeMember, d)
    compare(previews[1].members.length, 2)
  }

  function test_isSpecialWorkspace() {
    // Objects with negative ID or special name prefix
    verify(WindowModel.isSpecialWorkspace({ id: -98, name: "special:scratchpad" }))
    verify(WindowModel.isSpecialWorkspace({ id: -99, name: "special" }))
    verify(WindowModel.isSpecialWorkspace({ id: -1, name: "special:term" }))
    verify(WindowModel.isSpecialWorkspace({ id: 0, name: "special:custom" }))
    verify(WindowModel.isSpecialWorkspace({ id: -98 }))
    verify(WindowModel.isSpecialWorkspace({ name: "special:scratchpad" }))

    // Explicit special workspaces with POSITIVE IDs or type flags (not relying on magic negative ID)
    verify(WindowModel.isSpecialWorkspace({ id: 4, name: "special:scratchpad" }))
    verify(WindowModel.isSpecialWorkspace({ id: 99, name: "special:notes" }))
    verify(WindowModel.isSpecialWorkspace({ id: 5, isSpecial: true }))
    verify(WindowModel.isSpecialWorkspace({ id: 6, isScratchpad: true }))
    verify(WindowModel.isSpecialWorkspace("special:scratchpad"))
    verify(WindowModel.isSpecialWorkspace("special"))

    // Numbers
    verify(WindowModel.isSpecialWorkspace(-98))
    verify(WindowModel.isSpecialWorkspace(-1))
    verify(!WindowModel.isSpecialWorkspace(1))
    verify(!WindowModel.isSpecialWorkspace(0))

    // Normal numeric workspaces (even with non-standard names)
    verify(!WindowModel.isSpecialWorkspace({ id: 1, name: "1" }))
    verify(!WindowModel.isSpecialWorkspace({ id: 2, name: "2" }))
    verify(!WindowModel.isSpecialWorkspace({ id: 4, name: "code" }))
    verify(!WindowModel.isSpecialWorkspace({ id: 10, name: "10" }))
    verify(!WindowModel.isSpecialWorkspace({ id: 10, name: "browser" }))

    // Named normal workspaces with negative IDs assigned by Hyprland
    verify(!WindowModel.isSpecialWorkspace({ id: -1337, name: "DP-1:1" }))
    verify(!WindowModel.isSpecialWorkspace({ id: -1338, name: "DP-1:2" }))
    verify(!WindowModel.isSpecialWorkspace({ id: -1340, name: "code" }))

    // Null and undefined
    verify(!WindowModel.isSpecialWorkspace(null))
    verify(!WindowModel.isSpecialWorkspace(undefined))
  }

  function test_specialWorkspaceName() {
    compare(WindowModel.specialWorkspaceName({ name: "special:scratchpad" }), "scratchpad")
    compare(WindowModel.specialWorkspaceName("special:scratchpad"), "scratchpad")
    compare(WindowModel.specialWorkspaceName({ name: "special" }), "")
    compare(WindowModel.specialWorkspaceName("special"), "")
    compare(WindowModel.specialWorkspaceName({ name: "special:notes" }), "notes")
    compare(WindowModel.specialWorkspaceName(null), "scratchpad")
    compare(WindowModel.specialWorkspaceName(undefined), "scratchpad")
  }

  function test_workspaceBadgeText() {
    // Scratchpad workspaces show "S"
    compare(WindowModel.workspaceBadgeText(-98, true), "S")
    compare(WindowModel.workspaceBadgeText(-98, false), "S")
    compare(WindowModel.workspaceBadgeText(1, true), "S")

    // Normal numeric workspaces show their number
    compare(WindowModel.workspaceBadgeText(1, false), "1")
    compare(WindowModel.workspaceBadgeText(2, false), "2")
    compare(WindowModel.workspaceBadgeText(5, false), "5")
    compare(WindowModel.workspaceBadgeText(9, false), "9")

    // Workspace 10 shows "0"
    compare(WindowModel.workspaceBadgeText(10, false), "0")

    // Named workspaces show their custom name
    compare(WindowModel.workspaceBadgeText(-1337, false, "DP-1:1"), "DP-1:1")
    compare(WindowModel.workspaceBadgeText(-1338, false, "DP-1:2"), "DP-1:2")
    compare(WindowModel.workspaceBadgeText(-1340, false, "code"), "code")
    compare(WindowModel.workspaceBadgeText(-1341, false, "10"), "0")
  }

  function test_findWorkspaceCardIndex() {
    var model = [
      { workspaceId: 1, isInsertion: false, isScratchpad: false },
      { workspaceId: 2, isInsertion: false, isScratchpad: false },
      { workspaceId: 3, isInsertion: true,  isScratchpad: false },
      { workspaceId: 5, isInsertion: false, isScratchpad: false },
      { workspaceId: 10, isInsertion: false, isScratchpad: false },
      { workspaceId: -98, isInsertion: false, isScratchpad: true }
    ]

    // 1. Existing numeric workspaces
    compare(WindowModel.findWorkspaceCardIndex(model, 1), 0)
    compare(WindowModel.findWorkspaceCardIndex(model, 2), 1)
    compare(WindowModel.findWorkspaceCardIndex(model, 5), 3)
    compare(WindowModel.findWorkspaceCardIndex(model, 10), 4)

    // Key 0 maps to workspace 10
    compare(WindowModel.findWorkspaceCardIndex(model, 0), 4)

    // Insertion target 3 should be skipped
    compare(WindowModel.findWorkspaceCardIndex(model, 3), -1)

    // Missing workspaces
    compare(WindowModel.findWorkspaceCardIndex(model, 4), -1)
    compare(WindowModel.findWorkspaceCardIndex(model, 7), -1)

    // Scratchpad targets
    compare(WindowModel.findWorkspaceCardIndex(model, "scratchpad"), 5)
    compare(WindowModel.findWorkspaceCardIndex(model, "special"), 5)
    compare(WindowModel.findWorkspaceCardIndex(model, -1), 5)

    // Alternative model where workspace 0 exists instead of 10
    var modelWithZero = [
      { workspaceId: 0, isInsertion: false, isScratchpad: false },
      { workspaceId: 1, isInsertion: false, isScratchpad: false }
    ]
    compare(WindowModel.findWorkspaceCardIndex(modelWithZero, 0), 0)
    compare(WindowModel.findWorkspaceCardIndex(modelWithZero, 10), 0)

    // Named workspaces model
    var modelWithNamed = [
      { workspaceId: 1, isInsertion: false, isScratchpad: false, workspaceName: "1" },
      { workspaceId: -1337, isInsertion: false, isScratchpad: false, workspaceName: "DP-1:1" },
      { workspaceId: -1338, isInsertion: false, isScratchpad: false, workspaceName: "DP-1:2" },
      { workspaceId: -98, isInsertion: false, isScratchpad: true, workspaceName: "special:scratchpad" }
    ]
    compare(WindowModel.findWorkspaceCardIndex(modelWithNamed, "DP-1:1"), 1)
    compare(WindowModel.findWorkspaceCardIndex(modelWithNamed, "DP-1:2"), 2)
    compare(WindowModel.findWorkspaceCardIndex(modelWithNamed, 1), 0)
    compare(WindowModel.findWorkspaceCardIndex(modelWithNamed, 2), 2)
    compare(WindowModel.findWorkspaceCardIndex(modelWithNamed, "scratchpad"), 3)

    // Empty and invalid inputs
    compare(WindowModel.findWorkspaceCardIndex([], 1), -1)
    compare(WindowModel.findWorkspaceCardIndex(null, 1), -1)
    compare(WindowModel.findWorkspaceCardIndex(model, NaN), -1)
    compare(WindowModel.findWorkspaceCardIndex(model, "invalid"), -1)
  }

  function test_isSpecialWorkspace_namedOrdinaryNotSpecial() {
    verify(!WindowModel.isSpecialWorkspace({ id: -1337, name: "Web" }))
    verify(!WindowModel.isSpecialWorkspace({ id: -1338, name: "Music" }))
    verify(!WindowModel.isSpecialWorkspace({ id: -1339, name: "Chat" }))
    verify(WindowModel.isSpecialWorkspace({ id: -98, name: "special:scratchpad" }))
    verify(WindowModel.isSpecialWorkspace({ id: -99, name: "special:terminal" }))
    verify(WindowModel.isSpecialWorkspace({ id: -100, name: "special:music" }))
    verify(WindowModel.isSpecialWorkspaceName("special:terminal"))
    verify(WindowModel.isSpecialWorkspaceName("special:music"))
    verify(!WindowModel.isSpecialWorkspaceName("Web"))
    verify(!WindowModel.isSpecialWorkspaceName("Music"))
  }

  function test_findWorkspaceCardIndex_multipleSpecialsAndNamed() {
    var model = [
      { workspaceId: 1, isInsertion: false, isScratchpad: false },
      { workspaceId: 4, isInsertion: false, isScratchpad: false },
      { workspaceId: 9, isInsertion: false, isScratchpad: false },
      { workspaceId: -1337, isInsertion: false, isScratchpad: false }, // named Web
      { workspaceId: -98, isInsertion: false, isScratchpad: true, specialName: "terminal" },
      { workspaceId: -99, isInsertion: false, isScratchpad: true, specialName: "music" }
    ]

    // Named workspace by string name or negative ID
    compare(WindowModel.findWorkspaceCardIndex(model, -1337), 3)

    // Multiple specials: exact matching by target name
    compare(WindowModel.findWorkspaceCardIndex(model, -98), 4)
    compare(WindowModel.findWorkspaceCardIndex(model, -99), 5)
    compare(WindowModel.findWorkspaceCardIndex(model, "special:terminal"), 4)
    compare(WindowModel.findWorkspaceCardIndex(model, "special:music"), 5)
    compare(WindowModel.findWorkspaceCardIndex(model, "terminal"), 4)
    compare(WindowModel.findWorkspaceCardIndex(model, "music"), 5)

    // Generic scratchpad targets first scratchpad
    compare(WindowModel.findWorkspaceCardIndex(model, "scratchpad"), 4)
    compare(WindowModel.findWorkspaceCardIndex(model, "special"), 4)
  }

  function test_luaStringLiteralEscapesWorkspaceNames() {
    compare(WindowModel.luaStringLiteral("name:Web"), '"name:Web"')
    compare(WindowModel.luaStringLiteral('name:team"blue'), '"name:team\\"blue"')
    compare(WindowModel.luaStringLiteral("name:path\\tools"), '"name:path\\\\tools"')
    compare(WindowModel.luaStringLiteral("name:line\nbreak"), '"name:line\\010break"')
  }
  function test_pendingCloseRemovedImmediatelyWithoutChangingDefaultResolver() {
    var a = client("0x1", [], true, 0), b = client("0x2", [], false, 1)
    compare(WindowModel.resolveWorkspacePreviews([a, b], "0x1").length, 2)
    var result = WindowModel.resolveWorkspacePreviews([a, b], "0x1", { "0x1": true })
    compare(result.length, 1); compare(result[0].toplevel, b)
  }
  function test_closingGroupMemberDoesNotHideRemainingMember() {
    var a = client("0x1", ["0x1", "0x2"], true, 0)
    var b = client("0x2", ["0x1", "0x2"], false, 1)
    var result = WindowModel.resolveWorkspacePreviews([a, b], "0x1", { "0x1": true })
    compare(result.length, 1); compare(result[0].activeMember, b)
    compare(result[0].members.length, 1)
    compare(WindowModel.resolveWorkspacePreviews([a, b], "0x1", { "0x1": true, "0x2": true }).length, 0)
  }

  function test_workspaceKeySeparatesWorkspacesThatShareAnId() {
    var scratchpad = WindowModel.workspaceKey({ id: -1, name: "special:scratchpad" })
    var stash = WindowModel.workspaceKey({ id: -1, name: "special:stash" })
    var web = WindowModel.workspaceKey({ id: -1, name: "web" })
    verify(scratchpad !== stash)
    verify(scratchpad !== web)
    verify(stash !== web)
    verify(web <= WindowModel.WORKSPACE_KEY_BASE)
    compare(WindowModel.workspaceKey({ id: null, name: "web" }), web)
    compare(WindowModel.workspaceKey({ id: 3, name: "3" }), 3)
    compare(WindowModel.workspaceKey(null), -1)
  }
}
