local ADDON, ns = ...
local L, Settings = ns.L, ns.Settings
local S = Settings.Get

-- The options window, built like Forever Unit Frames' (Style.lua and
-- Widgets.lua are the same): a title bar, the pages on the left with the
-- language at the bottom, the chosen page on the right, a footer. Opened
-- from the minimap button or /fcm; the page under
-- Interface Options -> AddOns only has a button to open it.
local Window = {}
ns.Window = Window

local Style, Widgets = ns.Style, ns.Widgets

local function num(key, label, unit, step)
    local range = Settings.RANGES[key]
    return {
        key = key, label = label, min = range[1], max = range[2], step = step or 1, unit = unit or "px",
        get = function() return S(key) end,
        set = function(v) Settings.Set(key, v) end,
    }
end

local function setter(row, set)
    row.set = set
    return row
end

local function check(key, label)
    return {
        key = key, type = "check", label = label,
        get = function() return S(key) end,
        set = function(v) Settings.Set(key, v) end,
    }
end

-- A dropdown over fixed values, labelled prefix .. value.
local function choice(key, label, values, prefix)
    return {
        key = key, type = "select", label = label,
        choices = function()
            local list = {}
            for _, v in ipairs(values) do list[#list + 1] = { label = L[prefix .. v], value = v } end
            return list
        end,
        get = function() return S(key) end,
        set = function(v) Settings.Set(key, v) end,
    }
end

-- A dropdown over the media of a kind (Blizzard's and LibSharedMedia's).
local function media(key, label, kind)
    return {
        key = key, type = "select", label = label,
        choices = function()
            local list = {}
            for _, name in ipairs(ns.Media.Names(kind)) do
                list[#list + 1] = { label = name, value = name, font = kind == "font" and name or nil }   -- plain: a media name
            end
            return list
        end,
        -- A font stored under an older name shows under the one listed.
        get = function() return kind == "font" and LibForeverThemes.FontName(S(key)) or S(key) end,
        set = function(v) Settings.Set(key, v) end,
    }
end

local function colorRow(key, label, noOpacity)
    return {
        key = key, type = "color", label = label, noOpacity = noOpacity,
        get = function()
            local c = S(key)
            return { c[1], c[2], c[3], c[4] or 1 }
        end,
        set = function(c)
            Settings.Set(key, noOpacity and { c[1], c[2], c[3] } or { c[1], c[2], c[3], c[4] })
        end,
    }
end

-- Shows the row only while cond() holds (the page closes up around it).
local function visibleIf(row, cond)
    row.visible = cond
    return row
end

local function append(rows, more)
    for _, r in ipairs(more) do rows[#rows + 1] = r end
    return rows
end

-- Font, size, outline and colour of the text style `key` under a header.
local function textStyleRows(key, header)
    return {
        { type = "header", label = header },
        media(key .. "Font", "OPT_FONT", "font"),
        num(key .. "Size", "OPT_FONT_SIZE"),
        {
            key = key .. "Flag", type = "select", label = "OPT_OUTLINE",
            choices = function()
                return {
                    { label = L.OUTLINE_NONE, value = "" },
                    { label = L.OUTLINE_SHADOW, value = "SHADOW" },
                    { label = L.OUTLINE_NORMAL, value = "OUTLINE" },
                    { label = L.OUTLINE_THICK, value = "THICKOUTLINE" },
                    { label = L.OUTLINE_BOTH, value = "OUTLINESHADOW" },
                }
            end,
            get = function() return S(key .. "Flag") end,
            set = function(v) Settings.Set(key .. "Flag", v) end,
        },
        colorRow(key .. "Color", "OPT_COLOR", true),
    }
end

-- Theme refusals in the chat.
local function refused(ok, why)
    if not ok then ns.Print(L[("MSG_THEME_%s"):format(why)]) end
    return ok
end

-- The positions another theme's set has, taken over into the current one;
-- the list offers to undo that while the theme stays (this session only).
local themeUndo
local UNDO, NONE = "__undo", "__none"
local function themeCopyRow()
    return {
        type = "select", label = "OPT_THEME_COPY", placeholder = "OPT_THEME_COPY_PICK",
        choices = function()
            local list = {}
            if themeUndo and themeUndo.theme == ns.Themes.Current() then
                list[1] = { label = L.OPT_THEME_UNDO, value = UNDO }
            end
            for _, id in ipairs(ns.Themes.Stored()) do list[#list + 1] = { label = L["THEME_" .. id], value = id } end
            if #list == 0 then list[1] = { label = L.OPT_THEME_COPY_NONE, value = NONE } end
            return list
        end,
        get = function() return nil end,
        set = function(id)
            if id == NONE then return end
            if id == UNDO then
                local undo = themeUndo
                themeUndo = nil
                if undo then ns.Themes.Restore(undo.saved) end
                return
            end
            local saved, why = ns.Themes.CopyPlacement(id)
            if refused(saved, why) then themeUndo = { theme = ns.Themes.Current(), saved = saved } end
        end,
    }
end

-- The current theme's colours, kept apart from the theme sets.
local function themeColorRow()
    return {
        type = "select", label = "OPT_THEME_COLOR",
        choices = function()
            local Lib, list = LibForeverThemes, {}
            for _, e in ipairs(Lib.MenuColors(ns.Themes.SPECS, ns.Themes.Current())) do
                local label = L["THEME_COLOR_" .. e.theme .. "_" .. e.color]
                list[#list + 1] = { label = e.hd and "HD " .. label or label, value = Lib.MenuValue(e.theme, e.color) }
            end
            return list
        end,
        get = function() return LibForeverThemes.MenuValue(ns.Themes.Current(), ns.Themes.Color()) end,
        -- An HD colour switches to the HD theme (same settings), a plain one back.
        set = function(v)
            local theme, color = LibForeverThemes.ParseMenuValue(v)
            if refused(ns.Themes.Switch(theme)) then refused(ns.Themes.SetColor(color, theme)) end
        end,
    }
end

-- True while the hub addon "Forever Themes" sets this addon's theme; asked
-- on every refresh, as the player can change it while the game runs.
local function followsHub() return LibForeverThemes.Follows(ADDON) end
local function ownTheme() return not followsHub() end
local function noHub() return LibForeverThemes.Hub() == nil end
-- The hub's texts are the family's, in the client's language.
local function hubText(key) return function() return LibForeverThemes.Text(key, ns.Locale.Current()) end end

-- Greys the row out while cond() is false (value still shown).
local function enabledIf(row, cond)
    row.enabled = cond
    return row
end

-- The theme first: it swaps every other setting (Themes.lua).
local function themeRows()
    -- HD themes are colours of their base (colour row below).
    local theme = choice("theme", "OPT_THEME_PICK", LibForeverThemes.MenuIds(LibForeverThemes.SpecIds(ns.Themes.SPECS)), "THEME_")
    theme.get = function() return LibForeverThemes.BaseTheme(ns.Themes.Current()) end
    theme.set = function(v)
        -- The base already shown (its HD theme in use): HD stays.
        if v == LibForeverThemes.BaseTheme(ns.Themes.Current()) then return end
        refused(ns.Themes.Switch(v))
    end
    return {
        { type = "header", label = "OPT_THEME" },
        { type = "text", label = "OPT_THEME_HINT", height = 88 },
        enabledIf(theme, ownTheme),
        enabledIf(visibleIf(themeColorRow(), function() return #ns.Themes.Colors() > 0 end), ownTheme),
        visibleIf({ type = "text", label = hubText("HUB_FOLLOWS") }, followsHub),
        visibleIf({ type = "buttons", buttons = {
            { label = hubText("HUB_OPEN"), width = 240, onClick = function() LibForeverThemes.Hub().OpenOptions() end },
        } }, followsHub),
        visibleIf({ type = "text", label = hubText("HUB_MISSING") }, noHub),
        visibleIf({ type = "buttons", buttons = {
            { label = hubText("HUB_LINK"), width = 240, onClick = function() LibForeverThemes.ShowHubLink(nil, ns.Locale.Current()) end },
        } }, noHub),
        visibleIf({ type = "buttons", buttons = {
            { label = "OPT_THEME_ALL", width = 240, onClick = function()
                ns.Print(L.MSG_THEME_ALL, ns.Themes.ApplyToAll())
            end },
        } }, function() return ns.Themes.HasOthers() and ownTheme() end),
        themeCopyRow(),
        visibleIf({ type = "buttons", buttons = {
            { label = "OPT_THEME_RESET", width = 170, onClick = function() refused(ns.Themes.Reset()) end },
        } }, function() return ns.Themes.Current() ~= ns.Themes.CLASSIC end),
    }
end

-- General: theme, style, update rate, Blizzard's meter, minimap, report.
local function generalRows()
    local style = choice("style", "OPT_STYLE", { "FOREVER", "COMPACT" }, "STYLE_")
    -- Picking a style also takes its bar preset once (they stay editable).
    style.set = function(v)
        ns.Windows.ApplyStylePreset(v)
        Settings.Set("style", v)
    end
    return append(themeRows(), {
        { type = "header", label = "OPT_GENERAL" },
        style,
        num("refresh", "OPT_REFRESH", "s", Settings.STEPS.refresh),
        { type = "header", label = "OPT_BLIZZARD" },
        { type = "text", label = "OPT_BLIZZARD_HINT", height = 40 },
        check("hideBlizzard", "OPT_HIDE_BLIZZARD"),
        { type = "header", label = "OPT_REPORT" },
        choice("reportChannel", "OPT_REPORT_CHANNEL", ns.Report.CHANNELS, "REPORT_CH_"),
        num("reportLines", "OPT_REPORT_LINES", ""),
        { type = "header", label = "OPT_MINIMAP" },
        check("minimapShow", "OPT_MINIMAP_SHOW"),
    })
end

-- One window's setting as a row; the get/set go through Windows.
local function windowRow(i, field, row)
    row.window, row.field = i, field
    row.visible = function() return S("windowCount") >= i end
    return row
end

local function windowRows(i)
    return {
        windowRow(i, "header", { type = "header", label = function() return L.OPT_WINDOW_N:format(i) end }),
        windowRow(i, "mode", {
            type = "select", label = "OPT_MODE",
            choices = function()
                local list = {}
                for _, key in ipairs(ns.Windows.ModeKeys()) do
                    list[#list + 1] = { label = ns.Windows.ModeLabel(key), value = key }
                end
                return list
            end,
            get = function() return ns.Windows.Mode(i) end,
            set = function(v) ns.Windows.SetMode(i, v) end,
        }),
        windowRow(i, "view", {
            type = "select", label = "OPT_SESSION",
            choices = function()
                return { { label = L.SESSION_CURRENT, value = "current" }, { label = L.SESSION_OVERALL, value = "overall" } }
            end,
            get = function() return ns.Windows.Config(i).view end,
            set = function(v) ns.Windows.SetView(i, v) end,
        }),
        i > 1 and windowRow(i, "close", { type = "buttons", buttons = {
            { label = "MENU_CLOSE_WINDOW", width = 150, onClick = function() ns.Windows.Close(i) end },
        } }) or nil,
    }
end

local function windowsRows()
    local rows = {
        { type = "header", label = "OPT_WINDOWS" },
        -- Through Windows.SetCount: Add / Close keep leftovers and the lock right.
        setter(num("windowCount", "OPT_WINDOW_COUNT", ""), function(v) ns.Windows.SetCount(v) end),
        check("locked", "OPT_LOCK"),
        { type = "buttons", buttons = {
            { label = "MENU_NEW_WINDOW", width = 150, onClick = function() ns.Windows.Add() end },
        } },
    }
    for i = 1, Settings.RANGES.windowCount[2] do append(rows, windowRows(i)) end
    return rows
end

-- Layout: the quest log's position-and-size page, for the window picked
-- at the top (the pick is only the page's state, not a setting).
local layoutWindow = 1
local function pickedWindow()
    local i = math.min(layoutWindow, S("windowCount"))
    return i
end

local function windowField(row, field)
    row.field = field
    return row
end

-- The window select shared by the Layout and Bars pages.
local function windowPick()
    return windowField(visibleIf({
        type = "select", label = "OPT_LAYOUT_WINDOW",
        choices = function()
            local list = {}
            for i = 1, S("windowCount") do list[#list + 1] = { label = L.OPT_WINDOW_N:format(i), value = i } end
            return list
        end,
        get = function() return pickedWindow() end,
        set = function(v) layoutWindow = v; Window.Refresh() end,
    }, function() return S("windowCount") > 1 end), "window")
end

local function layoutRows()
    local function cfg() return ns.Windows.Config(pickedWindow()) end
    local pos = ns.Position.WindowRows(pickedWindow)
    local range = ns.Windows.RANGES
    local function windowNum(field, label, unit)
        return windowField({
            label = label, min = range[field][1], max = range[field][2], step = unit == "%" and 5 or 1,
            unit = unit or "",
            get = function() return cfg()[field] end,
            set = function(v) ns.Windows.SetConfig(pickedWindow(), { [field] = v }) end,
        }, field)
    end
    local scale = windowNum("scale", "OPT_SCALE", "%")
    scale.set = function(v) ns.Windows.SetScale(pickedWindow(), v) end
    return {
        windowPick(),
        { type = "header", label = "OPT_POSITION" },
        windowField({
            type = "check", label = "OPT_LOCK",
            get = function() return cfg().locked end,
            set = function(v) ns.Windows.SetConfig(pickedWindow(), { locked = v }) end,
        }, "locked"),
        { type = "text", label = "OPT_MOVE_HINT", height = 40 },
        windowField(pos[1], "x"), windowField(pos[2], "y"),
        windowNum("width", "OPT_WIDTH"),
        windowNum("rows", "OPT_ROWS"),
        { type = "buttons", buttons = {
            { label = "OPT_SNAP_MINIMAP", width = 170, onClick = function() ns.Windows.SnapBelowMinimap(pickedWindow()) end },
            { label = "OPT_RESET_POSITION", width = 150, onClick = function() ns.Windows.ResetPosition(pickedWindow()) end },
        } },
        { type = "header", label = "OPT_SCALE" },
        scale,
        { type = "header", label = "OPT_SPACING" },
        num("padding", "OPT_PADDING"),
        num("barSpacing", "OPT_BAR_SPACING"),
        { type = "header", label = "OPT_FADE" },
        num("fadeAlpha", "OPT_FADE_ALPHA", "%"),
        { type = "header", label = "OPT_DETAIL" },
        num("detailWidth", "OPT_WIDTH"),
        num("detailRows", "OPT_ROWS", ""),
        { type = "buttons", buttons = {
            { label = "OPT_RESET_POSITION", width = 150, onClick = function()
                local D = Settings.DEFAULTS
                Settings.SetMany({ detailPoint = D.detailPoint, detailX = D.detailX, detailY = D.detailY })
            end },
        } },
    }
end

local function barRows()
    local function useClass() return ns.Windows.Config(pickedWindow()).classColor end
    return {
        windowPick(),
        { type = "header", label = "OPT_COLORS" },
        windowField({
            type = "check", label = "OPT_BAR_CLASS_COLOR",
            get = useClass,
            set = function(v) ns.Windows.SetConfig(pickedWindow(), { classColor = v }) end,
        }, "classColor"),
        visibleIf(windowField({
            type = "color", label = "OPT_BAR_COLOR", noOpacity = true,
            get = function() local c = ns.Windows.Config(pickedWindow()).barColor; return { c[1], c[2], c[3], 1 } end,
            set = function(c) ns.Windows.SetConfig(pickedWindow(), { barColor = { c[1], c[2], c[3] } }) end,
        }, "barColor"), function() return not useClass() end),
        { type = "header", label = "OPT_DETAIL" },
        check("detailClassColor", "OPT_BAR_CLASS_COLOR"),
        visibleIf(colorRow("detailBarColor", "OPT_BAR_COLOR", true), function() return not S("detailClassColor") end),
        { type = "header", label = "OPT_BARS" },
        num("barHeight", "OPT_BAR_HEIGHT"),
        media("barTexture", "OPT_BAR_TEXTURE", "statusbar"),
        num("barBgAlpha", "OPT_BAR_BG_ALPHA", "%"),
        check("showIcon", "OPT_SHOW_ICON"),
        check("showRank", "OPT_SHOW_RANK"),
        check("animate", "OPT_ANIMATE"),
        { type = "header", label = "OPT_COLUMNS" },
        check("showTotal", "OPT_SHOW_TOTAL"),
        check("showPerSecond", "OPT_SHOW_PERSEC"),
        check("showPercent", "OPT_SHOW_PERCENT"),
    }
end

-- Appearance: background, border, corners, shadow, fading.
local function appearanceRows()
    return {
        { type = "header", label = "OPT_BACKGROUND" },
        choice("bgMode", "OPT_BG_MODE", { "SOLID", "GRADIENT", "TEXTURE" }, "BG_"),
        visibleIf(colorRow("bgColor", "OPT_BG_COLOR", true), function() return S("bgMode") ~= "TEXTURE" end),
        visibleIf(media("bgTexture", "OPT_BG_TEXTURE", "background"), function() return S("bgMode") == "TEXTURE" end),
        num("bgAlpha", "OPT_BG_ALPHA", "%"),
        check("headerLine", "OPT_HEADER_LINE"),
        { type = "header", label = "OPT_BORDER" },
        choice("borderStyle", "OPT_BORDER_STYLE", { "GOLD", "FLAT", "NONE" }, "BORDER_"),
        visibleIf(num("borderSize", "OPT_BORDER_SIZE"), function() return S("borderStyle") ~= "NONE" end),
        visibleIf(colorRow("borderColor", "OPT_BORDER_COLOR"), function() return S("borderStyle") == "FLAT" end),
        num("cornerRadius", "OPT_CORNER_RADIUS"),
        { type = "header", label = "OPT_SHADOW" },
        check("shadowEnabled", "OPT_SHADOW_SHOW"),
        visibleIf(num("shadowSize", "OPT_SHADOW_SIZE"), function() return S("shadowEnabled") end),
        visibleIf(num("shadowAlpha", "OPT_SHADOW_ALPHA", "%"), function() return S("shadowEnabled") end),
    }
end

local function textRows()
    local rows = {}
    for _, name in ipairs(Settings.TEXT_STYLES) do append(rows, textStyleRows(name, "STYLE_" .. name:upper())) end
    return rows
end

local function threatRows()
    return {
        { type = "header", label = "OPT_THREAT" },
        check("threatWarn", "OPT_THREAT_WARN"),
        visibleIf(num("threatWarnPct", "OPT_THREAT_PCT", "%"), function() return S("threatWarn") end),
        visibleIf(check("threatSound", "OPT_THREAT_SOUND"), function() return S("threatWarn") end),
        check("showPets", "OPT_SHOW_PETS"),
    }
end

-- The export/import field; Window.shareField for the tests.
local shareField = {}
Window.shareField = shareField

local function profileRows()
    return {
        { type = "header", label = "OPT_PROFILES" },
        {
            type = "select", label = "OPT_PROFILE_ACTIVE",
            choices = function()
                local list = {}
                for _, name in ipairs(ns.ProfileList()) do
                    list[#list + 1] = { label = name, value = name }
                end
                return list
            end,
            get = function() return ns.ActiveProfile() end,
            set = function(v)
                ns.SwitchProfile(v)
                Window.Refresh()
            end,
        },
        { type = "buttons", buttons = {
            { label = "OPT_PROFILE_SAVE_AS", width = 150, onClick = function() ns.AskProfileName() end },
            { label = "OPT_PROFILE_DELETE", width = 110, onClick = function() ns.AskDeleteProfile() end },
        } },
        { type = "header", label = "OPT_SHARE" },
        { type = "text", label = "OPT_SHARE_HINT", height = 40 },
        { type = "edit", ref = shareField },
        { type = "buttons", buttons = {
            { label = "OPT_EXPORT", width = 130, onClick = function()
                local box = shareField.box
                box:SetText(ns.Share.Export())
                box:SetFocus()
                box:HighlightText()
            end },
            { label = "OPT_IMPORT", width = 130, onClick = function()
                local ok = ns.Share.Import(shareField.box:GetText())
                ns.Print(ok and L.MSG_IMPORTED or L.MSG_IMPORT_FAILED)
                if ok then Window.Refresh() end
            end },
        } },
        { type = "header", label = "OPT_RESET" },
        { type = "text", label = "OPT_RESET_HINT" },
        { type = "buttons", buttons = {
            { label = "OPT_RESET_BUTTON", width = 200, onClick = function()
                Settings.ResetProfile()
                Window.Refresh()
            end },
        } },
    }
end

Window.PAGES = {
    { id = "general", label = "PAGE_GENERAL", icon = "IconGeneral", rows = generalRows },
    { id = "windows", label = "PAGE_WINDOWS", icon = "IconWindows", rows = windowsRows },
    { id = "layout", label = "PAGE_LAYOUT", icon = "IconLayout", rows = layoutRows },
    { id = "bars", label = "PAGE_BARS", icon = "IconBars", rows = barRows },
    { id = "appearance", label = "PAGE_APPEARANCE", icon = "IconBackground", rows = appearanceRows },
    { id = "text", label = "PAGE_TEXT", icon = "IconText", rows = textRows },
    { id = "threat", label = "PAGE_THREAT", icon = "IconWarning", rows = threatRows },
    { id = "profiles", label = "PAGE_PROFILES", icon = "IconProfiles", rows = profileRows },
}

-- --------------------------------------------------------------------------
-- Spec rows into widgets
-- --------------------------------------------------------------------------
local WIDTH, HEIGHT = 800, 580
-- The gold frame is about 17 px thick; everything inside starts here.
local FRAME_IN = 15
local TITLE_H, NAV_W, FOOTER_H = 30, 170, 40
local NAV_ROW_H, NAV_TOP, NAV_ICON = 28, 10, 18
local SCROLLBAR_W, WHEEL_STEP = 12, 40
local CONTENT_W = WIDTH - 2 * FRAME_IN - NAV_W - SCROLLBAR_W
-- Rows of the Divider art (texture pixels): tips, a plain line piece, the gem.
local DIVIDER_TOP, DIVIDER_LINE, DIVIDER_GEM, DIVIDER_BOTTOM = { 0, 16 }, { 30, 60 }, { 90, 125 }, { 199, 215 }
local ORNAMENT_ALPHA, ORNAMENT_W = 0.55, 130
local PAGE_TOP, PAGE_BOTTOM, SECTION_GAP, INSET = 4, 16, 8, 16
local TEXT_AREA_H, HINT_ROW_H = 70, 26
local BUTTON_H, BUTTON_W, BUTTON_GAP = 24, 140, 8

-- A label: a locale key or a function (read again on refresh).
local function labelText(label)
    if type(label) == "function" then return label() end
    return L[label]
end

-- Stacks rows top to bottom; a header after other rows gets a gap.
local function newStack(page)
    local stack = { y = PAGE_TOP, rows = {} }
    function stack.add(row, height)
        if row.isSection and #stack.rows > 0 then stack.y = stack.y + SECTION_GAP end
        row:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -stack.y)
        row:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -stack.y)
        row:SetHeight(height or row:GetHeight())
        stack.rows[#stack.rows + 1] = row
        stack.y = stack.y + (height or row:GetHeight())
    end
    return stack
end

-- A muted line of explanation.
local function hintRow(page, opt)
    local row = CreateFrame("Frame", nil, page)
    row.text = Style.Text(row, 11, "muted")
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", INSET, -4)
    row.text:SetPoint("RIGHT", row, "RIGHT", -INSET, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(true)
    row.text:SetText(labelText(opt.label))
    function row:Refresh() end
    function row:SetEnabled() end
    return row, opt.height or HINT_ROW_H
end

-- Several buttons side by side.
local function buttonsRow(page, opt)
    local row = CreateFrame("Frame", nil, page)
    local x = INSET
    row.buttons = {}
    for _, b in ipairs(opt.buttons) do
        local button = Widgets.Button(row, { text = labelText(b.label), width = b.width or BUTTON_W,
            onClick = b.onClick })
        button:SetPoint("LEFT", row, "LEFT", x, 0)
        x = x + (b.width or BUTTON_W) + BUTTON_GAP
        row.buttons[#row.buttons + 1] = button
    end
    function row:Refresh() end
    function row:SetEnabled(on) for _, button in ipairs(row.buttons) do button:SetEnabled(on) end end
    return row, BUTTON_H + 12
end

-- A text area to copy from or paste into (export / import).
local function editRow(page, opt)
    local row = CreateFrame("Frame", nil, page)
    local area = Widgets.TextArea(row, { width = CONTENT_W - 2 * INSET, height = TEXT_AREA_H })
    area:SetPoint("TOPLEFT", row, "TOPLEFT", INSET, -4)
    -- The buttons use it like an edit box.
    function area:SetFocus() area.edit:SetFocus() end
    function area:HighlightText() area.edit:HighlightText() end
    if opt.ref then opt.ref.box = area end
    function row:Refresh() end
    function row:SetEnabled() end
    return row, TEXT_AREA_H + 12
end

-- A section's icon: its own, else one matching a word of its label key,
-- else its page's.
local HEADER_KEYWORDS = {
    { "HIDDEN", "IconHide" },
    { "HIDE", "IconHide" },
    { "VISIBILITY", "IconDisplay" },
    { "SHOW", "IconDisplay" },
    { "REPUTATION", "IconReputation" },
    { "WHISPER", "IconWhisper" },
    { "IGNORE", "IconIgnore" },
    { "ADVANCED", "IconAdvanced" },
    { "WEIGHTS", "IconWeights" },
    { "MEMORY", "IconMemory" },
    { "SEARCH", "IconSearch" },
    { "BLIZZARD", "IconBlizzard" },
    { "FOCUS", "IconFocus" },
    { "TASK", "IconQuest" },
    { "PROFILE", "IconProfiles" },
    { "MINIMAP", "IconMinimap" },
    { "THEME", "IconTheme" },
    { "SHADOW", "IconShadow" },
    { "BORDER", "IconBorder" },
    { "BACKGROUND", "IconBackground" },
    { "BACKDROP", "IconBackground" },
    { "COLO", "IconColors" },
    { "FONT", "IconText" },
    { "TEXT", "IconText" },
    { "FADE", "IconOpacity" },
    { "OPACITY", "IconOpacity" },
    { "ALPHA", "IconOpacity" },
    { "POSITION", "IconPosition" },
    { "ANCHOR", "IconPosition" },
    { "SCALE", "IconScale" },
    { "SIZE", "IconSizes" },
    { "SPACING", "IconSpacing" },
    { "LOCK", "IconLock" },
    { "KEY", "IconKey" },
    { "BIND", "IconKey" },
    { "COMBAT", "IconCombat" },
    { "THREAT", "IconWarning" },
    { "REPORT", "IconReport" },
    { "TEST", "IconTest" },
    { "PREVIEW", "IconTest" },
    { "SHARE", "IconShare" },
    { "EXPORT", "IconShare" },
    { "IMPORT", "IconShare" },
    { "RESET", "IconReset" },
    { "LANGUAGE", "IconLanguage" },
    { "QUEST", "IconQuest" },
    { "DUNGEON", "IconDungeon" },
    { "INSTANCE", "IconDungeon" },
    { "RAID", "IconDungeon" },
    { "LOOT", "IconLoot" },
    { "TOOLTIP", "IconWindows" },
    { "WINDOW", "IconWindows" },
    { "BUTTON", "IconButtons" },
    { "LAYOUT", "IconLayout" },
    { "BAR", "IconBars" },
    { "MAP", "IconMap" },
    { "XP", "IconLevel" },
    -- Later additions: only headers nothing above matches (no icon while an addon lacks the art).
    { "DETAIL", "IconBreakdown" },
    { "_AGE", "IconCastbar" },
    { "COPY", "IconCopy" },
}

local function headerIcon(page, opt)
    local icon = opt.icon
    if type(icon) == "function" then icon = icon() end
    if icon then return icon end   -- plain: an art name or texture from our spec
    if type(opt.label) == "string" then
        for _, k in ipairs(HEADER_KEYWORDS) do
            if opt.label:find(k[1], 1, true) and ns.GoldArt[k[2]] then return k[2] end
        end
    end
    return page.icon
end

-- The widget for one spec row, and its height (nil: the widget's own).
local function widgetFor(page, opt)
    local kind = opt.type or "slider"
    if kind == "header" then
        local row = Widgets.Header(page, labelText(opt.label), headerIcon(page, opt))
        row.isSection = true
        return row
    elseif kind == "text" then
        return hintRow(page, opt)
    elseif kind == "buttons" then
        return buttonsRow(page, opt)
    elseif kind == "edit" then
        return editRow(page, opt)
    end
    local o = { label = labelText(opt.label), get = opt.get, set = opt.set,
        placeholder = opt.placeholder and labelText(opt.placeholder) }
    local row
    if kind == "check" then
        row = Widgets.Checkbox(page, o)
    elseif kind == "select" then
        o.items = function()
            local items = {}
            for _, c in ipairs(opt.choices()) do
                items[#items + 1] = { value = c.value, text = c.label, font = c.font }
            end
            return items
        end
        row = Widgets.Dropdown(page, o)
    elseif kind == "input" then
        o.maxLetters = opt.maxLetters
        row = Widgets.TextInput(page, o)
    elseif kind == "color" then
        o.noOpacity = opt.noOpacity
        row = Widgets.Color(page, o)
    else
        o.min, o.max, o.step = opt.min, opt.max, opt.step or 1
        row = Widgets.Slider(page, o)
    end
    -- A label that follows the settings (e.g. "X" for a free level).
    if type(opt.label) == "function" then
        local refresh = row.Refresh
        function row:Refresh()
            row:SetLabel(opt.label())
            refresh(self)
        end
    end
    return row
end

local function buildRows(page, spec)
    local stack = newStack(page)
    page.allRows = {}
    for _, opt in ipairs(spec) do
        local row, height = widgetFor(page, opt)
        stack.add(row, height)
        row.stackHeight, row.visibleIf, row.enabledIf = height or row:GetHeight(), opt.visible, opt.enabled
        page.allRows[#page.allRows + 1] = row
    end
    page.rows, page.height = stack.rows, stack.y + PAGE_BOTTOM
end

-- Rows with a `visible` condition (e.g. the texture only for a texture
-- background) come and go; the rows below close up.
local function stackVisible(page)
    if not page.allRows then return end
    local y, rows = PAGE_TOP, {}
    for _, row in ipairs(page.allRows) do
        local shown = not row.visibleIf or row.visibleIf()
        row:SetShown(shown)
        if shown and row.enabledIf then row:SetEnabled(row.enabledIf()) end
        if shown then
            if row.isSection and #rows > 0 then y = y + SECTION_GAP end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -y)
            rows[#rows + 1] = row
            y = y + row.stackHeight
        end
    end
    page.rows, page.height = rows, y + PAGE_BOTTOM
    page:SetHeight(page.height)
end

-- --------------------------------------------------------------------------
-- The window
-- --------------------------------------------------------------------------
local frame, current
local pages = {}

local function line(parent, colorKey)
    local t = parent:CreateTexture(nil, "BORDER")
    t:SetColorTexture(unpack(Style.COLORS[colorKey]))
    return t
end

local function horizontalLine(parent, anchor)
    local t = line(parent, "border")
    t:SetHeight(1)
    t:SetPoint(anchor .. "LEFT"); t:SetPoint(anchor .. "RIGHT")
    return t
end

local function pageFor(id)
    if pages[id] then return pages[id] end
    local spec
    for _, p in ipairs(Window.PAGES) do if p.id == id then spec = p end end
    if not spec then return nil end
    local page = CreateFrame("Frame", "ForeverCombatMeterPage" .. id, frame.scrollChild)
    page:SetPoint("TOPLEFT", frame.scrollChild, "TOPLEFT", 0, 0)
    page:SetWidth(CONTENT_W)
    page.icon = spec.icon
    if spec.build then spec.build(page) else buildRows(page, spec.rows()) end
    page:SetHeight(page.height)
    page:Hide()
    pages[id] = page
    return page
end

-- Scrolling: a gold thumb in a gold track.
local function updateScrollbar()
    local scroll, thumb = frame.scroll, frame.scrollThumb
    local range, view = scroll:GetVerticalScrollRange() or 0, scroll:GetHeight() or 0
    if range <= 0 or view <= 0 then thumb:Hide(); return end
    local thumbH = view * view / (view + range)
    thumb:SetHeight(thumbH)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", SCROLLBAR_W - 2,
        -(view - thumbH) * (scroll:GetVerticalScroll() or 0) / range)
    thumb:Show()
end

local function onWheel(scroll, delta)
    local v = (scroll:GetVerticalScroll() or 0) - delta * WHEEL_STEP
    scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange() or 0, v)))
    updateScrollbar()
end

-- Besides the wheel the thumb can be dragged, and a click on the track above
-- or below it turns a page (reported: with a broken wheel the lower options
-- were out of reach). Hovered or dragged, the thumb lights up.
local function setScroll(v)
    local scroll = frame.scroll
    scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange() or 0, v)))
    updateScrollbar()
end

local function cursorY(region)
    return select(2, GetCursorPosition()) / region:GetEffectiveScale()
end

local function followDrag(thumb)
    local scroll = frame.scroll
    local free = (scroll:GetHeight() or 0) - thumb:GetHeight()
    if free > 0 then
        setScroll(thumb.startScroll + (thumb.startY - cursorY(thumb)) * (scroll:GetVerticalScrollRange() or 0) / free)
    end
end

local function createThumb(body)
    local thumb = CreateFrame("Button", nil, body)
    thumb:SetWidth(SCROLLBAR_W - 4)
    thumb:SetFrameLevel(body:GetFrameLevel() + 5)
    local skin = Style.Slice(thumb, "ScrollThumb", "ARTWORK")
    local function wide(on)
        local v = (on or thumb.startY) and 1 or 0.8
        skin:SetVertexColor(v, v, v)
    end
    wide(false)
    thumb:SetScript("OnEnter", function() wide(true) end)
    thumb:SetScript("OnLeave", function() wide(false) end)
    thumb:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        self.startY, self.startScroll = cursorY(self), frame.scroll:GetVerticalScroll() or 0
        self:SetScript("OnUpdate", followDrag)
    end)
    thumb:SetScript("OnMouseUp", function(self)
        self.startY = nil
        self:SetScript("OnUpdate", nil)
        wide(self:IsMouseOver())
    end)
    thumb:EnableMouseWheel(true)
    thumb:SetScript("OnMouseWheel", function(_, delta) onWheel(frame.scroll, delta) end)
    thumb:Hide()
    return thumb
end

local function createTrack(body, scroll)
    local track = CreateFrame("Frame", nil, body)
    track:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 0, 0)
    track:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", SCROLLBAR_W, 0)
    local groove = CreateFrame("Frame", nil, track)
    groove:SetPoint("TOPRIGHT", track, "TOPRIGHT", -2, 0)
    groove:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", -2, 0)
    groove:SetWidth(SCROLLBAR_W - 4)
    Style.Slice(groove, "ScrollTrack")
    track:EnableMouse(true)
    track:EnableMouseWheel(true)
    track:SetScript("OnMouseWheel", function(_, delta) onWheel(scroll, delta) end)
    track:SetScript("OnMouseDown", function(self, button)
        local thumb = frame.scrollThumb
        if button ~= "LeftButton" or not thumb:IsShown() then return end
        local step = (scroll:GetHeight() or 0) - WHEEL_STEP
        setScroll((scroll:GetVerticalScroll() or 0) + (cursorY(self) < thumb:GetBottom() and step or -step))
    end)
end

local function createScroll(body)
    local scroll = CreateFrame("ScrollFrame", "ForeverCombatMeterOptionsScroll", body)
    scroll:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -SCROLLBAR_W, 0)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", onWheel)
    scroll:SetScript("OnScrollRangeChanged", updateScrollbar)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(CONTENT_W, 1)
    scroll:SetScrollChild(child)
    createTrack(body, scroll)
    local thumb = createThumb(body)
    frame.scroll, frame.scrollChild, frame.scrollThumb = scroll, child, thumb
end

-- Navigation ----------------------------------------------------------------------
local function paintNav()
    for id, b in pairs(frame.navButtons) do
        local selected = id == current
        Style.Paint(b.text, selected and "accent" or "text")
        b.selected = selected
        b.selectedArt:SetShown(selected)
        if b.icon then b.icon:SetAlpha(selected and 1 or 0.6) end   -- plain: a texture of ours
    end
    -- The ornament only where the page list leaves room for it.
    local ornament, lowest = nil, math.huge
    for _, b in pairs(frame.navButtons) do
        ornament = b:GetParent().ornament
        if b:IsShown() then lowest = math.min(lowest, b:GetBottom() or lowest) end
    end
    if ornament then ornament:SetShown((ornament:GetTop() or 0) < lowest - 8) end
end

local function navButton(nav, page, y)
    local b = CreateFrame("Button", "ForeverCombatMeterNav" .. page.id, nav)
    b:SetHeight(NAV_ROW_H)
    b:SetPoint("TOPLEFT", nav, "TOPLEFT", 0, -y)
    b:SetPoint("TOPRIGHT", nav, "TOPRIGHT", -1, -y)
    b.hover = Style.Fill(b, "hover", "ARTWORK")
    b.hover:Hide()
    b.selectedArt = Style.Slice(b, "NavSelected", "BORDER")
    b.selectedArt:Hide()
    b.text = Style.Text(b, 13, "text")
    b.text:SetPoint("LEFT", b, "LEFT", INSET, 0)
    b.text:SetText(L[page.label])
    if page.icon then   -- plain: an art name from PAGES
        b.icon = Style.Image(b, page.icon, "ARTWORK", NAV_ICON, NAV_ICON)
        b.icon:SetPoint("RIGHT", b, "RIGHT", -INSET, 0)
        b.text:SetPoint("RIGHT", b.icon, "LEFT", -4, 0)
        b.text:SetJustifyH("LEFT")
        b.text:SetWordWrap(false)
    end
    b:SetScript("OnEnter", function(self) self.hover:Show() end)
    b:SetScript("OnLeave", function(self) self.hover:Hide() end)
    b:SetScript("OnClick", function() Window.ShowPage(page.id) end)
    frame.navButtons[page.id] = b
end

-- The language, at the bottom of the navigation: a label above a dropdown
-- as wide as the column; the list opens upwards.
local LANGUAGE_BUTTON_H, LANGUAGE_LABEL_H, LANGUAGE_BOTTOM = 22, 18, 10

local function languageRow(nav)
    local row = Widgets.Dropdown(nav, {
        label = L.OPT_LANGUAGE,
        items = function()
            local list = { { value = "AUTO", text = L.LANGUAGE_AUTO } }
            for _, c in ipairs(ns.Locale.CHOICES) do list[#list + 1] = { value = c.value, text = c.label } end
            return list
        end,
        get = function() return ns.Locale.Setting() end,
        set = function(v) ns.Locale.Set(v) end,
        listAbove = true,
    })
    row:SetHeight(LANGUAGE_LABEL_H + LANGUAGE_BUTTON_H)
    row:SetPoint("BOTTOMLEFT", nav, "BOTTOMLEFT", INSET, LANGUAGE_BOTTOM)
    row:SetPoint("BOTTOMRIGHT", nav, "BOTTOMRIGHT", -INSET, LANGUAGE_BOTTOM)
    row:EnableMouse(false)
    row.hover:SetAlpha(0)
    row.label:ClearAllPoints()
    row.label:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    Style.Paint(row.label, "muted")
    row.button:ClearAllPoints()
    row.button:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.button:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.button:SetHeight(LANGUAGE_BUTTON_H)
    row:Refresh()
    frame.languageRow = row
end

-- The gold line on the navigation's right edge, its gem in the middle.
local function divider(nav)
    local a = ns.GoldArt.Divider
    local w = a.w / 2
    local function piece(rows, layer)
        local t = nav:CreateTexture(nil, layer or "BORDER")
        t:SetTexture(Style.ArtPath("Divider"))
        t:SetTexCoord(0, a.w / a.tw, rows[1] / a.th, rows[2] / a.th)
        t:SetWidth(w)
        return t, (rows[2] - rows[1]) / 2
    end
    local top, topH = piece(DIVIDER_TOP)
    top:SetPoint("TOPRIGHT", nav, "TOPRIGHT", w / 2, 0); top:SetHeight(topH)
    local bottom, bottomH = piece(DIVIDER_BOTTOM)
    bottom:SetPoint("BOTTOMRIGHT", nav, "BOTTOMRIGHT", w / 2, 0); bottom:SetHeight(bottomH)
    local gem, gemH = piece(DIVIDER_GEM, "ARTWORK")
    gem:SetPoint("RIGHT", nav, "RIGHT", w / 2, 0); gem:SetHeight(gemH)
    local upper = piece(DIVIDER_LINE)
    upper:SetPoint("TOP", top, "BOTTOM"); upper:SetPoint("BOTTOM", gem, "TOP")
    local lower = piece(DIVIDER_LINE)
    lower:SetPoint("TOP", gem, "BOTTOM"); lower:SetPoint("BOTTOM", bottom, "TOP")
end

-- The ornament above the language; hidden where the page list reaches it.
local function ornament(nav)
    local o = Style.Image(nav, "NavOrnament", "BORDER")
    local a = ns.GoldArt.NavOrnament
    o:SetSize(ORNAMENT_W, ORNAMENT_W * a.h / a.w)
    o:SetPoint("BOTTOM", frame.languageRow, "TOP", 0, 16)
    o:SetAlpha(ORNAMENT_ALPHA)
    nav.ornament = o
end

local function createNav(parent)
    local nav = CreateFrame("Frame", nil, parent)
    nav:SetWidth(NAV_W)
    Style.Tile(nav, "NavBackground")
    divider(nav)
    frame.navButtons = {}
    for i, page in ipairs(Window.PAGES) do navButton(nav, page, NAV_TOP + (i - 1) * NAV_ROW_H) end
    languageRow(nav)
    ornament(nav)
    return nav
end

-- Footer: lock or unlock the strip (drag it while unlocked).
local function refreshFooter()
    if frame and frame.lockButton then
        frame.lockButton.text:SetText(S("locked") and L.OPT_UNLOCK_FRAME or L.OPT_LOCK_FRAME)
    end
end

local function createFooter(parent)
    local footer = CreateFrame("Frame", nil, parent)
    footer:SetHeight(FOOTER_H)
    footer:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", FRAME_IN, FRAME_IN)
    footer:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -FRAME_IN, FRAME_IN)
    Style.Tile(footer, "NavBackground")
    horizontalLine(footer, "TOP")
    local lock = Widgets.Button(footer, { text = L.OPT_UNLOCK_FRAME, width = 160,
        onClick = function() Settings.SetLocked(not S("locked")) end })
    lock:SetPoint("LEFT", footer, "LEFT", 12, 0)
    frame.lockButton = lock
    refreshFooter()
    return footer
end

-- Title bar with the version and the gold close button.
local CLOSE_SIZE = 22

local function closeButton(titleBar)
    local b = CreateFrame("Button", nil, titleBar)
    b:SetSize(CLOSE_SIZE, CLOSE_SIZE)
    b:SetPoint("RIGHT", titleBar, "RIGHT", -6, 0)
    local normal = Style.Image(b, "Close", "ARTWORK", CLOSE_SIZE, CLOSE_SIZE)
    local hover = Style.Image(b, "CloseHover", "ARTWORK", CLOSE_SIZE, CLOSE_SIZE)
    normal:SetPoint("CENTER"); hover:SetPoint("CENTER")
    hover:Hide()
    b:SetScript("OnEnter", function() hover:Show(); normal:Hide() end)
    b:SetScript("OnLeave", function() hover:Hide(); normal:Show() end)
    b:SetScript("OnClick", function() frame:Hide() end)
    return b
end

local function createTitleBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(TITLE_H)
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", FRAME_IN, -FRAME_IN)
    bar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -FRAME_IN, -FRAME_IN)
    Style.Slice(bar, "TitleBar")
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() frame:StartMoving() end)
    bar:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        Window.SavePosition()
    end)
    local title = Style.Text(bar, 16, "accent")
    title:SetPoint("LEFT", bar, "LEFT", INSET, 0)
    title:SetText(L.ADDON_NAME)
    local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local version = Style.Text(bar, 11, "muted")
    version:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 1)
    version:SetText("v" .. ((getMetadata and getMetadata(ADDON, "Version")) or ""))
    bar.close = closeButton(bar)
    return bar
end

local WINDOW_NAME = "ForeverCombatMeterOptions"

-- Where the options window was dragged to: account wide, outside the
-- profiles ({ x, y }: centre from the screen's centre, top from the
-- screen's top, as Position.Read gives them). A new window (another
-- language) opens there too.
function Window.SavePosition()
    local x, y = ns.Position.Read(frame, "TOP")
    if x then ns.AccountDB().optionsPosition = { x = x, y = y } end
end

local function placeWindow()
    local pos = ns.AccountDB().optionsPosition
    frame:ClearAllPoints()
    if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
        frame:SetPoint("TOP", UIParent, "TOP", pos.x, pos.y)
    else
        frame:SetPoint("CENTER")
    end
end

local function createWindow()
    frame = CreateFrame("Frame", WINDOW_NAME, UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    placeWindow()
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    Style.Tile(frame, "Background")
    frame.titleBar = createTitleBar(frame)
    local footer = createFooter(frame)
    local nav = createNav(frame)
    nav:SetPoint("TOPLEFT", frame.titleBar, "BOTTOMLEFT", 0, 0)
    nav:SetPoint("BOTTOMLEFT", footer, "TOPLEFT", 0, 0)
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", frame.titleBar, "BOTTOMLEFT", NAV_W, 0)
    body:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", 0, 0)
    frame.body = body
    createScroll(body)
    -- The gold frame lies over everything; it takes no clicks.
    local border = CreateFrame("Frame", nil, frame)
    border:SetAllPoints(frame)
    border:SetFrameLevel(frame:GetFrameLevel() + 50)
    Style.Slice(border, "Frame", "OVERLAY")
    -- Its rim moves the window, as the title bar does.
    Style.DragRim(frame, frame.titleBar)
    -- Hiding the window (ESC, the cross) takes an open dropdown list along.
    frame:SetScript("OnHide", function() Widgets.CloseList() end)
    frame:SetScript("OnShow", function() Window.Refresh() end)
    frame:Hide()
    if UISpecialFrames then
        local listed = false
        for _, name in ipairs(UISpecialFrames) do if name == WINDOW_NAME then listed = true end end
        if not listed then table.insert(UISpecialFrames, WINDOW_NAME) end
    end
end

local function ensureWindow()
    if not frame then createWindow() end
end

-- Public API ----------------------------------------------------------------------

function Window.ShowPage(id)
    ensureWindow()
    local page = pageFor(id)
    if not page then return end
    Widgets.CloseList()
    for _, p in pairs(pages) do if p ~= page then p:Hide() end end
    current = id
    if page.rebuild then
        page.rebuild()
        page:SetHeight(page.height)
    end
    frame.scrollChild:SetHeight(page.height)
    frame.scroll:SetVerticalScroll(0)
    page:Show()
    stackVisible(page)
    frame.scrollChild:SetHeight(page.height)
    for _, row in ipairs(page.rows or {}) do row:Refresh() end
    paintNav()
    updateScrollbar()
end

-- Fetches every value on the visible page again.
function Window.Refresh()
    if not frame or not current then return end
    local page = pages[current]
    if not page then return end
    stackVisible(page)
    frame.scrollChild:SetHeight(page.height)
    for _, row in ipairs(page.rows or {}) do row:Refresh() end
    updateScrollbar()
    if frame.languageRow then frame.languageRow:Refresh() end
    refreshFooter()
end
ns.RefreshOptions = Window.Refresh

function Window.Open(pageID)
    ensureWindow()
    frame:Show()
    Window.ShowPage(pageID or current or "general")
end

function Window.Toggle()
    if Window.IsShown() then frame:Hide() else Window.Open() end
end

function Window.IsShown()
    return frame ~= nil and frame:IsShown()
end

-- A change from elsewhere (dragging, a slash command, a profile) shows on
-- the page.
Settings.OnChange(function()
    if frame and frame:IsShown() then Window.Refresh() end
end)

-- Every label is set when its widget is built: a new language gets a new
-- window. Frames cannot be destroyed, so the old one stays hidden and
-- unreferenced; the new one takes over its global name and page.
ns.Locale.OnChange(function()
    if not frame then return end
    local wasOpen, page = frame:IsShown(), current
    Window.SavePosition()   -- the new window opens where this one is
    frame:Hide()
    frame, pages = nil, {}
    if wasOpen then Window.Open(page) end
end)
