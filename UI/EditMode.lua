local _, KH = ...

local UI = KH.UI
local Edit = {}
UI.Edit = Edit

local MIN_W, MAX_W, MIN_H, MAX_H = 50, 300, 20, 120
local HANDLE = 10
local SNAP = 12
local CLICK = 4
local GROUPS = 8
local HANDLES = {
    { "TOPLEFT", -1, 1 }, { "TOP", 0, 1 }, { "TOPRIGHT", 1, 1 }, { "RIGHT", 1, 0 },
    { "BOTTOMRIGHT", 1, -1 }, { "BOTTOM", 0, -1 }, { "BOTTOMLEFT", -1, -1 }, { "LEFT", -1, 0 },
}

local bar, drag, moving
local boxes, tabs = {}, {}

local function F() return KH.db.settings.frames end

local function Clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local function Cursor()
    local x, y = GetCursorPosition()
    local scale = KH.Frames.Anchor():GetEffectiveScale()
    return x / scale, y / scale
end

local function TopLeft(block)
    local anchor = KH.Frames.Anchor(block)
    local left, top, screenTop = anchor:GetLeft(), anchor:GetTop(), UIParent:GetTop()
    if not (left and top and screenTop) then return nil end
    local ratio = UIParent:GetEffectiveScale() / anchor:GetEffectiveScale()
    return left, top - screenTop * ratio
end

local function ToTopLeft(block)
    local left, top = TopLeft(block)
    if left then KH.Frames.SetBlockPosition(block, "TOPLEFT", KH.Round(left), KH.Round(top)) end
end

local function Size(block)
    local f, info = F(), KH.Frames.blocks[block]
    return info.cols * f.width + (info.cols - 1) * f.spacingX, info.rows * f.height + (info.rows - 1) * f.spacingY
end

local function Rect(block)
    local left, top = TopLeft(block)
    if not left then return nil end
    local width, height = Size(block)
    return { id = block, left = left, top = top, right = left + width, bottom = top - height }
end

local function SetBlock(group, block)
    F().blockOf[group] = block ~= 1 and block or nil
end

local function Forget(block)
    if block ~= 1 then F().blockPos[block] = nil end
end

local function Shared(block, group)
    for g = 1, GROUPS do
        if g ~= group and KH.Frames.BlockOf(g) == block then return true end
    end
    return false
end

local function FreeBlock()
    local used = {}
    for g = 1, GROUPS do used[KH.Frames.BlockOf(g)] = true end
    for k = 1, GROUPS do
        if not used[k] then return k end
    end
end

local function Closer(best, d)
    if math.abs(d) <= SNAP and (not best or math.abs(d) < math.abs(best)) then return d end
    return best
end

function Edit.Snap(rect, others, gapX, gapY)
    local cx, cy = (rect.left + rect.right) / 2, (rect.top + rect.bottom) / 2
    for _, o in ipairs(others) do
        if cx >= o.left and cx <= o.right and cy <= o.top and cy >= o.bottom then return 0, 0, o.id end
    end
    local dx, dy
    for _, o in ipairs(others) do
        if rect.left <= o.right + gapX + SNAP and rect.right >= o.left - gapX - SNAP
            and rect.bottom <= o.top + gapY + SNAP and rect.top >= o.bottom - gapY - SNAP then
            for _, d in ipairs({ o.right + gapX - rect.left, o.left - gapX - rect.right, o.left - rect.left, o.right - rect.right }) do
                dx = Closer(dx, d)
            end
            for _, d in ipairs({ o.bottom - gapY - rect.top, o.top + gapY - rect.bottom, o.top - rect.top, o.bottom - rect.bottom }) do
                dy = Closer(dy, d)
            end
        end
    end
    return dx or 0, dy or 0
end

function Edit.Drop(block)
    KH.Frames.Anchor(block):StopMovingOrSizing()
    local mine = KH.Frames.blocks[block] and Rect(block)
    if not mine then
        KH.Frames.SavePosition(block)
        return
    end
    local others = {}
    for k = 1, GROUPS do
        if k ~= block and KH.Frames.blocks[k] then others[#others + 1] = Rect(k) end
    end
    local f = F()
    local dx, dy, join = Edit.Snap(mine, others, f.spacingX, f.spacingY)
    if join then
        for g = 1, GROUPS do
            if KH.Frames.BlockOf(g) == block then SetBlock(g, join) end
        end
        Forget(block)
    else
        KH.Frames.SetBlockPosition(block, "TOPLEFT", KH.Round(mine.left + dx), KH.Round(mine.top + dy))
    end
    KH.Frames.ApplyLayout()
end

local function StartMoving(block, from, group)
    local x, y = GetCursorPosition()
    moving = { block = block, from = from, group = group, x = x, y = y }
    KH.Frames.Anchor(block):StartMoving()
end

function Edit.EndMoving()
    local m = moving
    if not m then return end
    moving = nil
    local x, y = GetCursorPosition()
    if math.abs(x - m.x) + math.abs(y - m.y) >= CLICK then
        Edit.Drop(m.block)
        return
    end
    KH.Frames.Anchor(m.block):StopMovingOrSizing()
    if m.block ~= m.from then
        SetBlock(m.group, m.from)
        Forget(m.block)
        KH.Frames.ApplyLayout()
    end
end

function Edit.PullGroup(group)
    local spot = KH.Frames.groups[group]
    if InCombatLockdown() or not spot then return end
    local block = spot.block
    if Shared(block, group) then
        local left, top = TopLeft(block)
        if not left then return end
        block = FreeBlock()
        KH.Frames.SetBlockPosition(block, "TOPLEFT", KH.Round(left + spot.x), KH.Round(top - spot.y))
        SetBlock(group, block)
        KH.Frames.ApplyLayout()
    end
    StartMoving(block, spot.block, group)
end

function Edit.JoinGroups()
    local f = F()
    KH.Frames.SetBlockPosition(1, KH.Frames.BlockPosition(KH.Frames.BlockOf(1)))
    wipe(f.blockOf)
    wipe(f.blockPos)
    KH.Frames.ApplyLayout()
end

function Edit.SetPreview(on)
    KH.Frames.preview = on and "raid" or nil
    bar.preview:SetText(on and "Raid preview: on" or "Raid preview: off")
    KH.Frames.ApplyLayout()
end

function Edit.BeginDrag(handle)
    if InCombatLockdown() then return end
    local block = handle.block or 1
    ToTopLeft(block)
    local f, info = F(), KH.Frames.blocks[block] or {}
    local _, left, top = KH.Frames.BlockPosition(block)
    local x, y = Cursor()
    drag = { handle = handle, block = block, x = x, y = y, width = f.width, height = f.height, left = left, top = top,
        cols = info.cols or 1, rows = info.rows or 1 }
end

function Edit.EndDrag()
    if not drag then return end
    drag = nil
    KH:Fire("SETTINGS_UPDATED")
end

function Edit.UpdateDrag()
    if not drag then return end
    if InCombatLockdown() then
        drag = nil
        return
    end
    local f, h = F(), drag.handle
    local x, y = Cursor()
    local dx, dy = x - drag.x, y - drag.y
    local width, height, left, top = f.width, f.height, drag.left, drag.top
    if h.sx ~= 0 then
        width = KH.Round(Clamp(drag.width + h.sx * dx / drag.cols, MIN_W, MAX_W))
        if h.sx < 0 then left = drag.left - (width - drag.width) * drag.cols end
    end
    if h.sy ~= 0 then
        height = KH.Round(Clamp(drag.height + h.sy * dy / drag.rows, MIN_H, MAX_H))
        if h.sy > 0 then top = drag.top + (height - drag.height) * drag.rows end
    end
    if width ~= f.width or height ~= f.height then
        f.width, f.height = width, height
        KH.Frames.SetBlockPosition(drag.block, (KH.Frames.BlockPosition(drag.block)), left, top)
        KH.Frames.ApplyLayout()
    end
end

local function NewBox(block)
    local anchor = KH.Frames.Anchor(block)
    local box = CreateFrame("Frame", nil, anchor)
    box:SetPoint("TOPLEFT", anchor, "TOPLEFT", -4, 4)
    box:SetFrameStrata("HIGH")
    box:EnableMouse(true)
    box.bg = box:CreateTexture(nil, "BACKGROUND")
    box.bg:SetAllPoints()
    box.bg:SetColorTexture(0.2, 0.6, 1, 0.18)
    box:SetScript("OnMouseDown", function(_, mouse)
        if mouse == "LeftButton" and not InCombatLockdown() then KH.Safe(StartMoving, block, block) end
    end)
    box:SetScript("OnMouseUp", function() KH.Safe(Edit.EndMoving) end)

    for _, spec in ipairs(HANDLES) do
        local h = CreateFrame("Frame", nil, box)
        h.sx, h.sy, h.block = spec[2], spec[3], block
        h:SetSize(spec[2] == 0 and 24 or HANDLE, spec[3] == 0 and 24 or HANDLE)
        h:SetPoint("CENTER", box, spec[1])
        h:EnableMouse(true)
        h.tex = h:CreateTexture(nil, "OVERLAY")
        h.tex:SetAllPoints()
        h.tex:SetColorTexture(1, 0.82, 0, 0.9)
        h:SetScript("OnMouseDown", function(self) KH.Safe(Edit.BeginDrag, self) end)
        h:SetScript("OnMouseUp", function() KH.Safe(Edit.EndDrag) end)
    end
    boxes[block] = box
    return box
end

local function Tab(group)
    if tabs[group] then return tabs[group] end
    local tab = CreateFrame("Frame", nil, bar)
    tab:SetFrameStrata("DIALOG")
    tab:SetHeight(14)
    tab:EnableMouse(true)
    tab.bg = tab:CreateTexture(nil, "BACKGROUND")
    tab.bg:SetAllPoints()
    tab.bg:SetColorTexture(1, 0.82, 0, 0.9)
    tab.text = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tab.text:SetPoint("CENTER")
    tab.text:SetTextColor(0, 0, 0)
    tab.text:SetText("Group " .. group)
    tab:SetScript("OnMouseDown", function(_, mouse)
        if mouse == "LeftButton" then KH.Safe(Edit.PullGroup, group) end
    end)
    tab:SetScript("OnMouseUp", function() KH.Safe(Edit.EndMoving) end)
    tab:SetScript("OnEnter", function(self)
        UI.Tip(self, "Group " .. group, "Drag to move this group on its own. Drop it on other frames to join them.")
    end)
    tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
    tabs[group] = tab
    return tab
end

local function FitTabs()
    local count, f = 0, F()
    for _ in pairs(KH.Frames.groups) do count = count + 1 end
    for g = 1, GROUPS do
        local spot = count > 1 and KH.Frames.groups[g]
        if spot then
            local tab = Tab(g)
            tab:SetWidth(math.min(60, f.width - 4))
            tab:ClearAllPoints()
            tab:SetPoint("TOP", spot.button, "TOP", 0, -1)
            tab:Show()
        elseif tabs[g] then
            tabs[g]:Hide()
        end
    end
end

function Edit.Fit()
    if not Edit.IsActive() then return end
    for k = 1, GROUPS do
        if KH.Frames.blocks[k] then
            local box = boxes[k] or NewBox(k)
            local width, height = Size(k)
            box:SetSize(width + 8, height + 8)
            box:Show()
        elseif boxes[k] then
            boxes[k]:Hide()
        end
    end
    FitTabs()
end

local function Build()
    local anchor = KH.Frames.Anchor()
    bar = CreateFrame("Frame", nil, anchor)
    bar:SetFrameStrata("HIGH")
    bar:SetSize(1, 1)
    bar:SetPoint("TOPLEFT", anchor, "TOPLEFT")
    local done = UI.Button(bar, "Done", 70, function() Edit.Stop() end)
    done:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", -4, 6)
    local opts = UI.Button(bar, "Layout options", 110, function() UI.Main:Show("LAYOUT") end,
        "Bar sizes, text, spacing and how groups are arranged.")
    opts:SetPoint("LEFT", done, "RIGHT", 4, 0)
    bar.preview = UI.Button(bar, "Raid preview: off", 130, function() Edit.SetPreview(not KH.Frames.preview) end)
    bar.preview:SetPoint("LEFT", opts, "RIGHT", 4, 0)
    bar.preview:SetScript("OnEnter", function(self)
        UI.Tip(self, "Raid preview", "Fills all 8 raid groups with stand-in frames, so you can arrange them without a raid.")
    end)
    bar.preview:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local join = UI.Button(bar, "Join all groups", 120, function() Edit.JoinGroups() end,
        "Puts every raid group back together where group 1 is, so they all move as one.")
    join:SetPoint("LEFT", bar.preview, "RIGHT", 4, 0)
    bar.title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bar.title:SetPoint("BOTTOMLEFT", done, "TOPLEFT", 0, 4)
    bar.title:SetJustifyH("LEFT")
    bar.title:SetText("Edit mode: drag the edges or corners to resize, the middle to move.\n"
        .. "Raid groups: drag a Group tab to move that group on its own, onto other frames to join them.")
    bar:SetScript("OnUpdate", function() if drag then KH.Safe(Edit.UpdateDrag) end end)
end

function Edit.IsActive()
    return bar ~= nil and bar:IsShown()
end

function Edit.Start()
    if InCombatLockdown() then
        KH:Print("edit mode works out of combat only.")
        return
    end
    if not KH.Frames.Anchor() then return end
    if not bar then Build() end
    bar:Show()
    KH.Frames.preview = nil
    bar.preview:SetText("Raid preview: off")
    KH.Frames.SetEditing(true)
    Edit.Fit()
end

function Edit.Stop()
    Edit.EndMoving()
    drag = nil
    if bar then bar:Hide() end
    for _, box in pairs(boxes) do box:Hide() end
    if KH.Frames.editing then
        KH.Frames.preview = nil
        KH.Frames.SetEditing(false)
        KH:Print("layout saved.")
    end
end

function Edit.Toggle()
    if Edit.IsActive() then Edit.Stop() else Edit.Start() end
end

KH:On("FRAMES_LAID_OUT", function() Edit.Fit() end)
KH:RegisterEvent("PLAYER_REGEN_DISABLED", function()
    if Edit.IsActive() then
        Edit.Stop()
        KH:Print("edit mode closed: a fight started.")
    end
end)
