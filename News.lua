local ADDON, ns = ...
local L = ns.L

-- The announcement of the theme Classic 2.0: once per account, the standard
-- popup, a moment after the loading screen and out of combat. A fresh install
-- is not told: it never had anything else.
local News = {}
ns.News = News

News.VERSION = "classic2"
local SHOW_DELAY = 3    -- seconds: UIParent showing after the loading screen closes open windows
local DIALOG = "FOREVERCOMBATMETER_NEWS"

-- "Try it": Classic 2.0 the way the options' theme row sets it; while the hub
-- sets this addon's theme, its options instead (as the options' only button then).
function News.Try()
    if LibForeverThemes.Follows(ADDON) then return LibForeverThemes.Hub().OpenOptions() end
    ns.Themes.Switch("CLASSIC2")
end

StaticPopupDialogs[DIALOG] = {
    text = "",
    OnAccept = function() News.Try() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

function News.Due()
    return ns.AccountDB().newsSeen ~= News.VERSION
end

local pending = false

local function show()
    pending = false
    if not News.Due() then return end
    local dialog = StaticPopupDialogs[DIALOG]
    -- Read now: the language setting is only known after ADDON_LOADED.
    dialog.text = ("%s\n\n%s"):format(L.ADDON_NAME, L.NEWS_TEXT)
    dialog.button1, dialog.button2 = L.NEWS_TRY, CLOSE or "Close"
    -- Recorded only if it really showed, or it could never be seen.
    if StaticPopup_Show(DIALOG) then ns.AccountDB().newsSeen = News.VERSION end
end

-- A new player has nothing to be told what changed.
ns.On("PLAYER_LOGIN", function()
    if ns.FreshInstall() then ns.AccountDB().newsSeen = News.VERSION end
end)

ns.On("LOADING_SCREEN_DISABLED", function()
    if pending or not News.Due() then return end
    pending = true
    C_Timer.After(SHOW_DELAY, function() ns.AfterCombat("news", show) end)
end)
