local ADDON, ns = ...

-- This character's settings as one table, out and in again, for the suite
-- addon Forever UI, which knows us by this global. Our own storage stays
-- where it is; without the suite nothing here runs. Tested against the
-- suite: ForeverUI/tests/stories.lua.
local api = {}
_G[ADDON] = api

-- Raised when the table's shape changes.
local FORMAT = 1

function api.SuiteProfile() return ns.ActiveProfile() end

-- "NEW": this account had no settings of ours before this login.
function api.SettingsState() return ns.FreshInstall() and "NEW" or "EXISTING" end

-- Copies: the active profile with its themes' settings. The name is there to read only.
function api.ExportSettings()
    return CopyTable({ format = FORMAT, profileName = ns.ActiveProfile(), profile = ns.DB() })
end

-- Exported settings onto this character at once, as the profile `name`: no
-- other profile is written, one that exists only with replace. true, or nil
-- and why not, with nothing changed.
function api.ApplySettings(data, name, replace)
    if type(data) ~= "table" or data.format ~= FORMAT or type(data.profile) ~= "table" then
        return nil, "FORMAT"
    end
    if InCombatLockdown() then return nil, "COMBAT" end
    return ns.PutProfile(name, data.profile, replace)
end

-- Hides everything until the next loading, or shows it again; nothing is stored.
api.Mute = ns.Windows.Mute

function api.DockFrame(i)
    if i > ns.Settings.Get("windowCount") then return end
    local range = ns.Windows.RANGES.width
    return ns.Windows.Frame(i), 0, range[1], range[2]
end

function api.DockPlace(i, right, top, width)
    if InCombatLockdown() or not api.DockFrame(i) then return end
    local scale = ns.Windows.Config(i).scale / 100
    ns.Windows.SetConfig(i, {
        point = "TOPRIGHT", x = right - UIParent:GetWidth(), y = top - UIParent:GetHeight(),
        width = width and width / scale,
    })
end
