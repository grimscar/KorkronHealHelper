local _, KH = ...

local Style = KH.Style
local UI = {}
KH.UI = UI

function UI.MakePopup(frame)
    frame:SetToplevel(true)
    frame:HookScript("OnShow", function(self) self:Raise() end)
end

function UI.CreateWindow(name, width, height, title)
    local frame = CreateFrame("Frame", name, UIParent)
    frame:SetSize(width, height)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetFrameStrata("HIGH")
    frame:Hide()
    tinsert(UISpecialFrames, name)
    UI.MakePopup(frame)
    Style.Window(frame, title or "")
    return frame
end

function UI.Button(parent, text, width, onClick, tooltip)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width or 100, 22)
    Style.Button(btn)
    btn:SetText(text)
    btn:SetScript("OnClick", function(...) KH.Safe(onClick, ...) end)
    if tooltip then
        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(text)
            GameTooltip:AddLine(tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return btn
end

function UI.Text(parent, font, wrap)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "KorkronHealHelperFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(wrap and true or false) end
    return fs
end

function UI.Tip(owner, title, text)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:AddLine(title)
    if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:Show()
end

function UI.Check(parent, label, tooltip, get, set)
    local cb = CreateFrame("CheckButton", nil, parent)
    cb:SetSize(24, 24)
    Style.CheckBox(cb)
    cb.label = UI.Text(cb, "KorkronHealHelperFontHighlight")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb.label:SetText(label)
    cb:SetScript("OnClick", function(self) KH.Safe(set, self:GetChecked() and true or false) end)
    cb:SetScript("OnShow", function(self) self:SetChecked(get() and true or false) end)
    if tooltip then
        cb:SetScript("OnEnter", function(self) UI.Tip(self, label, tooltip) end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    cb:SetChecked(get() and true or false)
    return cb
end

function UI.Stepper(parent, label, tooltip, get, step, format)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(300, 24)
    f.label = UI.Text(f, "KorkronHealHelperFontHighlight")
    f.label:SetPoint("LEFT", 0, 0)
    f.label:SetText(label)
    f.minus = UI.Button(f, "-", 24, function() step(-1); f:Refresh() end)
    f.minus:SetPoint("LEFT", 190, 0)
    f.value = UI.Text(f, "KorkronHealHelperFontNormal")
    f.value:SetPoint("LEFT", f.minus, "RIGHT", 4, 0)
    f.value:SetWidth(52)
    f.value:SetJustifyH("CENTER")
    f.plus = UI.Button(f, "+", 24, function() step(1); f:Refresh() end)
    f.plus:SetPoint("LEFT", f.value, "RIGHT", 4, 0)
    function f:Refresh() self.value:SetText(format(get())) end
    f:SetScript("OnShow", function(self) self:Refresh() end)
    if tooltip then
        f:EnableMouse(true)
        f:SetScript("OnEnter", function(self) UI.Tip(self, label, tooltip) end)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    f:Refresh()
    return f
end

local menu
local MENU_ROW = 18
local MENU_PAD = 6
UI.SCROLL_BAR = 22

local function BuildMenu()
    menu = CreateFrame("Frame", "KorkronHealHelperDropDownMenu", UIParent, "BackdropTemplate")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    Style.Panel(menu)
    menu.scroll = CreateFrame("ScrollFrame", "KorkronHealHelperDropDownMenuScroll", menu, "UIPanelScrollFrameTemplate")
    menu.scroll:SetPoint("TOPLEFT", MENU_PAD, -MENU_PAD)
    Style.ScrollBar(menu.scroll)
    menu.list = CreateFrame("Frame", nil, menu.scroll)
    menu.scroll:SetScrollChild(menu.list)
    menu.buttons = {}
    menu:Hide()
    tinsert(UISpecialFrames, "KorkronHealHelperDropDownMenu")
end

local function MenuButton(i)
    local btn = menu.buttons[i]
    if btn then return btn end
    btn = CreateFrame("Button", nil, menu.list)
    btn:SetHeight(MENU_ROW)
    btn:SetPoint("TOPLEFT", 0, -(i - 1) * MENU_ROW)
    btn:SetPoint("RIGHT", menu.list, "RIGHT", 0, 0)
    local gold = Style.COLOR.gold
    btn.hl = btn:CreateTexture(nil, "HIGHLIGHT")
    btn.hl:SetAllPoints()
    btn.hl:SetColorTexture(gold[1], gold[2], gold[3], 0.12)
    btn.check = Style.Tick(btn, 14)
    btn.check:SetPoint("LEFT", 1, 0)
    btn.text = btn:CreateFontString(nil, "OVERLAY", "KorkronHealHelperFontHighlightSmall")
    btn.text:SetPoint("RIGHT", 0, 0)
    btn.text:SetJustifyH("LEFT")
    btn:SetScript("OnClick", function(self)
        local opt, pick = self.option, menu.onPick
        menu:Hide()
        if opt and not opt.header and pick then KH.Safe(pick, opt) end
    end)
    menu.buttons[i] = btn
    return btn
end

function UI.ShowMenu(anchor, options, onPick, width)
    if not menu then BuildMenu() end
    if menu:IsShown() and menu.anchor == anchor then
        menu:Hide()
        return
    end
    menu.anchor, menu.onPick = anchor, onPick
    for i, opt in ipairs(options) do
        local btn = MenuButton(i)
        btn.option = opt
        btn.text:ClearAllPoints()
        btn.text:SetPoint("RIGHT", 0, 0)
        if opt.header then
            btn.text:SetFontObject("KorkronHealHelperFontNormalSmall")
            btn.text:SetPoint("LEFT", 0, 0)
            btn.text:SetText(opt.header)
            btn.check:Hide()
            btn:EnableMouse(false)
        else
            btn.text:SetFontObject("KorkronHealHelperFontHighlightSmall")
            btn.text:SetPoint("LEFT", 18, 0)
            btn.text:SetText(opt.label)
            btn.check:SetShown(opt.selected and true or false)
            btn:EnableMouse(true)
        end
        btn:Show()
    end
    for i = #options + 1, #menu.buttons do menu.buttons[i]:Hide() end
    local w = width or math.max(160, anchor:GetWidth())
    local rows = math.min(#options, math.floor((UIParent:GetHeight() - MENU_PAD * 2) / MENU_ROW))
    local bar = rows < #options and UI.SCROLL_BAR or 0
    menu.list:SetSize(w, #options * MENU_ROW)
    menu.scroll:SetPoint("BOTTOMRIGHT", -MENU_PAD - bar, MENU_PAD)
    menu.scroll.ScrollBar:SetShown(bar > 0)
    menu.scroll:SetVerticalScroll(0)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    menu:SetSize(w + MENU_PAD * 2 + bar, rows * MENU_ROW + MENU_PAD * 2)
    menu:Show()
    menu:Raise()
end

function UI.HideMenu()
    if menu then menu:Hide() end
end

local copyBox
function UI.ShowCopyBox(title, text)
    if not copyBox then
        copyBox = UI.CreateWindow("KorkronHealHelperCopyBox", 620, 420, "")
        local scroll = CreateFrame("ScrollFrame", "KorkronHealHelperCopyBoxScroll", copyBox, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 12, Style.TOP)
        scroll:SetPoint("BOTTOMRIGHT", -32, 12)
        Style.ScrollBar(scroll)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject("KorkronHealHelperFontHighlight")
        edit:SetWidth(570)
        edit:SetScript("OnEscapePressed", function() copyBox:Hide() end)
        scroll:SetScrollChild(edit)
        copyBox.edit = edit
    end
    copyBox.title:SetText(title)
    copyBox.edit:SetText(text)
    copyBox:Show()
    copyBox.edit:SetFocus()
    copyBox.edit:HighlightText()
end
