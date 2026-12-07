-- RABuffs_ui.lua
--  Handles command line user interaction and addon-to-addon / addon-to-people communications.
-- Version 0.13.0

RAB_Sync_HideMasks = {
    "^<RAB> Version",
    "^<RAB> Requesting ",
};

RAB_Versions = {}; -- [Realm.Name] = {name=Name,v=display,d=compare,l=lastseen}.
RAB_VersionTime = 0;

-- Class colour codes, looked up as RAB_Chat_Colors["Shaman"]. Each lookup reads the game's class colours
-- live: CUSTOM_CLASS_COLORS (class-colour addons) first, then RAID_CLASS_COLORS, so a colour changed in
-- game is used straight away. The fixed codes are the last resort. A name that isn't a class gives nil.
local RAB_FallbackClassColors = {
    Hunter  = "|cffaad372",
    Warrior = "|cffc69b6d",
    Rogue   = "|cfffff468",
    Mage    = "|cff68ccef",
    Priest  = "|cffffffff",
    Warlock = "|cff9382c9",
    Druid   = "|cffff7c0a",
    Shaman  = "|cff0070de",
    Paladin = "|cfff48cba"
};
local RAB_ClassColorCache = {}; -- [class] = { r, g, b, code }, so an unchanged colour builds no new string

RAB_Chat_Colors = setmetatable({}, {
    __index = function(_, class)
        if (type(class) ~= "string" or RAB_FallbackClassColors[class] == nil) then
            return nil;
        end
        local token = string.upper(class);
        local c = (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[token]) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]);
        if (c == nil or c.r == nil or c.g == nil or c.b == nil) then
            return RAB_FallbackClassColors[class];
        end
        local cached = RAB_ClassColorCache[class];
        if (cached == nil or cached[1] ~= c.r or cached[2] ~= c.g or cached[3] ~= c.b) then
            cached = { c.r, c.g, c.b, string.format("|cff%02x%02x%02x",
                math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5)) };
            RAB_ClassColorCache[class] = cached;
        end
        return cached[4];
    end
});

StaticPopupDialogs["RAB_MSG"] = {
    button1 = TEXT(OKAY),
    whileDead = 1,
    timeout = 0,
    hideOnEscape = 1
};

RAB_ProfileToDelete = nil; -- Global variable to store profile name

StaticPopupDialogs["RAB_PROFILE_DELETE_CONFIRM"] = {
    text = "Are you sure you want to delete profile '%s'?",
    button1 = TEXT(YES),
    button2 = TEXT(NO),
    OnAccept = function()
        if RAB_ProfileToDelete then
            RAB_DeleteProfile(RAB_ProfileToDelete);
            RAB_ProfileToDelete = nil;
            if RAB_Options_RefreshProfiles then
                RAB_Options_RefreshProfiles();
            end
        end
    end,
    whileDead = 1,
    timeout = 0,
    hideOnEscape = 1
};

StaticPopupDialogs["RAB_PROFILE_CREATE_PROMPT"] = {
    text = "Enter name for new profile:",
    button1 = TEXT(OKAY),
    button2 = TEXT(CANCEL),
    hasEditBox = 1,
    maxLetters = 20,
    OnAccept = function()
        local profileName = getglobal(this:GetParent():GetName().."EditBox"):GetText();
        if profileName and profileName ~= "" then
            if RAB_CreateNewProfile(profileName) then
                RAB_SetCurrentProfile(profileName);
                if RABui_UpdateTitle then
                    RABui_UpdateTitle();
                end
                if RAB_Options_RefreshProfiles then
                    RAB_Options_RefreshProfiles();
                end
            end
        end
    end,
    EditBoxOnEnterPressed = function()
        local profileName = this:GetText();
        if profileName and profileName ~= "" then
            if RAB_CreateNewProfile(profileName) then
                RAB_SetCurrentProfile(profileName);
                if RABui_UpdateTitle then
                    RABui_UpdateTitle();
                end
                if RAB_Options_RefreshProfiles then
                    RAB_Options_RefreshProfiles();
                end
            end
            this:GetParent():Hide();
        end
    end,
    EditBoxOnEscapePressed = function()
        this:GetParent():Hide();
    end,
    whileDead = 1,
    timeout = 0,
    hideOnEscape = 1
};

StaticPopupDialogs["RAB_PROFILE_SAVE_PROMPT"] = {
    text = "Enter profile name:",
    button1 = TEXT(OKAY),
    button2 = TEXT(CANCEL),
    hasEditBox = 1,
    maxLetters = 20,
    OnAccept = function()
        local profileName = getglobal(this:GetParent():GetName().."EditBox"):GetText();
        if profileName and profileName ~= "" then
            if RAB_SaveProfile(profileName) then
                RAB_SetCurrentProfile(profileName);
                if RAB_Options_RefreshProfiles then
                    RAB_Options_RefreshProfiles();
                end
            end
        else
            RAB_Print("Error: Please enter a profile name");
        end
    end,
    EditBoxOnEnterPressed = function()
        local profileName = this:GetText();
        if profileName and profileName ~= "" then
            if RAB_SaveProfile(profileName) then
                RAB_SetCurrentProfile(profileName);
                if RAB_Options_RefreshProfiles then
                    RAB_Options_RefreshProfiles();
                end
            end
            this:GetParent():Hide();
        end
    end,
    EditBoxOnEscapePressed = function()
        this:GetParent():Hide();
    end,
    whileDead = 1,
    timeout = 0,
    hideOnEscape = 1
};

StaticPopupDialogs["RAB_CLEAR_ALL_BARS_CONFIRM"] = {
    text = "This will instantly save empty bars to (%s). Save a new profile first if you haven't already so you don't lose your current bars. Continue?",
    button1 = TEXT(YES),
    button2 = TEXT(NO),
    OnAccept = function()
        RABui_Settings_Layout_ClearAllBars_Confirmed();
    end,
    whileDead = 1,
    timeout = 0,
    hideOnEscape = 1
};

RAB_ExportedProfileData = nil; -- Global to store exported profile data

StaticPopupDialogs["RAB_PROFILE_EXPORT"] = {
    text = "Profile exported! Copy the text below:",
    button1 = TEXT(OKAY),
    hasEditBox = 1,
    maxLetters = 0,
    OnShow = function()
        local editBox = getglobal(this:GetName().."EditBox");
        if editBox and RAB_ExportedProfileData then
            editBox:SetText(RAB_ExportedProfileData);
            editBox:HighlightText();
            editBox:SetFocus();
            -- Make edit box much wider
            editBox:SetWidth(450);
        end
        -- Move button1 down
        local button1 = getglobal(this:GetName().."Button1");
        if button1 then
            button1:ClearAllPoints();
            button1:SetPoint("BOTTOM", this, "BOTTOM", 0, 16);
        end
        -- Adjust dialog dimensions
        this:SetHeight(200);
        this:SetWidth(500);
    end,
    EditBoxOnEscapePressed = function()
        this:GetParent():Hide();
    end,
    whileDead = 1,
    timeout = 0,
    hideOnEscape = 1
};

RAB_ImportProfileData = nil; -- Global to store profile data for import

StaticPopupDialogs["RAB_PROFILE_IMPORT_DATA"] = {
    text = "Paste exported profile data below:",
    button1 = TEXT(OKAY),
    button2 = TEXT(CANCEL),
    hasEditBox = 1,
    maxLetters = 0,
    OnAccept = function()
        local editBox = getglobal(this:GetParent():GetName().."EditBox");
        RAB_ImportProfileData = editBox:GetText();
        if RAB_ImportProfileData and RAB_ImportProfileData ~= "" then
            StaticPopup_Show("RAB_PROFILE_IMPORT_NAME");
        else
            RAB_Print("Error: No profile data provided");
        end
    end,
    EditBoxOnEscapePressed = function()
        this:GetParent():Hide();
    end,
    whileDead = 1,
    timeout = 0,
    hideOnEscape = 1
};

StaticPopupDialogs["RAB_PROFILE_IMPORT_NAME"] = {
    text = "Enter a name for the imported profile:",
    button1 = TEXT(OKAY),
    button2 = TEXT(CANCEL),
    hasEditBox = 1,
    maxLetters = 20,
    OnAccept = function()
        local profileName = getglobal(this:GetParent():GetName().."EditBox"):GetText();
        if profileName and profileName ~= "" and RAB_ImportProfileData then
            -- Check if profile exists
            local profileKey = RAB_GetProfileKey(profileName);
            if RABui_Settings.Layout[profileKey] then
                -- Profile exists, show warning
                RAB_ProfileToImport = profileName;
                StaticPopup_Show("RAB_PROFILE_IMPORT_CONFIRM", profileName);
            else
                -- Profile doesn't exist, import directly
                if RAB_ImportProfile(profileName, RAB_ImportProfileData) then
                    RAB_SetCurrentProfile(profileName);
                    RAB_LoadProfile(profileName);
                    if RAB_Options_RefreshProfiles then
                        RAB_Options_RefreshProfiles();
                    end
                end
                RAB_ImportProfileData = nil;
            end
        end
    end,
    EditBoxOnEnterPressed = function()
        local profileName = this:GetText();
        if profileName and profileName ~= "" and RAB_ImportProfileData then
            local profileKey = RAB_GetProfileKey(profileName);
            if RABui_Settings.Layout[profileKey] then
                RAB_ProfileToImport = profileName;
                StaticPopup_Show("RAB_PROFILE_IMPORT_CONFIRM", profileName);
                this:GetParent():Hide();
            else
                if RAB_ImportProfile(profileName, RAB_ImportProfileData) then
                    RAB_SetCurrentProfile(profileName);
                    RAB_LoadProfile(profileName);
                    if RAB_Options_RefreshProfiles then
                        RAB_Options_RefreshProfiles();
                    end
                end
                RAB_ImportProfileData = nil;
                this:GetParent():Hide();
            end
        end
    end,
    EditBoxOnEscapePressed = function()
        this:GetParent():Hide();
    end,
    whileDead = 1,
    timeout = 0,
    hideOnEscape = 1
};

RAB_ProfileToImport = nil; -- Global variable to store profile name for import

StaticPopupDialogs["RAB_PROFILE_IMPORT_CONFIRM"] = {
    text = "A profile named '%s' already exists. Overwrite it?",
    button1 = TEXT(YES),
    button2 = TEXT(NO),
    OnAccept = function()
        if RAB_ProfileToImport and RAB_ImportProfileData then
            if RAB_ImportProfile(RAB_ProfileToImport, RAB_ImportProfileData) then
                RAB_SetCurrentProfile(RAB_ProfileToImport);
                RAB_LoadProfile(RAB_ProfileToImport);
                if RAB_Options_RefreshProfiles then
                    RAB_Options_RefreshProfiles();
                end
            end
            RAB_ProfileToImport = nil;
            RAB_ImportProfileData = nil;
        end
    end,
    OnCancel = function()
        -- Go back to name entry
        StaticPopup_Show("RAB_PROFILE_IMPORT_NAME");
    end,
    whileDead = 1,
    timeout = 0,
    hideOnEscape = 1
};

function RAB_Print(text, type)
    local r, g, b = 0.3, 0.5, 1;
    if (type == "warn") then r, g, b = 1, 0.8, 0; end
    if (type == "ok") then r, g, b = 0, 0.7, 0; end
    DEFAULT_CHAT_FRAME:AddMessage(text, r, g, b);
end

function RAB_Loaded()
    local key, val, key2, val2, ar;
    if (RABui_Settings.lastVersion ~= nil and RABui_Settings.lastVersion ~= RABuffs_Version) then
        RAB_LoadShow = "changelog";
        RAB_Print(string.format(sRAB_UpdateComplete, RABui_Settings.lastVersion, RABuffs_Version, RABuffs_Version));
        RABui_Settings.lastVersion = RABuffs_Version;
    elseif (RABui_Settings.firstRun == true) then
        RAB_LoadShow = "welcome";
        RABui_Settings.firstRun = false;
    end
    if (RABui_Settings.newestVersion == "fresh" or RABui_Settings.newestVersion < RABuffs_DeciVersion) then
        RABui_Settings.newestVersion = RABuffs_DeciVersion;
        RABui_Settings.newestVersionTitle = RABuffs_Version;
        RABui_Settings.newestVersionPlayer = UnitName("player");
        RABui_Settings.newestVersionRealm = GetCVar("realmName");
    end

end

SLASH_RABUFFSQ1 = "/rq";
SLASH_RABUFFSQ2 = "/rabq";
SlashCmdList["RABUFFSQ"] = function(msg)
    if (RABUFFS_CLASSICAPI_MISSING) then
        return;
    end
    msg = strlower(msg);
    RAB_Lock = 0;
    if (msg == "help" or msg == "") then
        local key, val;
        for key, val in sRAB_Slash_QHelp do
            RAB_Print(val);
        end
        return;
    end

    local target = "CONSOLE";
    if (strsub(msg, 1, 4) == "raid") then
        target = "RAID";
        msg = strsub(msg, 6);
    elseif (strsub(msg, 1, 5) == "party") then
        target = "PARTY";
        msg = strsub(msg, 7);
    elseif (strsub(msg, 1, 7) == "officer") then
        target = "OFFICER";
        msg = strsub(msg, 9);
    elseif (string.find(msg, "^w (%a+) (.+)") ~= nil) then
        _, _, target, msg = string.find(msg, "^w (%a+) (.+)");
    elseif (string.find(msg, "^c (%w+) (.+)") ~= nil) then
        _, _, target, msg = string.find(msg, "^c (%w+) (.+)");
        target = "CHANNEL:" .. target;
    end

    local invert = (string.find(msg, "^not (.+)") ~= nil);
    if (invert) then
        _, _, msg = string.find(msg, "^not (.+)");
    end

    -- the query functions take a bar-shaped table, not the typed text
    local userData = RAB_ParseQuery(msg);
    if (userData ~= nil) then
        RAB_BuffCheckOutput(userData, target, invert);
    else
        RAB_Print(sRAB_Slash_UnrecognizedQuery, "warn");
    end
end

SLASH_RABUFFS1 = "/rab";
SLASH_RABUFFS2 = "/rabuffs";
SlashCmdList["RABUFFS"] = function(msg)
    if (RABUFFS_CLASSICAPI_MISSING) then
        return;
    end
    local _, _, cmd, param = string.find(msg, "(%a+) (.+)");
    if (cmd == nil) then
        cmd = msg;
    end
    cmd = strlower(cmd);

    if (msg == "") then
        RAB_OpenOptions();
        for key, val in sRAB_Slash_Help do
            RAB_Print(val);
        end
    elseif (cmd == "show") then
        RABui_UpdateBars();
        RABFrame:Show();
    elseif (cmd == "hide") then
        RABFrame:Hide();
        RAB_Print(sRAB_Menu_HiddenWindow);
    elseif (cmd == "info") then
        RAB_Lock = 0;
        RAB_BuffCheckOutput(RAB_ParseQuery("info"), "CONSOLE");
    elseif (cmd == "versioncheck") then
        if (param == "") then
            param = nil;
        end
        if (param == "guild") then
            RAB_Print(sRAB_VersionCheck_BeginGuild);
            RAB_VersionCheck_RequestsExpire = time() + 10;
            RAB_SendMessage(RAB_RequestingVersion, "GUILD");
        elseif (UnitInRaid("player") and (param == nil or param == "raid")) then
            RAB_Print(sRAB_VersionCheck_BeginRaid);
            RAB_VersionCheck_RequestsExpire = time() + 10;
            RAB_SendMessage(RAB_RequestingVersion, "RAID");
        elseif (GetNumPartyMembers() > 0 and (param == nil or param == "party")) then
            RAB_Print(sRAB_VersionCheck_BeginParty);
            RAB_VersionCheck_RequestsExpire = time() + 10;
            RAB_SendMessage(RAB_RequestingVersion, "PARTY");
        elseif (param ~= nil and param ~= "party" and param ~= "raid") then
            RAB_Print(string.format(sRAB_VersionCheck_BeginWhisper, param));
            RAB_VersionCheck_RequestsExpire = time() + 10;
            RAB_SendMessage(RAB_RequestingVersion, "WHISPER:" .. param);
        else
            RAB_Print(sRAB_VersionCheck_NotInGroup, "warn");
        end
    elseif (cmd == "regtest") then
        RAB_Print("[RABuffs] Performing query test.");
        local pass, fail, m = 0, 0, gcinfo();
        for key, val in RAB_Buffs do
            local userData = { buffKey = key, groups = "", classes = "", selfLimit = false, excludeNames = {} };
            local ok, res = pcall(RAB_CallRaidBuffCheck, userData, false, false);
            if (not ok) then
                RAB_Print("[RABuffs] " .. key .. " failed: " .. tostring(res), "warn");
                fail = fail + 1;
            else
                local m2 = gcinfo();
                for i = 1, 100 do
                    RAB_CallRaidBuffCheck(userData, false, false);
                end
                pass = pass + 1;
                if (gcinfo() - m2 > 0) then
                    RAB_Print("[RABuffs] " .. key .. ": " .. gcinfo() - m2 .. " kB / 100 runs.");
                end
            end
        end
        m = gcinfo() - m;
        RAB_Print("[RABuffs] Query test complete. " .. pass .. " passed, " .. fail .. " failed. " .. m .. " kB.",
            (fail > 0 and "warn" or "ok"));
    elseif (cmd == "coreinfo") then
        RAB_Core_List();
    elseif (cmd == "profile") then
        if (param == nil or param == "") then
            RAB_Print("Profile commands: save <name>, load <name>, delete <name>, list, current");
        else
            local _, _, subcmd, profileName = string.find(param, "(%a+) (.+)");
            if (subcmd == nil) then
                subcmd = param;
            end

            if (subcmd == "list") then
                local profiles = RAB_GetAllProfiles();
                local current = RAB_GetCurrentProfile();
                RAB_Print("Available profiles:");
                for i, profile in ipairs(profiles) do
                    local marker = (profile == current) and " (current)" or "";
                    RAB_Print("  " .. profile .. marker);
                end
                if (table.getn(profiles) == 0) then
                    RAB_Print("  Default (current)");
                end
            elseif (subcmd == "current") then
                local current = RAB_GetCurrentProfile();
                RAB_Print("Current profile: " .. current);
            elseif (subcmd == "save" and profileName) then
                RAB_SaveProfile(profileName);
            elseif (subcmd == "load" and profileName) then
                RAB_LoadProfile(profileName);
            elseif (subcmd == "delete" and profileName) then
                RAB_DeleteProfile(profileName);
            else
                RAB_Print("Usage: /rab profile <save|load|delete|list|current> [name]", "warn");
            end
            if (RAB_Options_RefreshProfiles) then
                RAB_Options_RefreshProfiles();
            end
        end
    else
        RAB_Print(sRAB_Slash_UnrecognizedCommand, "warn");
    end
end

function RAB_ChatFrame_OnEvent(poparg1, poparg2) -- Hiding RABuffs Chat / Whispers
    if (event == "CHAT_MSG_WHISPER_INFORM" or event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_RAID" or event == "CHAT_MSG_PARTY") then
        local key, val;
        for key, val in RAB_Sync_HideMasks do
            if (string.find(arg1, val) ~= nil) then
                return;
            end
        end
    end
    if (RABui_Settings.colorizechat and (event == "CHAT_MSG_CHANNEL" or event == "CHAT_MSG_RAID" or event == "CHAT_MSG_PARTY" or event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" or event == "CHAT_MSG_GUILD" or event == "CHAT_MSG_OFFICER") and
            string.find(arg1, "^<Buffs> ") ~= nil) then
        arg1 = string.gsub(arg1, "([^ ]+) %[(%w+); G(%d)%]", RAB_ChatFrame_Color);
    end
    RAB_RealChatFrame_OnEvent(poparg1, poparg2);
end

function RAB_ChatFrame_Color(full, class, arg3)
    return RAB_Chat_Colors[class] .. full .. "|r [G" .. arg3 .. "]";
end

function RAB_UpdatePeople(nick, display, version)
    if (version > RABuffs_DeciVersion and version > RABui_Settings.newestVersion) then
        RABui_Settings.newestVersion = version;
        RABui_Settings.newestVersionTitle = display;
        RABui_Settings.newestVersionPlayer = nick;
        RABui_Settings.newestVersionRealm = GetCVar("realmName");
    end
    local key = GetCVar("realmName") .. "." .. nick;
    if (RAB_Versions[key] == nil) then
        RAB_Versions[key] = { name = nick, v = display, d = version, l = time() };
    else
        RAB_Versions[key].v, RAB_Versions[key].d, RAB_Versions[key].l = display, version, time();
    end
end

-- RAB_Loaded runs from RABui_Load (RABuffs_vui.lua), after the strings are loaded: two PLAYER_LOGIN
-- subscribers fire in no fixed order, and the update message needs sRAB_UpdateComplete.
