bool permissionsOkay = false;
ResetHook@ resetHook = ResetHook();
SpectateHook@ spectateHook = SpectateHook();
ToggleHook@ toggleHook = ToggleHook();
const string SetFocusedRecord_PageUID = "SetFocusedRecord";

UI::Font@ g_fontStd;
UI::Font@ g_fontBold;
UI::Font@ g_fontLarge;
UI::Font@ g_fontLarger;
UI::Font@ g_fontMono;

void Main() {
    startnew(CheckMLFeedEnabled);
    trace('ghosts++ checking permissions');
    CheckRequiredPermissions();
    trace('checked permissions');
    CheckAndSetGameVersionSafe();
    if (!KnownSafe) {
        while (!GameVersionSafe) yield();
        // initialization problems when GameVersionSafe is false in a map
        while (GetApp().RootMap !is null) yield();
    }
    // startnew(WindowFocusCoro);
    Meta::StartWithRunContext(Meta::RunContext::BeforeScripts, Loop_BeforeScripts);
    startnew(MapCoro);
    startnew(ClearTaskCoro);
    startnew(SetupIntercepts);
    startnew(InitGP);
    startnew(LoadFonts);
    startnew(OnUpdatedGpsScrubbingSetting);
    dev_trace('started coros');
    dev_trace('checking spec');
    if (GetApp().PlaygroundScript !is null) {
        trace('in playground! getting current values');
        // get current spec'd ghost id and update values
        SetCurrentGhostValues();
        if (IsSpectatingGhost()) {
            trace("starting watch loop on init because we're spectating a ghost");
            g_SaveGhostTab.StartWatchGhostsLoopLoop();
        }
        @g_GhostFinder = GhostFinder();
    }

    Meta::StartWithRunContext(Meta::RunContext::AfterMainLoop, ForceGhostAlphaLoop);

#if FALSE
    startnew(RunGhostTest);
#endif
}

void CheckMLFeedEnabled() {
    auto mlhook = Meta::GetPluginFromID("MLHook");
    if (mlhook is null) {
        NotifyError("MLHook not found. Ghosts++ will not work.");
        return;
    }
    if (!mlhook.Enabled) {
        NotifyError("MLHook is disabled. Please enable it (toggle it on). Ghosts++ will not work otherwise.");
        return;
    }
}

// startnew(ForceGhostAlphaLoop).WithRunContext(Meta::RunContext::AfterMainLoop);
void ForceGhostAlphaLoop() {
    auto app = GetApp();
    while (true) {
        yield();
        if (!S_GhostOpacityOverrideOnline && !S_SetGhostAlphaTo1) {
            sleep(91); continue;
        }
        if (app.PlaygroundScript !is null) {
            if (S_SetGhostAlphaTo1) {
                // persists, so don't need to do this very often
                cast<CSmArenaRulesMode>(app.PlaygroundScript).Ghosts_SetMaxAlpha(S_GhostOpacitySolo);
            }
            sleep(131); continue;
        } else if (S_GhostOpacityOverrideOnline && app.CurrentPlayground !is null) {
            auto net = app.Network;
            auto si = cast<CTrackManiaNetworkServerInfo>(net.ServerInfo);
            // only enable for time attack, otherwise it affects royal, etc.
            if (!IsTimeAttackDebounced(si)) {
                sleep(91); continue;
            }
            // need to set this every frame
            auto cp = cast<CSmArenaClient>(app.CurrentPlayground);
            if (cp is null) continue;
            if (cp.Arena is null) continue;
            if (cp.Arena.Rules is null) continue;
            CSmArenaRules_SetGhostAlpha(cp.Arena.Rules, S_GhostOpacityTimeAttack);
        }
    }
}

uint lastTaCheck = 0;
bool lastTaCheckResult = false;
bool IsTimeAttackDebounced(CTrackManiaNetworkServerInfo@ si) {
    if (lastTaCheck + 1000 > Time::Now) return lastTaCheckResult;
    lastTaCheck = Time::Now;
    lastTaCheckResult = si.CurGameModeStr == "TM_TimeAttack_Online"
        || si.CurGameModeStr == "TM_COTDQualifications_Online";
    return lastTaCheckResult;
}

void LoadFonts() {
    @g_fontStd = UI::LoadFont("DroidSans.ttf", 16.);
    @g_fontBold = UI::LoadFont("DroidSans-bold.ttf");
    @g_fontLarge = UI::LoadFont("DroidSans.ttf", 20.);
    @g_fontLarger = UI::LoadFont("DroidSans.ttf", 26.);
    @g_fontMono = UI::LoadFont("DroidSansMono.ttf", 16.);
}

void InitGP() {
    yield();
    yield();
    yield();
    auto app = GetApp();
    while (app.PlaygroundScript is null) yield();
    _OnEnabledOrStart();

    // MLHook::RegisterMLHook(spectateHook, "TMGame_Record_SpectateGhost", true);
    // MLHook::RegisterMLHook(spectateHook, "TMGame_Record_Spectate", true);
    // MLHook::RegisterMLHook(toggleHook, "TMGame_Record_ToggleGhost", true);
    // MLHook::RegisterMLHook(toggleHook, "TMGame_Record_TogglePB", true);
    // MLHook::InjectManialinkToPlayground(SetFocusedRecord_PageUID, SETFOCUSEDRECORD_SCRIPT_TXT, true);

    startnew(WatchAndRemoveFadeOut);
    trace('init done');
    g_Initialized = true;
}

void _OnEnabledOrStart() {
    trace('registering callback & hook');
    MLHook::RegisterPlaygroundMLExecutionPointCallback(ML_PG_Callback);
    MLHook::RegisterMLHook(resetHook, "RaceMenuEvent_NextMap", true);
    MLHook::RegisterMLHook(resetHook, "RaceMenuEvent_Exit", true);
    SetCurrentGhostValues();
    if (IsSpectatingGhost())
        g_SaveGhostTab.StartWatchGhostsLoopLoop();
}

bool g_Initialized = false;

void Unload() {
    // nothing to do if game version is not safe, moreover, we might accidentally call unsafe stuff if we do it in this situation
    if (GameVersionSafe) {
        trace('unloading ghosts++ #1 paused');
        // if (scrubberPaused) GhostClipsMgr::UnpauseClipPlayers(GhostClipsMgr::Get(GetApp()), 0., 60.0);
        if (scrubberMgr !is null)
            scrubberMgr.ResetAll();
        trace('unloading ghosts++ #2 mlhook');
        MLHook::UnregisterMLHooksAndRemoveInjectedML();
        trace('unloading ghosts++ #3 done');
        EngineSounds::Unapply();
        CheckUnhookAllRegisteredHooks();
    }
}
void OnDestroyed() {
    NoFlashCar::IsApplied = false;
    KinematicsControl::IsApplied = false;
    CameraPolish::Hook_CameraUpdatePos.Stop();
    Unload();
    NodPtrs::Unload();
}
void OnDisabled() { Unload(); }

void OnEnabled() {
    _OnEnabledOrStart();
}

/** Called when a setting in the settings panel was changed.
*/
void OnSettingsChanged() {
    OnUpdatedGpsScrubbingSetting();
}

// check for permissions and
void CheckRequiredPermissions() {
    permissionsOkay = Permissions::ViewRecords() && Permissions::PlayRecords();
    if (!permissionsOkay) {
        NotifyWarning("Your edition of the game does not support playing against record ghosts.\n\nThis plugin won't work, sorry :(.");
        while(true) { sleep(10000); } // do nothing forever
    }
}

// void WindowFocusCoro() {
//     while (true) {
//         yield();
//         if (UI::IsWindowFocused())
//     }
// }

string s_currMap = "";

void MapCoro() {
    s_currMap = CurrentMap;
    while(true) {
        sleep(273); // no need to check that frequently. 273 seems primeish
        if (s_currMap != CurrentMap) {
            s_currMap = CurrentMap;
            startnew(OnMapChange);
        }
    }
}

void OnMapChange() {
    lastSpectatedGhostRaceTime = 0;
    lastLoadedGhostRaceTime = 0;
    maxTime = 0.;
    if (s_currMap.Length > 0) {
        @g_GhostFinder = GhostFinder();
    }
    if (tabs is null) return;
    for (uint i = 0; i < tabs.Length; i++) {
        tabs[i].OnMapChange();
    }
    if (scrubberMgr is null) return;
    scrubberMgr.ResetAll();
    EngineSounds::Unapply();
}


void WatchAndRemoveFadeOut() {
    auto app = GetApp();
    while (true) {
        yield();
        while (app.PlaygroundScript is null) yield();
        while (app.Network.ClientManiaAppPlayground is null || app.Network.ClientManiaAppPlayground.UILayers.Length < 5) yield();
        sleep(1000);
        if (app.Network.ClientManiaAppPlayground is null) continue;
        for (uint i = 0; i < app.Network.ClientManiaAppPlayground.UILayers.Length; i++) {
            auto layer = app.Network.ClientManiaAppPlayground.UILayers[i];
            auto qf = cast<CGameManialinkQuad>(layer.LocalPage.GetFirstChild("quad-fade"));
            if (qf !is null) {
                qf.Size = vec2(0, 0);
                // log_trace("!! SET SIZE ON QUAD FADE");
            }
        }
        string uid = app.RootMap.EdChallengeId;
        while (app.RootMap !is null && uid == app.RootMap.EdChallengeId) yield();
    }
}

float g_DT = 20;
float g_DT_sec = 0.02;
void Update(float dt) {
    g_DT_sec = (g_DT = dt) * 0.001;
}

uint lastRefresh = 0;
const uint disableTime = 3000;
void Render() {
    if (!GameVersionSafe) return;
    if (!permissionsOkay) return;
    if (!g_Initialized) return;
    if (!S_EnableInEditor && GetApp().Editor !is null) return;
    if (S_DrawLetterboxBars) UpdateDrawLetterboxBars();
    // if (!S_ShowWindow) return;
    DrawScrubber();
    RenderLoadingGhostsMsg();
    return;
}

void RenderMenu() {
    if (!GameVersionSafe) return;
    if (!permissionsOkay) return;
    if (!g_Initialized) return;
    if (UI::MenuItem("\\$888" + Icons::HandPointerO + "\\$z " + PluginName, "", S_ShowWindow)) {
        S_ShowWindow = !S_ShowWindow;
    }
}

string get_CurrentMap() {
    auto map = GetApp().RootMap;
    if (map is null) return "";
    return map.MapInfo.MapUid;
}

// /**
// TMGame_Record_SpectateGhost
// TMGame_Record_ToggleGhost
// TMGame_Record_TogglePB
//  */
// void ToggleGhost(const string &in playerId) {
//     if (!permissionsOkay) return;
//     // trace('toggled ghost for ' + playerId);
//     MLHook::Queue_SH_SendCustomEvent("TMGame_Record_ToggleGhost", {playerId});
//     bool enabled = false;
//     toggleCache.Get(playerId, enabled);
//     toggleCache[playerId] = !enabled;
// }

// void ToggleSpectator() {
//     if (!permissionsOkay) return;
//     auto pids = UpdateMapRecords();
//     if (lastRecordPid == "" || int(pids.Length) < g_numGhosts) {
//         NotifyWarning("\n>> Toggle ghosts first at least once. <<\n");
//     } else {
//         MLHook::Queue_SH_SendCustomEvent("TMGame_Record_SpectateGhost", {pids[g_numGhosts - 1]});
//     }
// }


/*
UI STUFF
*/

void Notify(const string &in msg) {
    UI::ShowNotification(Meta::ExecutingPlugin().Name, msg);
    trace("Notified: " + msg);
}

void NotifySuccess(const string &in msg) {
    UI::ShowNotification(Meta::ExecutingPlugin().Name, msg, vec4(.4, .7, .1, .3), 12000);
    trace("Notified: " + msg);
}

void NotifyError(const string &in msg) {
    warn(msg);
    UI::ShowNotification(Meta::ExecutingPlugin().Name + ": Error", msg, vec4(.9, .3, .1, .3), 12000);
}

void NotifyWarning(const string &in msg, const int time = 12000) {
    warn(msg);
    UI::ShowNotification(Meta::ExecutingPlugin().Name + ": Warning", msg, vec4(.7, .4, .1, .3), time);
}


bool IsSpectatingGhost(CGamePlaygroundScript@ ps = null) {
    if (ps is null) {
        @ps = GetApp().PlaygroundScript;
        if (ps is null) return false;
    }
    if (ps.UIManager is null) return false;
    return ps.UIManager.UIAll.ForceSpectator;
}

double lastExitPauseAt;
void ExitSpectatingGhost() {
    if (scrubberMgr !is null) lastExitPauseAt = scrubberMgr.pauseAt;
    auto ps = GetApp().PlaygroundScript;
    if (ps is null || ps.UIManager is null) return;
    SendEvent_TMGame_Record_Spectate_None();
    // Update_ML_SetSpectateID("");
}

void SendEvent_TMGame_Record_Spectate_None() {
    SendEvent_TMGame_Record_Spectate("");
}

void SendEvent_TMGame_Record_Spectate(const string &in wsid) {
    MLHook::Queue_PG_SendCustomEvent("TMGame_Record_Spectate", {wsid});
}

void SendEvent_TMGame_Record_Toggle(const string &in wsid) {
    MLHook::Queue_SH_SendCustomEvent("TMGame_Record_ToggleGhost", {wsid});
}

void ExitSpectatingGhostAndCleanUp() {
    auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
    auto cp = GetApp().CurrentPlayground;
    if (ps is null || ps.UIManager is null || cp is null) return;
    if (spectateHook.lastLoadWsid.Length > 0)
        SendEvent_TMGame_Record_Spectate(spectateHook.lastLoadWsid);
    spectateHook.lastLoadWsid = "";
    // return;
    // auto speccing = GetCurrentlySpecdGhostInstanceId(ps);
    // speccing =
    // auto mgr = GhostClipsMgr::Get(GetApp());
    // auto g = GhostClipsMgr::GetGhostFromInstanceId(mgr, speccing);
    // string wsid = g is null ? "" : LoginToWSID(g.GhostModel.GhostLogin);
    // SendEvent_TMGame_Record_Spectate(wsid);
    // lastSpectatedGhostInstanceId
    ExitSpectatingGhost();
    Call_Ghosts_SetStartTime(ps, -1);
    ps.UIManager.UIAll.UISequence = CGamePlaygroundUIConfig::EUISequence::Playing;
    ps.UIManager.UIAll.ForceSpectator = false;
    ps.UIManager.UIAll.SpectatorForceCameraType = 15;
    ps.UIManager.UIAll.Spectator_SetForcedTarget_Clear();
    ps.SpawnPlayer(cast<CSmScriptPlayer>(cast<CSmPlayer>(cp.Players[0]).ScriptAPI), 0, 0, GetDefaultMapSpawn(ps), ps.Now);
    // yield();
    // ps.SpawnPlayer(cast<CSmScriptPlayer>(cast<CSmPlayer>(cp.Players[0]).ScriptAPI), 0, 0, GetDefaultMapSpawn(ps), ps.Now);
    // ps.RespawnPlayer(cast<CSmScriptPlayer>(cast<CSmPlayer>(cp.Players[0]).ScriptAPI));
}


// From Titles/Trackmania/Scripts/Libs/Nadeo/TMGame/Modes/Map.Script.txt, Void LoadMap()
CGameScriptMapSpawn@ GetDefaultMapSpawn(CSmArenaRulesMode@ ps) {
    bool spawnIsMultilap = false;
    CGameScriptMapSpawn@ spawn;
    for (uint i = 0; i < ps.MapLandmarks.Length; i++) {
        auto lm = ps.MapLandmarks[i];
        bool isMultilap = lm.Tag == "StartFinish";
        if (!(lm.Tag == "Spawn" || isMultilap)) continue;
        if (isMultilap) {
            if (lm.PlayerSpawn !is null && lm.Waypoint !is null && lm.Waypoint.IsMultiLap) {
                spawnIsMultilap = true;
                @spawn = lm.PlayerSpawn;
            }
        } else if (spawn is null || spawnIsMultilap) {
            spawnIsMultilap = false;
            @spawn = lm.PlayerSpawn;
        }
    }
    return spawn;
}

uint UNLOCK_TIMER_AMOUNT = 0x2000000;

bool IsTimerUnlocked(CSmArenaRulesMode@ ps) {
    if (ps is null) return false;
    return ps.Now >= UNLOCK_TIMER_AMOUNT;
}

void UnlockPlaygroundTimer(CSmArenaRulesMode @ps) {
    if (IsTimerUnlocked(ps)) return;
    auto app = GetApp();
    // check a bunch of things that should be false only when in solo
    auto cp = cast<CSmArenaClient>(app.CurrentPlayground);
    if (ps is null || cp is null) return;
    if (app.Editor !is null || app.PlaygroundScript is null) return;
    auto ghostTime = ps.Now - Math::Max(0, lastSetStartTime);
    uint newNow = ps.Now + UNLOCK_TIMER_AMOUNT;
    Dev::SetOffset(cp, GetOffset(cp, "PredictionSmooth") + 0x14, newNow);
    if (int(ps.StartTime) >= 0) {
        // don't increase this more than once.
        if (ps.StartTime < UNLOCK_TIMER_AMOUNT) {
            ps.StartTime += UNLOCK_TIMER_AMOUNT;
        }
        // Call_Ghosts_SetStartTime(ps, newNow - ghostTime);
        setGhostStartTimeNextFrame = newNow - ghostTime;
        startnew(SetGhostStartTimeNextFrameAfterUnlock);
    }
}

bool IsPlayerDriving() {
    auto cp = cast<CSmArenaClient>(GetApp().CurrentPlayground);
    if (cp is null) return false;
    if (cp.GameTerminals.Length == 0) return false;
    auto gt = cp.GameTerminals[0];
    if (gt.UISequence_Current == SGamePlaygroundUIConfig::EUISequence::Finish) return true;
    if (gt.UISequence_Current != SGamePlaygroundUIConfig::EUISequence::Playing) return false;
    if (gt.GUIPlayer is null || gt.ControlledPlayer is null) return false;
    return gt.GUIPlayer.User.Id.Value == gt.ControlledPlayer.User.Id.Value;
}

int setGhostStartTimeNextFrame = 0;
void SetGhostStartTimeNextFrameAfterUnlock() {
    yield();
    Call_Ghosts_SetStartTime(cast<CSmArenaRulesMode>(GetApp().PlaygroundScript), setGhostStartTimeNextFrame);
    // trace('set ghosts start time to: ' + setGhostStartTimeNextFrame);
}


void CheckUnlockTimelinePrompt(uint ghostRaceTime) {
    if (S_SuppressUnlockTimelinePrompt) return;
    auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
    if (ps is null) return;
    if (IsTimerUnlocked(ps)) return;
    if (ghostRaceTime < 90000) return;
    if (ghostRaceTime < ps.Now + 30000) return;
    g_ShowUnlockTimerPrompt = true;
}


/** Called whenever a key is pressed on the keyboard. See the documentation for the [`VirtualKey` enum](https://openplanet.dev/docs/api/global/VirtualKey).
*/
UI::InputBlocking OnKeyPress(bool down, VirtualKey key) {
    // if (down && key == VirtualKey::Escape && IsSpectatingGhost()) {
    //     ExitSpectatingGhost();
    //     if (scrubberMgr !is null) scrubberMgr.ResetAll();
    //     // GetApp().Network.PlaygroundInterfaceScriptHandler.CloseInGameMenu(CGameScriptHandlerPlaygroundInterface::EInGameMenuResult::Resume);
    //     return UI::InputBlocking::Block;
    // }
    return UI::InputBlocking::DoNothing;
}

/** Called whenever the mouse wheel is scrolled. `x` and `y` are the scroll delta values.
*/
UI::InputBlocking OnMouseWheel(int x, int y) {
    pendingScroll = vec2(x, y);
    return UI::InputBlocking::DoNothing;
}

vec2 pendingScroll = vec2();

void RenderEarly() {
    pendingScroll = vec2();

    DrawUnlockTimelinePromptWindow();
}


void Loop_BeforeScripts() {
    // if app.BackToMainMenu() is called, it can crash the game if ghosts are paused. (Not always, but sometimes)
    // This happens in the game's main loop, but plugins call BackToMainMenu during render.
    // Check here whether an BackToMainMenu was called and if so, unpause.
    auto app = cast<CGameManiaPlanet>(GetApp());
    while (true) {
        if (scrubberMgr !is null && IsBackToMenuRequested(app)) {
            log_warn("Unpausing ghosts because IsBackToMenuRequested(app) == true");
            scrubberMgr.ResetAll();
            while (IsBackToMenuRequested(app)) yield();
        }
        yield();
    }
}

uint16 O_GAMECTNAPP_BACKTOMENUCALLED = GetOffset("CGameCtnApp", "Editor") - (0x7D8 - 0x7B4);

bool IsBackToMenuRequested(CGameManiaPlanet@ app) {
    // 0x7B4 is 1 after BackToMainMenu is called.
    // 0x7B8 is never 1; 0x7BC is 1 after it starts going back to menu.
    return Dev::GetOffsetUint32(app, O_GAMECTNAPP_BACKTOMENUCALLED) > 0;

    // auto ret = Dev::GetOffsetUint32(app, 0x7B8) > 0
    // || Dev::GetOffsetUint32(app, 0x7B4) > 0
    // || Dev::GetOffsetUint32(app, 0x7BC) > 0;
    // if (ret) {
    //     log_warn("0x7B4: " + Dev::GetOffsetUint32(app, 0x7B4));
    //     log_warn("0x7B8: " + Dev::GetOffsetUint32(app, 0x7B8));
    //     log_warn("0x7BC: " + Dev::GetOffsetUint32(app, 0x7BC));
    // }
    // return ret;
}


#if FALSE
const uint16 O_CTN_GHOST_ENT_RECORD_DATA = GetOffset("CGameCtnGhost", "Validate_ExtraTool_Info") + (0x2E0 - 0x220);

CSceneVehicleVis::EntRecordDelta@[]@ GetSamplesFromGhost(CGameCtnGhost@ ghost) {
    auto entRecordData = cast<CPlugEntRecordData>(Dev::GetOffsetNod(ghost, O_CTN_GHOST_ENT_RECORD_DATA));
    auto samplesAllPtr = Dev::GetOffsetUint64(ghost, O_CTN_GHOST_ENT_RECORD_DATA + 0x8);
    auto samplesAllBufLen = Dev::GetOffsetUint32(ghost, O_CTN_GHOST_ENT_RECORD_DATA + 0x10);
    auto samples1PtrAlt = ReadUint64PtrSafe(samplesAllPtr, 0);

    if (entRecordData is null) {
        NotifyWarning("Null ent record data");
        return {};
    }
    auto visSampleDataPtr = Dev::GetOffsetUint64(entRecordData, 0x40);
    while (visSampleDataPtr != 0 && Dev::ReadUInt8(visSampleDataPtr + 0x8) != 0x2) {
        trace("found samples of type: " + Dev::ReadUInt8(visSampleDataPtr + 0x8) + " at " + Text::FormatPointer(visSampleDataPtr));
        visSampleDataPtr = ReadUint64PtrSafe(visSampleDataPtr, 0);
    }
    if (visSampleDataPtr == 0 || Dev::ReadUInt8(visSampleDataPtr + 0x8) != 0x2) {
        NotifyWarning("Failed to find samples of type 0x2 (vehicle); next ptr: " + Text::FormatPointer(visSampleDataPtr));
        return {};
    }

    if (visSampleDataPtr + 0x8 != samples1PtrAlt) {
        NotifyWarning("Alt ptr: " + Text::FormatPointer(samples1PtrAlt) + "\nGot Ptr: " + Text::FormatPointer(visSampleDataPtr + 0x8));
    }

    // auto nextSamplePtr = ReadUint64PtrSafe(visSampleDataPtr, 0x18);
    auto nextSamplePtr = ReadUint64PtrSafe(samples1PtrAlt, 0x10);

    CSceneVehicleVis::EntRecordDelta@[] data;

    while (nextSamplePtr > 0) {
        auto time = Dev::ReadUInt32(nextSamplePtr + 0x8);
        auto dataPtr = ReadUint64PtrSafe(nextSamplePtr, 0x10);
        auto dataLen = Dev::ReadUInt32(nextSamplePtr + 0x18);
        data.InsertLast(CSceneVehicleVis::EntRecordDelta(time, dataPtr, dataLen));
        yield();
        nextSamplePtr = ReadUint64PtrSafe(nextSamplePtr, 0);
    }

    return data;
}

uint64 ReadUint64PtrSafe(uint64 ptr, uint16 offset) {
    if (ptr == 0) { trace('ptr == 0'); return 0; }
    if (ptr & 0x7 != 0) { trace('ptr & 0x7 != 0'); return 0; }
    if (ptr <= 0xFFFFFFFF) { trace('ptr <= 0xFFFFFFFF'); return 0; }
    if (ptr > 0xF0F0FFFFFFFF) { trace('ptr > 0xF0F0FFFFFFFF'); return 0; }
    return Dev::ReadUInt64(ptr + offset);
}

namespace CSceneVehicleVis {
    // conveniently the same format as in gbx files
    class EntRecordDelta {
        protected uint64 ptr;
        protected uint len;
        uint time;

        EntRecordDelta(uint time, uint64 ptr, uint len) {
            this.ptr = ptr;
            this.len = len;
            this.time = time;
            ReadFromPtr();
            trace('Instantiated EntRecordDelta @ ' + Text::FormatPointer(ptr) + ' // time: ' + time + ' // pos: ' + position.ToString());
        }

        vec3 position;
        quat rotation;
        float speed;
        vec3 velocity;

        float gas, brake;

        protected void ReadFromPtr() {
            // read pos, speed, rotation, velocity
            Seek(47);
            position = ReadVec3();
            auto angle = ReadUInt16ToFloat(Math::PI, 0xFFFF);
            auto axisHeading = ReadInt16ToFloat(Math::PI, 0x7FFF);
            auto axisPitch = ReadInt16ToFloat(Math::PI / 2., 0x7FFF);
            speed = Math::Exp(ReadInt16ToFloat(1., 1000));
            auto velHeading = ReadInt8ToFloat(Math::PI, 0x7F);
            auto velPitch = ReadInt8ToFloat(Math::PI / 2., 0x7F);
            auto axis = vec3(
                Math::Sin(angle) * Math::Cos(axisPitch) * Math::Cos(axisHeading),
                Math::Sin(angle) * Math::Cos(axisPitch) * Math::Sin(axisHeading),
                Math::Sin(angle) * Math::Sin(axisPitch)
            );
            rotation = quat(axis, Math::Cos(angle));
            velocity = vec3(
                Math::Cos(velPitch) * Math::Cos(velHeading),
                Math::Cos(velPitch) * Math::Sin(velHeading),
                Math::Sin(velPitch)
            ) * speed;

            // read braking and gas
            Seek(15);
            gas = ReadUInt8ToFloat(1.0, 255);
            Seek(18);
            brake = ReadUInt8ToFloat(1.0, 255);
            gas += brake;
        }

        protected uint currOffset = 0;
        void Seek(uint offset) {
            // should only be 107 long
            if (offset >= 120) throw('offset too large');
            currOffset = offset;
        }

        vec3 ReadVec3() {
            auto v = Dev::ReadVec3(ptr + currOffset);
            currOffset += 0xC;
            return v;
        }

        float ReadUInt16ToFloat(float coef, int divisor) {
            auto v = Dev::ReadUInt16(ptr + currOffset);
            currOffset += 0x2;
            return float(v) * coef / float(divisor);
        }

        float ReadInt16ToFloat(float coef, int divisor) {
            auto v = Dev::ReadInt16(ptr + currOffset);
            currOffset += 0x2;
            return float(v) * coef / float(divisor);
        }

        float ReadInt8ToFloat(float coef, int divisor) {
            auto v = Dev::ReadInt8(ptr + currOffset);
            currOffset += 0x1;
            return float(v) * coef / float(divisor);
        }

        float ReadUInt8ToFloat(float coef, int divisor) {
            auto v = Dev::ReadUInt8(ptr + currOffset);
            currOffset += 0x1;
            return float(v) * coef / float(divisor);
        }
    }
}





void RunGhostTest() {
    auto app = GetApp();
    if (app.RootMap !is null && app.RootMap.ModPackDesc !is null) {
        Fids::Preload(app.RootMap.ModPackDesc.Fid);
    }

    sleep(250);
    while (app.PlaygroundScript is null) yield();
    while (app.PlaygroundScript !is null && Ghosts_PP::GetCurrentGhosts(app) is null) yield();
    while (app.PlaygroundScript !is null && Ghosts_PP::GetCurrentGhosts(app).Length == 0) yield();
    if (app.PlaygroundScript !is null) {
        auto ghosts = Ghosts_PP::GetCurrentGhosts(app);
        auto bestGhost = ghosts[0];
        for (uint i = 0; i < ghosts.Length; i++) {
            if (bestGhost.RaceTime > ghosts[i].RaceTime) {
                @bestGhost = ghosts[i];
            }
        }
        array<CSceneVehicleVis::EntRecordDelta@>@ entDeltas = GetSamplesFromGhost(bestGhost);
        print("Got deltas of length: " + entDeltas.Length);
        while (app.PlaygroundScript !is null) {
            // trace('drawing path');
            nvg_DrawGhostPath(entDeltas);
            // nvg_DrawLetterbox(0.5);
            yield();
        }
    }
}


void nvg_DrawGhostPath(array<CSceneVehicleVis::EntRecordDelta@>@ samples) {
    if (samples.Length == 0) return;
    nvg::Reset();
    nvg::BeginPath();
    nvg::StrokeWidth(3.0);
    nvg::StrokeColor(vec4(1));
    nvgMoveToWorldPos(samples[0].position);
    for (uint i = 0; i < samples.Length; i++) {
        nvgToWorldPos(samples[i].position, samples[i].brake > 0 ? vec4(1, .5, .5, 1) : vec4(.2, 1, .2, 1));
    }
}



bool nvgWorldPosLastVisible = false;
vec3 nvgLastWorldPos = vec3();

void nvgWorldPosReset() {
    nvgWorldPosLastVisible = false;
}

void nvgToWorldPos(vec3 &in pos, vec4 &in col = vec4(1)) {
    nvgLastWorldPos = pos;
    auto uv = Camera::ToScreen(pos);
    if (uv.z > 0) {
        nvgWorldPosLastVisible = false;
        return;
    }
    if (nvgWorldPosLastVisible)
        nvg::LineTo(uv.xy);
    else
        nvg::MoveTo(uv.xy);
    nvgWorldPosLastVisible = true;
    nvg::StrokeColor(col);
    nvg::Stroke();
    nvg::ClosePath();
    nvg::BeginPath();
    nvg::MoveTo(uv.xy);
}

void nvgMoveToWorldPos(vec3 pos) {
    nvgLastWorldPos = pos;
    auto uv = Camera::ToScreen(pos);
    if (uv.z > 0) {
        nvgWorldPosLastVisible = false;
        return;
    }
    nvg::MoveTo(uv.xy);
    nvgWorldPosLastVisible = true;
}
#endif


#if DEV
string UiSequenceName(int seq) {
    // CGamePlaygroundUIConfig::EUISequence declaration order
    if (seq == 0) return "None";
    if (seq == 1) return "Playing";
    if (seq == 2) return "Intro";
    if (seq == 3) return "Outro";
    if (seq == 4) return "Podium";
    if (seq == 5) return "CustomMTClip";
    if (seq == 6) return "EndRound";
    if (seq == 7) return "PlayersPresentation";
    if (seq == 8) return "UIInteraction";
    if (seq == 9) return "RollingBackgroundIntro";
    if (seq == 10) return "CustomMTClip_WithUIInteraction";
    if (seq == 11) return "Finish";
    return "seq_" + seq;
}

Json::Value@ BuildWatchDebugState() {
    auto o = Json::Object();
    auto app = GetApp();
    auto ps = cast<CSmArenaRulesMode>(app.PlaygroundScript);
    o["hasPlaygroundScript"] = ps !is null;
    o["isSpectating"] = IsSpectatingGhost();
    o["watchLoopActive"] = g_SaveGhostTab !is null && g_SaveGhostTab.watchLoopActive;
    o["lastSpectatedGhostRaceTime"] = lastSpectatedGhostRaceTime;
    o["lastLoadedGhostRaceTime"] = lastLoadedGhostRaceTime;
    o["lastSetStartTime"] = lastSetStartTime;
    o["lastGhostsStartOrSpawnTime"] = lastGhostsStartOrSpawnTime;
    o["mostRecentGhostTimeMax"] = MostRecentGhostTimeMax();
    o["lastSpectatedGhostInstanceId"] = Text::Format("#%08x", lastSpectatedGhostInstanceId.Value);
    o["blockAllSetTimeNow"] = g_BlockAllGhostsSetTimeNow;
    o["blockNextSetTimeAny"] = g_BlockNextGhostsSetTimeAny;
    o["allowWindowActive"] = Time::Now <= allowSetStartTimeNow_BeforeEq;
    o["allowWindowMs"] = int(allowSetStartTimeNow_BeforeEq) - int(Time::Now);
    o["timerUnlocked"] = IsTimerUnlocked(ps);
    if (ps !is null && ps.UIManager !is null && ps.UIManager.UIAll !is null) {
        o["now"] = int(ps.Now);
        o["psStartTime"] = int(ps.StartTime);
        o["forceSpectator"] = ps.UIManager.UIAll.ForceSpectator;
        int seq = int(ps.UIManager.UIAll.UISequence);
        o["uiSequence"] = seq;
        o["uiSequenceName"] = UiSequenceName(seq);
        int deadline = int(lastSpectatedGhostRaceTime) + lastSetStartTime + 50;
        o["loopDeadline"] = deadline;
        o["loopWaitRemaining"] = deadline - int(ps.Now);
        o["ghostPlayTime"] = int(ps.Now) - lastSetStartTime;
        o["specInstanceId"] = Text::Format("#%08x", GetCurrentlySpecdGhostInstanceId(ps));
    }
    if (scrubberMgr !is null) {
        o["scrubberMode"] = int(scrubberMgr.mode);
        o["isPaused"] = scrubberMgr.IsPaused;
        o["isStdPlayback"] = scrubberMgr.IsStdPlayback;
        o["isScrubbing"] = scrubberMgr.isScrubbing;
        o["pauseAt"] = scrubberMgr.pauseAt;
        o["playbackSpeed"] = scrubberMgr.playbackSpeed;
        o["unpausedFlag"] = scrubberMgr.unpausedFlag;
    } else {
        o["scrubberNull"] = true;
    }
    auto mgr = GhostClipsMgr::Get(app);
    if (mgr !is null) {
        o["ghostCount"] = mgr.Ghosts.Length;
        auto ghosts = Json::Array();
        uint n = mgr.Ghosts.Length;
        if (n > 16) n = 16;
        for (uint i = 0; i < n; i++) {
            auto g = mgr.Ghosts[i].GhostModel;
            auto gj = Json::Object();
            gj["ix"] = i;
            gj["nickname"] = string(g.GhostNickname);
            gj["raceTime"] = int(g.RaceTime);
            ghosts.Add(gj);
        }
        o["ghosts"] = ghosts;
        auto mainClip = GhostClipsMgr::GetMainClipPlayer(mgr);
        if (mainClip !is null) {
            float clipCurr = ClipPlayer_GetCurrSeconds(mainClip);
            float clipCurr2 = ClipPlayer_GetCurrSeconds2(mainClip);
            float clipCurr3 = ClipPlayer_GetCurrSeconds3(mainClip);
            uint clipStart = ClipPlayer_GetStartTime(mainClip);
            o["clipCurr"] = clipCurr;
            o["clipCurr2"] = clipCurr2;
            o["clipCurr3"] = clipCurr3;
            o["clipTotal"] = ClipPlayer_GetTotalTime(mainClip);
            o["clipPaused"] = ClipPlayer_GetTotalTime(mainClip) < 0.0;
            o["clipStart"] = clipStart;
            o["clipFrameDeltaMs"] = ClipPlayer_GetFrameDelta(mainClip) * 1000.0;
            o["clipDoDeltaAdvance"] = Dev::GetOffsetUint32(mainClip, O_GHOSTCLIPPLAYER_DO_DELTA_ADVANCE);
            o["clipAtEnd"] = ClipPlayer_GetTotalTime(mainClip) > 0.0
                && clipCurr + 0.05 >= ClipPlayer_GetTotalTime(mainClip);
            int playMs = ps !is null ? int(ps.Now) - lastSetStartTime : 0;
            int clipMs = int(clipCurr * 1000.0);
            o["startDeltaMs"] = lastSetStartTime - int(clipStart);
            o["playVsClipMs"] = playMs - clipMs;
            o["clip12Ms"] = int((clipCurr - clipCurr2) * 1000.0);
            o["clip13Ms"] = int((clipCurr - clipCurr3) * 1000.0);
            if (scrubberMgr !is null) {
                o["pauseVsPlayMs"] = int(scrubberMgr.pauseAt) - playMs;
                o["pauseVsClipMs"] = int(scrubberMgr.pauseAt) - clipMs;
            }
        }
    }
    return o;
}
#endif

// Adapted from Archivist

const uint PORT = 29907;
const string HOSTNAME = "127.0.0.1";

const string HTTP_BASE_URL = "http://" + HOSTNAME + ":" + PORT + "/";

/* Main server logic */

HttpServer@ server = null;

// Start the http server. Idempotent.
void StartHttpServer() {
    if (server !is null) return;
    @server = HttpServer(HOSTNAME, PORT);
    @server.RequestHandler = RouteRequests;
    server.StartServer();
}

/* Request handler -- saving ghosts */

HttpResponse@ RouteRequests(const string &in type, const string &in route, dictionary@ headers, MemoryBuffer@ body) {
    log_trace("Route: " + route);
    if (body is null) @body = MemoryBuffer();
    log_trace("Data length: " + body.GetSize());
    if (route.StartsWith('/save_ghost/')) return HandleGhostUpload(type, route, headers, body);
    if (route.StartsWith('/get_ghost/')) return HandleGetGhost(type, route, headers, body);
#if DEV
    if (route.StartsWith('/dev/parse_replay/')) return HandleDevParseReplay(type, route, headers, body);
#endif
    log_trace("Did not find route.");
    return _404_Response;
}

HttpResponse@ HandleGetGhost(const string &in type, const string &in route, dictionary@ headers, MemoryBuffer@ body) {
    if (type != "GET") return HttpResponse(405, "Must be a GET request.");
    if (!route.StartsWith("/get_ghost/")) return _404_Response;
    try {
        auto key = route.Replace("/get_ghost/", "");
        log_trace('loading ghost: ' + key);
        if (!Cache::Ghosts.Exists(key)) return _404_Response;
        auto buf = Cache::ReadGhost(key);
        log_trace('got buf: ' + buf.GetSize());
        return HttpResponse(200, buf);
    } catch {
        log_warn("Exception in HandleGetGhost: " + getExceptionInfo());
    }
    return HttpResponse(500);
}

// todo
HttpResponse@ HandleGhostUpload(const string &in type, const string &in route, dictionary@ headers, MemoryBuffer@ body) {
    if (type != "POST" && type != "GET") return HttpResponse(405, "Must be a POST or GET request.");
    if (!route.ToLower().EndsWith(".ghost.gbx")) {
        return _404_Response;
    }
    uint suffix = 0;

    auto lastSlash = route.LastIndexOf("/");
    if (lastSlash == -1) {
        return HttpResponse(400, "Bad path: " + route);
    }
    auto filename = Net::UrlDecode(route.SubStr(lastSlash + 1));

    auto fullPath = Cache::GetGhostFilename(filename);
    while (IO::FileExists(fullPath)) {
        suffix++;
        if (suffix >= 100) throw("More than 100 replays with the same filename...");
    }
    string folderPath = GetFolderPath(fullPath);

    if (type == "GET") {
        try {
            IO::File gfile(fullPath, IO::FileMode::Read);
            return HttpResponse(200, gfile.ReadToEnd());
        } catch {
            return HttpResponse(500, "Exception reading ghost: " + getExceptionInfo());
        }
    }

    if (S_ShowSaveNotifications) {
        Notify("Saving ghost to: " + fullPath);
    }
    if (!IO::FolderExists(folderPath)) {
        IO::CreateFolder(folderPath, true);
    }
    Cache::SaveGhostFile(filename, body);
    // IO::File ghostFile(fullPath, IO::FileMode::Write);
    // ghostFile.Write(body);
    // ghostFile.Close();
    return HttpResponse(200, fullPath);
}


string ReplayPathWithSuffix(const string &in route, uint suffixCount) {
    string path = route;
    if (!path.StartsWith("/")) path = "/" + path;
    path = IO::FromUserGameFolder("Replays" + path);
    if (suffixCount > 0) {
        path += "_" + Text::Format("%02d", suffixCount);
    }
    return path;
}

// Note: must use `/` for final path delimeter.
string GetFolderPath(const string &in path) {
    auto parts = path.Split("/");
    if (parts.Length < 2) throw("Bad path for getting folder: " + path);
    parts.RemoveLast();
    return Text::Join(parts, "/");
}


/* Main server class */


enum ServerState {
    NotStarted,
    Running,
    Shutdown,
    Error
}

class HttpResponse {
    int status = 405;
    string _body;
    MemoryBuffer@ _buf;
    dictionary headers;

    string body {
        get { return _body; }
    }

    // yep works
    void set_body(const string &in value) {
        _body = value;
        headers['Content-Length'] = tostring(value.Length);
    }

    HttpResponse() {
        InitHeaders(0);
    }
    HttpResponse(int status, const string &in body = "") {
        InitHeaders(body.Length);
        this.status = status;
        this.body = body;
    }
    HttpResponse(int status, MemoryBuffer@ buf) {
        buf.Seek(0);
        InitHeaders(buf.GetSize(), "application/octet-stream");
        this.status = status;
        @this._buf = buf;
    }

    protected void InitHeaders(uint contentLength, const string &in contentType = "text/plain") {
        headers['Content-Length'] = tostring(contentLength);
        headers['Content-Type'] = contentType;
        headers['Server'] = "AngelScript HttpServer " + Meta::ExecutingPlugin().Version;
        headers['Connection'] = "close";
    }

    const string StatusMsgText() {
        switch (status) {
            case 200: return "OK";
            case 404: return "Not Found";
            case 405: return "Method Not Allowed";
            case 500: return "Internal Server Error";
        }
        if (status < 300) return "OK?";
        if (status < 400) return "Redirect?";
        if (status < 500) return "Request Error?";
        return "Server Error?";
    }
}

// Returns status
funcdef HttpResponse@ ReqHandlerFunc(const string &in type, const string &in route, dictionary@ headers, MemoryBuffer@ body);

/* An http server. Call `.StartServer()` to start listening. Default port is 29805 and default host is localhost. */
class HttpServer {
    // 29805 = 0x746d = 'tm'
    uint16 port = 29805;
    string host = "localhost";
    protected ServerState state = ServerState::NotStarted;

    HttpServer() {}
    HttpServer(uint16 port) {
        this.port = port;
    }
    HttpServer(const string &in hostname) {
        this.host = hostname;
    }
    HttpServer(const string &in hostname, uint16 port) {
        this.port = port;
        this.host = hostname;
    }

    protected Net::Socket@ socket = null;
    ReqHandlerFunc@ RequestHandler = null;

    void Shutdown() {
        state = ServerState::Shutdown;
        try {
            socket.Close();
        } catch {}
        log_info("Server shut down.");
    }

    void StartServer() {
        if (RequestHandler is null) {
            throw("Must set .RequestHandler before starting server!");
        }
        if (state != ServerState::NotStarted) {
            throw("Cannot start HTTP server twice.");
        }
        @socket = Net::Socket();
        log_info("Starting server: " + host + ":" + port);
        if (!socket.Listen(host, port)) {
            SetError("failed to start listening");
            return;
        }
        state = ServerState::Running;
        log_info("Server running.");
        startnew(CoroutineFunc(this.AcceptConnections));
    }

    protected void SetError(const string &in errMsg) {
        log_warn('HttpServer terminated with error: ' + errMsg);
        state = ServerState::Error;
        try {
            socket.Close();
        } catch {};
        @socket = null;
    }

    protected void AcceptConnections() {
        while (state == ServerState::Running) {
            yield();
            auto client = socket.Accept();
            if (client is null) continue;
            log_info("Accepted new client // Remote: " + client.GetRemoteIP());
            startnew(CoroutineFuncUserdata(this.RunClient), client);
        }
    }

    protected void RunClient(ref@ clientRef) {
        auto client = cast<Net::Socket>(clientRef);
        if (client is null) return;
        uint clientStarted = Time::Now;
        while (Time::Now - clientStarted < 10000 && client.Available() == 0) yield();
        if (client.Available() == 0) {
            log_info("Timing out client: " + client.GetRemoteIP());
            client.Close();
            return;
        }
        RunRequest(client);
        log_trace("Closing client.");
        client.Close();
    }

    protected void RunRequest(Net::Socket@ client) {
        string reqLine;
        if (!client.ReadLine(reqLine)) {
            log_warn("RunRequest: could not read first line!");
            return;
        }
        reqLine = reqLine.Trim();
        auto reqParts = reqLine.Split(" ", 3);
        log_trace("RunRequest got first line: " + reqLine + " (parts: " + reqParts.Length + ")");
        auto headers = ParseHeaders(client);
        log_trace("Got " + headers.GetSize() + " headers.");
        // auto headerKeys = headers.GetKeys();
        auto reqType = reqParts[0];
        auto reqRoute = reqParts[1];
        auto httpVersion = reqParts[2];
        if (!httpVersion.StartsWith("HTTP/1.")) {
            log_warn("Unsupported HTTP version: " + httpVersion);
            return;
        }
        MemoryBuffer@ buf;
        if (headers.Exists('Content-Length')) {
            auto len = Text::ParseInt(string(headers['Content-Length']));
            // data = client.ReadRaw(len);
            @buf = client.ReadBuffer(len);
        }
        if (client.Available() > 0) {
            log_warn("After reading headers and body there are " + client.Available() + " bytes remaining!");
        }
        HttpResponse@ resp = HttpResponse();
        try {
            @resp = RequestHandler(reqType, reqRoute, headers, buf);
        } catch {
            log_error("Exception in RequestHandler: " + getExceptionInfo());
            resp.status = 500;
            resp.body = "Exception: " + getExceptionInfo();
        }
        string respHdrsStr = FormatHeaders(resp.headers);
        string fullResponse = httpVersion + " " + resp.status + " " + resp.StatusMsgText() + "\r\n" + respHdrsStr;
        fullResponse += "\r\n\r\n" + resp.body;
        auto respBuf = MemoryBuffer();
        respBuf.Write(fullResponse);
        log_debug("Response: " + fullResponse);
        if (resp._buf !is null) {
            resp._buf.Seek(0);
            respBuf.WriteFromBuffer(resp._buf, resp._buf.GetSize());
        }
        // need to use WriteRaw b/c otherwise strings are length prefixed
        // client.WriteRaw(fullResponse);
        respBuf.Seek(0);
        client.Write(respBuf, respBuf.GetSize());
        log_info("["+Time::Stamp + " | " + client.GetRemoteIP()+"] " + reqType + " " + reqRoute + " " + resp.status);
        log_trace("Completed request.");
    }

    protected dictionary@ ParseHeaders(Net::Socket@ client) {
        dictionary headers;
        string nextLine;
        while (true) {
            while (client.Available() == 0) yield();
            client.ReadLine(nextLine);
            nextLine = nextLine.Trim();
            if (nextLine.Length > 0) {
                AddHeader(headers, nextLine);
            } else break;
        }
        return headers;
    }

    protected void AddHeader(dictionary@ d, const string &in line) {
        auto parts = line.Split(":", 2);
        if (parts.Length < 2) {
            log_warn("Header line failed to parse: " + line + " // " + parts[0]);
        } else {
            d[parts[0]] = parts[1];
            if (parts[0].ToLower().Contains("authorization")) {
                parts[1] = "<auth omitted>";
            }
            log_trace("Parsed header line: " + parts[0] + ": " + parts[1]);
        }
    }
}


string FormatHeaders(dictionary@ headers) {
    auto keys = headers.GetKeys();
    for (uint i = 0; i < keys.Length; i++) {
        if (keys[i].ToLower().Contains("authorization")) {
            keys[i] += ": <auth omitted>";
        } else {
            keys[i] += ": " + string(headers[keys[i]]);
        }
    }
    return Text::Join(keys, "\r\n");
}


HttpResponse@ _404_Response = HttpResponse(404, "Not found");


void SetupIntercepts() {
    Dev::InterceptProc("CSmArenaRulesMode", "Ghosts_SetStartTime", _Ghosts_SetStartTime);
    Dev::InterceptProc("CSmArenaRulesMode", "SpawnPlayer", _SpawnPlayer);
    Dev::InterceptProc("CSmArenaRulesMode", "RespawnPlayer", _RespawnPlayer);
    Dev::InterceptProc("CGameGhostMgrScript", "Ghost_Add", _Ghost_Add);
    Dev::InterceptProc("CGameGhostMgrScript", "Ghost_AddWaypointSynced", _Ghost_AddWaypointSynced);
    Dev::InterceptProc("CGameGhostMgrScript", "Ghost_Remove", _Ghost_Remove);
    Dev::InterceptProc("CGameGhostMgrScript", "Ghost_RemoveAll", _Ghost_RemoveAll);
    Dev::InterceptProc("CGamePlaygroundUIConfig", "Spectator_SetForcedTarget_Ghost", _Spectator_SetForcedTarget_Ghost);
    // not a proc
    // Dev::InterceptProc("CGamePlaygroundUIConfig", "Spectator_SetForcedTarget_Clear", _Spectator_SetForcedTarget_Clear);
    Dev::InterceptProc("CGameScriptHandlerPlaygroundInterface", "CloseInGameMenu", _CGSHPI_CloseInGameMenu);
    // cannot intercept as not proc
    // Dev::InterceptProc("CGameManiaPlanet", "BackToMainMenu", _BackToMainMenu);
    // Dev::InterceptProc("CTrackMania", "BackToMainMenu", _BackToMainMenu_TM);
}

bool g_BlockNextSpawnPlayer;
uint lastSpawnTime;
int lastGhostsStartOrSpawnTime;
bool _SpawnPlayer(CMwStack &in stack, CMwNod@ nod) {
    auto pg = cast<CSmArenaRulesMode>(nod);
    if (pg !is null) {
        // todo, use start time instead
        lastSpawnTime = pg.Now;
        lastGhostsStartOrSpawnTime = lastSpawnTime;
    }
    if (g_BlockNextSpawnPlayer) {
        log_warn("Blocking spawn player");
        g_BlockNextSpawnPlayer = false;
        return false;
    }
    log_warn("SpawnPlayer: resetting scrubber state");
    if (scrubberMgr !is null) scrubberMgr.ResetAll();
    startnew(CoroutineFunc(scrubberMgr.ResetAll));
    startnew(SetGhostStartTimeToMatchPlayer);
    return true;
}

void SetGhostStartTimeToMatchPlayer() {
    auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
    auto cp = cast<CSmArenaClient>(GetApp().CurrentPlayground);
    if (ps is null || cp is null || cp.Players.Length == 0) return;
    auto p = cast<CSmPlayer>(cp.Players[0]);
    if (p is null) return;
    // dev_trace("SetGhostStartTimeToMatchPlayer");
    Call_Ghosts_SetStartTime(ps, -1);
}

bool _RespawnPlayer(CMwStack &in stack) {
    log_warn("RespawnPlayer: resetting scrubber state");
    if (scrubberMgr !is null) scrubberMgr.ResetAll();
    return true;
}
bool _CGSHPI_CloseInGameMenu(CMwStack &in stack) {
    auto result = CGameScriptHandlerPlaygroundInterface::EInGameMenuResult(stack.CurrentEnum(0));
    bool isExiting = result == CGameScriptHandlerPlaygroundInterface::EInGameMenuResult::Quit;
    // having ghosts in the paused state can crash the game when exiting a map
    if (isExiting && scrubberMgr !is null && !scrubberMgr.unpausedFlag) {
        scrubberMgr.ResetAll();
        log_trace("Reset paused scrubber due to exit map");
        // startnew(CoroutineFunc(scrubberMgr.DoPause));
    }
    return true;
}

uint lastLoadedGhostRaceTime = 0;
bool ghostAddSkipIntercept = false;
bool _Ghost_Add(CMwStack &in stack, CMwNod@ nod) {
    if (ghostAddSkipIntercept) return true;
    auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
    if (ps is null || ps.Now < 1000) return true;

    // having ghosts in the paused state can crash the game when loading ghosts
    // ! sometimes a null ptr exception is thrown here
    if (scrubberMgr !is null && !scrubberMgr.unpausedFlag) {
        scrubberMgr.DoUnpause();
        log_trace("Starting DoPause soon b/c adding ghost");
        startnew(CoroutineFunc(scrubberMgr.DoPause));
    }

    if (ps !is null) {
        // auto gm = cast<CGameGhostMgrScript>(nod);
        auto ghost = cast<CGameGhostScript>(stack.CurrentNod(1));
        if (ghost !is null) {
            Cache::CheckForNameToAddSoon(ghost.Nickname, ghost.Result.Time);
            lastLoadedGhostRaceTime = ghost.Result.Time;

            // todo: if doing PB detection in future, we cannot test the ghost name. We should instead use the name of the ghost in clip[0] which is always pb if it's loaded/shown.
            // auto ctnGhost = GetCtnGhost(ghost);
            // if (ctnGhost !is null && !ctnGhost.GhostNickname.StartsWith("$")) {
            //     // trace('ctnGhost not null');
            //     // Update_ML_SetGhostLoaded(LoginToWSID(ctnGhost.GhostLogin));
            // } else {
            //     // trace('ctnGhost null');
            // }
        }
    }
    startnew(Update_ML_SyncAll);

    return true;
}

bool _Ghost_AddWaypointSynced(CMwStack &in stack) {
    if (scrubberMgr !is null && !scrubberMgr.unpausedFlag) {
        scrubberMgr.DoUnpause();
        log_trace("Starting DoPause soon b/c _Ghost_AddWaypointSynced");
        startnew(CoroutineFunc(scrubberMgr.DoPause));
    }
    return true;
}

uint allowSetStartTimeNow_BeforeEq = 0;

bool _Ghost_Remove(CMwStack &in stack) {
    // having ghosts in the paused state can crash the game when removing a ghost
    if (scrubberMgr !is null && !scrubberMgr.unpausedFlag) {
        scrubberMgr.DoUnpause();
        log_trace("Starting DoPause soon b/c _Ghost_Remove");
        startnew(CoroutineFunc(scrubberMgr.DoPause));
    }
    startnew(Update_ML_SyncAll);
    allowSetStartTimeNow_BeforeEq = Time::Now + 100;
    return true;
}

bool _Ghost_RemoveAll(CMwStack &in stack) {
    // having ghosts in the paused state can crash the game when removing a ghost
    if (scrubberMgr !is null && !scrubberMgr.unpausedFlag) {
        scrubberMgr.DoUnpause();
        log_trace("Starting DoPause soon b/c _Ghost_RemoveAll");
        startnew(CoroutineFunc(scrubberMgr.DoPause));
    }
    return true;
}

bool g_BlockNextGhostsSetTimeReset;
bool g_BlockNextGhostsSetTimeAny;
bool g_BlockAllGhostsSetTimeNow = true;
bool g_AllowNextForceGhostDespiteNowBlock = true;
uint lastBlockedSetStartTimeNow = 1;
int lastSetStartTime = 5000;
bool _Ghosts_SetStartTime(CMwStack &in stack, CMwNod@ nod) {
    auto ghostStartTime = stack.CurrentInt(0);
    // log_debug("_Ghosts_SetStartTime: " + ghostStartTime);
    // if (false && g_BlockNextGhostsSetTimeReset && int(ghostStartTime) < 0) {
    //     warn("blocking ghost SetStartTime reset");
    //     g_BlockNextGhostsSetTimeReset = false;
    //     return false;
    // }

    auto ps = cast<CSmArenaRulesMode>(nod);

    if (g_BlockAllGhostsSetTimeNow && IsSpectatingGhost() && Time::Now > allowSetStartTimeNow_BeforeEq) {
        bool isNearlyNow = ghostStartTime == int(ps.Now) - 1;
        if (ghostStartTime == int(ps.Now) || isNearlyNow) {
            warn("blocking ghost SetStartTime Now" + (isNearlyNow ? "-1" : ""));
            lastBlockedSetStartTimeNow = Time::Now;
            return false;
        } else {
            dev_trace("ghost SetStartTime not Now: " + ghostStartTime + " / " + ps.Now);
        }
    }

    if (g_BlockNextGhostsSetTimeAny && Time::Now > allowSetStartTimeNow_BeforeEq) {
        warn("blocking ghost SetStartTime any: " + ghostStartTime);
        g_BlockNextGhostsSetTimeAny = false;
        return false;
    }

    lastSetStartTime = ghostStartTime;
    // lastGhostsStartOrSpawnTime = Math::Max(lastGhostsStartOrSpawnTime, ghostStartTime);
    lastGhostsStartOrSpawnTime = ghostStartTime;
    return true;
}

void Call_Ghosts_SetStartTime(CSmArenaRulesMode@ ps, int startTime) {
    g_BlockAllGhostsSetTimeNow = false;
    if (ps is null) return;
    ps.Ghosts_SetStartTime(startTime);
    // log_debug("ghosts call set start time: " + startTime);
    g_BlockAllGhostsSetTimeNow = true;
}

MwId lastSpectatedGhostInstanceId = MwId(uint(-1));
uint lastSpectatedGhostRaceTime = 0;

bool _Spectator_SetForcedTarget_Ghost(CMwStack &in stack, CMwNod@ nod) {
    bool blockAfterBlockedSetStartTime = lastBlockedSetStartTimeNow + 25 >= Time::Now
        && IsSpectatingGhost();
#if DEV
#else
    if (blockAfterBlockedSetStartTime) {
        // if we just blocked a set start time, don't let the mode change target ghost
        log_trace("blocking SetForcedTarget_Ghost due to blocked SetStartTime Now");
        return false;
    }
#endif


    auto ghostInstId = stack.CurrentId(0);
    if (lastSpectatedGhostInstanceId.Value == ghostInstId.Value) {
        dev_trace("SetForcedTarget_Ghost called for same ghost instance id; ignoring but applying last SpectatorForceCameraType");
        auto uiAll = cast<CGamePlaygroundUIConfig>(nod);
        if (uiAll !is null) uiAll.SpectatorForceCameraType = lastSetForcedCamera;
    }

    auto mgr = GhostClipsMgr::Get(GetApp());
    auto ghost = mgr is null ? null : GhostClipsMgr::GetGhostFromInstanceId(mgr, ghostInstId.Value);

    if (ghost !is null) {
        log_trace('SetForcedTarget_Ghost: ' + (ghost is null ? "null" : string(ghost.GhostModel.GhostNickname)) + " / InstanceId: " + Text::Format("#%08x", lastSpectatedGhostInstanceId.Value) + " / RaceTime: " + lastSpectatedGhostRaceTime);
    } else {
        log_info("SetForcedTarget_Ghost called for a ghost that does not exist; inst id: " + Text::Format("#%08x", ghostInstId.Value));
    }

#if DEV
    // if we just blocked a set start time, don't let the mode change target ghost
    if (blockAfterBlockedSetStartTime) {
        log_trace("[DEV] Blocking set forced target ghost due to blocked set start time now");
        return false;
    }
#endif

    // if (lastBlockedSetStartTimeNow == Time::Now && !g_AllowNextForceGhostDespiteNowBlock) {
    //     warn("Blocking set forced target ghost due to blocked set start time now");
    //     return false;
    // }
    g_AllowNextForceGhostDespiteNowBlock = false;

    lastSpectatedGhostInstanceId = ghostInstId;
    lastSpectatedGhostRaceTime = (ghost is null) ? 0 : ghost.GhostModel.RaceTime;
    g_SaveGhostTab.StartWatchGhostsLoopLoop();
    if (lastSpectatedGhostRaceTime > 0) {
        CheckUnlockTimelinePrompt(lastSpectatedGhostRaceTime);
    }

    return true;
}

bool g_BlockNextClearForcedTarget;
bool _Spectator_SetForcedTarget_Clear(CMwStack &in stack) {
    if (g_BlockNextClearForcedTarget) {
        warn("Blocking clear forced target");
        g_BlockNextClearForcedTarget = false;
        return false;
    }
    // warn("SetForcedTarget_Clear");
    return true;

}


// update values set by intercepts
void SetCurrentGhostValues() {
    auto app = cast<CTrackMania>(GetApp());
    auto ps = cast<CSmArenaRulesMode>(app.PlaygroundScript);
    // auto cp = cast<CSmArenaClient>(app.CurrentPlayground);
    if (ps is null) return;
    // if (!ps.UIManager.UIAll.ForceSpectator) return;
    trace('Setting current ghost values (if non null)');
    // auto currInstIdOffset = GetOffset("CGamePlaygroundUIConfig", "SpectatorCamAutoLatitude") - 0x14;
    // uint instId = Dev::GetOffsetUint32(ps.UIManager.UIAll, currInstIdOffset);
    // 0 none, 1 all players, 2 all map, 3 clan, ? entity, ? landmark, 6 ghost
    // uint specFlag = Dev::GetOffsetUint32(ps.UIManager.UIAll, currInstIdOffset - 0x4);
    // if (specFlag != 6) {
    //     trace('spec target type == ' + specFlag + ' (not ghost)');
    //     return;
    // }
    // trace('current spectating instId: ' + instId);

    // if (instId == 0) return;
    auto mgr = GhostClipsMgr::Get(GetApp());
    if (mgr is null) return;
    auto maxTime = GhostClipsMgr::GetMaxGhostDuration(mgr);
    // auto ghost = GhostClipsMgr::GetGhostFromInstanceId(mgr, instId);
        // lastSpectatedGhostInstanceId = instId;
    lastSpectatedGhostRaceTime = maxTime;
    lastLoadedGhostRaceTime = maxTime;
    lastSetStartTime = GhostClipsMgr::GetCurrentGhostTime(mgr);
    trace('Set current ghost values: ' + lastSetStartTime + ' / ' + lastSpectatedGhostRaceTime); // + ' / ' + Text::Format("%08x", instId));
    if (IsSpectatingGhost()) {
        lastSpectatedGhostInstanceId = GetCurrentlySpecdGhostInstanceId(ps);
        auto g = GhostClipsMgr::GetGhostFromInstanceId(mgr, lastSpectatedGhostInstanceId.Value);
        if (g !is null) lastSpectatedGhostRaceTime = g.GhostModel.RaceTime;
    }
}

// ! clip pausing and unpausing moved to GhostClips.as

// If spectating a ghost, return it's instance ID, otherwise return 0x0FF0000
uint GetCurrentlySpecdGhostInstanceId(CSmArenaRulesMode@ ps) {
    if (ps is null) return 0x0FF00000;
    auto currInstIdOffset = GetOffset("CGamePlaygroundUIConfig", "SpectatorCamAutoLatitude") - 0x14;
    uint instId = Dev::GetOffsetUint32(ps.UIManager.UIAll, currInstIdOffset);
    // 0 none, 1 all players, 2 all map, 3 clan, ? entity, ? landmark, 6 ghost
    uint specFlag = Dev::GetOffsetUint32(ps.UIManager.UIAll, currInstIdOffset - 0x4);
    if (specFlag != 6) {
        log_trace('spec target type == ' + specFlag + ' (not ghost); ghost inst id is: ' + Text::Format("#%08x", instId));
        return 0x0FF00000;
    }
    return instId;
}


const string PluginName = Meta::ExecutingPlugin().Name;
const string MenuTitle = "\\$dd5" + Icons::HandPointerO + "\\$z " + PluginName;

const int TABLE_FLAGS = UI::TableFlags::SizingStretchProp | UI::TableFlags::RowBg;

PBTab@ g_PBTab = PBTab();
NearTime@ g_NearTimeTab = NearTime();
AroundRank@ g_AroundRankTab = AroundRank();
Intervals@ g_IntervalsTab = Intervals();
FavoritesTab@ g_Favorites = FavoritesTab();
PlayersTab@ g_Players = PlayersTab();
SavedTab@ g_Saved = SavedTab();
MedalsTab@ g_Medals = MedalsTab();
LeaderboardTab@ g_LeaderboardTab = LeaderboardTab();
LoadGhostsTab@ g_LoadGhostTab = LoadGhostsTab();
SaveGhostsTab@ g_SaveGhostTab = SaveGhostsTab();
DebugGhostsTab@ g_DebugTab = DebugGhostsTab();
DebugCacheTab@ g_DebugCacheTab = DebugCacheTab();
DebugClipsTab@ g_DebugClips = DebugClipsTab();
ScrubberDebugTab@ g_ScrubDebug = ScrubberDebugTab();
DebugLaunchedPbGhostTab@ g_DebugLaunchedPbGhostTab = DebugLaunchedPbGhostTab();
UrlTab@ g_UrlTab = UrlTab();

Tab@[]@ tabs = {g_PBTab, g_NearTimeTab, g_AroundRankTab, g_IntervalsTab, g_Favorites, g_LoadGhostTab, g_SaveGhostTab, g_Saved, g_Players, g_Medals, g_DebugTab, g_DebugClips, g_ScrubDebug, g_UrlTab, g_LeaderboardTab};

/** Render function called every frame intended for `UI`.
*/
void RenderInterface() {
    if (!GameVersionSafe) return;
    if (!permissionsOkay) return;
    if (!g_Initialized) return;
    if (!S_ShowWindow) return;
    if (!S_EnableInEditor && GetApp().Editor !is null) return;
    // only show a window outside the map in dev mode
#if DEV
#else
    if (GetApp().PlaygroundScript is null) return;
#endif

    if (!Cache::hasDoneInit) startnew(Cache::Initialize);
    UI::SetNextWindowSize(600, 300, UI::Cond::FirstUseEver);
    if (UI::Begin(MenuTitle, S_ShowWindow)) {
        if (GetApp().PlaygroundScript is null) {
            UI::Text("Please load a map in Solo mode");
#if SIG_DEVELOPER
            UI::BeginTabBar("save or load ghosts");
            g_DebugTab.Draw();
            g_ScrubDebug.Draw();
            g_DebugClips.Draw();
            g_DebugCacheTab.Draw();
            g_DebugLaunchedPbGhostTab.Draw();
            g_Favorites.Draw();
            g_Players.Draw();
            UI::EndTabBar();
#endif
        } else if (!Cache::IsInitialized) {
            UI::Text("Loading...");
        } else {
            // if (UI::BeginChild("main-lhs", vec2(300., 0))) {
            //     UI::AlignTextToFramePadding();
            //     UI::Text("Current Ghosts:");
            //     UI::Indent();
            //     g_SaveGhostTab.DrawInner();
            //     UI::Unindent();
            // }
            // UI::EndChild();
            // UI::SameLine();
            if (UI::BeginChild("main-rhs")) {
            UI::BeginTabBar("save or load ghosts");
            g_SaveGhostTab.Draw();
            g_LoadGhostTab.Draw();
#if SIG_DEVELOPER
            g_DebugTab.Draw();
            g_ScrubDebug.Draw();
            g_DebugClips.Draw();
            g_DebugCacheTab.Draw();
            g_DebugLaunchedPbGhostTab.Draw();
#else
            // g_LoadGhostTab.DrawInner();
#endif
            UI::EndTabBar();
            }
            UI::EndChild();
        }
    }
    UI::End();
}

class Tab {
    string Name;

    Tab(const string &in name) {
        Name = name;
    }

    void Draw() {
        if (UI::BeginTabItem(Name)) {
            UI::BeginChild("tab-child-" + Name);
            DrawInner();
            UI::EndChild();
            UI::EndTabItem();
        }
    }

    void DrawInner() {
        throw("overload me");
    }

    void OnMapChange() {
        // overload me
        // reset times and things
    }
}

class SaveGhostsTab : Tab {
    SaveGhostsTab() {
        super("Curr Ghosts");
    }

    uint[] saving;

    void DrawInner() override {
        auto mgr = GhostClipsMgr::Get(GetApp());
        if (mgr is null) return;
        if (mgr.Ghosts.Length == 0) {
            UI::Text("No ghosts loaded.");
            return;
        }

        UI::PushStyleColor(UI::Col::TableRowBgAlt, vec4(.3, .3, .3, .3));
        auto nbCols = 7;
        if (UI::BeginTable("save-ghosts", nbCols, TABLE_FLAGS)) {

            UI::TableSetupColumn("Ix", UI::TableColumnFlags::WidthFixed, 30.);
            UI::TableSetupColumn("Name", UI::TableColumnFlags::WidthStretch);
            // UI::TableSetupColumn("Plat", UI::TableColumnFlags::WidthFixed, 32.);
            UI::TableSetupColumn("Time", UI::TableColumnFlags::WidthFixed, 70.);
            UI::TableSetupColumn("Inputs", UI::TableColumnFlags::WidthFixed, 32.);
            UI::TableSetupColumn("Spectate", UI::TableColumnFlags::WidthFixed, 32.);
            UI::TableSetupColumn("Save", UI::TableColumnFlags::WidthFixed, 32.);
            UI::TableSetupColumn("Unload", UI::TableColumnFlags::WidthFixed, 32.);

            int launchedCpIx = Ghosts_PP::GetLaunchedCpGhostIx(mgr);

            UI::ListClipper clip(mgr.Ghosts.Length);
            while (clip.Step()) {
                for (int i = clip.DisplayStart; i < Math::Min(clip.DisplayEnd, mgr.Ghosts.Length); i++) {
                    UI::PushID(i);
                    auto item = mgr.Ghosts[i];
                    auto id = GhostClipsMgr::GetInstanceIdAtIx(mgr, i);
                    DrawSaveGhost(mgr.Ghosts[i], i, id, int(i) == launchedCpIx);
                    UI::PopID();
                }
            }

            UI::EndTable();
        }
        UI::PopStyleColor();

        DrawInputs();
#if DEV
        // auto bufOffset = Reflection::GetType("NGameGhostClips_SMgr").GetMember("Ghosts").Offset + 0x10;
        // auto bufPtr = Dev::GetOffsetUint64(mgr, bufOffset);
        // auto bufLen = Dev::GetOffsetUint32(mgr, bufOffset + 0xC);
        // auto bufCapacity = Dev::GetOffsetUint32(mgr, bufOffset + 0x10);

        // for (uint i = 0; i < bufCapacity; i++) {
        //     auto u1 = Dev::ReadUInt32(bufPtr + i * 4);
        //     auto u2 = Dev::ReadUInt32(bufPtr + bufCapacity * 4 + i * 4);
        //     auto u3 = Dev::ReadUInt32(bufPtr + bufCapacity * 8 + i * 4);
        //     UI::Text(
        //         Text::Format("%2d. ", i) +
        //         Text::Format("%08x    ", u1) +
        //         Text::Format("%08x    ", u2) +
        //         Text::Format("%08x    ", u3)
        //     );
        // }
#endif
    }

    void DrawSaveGhost(NGameGhostClips_SClipPlayerGhost@ gc, uint i, uint id, bool isLaunchedCp) {
        CGameCtnGhost@ gm = gc.GhostModel;
        auto clip = gc.Clip;
        auto rt = Time::Format(gm.RaceTime);

        UI::TableNextRow();

        UI::TableNextColumn();
        UI::AlignTextToFramePadding();
        UI::Text(Text::Format("%02d. ", i+1)); // + Text::Format("%08x", id));
#if SIG_DEVELOPER
        AddSimpleTooltip("InstanceId: " + Text::Format("0x%08x", id));
#endif

        UI::TableNextColumn();
        string name = Text::OpenplanetFormatCodes(gm.GhostNickname);
        if (isLaunchedCp) {
            name += " \\$z\\$888[CP-sync]";
        }
        UI::Text(name);
        if (isLaunchedCp) {
            AddSimpleTooltip("CP-synced flying respawn PB (special clip player)");
        }

        // UI::TableNextColumn();
        // UI::Text(GhostLogoToStr(gm.m_GhostNameLogoType));

        UI::TableNextColumn();
        UI::Text(rt);

        UI::TableNextColumn();
        bool clicked = UI::Button(Icons::ThList + "##" + i);
        AddSimpleTooltip("Inputs");
        if (clicked) ShowInputs(gm);

        UI::TableNextColumn();
        clicked = UI::Button(Icons::Eye + "##" + i);
        AddSimpleTooltip("Spectate");
        if (clicked) startnew(CoroutineFuncUserdataInt64(SpectateGhost), int64(i));

        UI::TableNextColumn();
        UI::BeginDisabled(saving.Find(id) >= 0);
        clicked = UI::Button(Icons::FloppyO + "##" + i);
        AddSimpleTooltip("Save " + gm.GhostNickname + "'s " + rt + " ghost for later.");
        if (clicked) startnew(CoroutineFuncUserdata(SaveGhost), gm);
        UI::EndDisabled();

        UI::TableNextColumn();
        clicked = UI::Button(Icons::Times + "##" + i);
        AddSimpleTooltip("Unload ghost");
        if (clicked) UnloadGhost(i);
    }

    void SpectateGhost(int64 _i) {
        uint i = uint(_i);
        auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
        if (ps is null) throw("null playground script");
        auto cp = cast<CSmArenaClient>(GetApp().CurrentPlayground);

        if (S_SetGhostAlphaTo1) ps.Ghosts_SetMaxAlpha(S_GhostOpacitySolo);
        g_SaveGhostTab.StartWatchGhostsLoopLoop();

        // auto cmap = GetApp().Network.ClientManiaAppPlayground;
        // if (cmap is null) throw("null cmap");
        auto mgr = GhostClipsMgr::Get(GetApp());
        auto id = GhostClipsMgr::GetInstanceIdAtIx(mgr, i);
        auto g = mgr.Ghosts[i].GhostModel;

        // SendEvent_TMGame_Record_Spectate(NadeoServices::LoginToAccountId(g.GhostLogin));
        Update_ML_SetSpectateID(NadeoServices::LoginToAccountId(g.GhostLogin));

        auto ghostPlayTime = int(ps.Now) - lastSetStartTime;
        // if we choose a ghost that has already finished, restart ghosts
        if (int(g.RaceTime) < ghostPlayTime) {
            Call_Ghosts_SetStartTime(ps, ps.Now); // was ps.Now
        }
        g_BlockNextGhostsSetTimeAny = true;

        log_info("spectating ghost with instance id: " + id);
        //cast<CSmPlayer>(cp.Players[0]).;
        ps.UnspawnPlayer(cast<CSmScriptPlayer>(cast<CSmPlayer>(cp.Players[0]).ScriptAPI));
        ps.UIManager.UIAll.ForceSpectator = true;
        // normally 1 but this works and prevents ghost scrubber doing annoying things
        ps.UIManager.UIAll.SpectatorForceCameraType = 3;
        ps.UIManager.UIAll.Spectator_SetForcedTarget_Ghost(MwId(id));
        // ps.UIManager.UIAll.UISequence = CGamePlaygroundUIConfig::EUISequence::EndRound;

        if (scrubberMgr !is null && !scrubberMgr.IsStdPlayback)
            EngineSounds::SetEngineSoundVdBFromSettings_SpawnCoro();
    }

    void StartWatchGhostsLoopLoop() {
        startnew(CoroutineFunc(this.WatchGhostsToLoopThem)); // .WithRunContext(Meta::RunContext::NetworkAfterMainLoop);
    }

    bool watchLoopActive = false;
    void WatchGhostsToLoopThem() {
        if (watchLoopActive) return;
        watchLoopActive = true;
        auto app = GetApp();
        // main ghost watch loop
        while (IsSpectatingGhost() && watchLoopActive) {
            // curr loaded max time
            // uint maxTime = GhostClipsMgr::GetMaxGhostDuration(GetApp());
            // auto g = GhostClipsMgr::GetGhostFromInstanceId()
            // CSmArenaRulesMode@ ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);

            // while PS exists and now < finish time of longest ghost
            while (IsSpectatingGhost() && int(app.PlaygroundScript.Now) < (int(lastSpectatedGhostRaceTime) + lastSetStartTime + 60 - 10)) {
                yield();
            }
            if (!IsSpectatingGhost()) break;
            // TODO: this might set ghosts paused in wrong context
            try {
                if (scrubberMgr !is null && !scrubberMgr.IsPaused && !scrubberMgr.isScrubbing) {
                    if (!scrubberMgr.IsStdPlayback) {
                        scrubberMgr.DoUnpause();
                        trace('DoPause soon because !IsStdPlayback');
                        startnew(CoroutineFunc(scrubberMgr.DoPause));
                        EngineSounds::SetEngineSoundVdBFromSettings_SpawnCoro();
                    }
                    scrubberMgr.SetProgress(0.001);
                }
            } catch {
                // can get a null ptr exception here (from mlhook, but from this code) if we reload the plugin and the loop is active
                // warn("Got weird exception (null ptr?): " + getExceptionInfo());
            }
            yield();
        }
        watchLoopActive = false;
        g_BlockNextGhostsSetTimeAny = false;
    }

    void UnloadGhost(uint i) {
        auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
        if (ps is null) throw("null playground script");
        auto mgr = GhostClipsMgr::Get(GetApp());
        auto id = GhostClipsMgr::GetInstanceIdAtIx(mgr, i);
        Update_ML_SetGhostUnloaded(NadeoServices::LoginToAccountId(mgr.Ghosts[i].GhostModel.GhostLogin));
        log_info("unloading ghost with instance id: " + id);
        ps.GhostMgr.Ghost_Remove(MwId(id));
        auto ix = saving.Find(id);
        if (ix >= 0) saving.RemoveAt(ix);
    }

    string GenGhostFileName(const string &in login, const string &in uid, const string &in nickname, const string &in ts) {
        return Text::Join({nickname, uid, ts}, "_") + ".ghost.gbx";
    }

    void SaveGhost(ref@ ghostRef) {
        auto gm = cast<CGameCtnGhost@>(ghostRef);
        if (gm is null) throw("null ghostRef");
        auto fileName = GenGhostFileName(gm.GhostLogin, gm.Validate_ChallengeUid.GetName(), gm.GhostNickname, tostring(Time::Stamp));
        // locally hosted http server
        auto uploadUrl = HTTP_BASE_URL + "save_ghost/" + fileName;
        auto gs = CreateGhostScript(gm);

        if (gs is null) {
            NotifyWarning("Failed to create CGameGhostScript");
            return;
        }

        GetApp().Network.ClientManiaAppPlayground.DataFileMgr.Ghost_Upload(uploadUrl, gs, "");

        yield(10);

        CleanupGhostScript(gs);
        Cache::AddSavedGhost(gm, fileName);

        // we could upload the ghost like archivist, but it's easier to just get the current LB ghost
        // GetApp().PlaygroundScript.ScoreMgr.Map_GetPlayerListRecordList()
        // startnew(CoroutineFuncUserdata(RunSaveGhost), ref(array<string> = {gm.GhostLogin, gm.Validate_ChallengeUid.GetName(), gm.GhostNickname, tostring(id)}));
    }

    /*
    void RunSaveGhost(ref@ r) {
        auto args = cast<string[]>(r);
        auto login = args[0];
        auto uid = args[1];
        auto nickname = args[2];
        auto id = Text::ParseUInt(args[3]);
        auto recs = Core::GetMapPlayerListRecordList({NadeoServices::LoginToAccountId(login)}, uid);
        if (recs is null) {
            NotifyWarning("Failed to get ghost download link: " + Text::Join({nickname, login, uid}, " / "));
            return;
        }
        auto rec = recs[0];
        Cache::AddRecord(rec, login, nickname);
        // don't remove from the saving list b/c it'll get reset on map change
        // auto ix = saving.Find(id);
        // if (ix >= 0) saving.RemoveAt(ix);
    }
    */

    void OnMapChange() override {
        saving.RemoveRange(0, saving.Length);
    }

    GhostInputsLoader@ inputsLoader;
    uint inputsGen = 0;
    bool showInputsWindow = false;
    void ShowInputs(CGameCtnGhost@ g, GhostInputsSource source = GhostInputsSource::ClipManager, ClearTask@ devTask = null) {
        inputsGen++;
        @inputsLoader = null;
        showInputsWindow = true;
        try {
            @inputsLoader = GhostInputsLoader(g, inputsGen, this, source);
            if (devTask !is null) @inputsLoader.devTask = devTask;
            startnew(CoroutineFunc(inputsLoader.Run));
        } catch {
            showInputsWindow = false;
            if (devTask !is null) devTask.Release();
            NotifyWarning("Failed to read ghost inputs: " + getExceptionInfo());
        }
    }

    void DrawInputs() {
        if (!showInputsWindow) return;
        UI::SetNextWindowSize(640, 480, UI::Cond::FirstUseEver);
        if (UI::Begin("Ghost Inputs###ghost-inputs", showInputsWindow)) {
            DrawInputsWindowBody();
        }
        UI::End();
    }

    void DrawInputsWindowBody() {
        GhostInputsLoader@ loader = inputsLoader;
        if (loader is null || loader.parser is null) {
            UI::Text("No input data.");
            return;
        }

        TmInputChange@[]@ inputs = loader.parser.inputs;
        loader.EnsureRows();
        GhostInputRow@[]@ rows = loader.rows;

        if (loader.Active) {
            UI::ProgressBar(loader.Progress, vec2(-1, 0),
                loader.parser.TicksParsed + " / " + loader.parser.TicksTotal + " ticks · " + loader.EtaText);
            UI::Text(inputs.Length + " input changes (so far) · " + loader.cps.Length + " CPs");
            UI::Dummy(vec2(0, 4));
        } else if (loader.finished) {
            UI::AlignTextToFramePadding();
            UI::Text(inputs.Length + " input changes · " + loader.cps.Length + " CPs · parsed in " + Time::Format(loader.ElapsedMs) + " \\$<\\$ab4 | \\$i Decode of inputs may have errors. Please report issues. \\$>");
            UI::Dummy(vec2(0, 4));
        } else if (loader.failed) {
            UI::Text("Parsing failed at tick " + loader.parser.TicksParsed + " / " + loader.parser.TicksTotal
                + " after " + inputs.Length + " changes: " + loader.error);
            UI::Dummy(vec2(0, 4));
        } else {
            UI::Text("Parsing cancelled (" + loader.cancelReason + "); " + inputs.Length + " input changes (partial).");
            UI::Dummy(vec2(0, 4));
        }

        if (rows.Length == 0) return;

        auto flags = UI::TableFlags::RowBg
            | UI::TableFlags::SizingFixedFit
            | UI::TableFlags::ScrollY
            | UI::TableFlags::Resizable
            | UI::TableFlags::Hideable
            // | UI::TableFlags::BordersInnerV
            | UI::TableFlags::Reorderable;
        UI::PushStyleColor(UI::Col::TableRowBgAlt, vec4(.3, .3, .3, .3));

        int numCols = 9;
#if DEV
        numCols += 1;
#endif

        if (UI::BeginTable("ghost-inputs", numCols, flags, UI::GetContentRegionAvail())) {
            UI::TableSetupScrollFreeze(0, 1);
            UI::TableSetupColumn("Time", UI::TableColumnFlags::WidthFixed, 84.);
            UI::TableSetupColumn("Steer", UI::TableColumnFlags::WidthFixed, 64.);
            UI::TableSetupColumn("Acc", UI::TableColumnFlags::WidthFixed, 42.);
            UI::TableSetupColumn("Brk", UI::TableColumnFlags::WidthFixed, 42.);
            UI::TableSetupColumn("Horn", UI::TableColumnFlags::WidthFixed, 46.);
#if DEV
            UI::TableSetupColumn("Look", UI::TableColumnFlags::WidthFixed, 46.);
#endif
            UI::TableSetupColumn("Respawn", UI::TableColumnFlags::WidthFixed, 84.);
            UI::TableSetupColumn("Mouse", UI::TableColumnFlags::WidthFixed | UI::TableColumnFlags::DefaultHide, 80.);
            UI::TableSetupColumn("Tick", UI::TableColumnFlags::WidthFixed, 50.);
            UI::TableSetupColumn("Slots", UI::TableColumnFlags::WidthStretch);
            UI::TableHeadersRow();

            // inputs grows while parsing; re-clip against its current length each frame
            UI::ListClipper clip(rows.Length);
            while (clip.Step()) {
                for (int i = clip.DisplayStart; i < Math::Min(clip.DisplayEnd, int(rows.Length)); i++) {
                    DrawInputsRow(rows[i]);
                }
            }
            UI::EndTable();
        }
        UI::PopStyleColor();
    }
}

uint64 _GetPgPointer() {
    return Dev::GetOffsetUint64(GetApp(), O_APP_CURR_PG);
}

// Ghost source, decides how to check if ghost is possibly gone.
enum GhostInputsSource {
    ClipManager,     // Normal UI path: ghosts from GhostClipsMgr
    DevDataFileMgr,  // DEV test hook: ghosts from the race's DataFileMgr
}

// parse budget, ms per frame.
const int GhostInputsParseSliceMs = 8;

// Manages loading parsed ghost record inputs. Cancelled when replaced, window closed, leave playground, etc.
class GhostInputsLoader {
    SaveGhostsTab@ owner;
    CGameCtnGhost@ ghost;
    GhostInputsParser@ parser;
    GhostInputsSource source;
    uint64 devCpPtr;    // curr pg ptr snapshot for DevDataFileMgr ghosts
    ClearTask@ devTask; // DEV source: unreleased Replay_Load task keeps the ghost alive
    Ghosts_PP::CheckpointIxTime@[] cps;
    GhostInputRow@[] rows;
    int rowsFromChanges = -1;
    uint gen;
    int64 startMs;
    int64 endMs;    // 0 while running; freezes ElapsedMs when parsed.
    bool finished = false;
    bool failed = false;
    string cancelReason;
    string error;

    GhostInputsLoader(CGameCtnGhost@ g, uint generation, SaveGhostsTab@ tab, GhostInputsSource src = GhostInputsSource::ClipManager) {
        @ghost = g;
        @owner = tab;
        source = src;
        devCpPtr = src == GhostInputsSource::DevDataFileMgr ? _GetPgPointer() : 0;
        gen = generation;
        startMs = Time::Now;
        @parser = GhostInputsParser(g);
        try {
            cps = Ghosts_PP::GetGhostCheckpoints(g);
        } catch {
            warn("Ghost Inputs: checkpoints unavailable: " + getExceptionInfo());
        }
    }

    void EnsureRows() {
        int n = parser is null ? 0 : parser.inputs.Length;
        if (rowsFromChanges == n) return;
        GhostInputRow@[] merged;
        uint ii = 0;
        uint ci = 0;
        while (ii < uint(n) || ci < cps.Length) {
            bool takeCp = ii >= uint(n);
            if (!takeCp && ci < cps.Length && cps[ci].Time < parser.inputs[ii].Time) takeCp = true;
            if (takeCp) {
                bool finish = ci + 1 == cps.Length;
                merged.InsertLast(GhostInputRow(int(ci) + 1, cps[ci].Time, finish));
                ci++;
            } else {
                merged.InsertLast(GhostInputRow(parser.inputs[ii]));
                ii++;
            }
        }
        rows = merged;
        rowsFromChanges = n;
    }

    bool get_Active() { return !finished && !failed && cancelReason.Length == 0; }
    int64 get_ElapsedMs() { return (endMs > 0 ? endMs : Time::Now) - startMs; }
    int get_ChangesCount() { return parser is null ? 0 : parser.inputs.Length; }

    float get_Progress() {
        return parser is null || parser.TicksTotal <= 0 ? 0.0f : float(parser.TicksParsed) / float(parser.TicksTotal);
    }

    // Extrapolates remaining time from elapsed time per parsed tick.
    string get_EtaText() {
        if (parser is null || parser.TicksParsed < 256) return "estimating…";
        int64 remaining = int64(parser.TicksTotal - parser.TicksParsed);
        int64 etaMs = ElapsedMs * remaining / parser.TicksParsed;
        return "ETA " + Time::Format(etaMs);
    }

    void Run() {
        try {
            // check StillCurrent to bail if ghost might be gone
            while (true) {
                if (!StillCurrent()) { _ReleaseDevTask(); return; }
                if (parser.ParseChunk(GhostInputsParseSliceMs)) break;
                yield();
            }
            finished = true;
            endMs = Time::Now;
            _ReleaseDevTask();
            trace("Ghost Inputs: parsed " + ChangesCount + " input changes from "
                + parser.TicksTotal + " ticks in " + ElapsedMs + " ms");
        } catch {
            failed = true;
            endMs = Time::Now;
            _ReleaseDevTask();
            error = getExceptionInfo();
            warn("Ghost Inputs: parse failed at tick " + parser.TicksParsed + "/" + parser.TicksTotal
                + " (" + ChangesCount + " changes parsed): " + error);
        }
    }

    void _ReleaseDevTask() {
        if (devTask is null) return;
        ClearTask@ task = devTask;
        @devTask = null; // detach first
        task.Release();
    }

    bool StillCurrent() {
        if (owner is null || gen != owner.inputsGen) {
            cancelReason = "superseded";
        } else if (!owner.showInputsWindow) {
            cancelReason = "window closed";
        } else if (source == GhostInputsSource::DevDataFileMgr) {
            // ghost kept alive by unreleased Replay_Load task (and ReferencedGhost)
            // pg change => (maybe) unsafe to access ghost.
            if (_GetPgPointer() != devCpPtr) {
                cancelReason = "playground changed";
            } else {
                return true;
            }
        } else {
            auto mgr = GhostClipsMgr::Get(GetApp());
            if (mgr is null) {
                cancelReason = "no ghost manager";
            } else {
                for (uint i = 0; i < mgr.Ghosts.Length; i++) {
                    if (mgr.Ghosts[i].GhostModel is ghost) return true;
                }
                cancelReason = "ghost unloaded";
            }
        }
        endMs = Time::Now;
        trace("Ghost Inputs: parse cancelled (" + cancelReason + ") at tick "
            + parser.TicksParsed + "/" + parser.TicksTotal);
        return false;
    }
}

class GhostInputRow {
    TmInputChange@ input;
    int cpNumber = 0;
    bool isFinish = false;
    int64 time;

    GhostInputRow(TmInputChange@ c) {
        @input = c;
        time = c is null ? 0 : c.Time;
    }

    GhostInputRow(int number, int64 t, bool finish) {
        cpNumber = number;
        isFinish = finish;
        time = t;
    }

    bool get_IsCheckpoint() { return input is null && (cpNumber > 0 || isFinish); }
}

void DrawInputsRow(GhostInputRow@ row) {
    UI::TableNextRow();
    if (row !is null && row.IsCheckpoint) {
        vec4 bg = row.isFinish ? vec4(0.75f, 0.28f, 0.28f, 0.45f) : vec4(0.25f, 0.48f, 0.85f, 0.40f);
        UI::TableSetBgColor(UI::TableBgTarget::RowBg0, bg);
    }
    UI::TableNextColumn();
    if (row is null) {
        UI::TextATFP("--");
        return;
    }
    if (row.IsCheckpoint) {
        UI::TextATFP(Time::Format(row.time));
        UI::TableNextColumn();
        UI::Text(row.isFinish ? "Finish" : "CP " + row.cpNumber);
        return;
    }
    TmInputChange@ c = row.input;
    if (c is null) {
        UI::TextATFP("--");
        return;
    }

    UI::TextATFP(Time::Format(c.Time));
    UI::TableNextColumn();
    UI::TextATFP((c.SteerF < 0.0f ? "L" : c.SteerF > 0.0f ? "R" : "") + Text::Format("%+.2f", c.SteerF));
    // UI::ProgressBar((c.steer + 127.) / 255., vec2(0, 16), c.steer < 0 ? "L" : c.steer > 0 ? "R" : "");
    UI::TableNextColumn();
    DrawInputFlag(c.Gas, "A");
    UI::TableNextColumn();
    DrawInputFlag(c.Brake, "B");
    UI::TableNextColumn();
    DrawInputFlag(c.Horn, "H");
#if DEV
    UI::TableNextColumn();
    DrawInputFlag(c.RearView, "L");
#endif
    UI::TableNextColumn();
    UI::TextATFP(FormatInputRespawn(c));
    UI::TableNextColumn();
    UI::TextATFP(FormatInputMouse(c));
    UI::TableNextColumn();
    UI::TextATFP(tostring(c.Tick));
    UI::TableNextColumn();
    UI::TextATFP(FormatInputSlots(c));
}

void DrawInputFlag(bool on, const string &in mark) {
    UI::AlignTextToFramePadding();
    if (on) {
        UI::Text(mark);
    } else {
        UI::TextDisabled("·");
    }
}

string FormatInputRespawn(TmInputChange@ c) {
    if (c is null) return "";
    string s = "";
    if (c.Respawn) s += "R";
    if (c.SecondaryRespawn) s += (s.Length == 0 ? "S" : "+S");
    return s;
}

string FormatInputSlots(TmInputChange@ c) {
    if (c is null) return "";
    string s = "";
    // Note slots 1–4 stay marked. AK n is about slot n+4: slot 6 shows 2, slot 8 shows 4.
    if (c.ActionSlot1) s += "s1";
    if (c.ActionSlot2) s += "s2";
    if (c.ActionSlot3) s += "s3";
    if (c.ActionSlot4) s += "s4";
    if (c.ActionSlot5) s += "ak1";
    if (c.ActionSlot6) s += "ak2";
    if (c.ActionSlot7) s += "ak3";
    if (c.ActionSlot8) s += "ak4";
    if (c.ActionSlot9) s += "ak5";
    if (c.ActionSlot0) s += "s0";
    return s;
}

string FormatInputMouse(TmInputChange@ c) {
    if (c is null) return "";
    if (c.MouseX == 0 && c.MouseY == 0) return "";
    return "" + c.MouseX + ", " + c.MouseY;
}

int64 MostRecentGhostTimeMax() {
    return 60 + (lastLoadedGhostRaceTime > lastSpectatedGhostRaceTime ? lastLoadedGhostRaceTime : lastSpectatedGhostRaceTime);
}

class LoadGhostsTab : Tab {
    LoadGhostsTab() {
        super("Load Ghosts");
    }

    void DrawInner() override {
        UI::BeginTabBar("ghosts++ load tabs");
        g_Favorites.Draw();
        g_Players.Draw();
        g_Saved.Draw();
        g_Medals.Draw();
        g_LeaderboardTab.Draw();
        g_UrlTab.Draw();
        // g_PBTab.Draw();
        // g_NearTimeTab.Draw();
        // g_AroundRankTab.Draw();
        // g_IntervalsTab.Draw();
        UI::EndTabBar();
    }
}


class PlayersTab : Tab {

    PlayersTab() {
        super("Players");
    }

    string m_PlayerFilter = "";
    string[] loading;

    Json::Value@[]@ get_DefaultList() {
        return Cache::LoginsArr;
    }

    bool loadingWsid = false;
    void DrawInner() override {
        bool changed;
        UI::BeginDisabled(loadingWsid);
        UI::SetNextItemWidth(UI::GetWindowContentRegionWidth() * .5);
        m_PlayerFilter = UI::InputText("Filter", m_PlayerFilter, changed);
        if (m_PlayerFilter.Length == 36 && IsWSID(m_PlayerFilter)) {
            UI::SameLine();
            if (UI::Button(Icons::Plus+"##add-wsid")) {
                startnew(CoroutineFuncUserdataString(this.AddWSID), m_PlayerFilter);
            }
        }
        UI::EndDisabled();
        UI::SameLine();
        if (UI::Button("Reset##playersfilter")) {
            m_PlayerFilter = "";
            changed = true;
        }
        if (changed) {
            startnew(CoroutineFunc(UpdatePlayerFilter));
        }

        UI::Separator();

        auto players = (m_PlayerFilter.Length > 0) ? filteredPlayers : DefaultList;

        UI::PushStyleColor(UI::Col::TableRowBgAlt, vec4(.3, .3, .3, .3));
        if (UI::BeginTable("players", 3, TABLE_FLAGS)) {
            UI::TableSetupColumn("Fav Player", UI::TableColumnFlags::WidthFixed, 40.);
            UI::TableSetupColumn("Name", UI::TableColumnFlags::WidthStretch);
            UI::TableSetupColumn("Find Ghost", UI::TableColumnFlags::WidthFixed, 100.);

            UI::ListClipper clip(players.Length);
            while (clip.Step()) {
                for (int i = clip.DisplayStart; i < clip.DisplayEnd; i++) {
                    if (i >= int(players.Length)) break;
                    auto j = players[i];
                    if (j.GetType() !=  Json::Type::Object) {
                        warn('not obj: ' + Json::Write(j));
                        @j = Json::Object();
                        j['key'] = 'unknown';
                        j['names'] = Json::Object();
                        j['names']['< UNK ERROR >'] = 1;
                    }
                    auto jNames = j['names'];
                    if (jNames.GetType() != Json::Type::Object) break;
                    // trace('j: ' + Json::Write(j));
                    auto names = jNames.GetKeys();
                    string namesStr = Text::Join(names, ", ");
                    string login = j['key'];

                    UI::PushID(i);
                    UI::TableNextRow();
                    UI::TableNextColumn();
                    Cache::DrawPlayerFavButton(login);

                    UI::TableNextColumn();
                    UI::AlignTextToFramePadding();
                    UI::Text((i + 1) + ". " + namesStr);

                    UI::TableNextColumn();
                    UI::BeginDisabled(loading.Find(login) >= 0);
                    if (UI::Button("Find Ghost##" + i)) {
                        OnClickFindGhost(j);
                    }
                    UI::EndDisabled();
                    UI::PopID();
                }
            }

            UI::EndTable();
        }

        UI::PopStyleColor(1);
    }

    void AddWSID(const string &in wsid) {
        string login;
        try {
            login = NadeoServices::AccountIdToLogin(wsid);
        } catch {
            NotifyError("Invalid WSID: " + wsid);
            return;
        }
        loadingWsid = true;
        auto name = NadeoServices::GetDisplayNameAsync(wsid);
        Cache::AddLogin(wsid, login, name);
        NotifySuccess("Added player to player cache: " + name);
        loadingWsid = false;
        m_PlayerFilter = name;
        startnew(CoroutineFunc(UpdatePlayerFilter));
    }

    void OnClickFindGhost(Json::Value@ j) {
        loading.InsertLast(string(j['key']));
        startnew(CoroutineFuncUserdata(this.FindAndLoadGhost), j);
    }

    // find an load a ghost from a player json
    void FindAndLoadGhost(ref@ r) {
        auto j = cast <Json::Value>(r);
        string login = j['key'];
        trace(Json::Write(j));
        string wsid = j['wsid'];
        auto names = j['names'].GetKeys();

        Update_ML_SetGhostLoading(wsid);
        Core::LoadGhostOfPlayer(wsid, s_currMap, Text::Join(names, ", "));
        Update_ML_SetGhostLoaded(wsid);
        // no need to refind someones ghost (is there?)
        // auto ix = loading.Find(login);
        // if (ix >= 0) loading.RemoveAt(ix);
    }

    Json::Value@[] filteredPlayers;
    void UpdatePlayerFilter() {
        filteredPlayers.RemoveRange(0, filteredPlayers.Length);
        Cache::GetPlayersFromNameFilter(m_PlayerFilter, filteredPlayers);
    }

    void OnMapChange() override {
        loading.RemoveRange(0, loading.Length);
    }

    void OnPlayerAdded() {
        UpdatePlayerFilter();
    }
}



class FavoritesTab : PlayersTab {
    FavoritesTab() {
        super();
        Name = "Favs";
        startnew(CoroutineFunc(this.InitSoon));
    }

    void OnMapChange() override {
        PlayersTab::OnMapChange();
        if (S_AutoloadFavoritedPlayers)
            startnew(CoroutineFunc(AutoloadFavoritePlayers));
    }

    void InitSoon() {
        sleep(100);
        while (!Cache::IsInitialized) yield();
        UpdatePlayerFilter();
    }

    array<Json::Value@>@ get_DefaultList() override property {
        return filteredPlayers;
    }

    void UpdatePlayerFilter() override {
        filteredPlayers.RemoveRange(0, filteredPlayers.Length);
        Cache::GetFavoritesFromNameFilter(m_PlayerFilter, filteredPlayers);
    }

    void OnFavAdded() {
        UpdatePlayerFilter();
    }

    void AutoloadFavoritePlayers() {
        auto app = GetApp();
        if (app.RootMap is null) return;
        sleep(200);
        if (app.RootMap is null) return;
        if (app.PlaygroundScript is null) return;
        auto net = app.Network;
        while (net.ClientManiaAppPlayground is null) {
            // trace('waiting for cmap');
            yield();
        }
        while (net.ClientManiaAppPlayground.UILayers.Length < 10) {
            // trace('waiting for cmap.UILayers.Len >= 10');
            yield();
        }
        if (app.RootMap is null) return;

        Json::Value@[] @favs = {};
        Cache::GetFavoritesFromNameFilter("", favs);
        uint nbToLoad = Math::Min(favs.Length, S_AutoloadFavoritedPlayersNb);
        for (uint i = 0; i < nbToLoad; i++) {
            OnClickFindGhost(Cache::GetLogin(favs[i]['key']));
        }
    }
}



bool SortGhosts(const Json::Value@ const &in a, const Json::Value@ const &in b) {
    if (a is null) return false;
    if (b is null) return true;
    return (int(a['time']) - int(b['time'])) < 0;
};


class SavedTab : Tab {
    SavedTab() {
        super("Saved");
    }

    bool cacheLoaded = false;
    bool cacheLoadStarted = false;
    Json::Value@[] ghostsForMap;

    void CheckLocalCache() {
        if (cacheLoadStarted) return;
        cacheLoadStarted = true;
        startnew(CoroutineFunc(this.LoadCache));
    }

    void LoadCache() {
        Cache::GetGhostsForMap(s_currMap, ghostsForMap);
        if (ghostsForMap.Length > 1)
            ghostsForMap.Sort(SortGhosts);
        cacheLoaded = true;
    }

    void DrawInner() override {
        CheckLocalCache();
        if (!cacheLoaded) {
            UI::Text("Loading...");
            return;
        }

        UI::PushStyleColor(UI::Col::TableRowBgAlt, vec4(.3, .3, .3, .3));
        if (UI::BeginTable("saved ghosts", 5, TABLE_FLAGS)) {
            UI::TableSetupColumn("Ix", UI::TableColumnFlags::WidthFixed, 40.);
            UI::TableSetupColumn("Name", UI::TableColumnFlags::WidthStretch);
            UI::TableSetupColumn("Time", UI::TableColumnFlags::WidthFixed, 80.);
            UI::TableSetupColumn("date", UI::TableColumnFlags::WidthFixed, 80.);
            UI::TableSetupColumn("Load", UI::TableColumnFlags::WidthFixed, 50.);

            UI::ListClipper clip(ghostsForMap.Length);
            while (clip.Step()) {
                for (int i = clip.DisplayStart; i < clip.DisplayEnd; i++) {
                // for (int i = 0; i < ghostsForMap.Length; i++) {
                    auto j = ghostsForMap[i];
                    string key = j['key'];
                    string name = j.Get('name', "?");
                    // string name = j['name'];
                    string time = Time::Format(j.Get('time', 0));
                    // string time = j['time'];
                    string date = j.Get('date', '?');
                    // string date = j['date'];
                    UI::PushID(i);

                    UI::TableNextRow();
                    UI::TableNextColumn();
                    UI::AlignTextToFramePadding();
                    UI::Text(Text::Format("%02d.", i + 1));
                    UI::TableNextColumn();
                    UI::Text(name);
                    UI::TableNextColumn();
                    UI::Text(time);
                    UI::TableNextColumn();
                    UI::Text(date);
                    UI::TableNextColumn();
                    UI::BeginDisabled(loading.Find(key) >= 0);
                    if (UI::Button("Load##"+i)) {
                        startnew(CoroutineFuncUserdata(this.LoadGhost), j);
                    }
                    UI::EndDisabled();

                    UI::PopID();
                }
            }

            UI::EndTable();
        }
        UI::PopStyleColor();
    }

    string[] loading;
    void LoadGhost(ref@ r) {
        auto j = cast<Json::Value>(r);
        string key = j['key'];
        string name = j['name'];
        // string wsid = j['wsid'];
        string time = Time::Format(int(j['time']));
        loading.InsertLast(key);
        Notify("Loading ghost: " + name + " / " + time);
        if (IsGhostLoaded(j)) {
            NotifyWarning("Ghost already loaded: " + name + " / " + time);
            sleep(1000);
        } else {
            Cache::LoadGhost(key);
        }
        auto ix = loading.Find(key);
        if (ix >= 0) loading.RemoveAt(ix);
    }

    void OnMapChange() override {
        ClearLocalCache();
    }

    void OnNewGhostSaved() {
        ClearLocalCache();
    }

    void ClearLocalCache() {
        cacheLoaded = false;
        cacheLoadStarted = false;
        ghostsForMap.RemoveRange(0, ghostsForMap.Length);
    }
}

class MedalsTab : Tab {
    int[] medals = {-1, -1, -1, -1, -1};

    MedalsTab() {
        super("Medals");
        startnew(CoroutineFunc(this.PopulateMedalTimes));
    }

    uint nbGhosts = 2;

    void DrawInner() override {
        UI::AlignTextToFramePadding();
        UI::Text("Load Medal Ghosts:");
        UI::Indent();
        UI::BeginDisabled(isLoadingGhosts);
        UI::SetNextItemWidth(100.);
        nbGhosts = Math::Clamp(UI::InputInt("Number of ghosts", nbGhosts), 1, 2);
        if (medals[4] > 0 && UI::Button(Time::Format(medals[4]) + " / Champion Medal Ghosts")) {
            LoadGhostsNear(medals[4], nbGhosts);
        }
        if (UI::Button(Time::Format(medals[3]) + " / AT Medal Ghosts")) {
            LoadGhostsNear(medals[3], nbGhosts);
        }
        if (UI::Button(Time::Format(medals[2]) + " / Gold Medal Ghosts")) {
            LoadGhostsNear(medals[2], nbGhosts);
        }
        if (UI::Button(Time::Format(medals[1]) + " / Silver Medal Ghosts")) {
            LoadGhostsNear(medals[1], nbGhosts);
        }
        if (UI::Button(Time::Format(medals[0]) + " / Bronze Medal Ghosts")) {
            LoadGhostsNear(medals[0], nbGhosts);
        }
        UI::EndDisabled();
        UI::Unindent();
    }

    void OnMapChange() override {
        if (s_currMap.Length == 0) return;
        medals[0] = medals[1] = medals[2] = medals[3] = medals[4] = -1;
        startnew(CoroutineFunc(this.PopulateMedalTimes));
    }

    void PopulateMedalTimes() {
        // give some time for other things to catch up, like CM
        while (GetApp().PlaygroundScript !is null && GetApp().PlaygroundScript.Now < 5000) yield();
        if (GetApp().PlaygroundScript is null) return;

        auto map = GetApp().RootMap;
        if (map is null) return;
        medals[0] = map.TMObjective_BronzeTime;
        medals[1] = map.TMObjective_SilverTime;
        medals[2] = map.TMObjective_GoldTime;
        medals[3] = map.TMObjective_AuthorTime;
#if DEPENDENCY_CHAMPIONMEDALS
        if (Meta::GetPluginFromID("ChampionMedals").Enabled) {
            medals[4] = ChampionMedals::GetCMTime();
            if (medals[4] < 1) {
                sleep(2500);
                medals[4] = ChampionMedals::GetCMTime();
            }
        }
#else
        medals[4] = -1;
#endif
    }
}
class LeaderboardTab : Tab {
    LeaderboardTab() {
        super("Leaderboard");
    }

    void DrawInner() override {
        if (g_GhostFinder is null) return;
        g_GhostFinder.EnsureLoaded();
        if (!g_GhostFinder.IsInitialized) {
            UI::Text("Loading...");
            return;
        }

        UI::PushStyleColor(UI::Col::TableRowBgAlt, vec4(.3, .3, .3, .3));
        if (UI::BeginTable("leaderboard", 5, TABLE_FLAGS)) {
            UI::TableSetupColumn("Rank", UI::TableColumnFlags::WidthFixed, 40.);
            UI::TableSetupColumn("Fav", UI::TableColumnFlags::WidthFixed, 40.);
            UI::TableSetupColumn("Name", UI::TableColumnFlags::WidthStretch);
            UI::TableSetupColumn("Time", UI::TableColumnFlags::WidthFixed, 80.);
            // UI::TableSetupColumn("Date", UI::TableColumnFlags::WidthFixed, 80.);
            UI::TableSetupColumn("Load", UI::TableColumnFlags::WidthFixed, 50.);

            UI::ListClipper clip(g_GhostFinder.NbRecords);
            while (clip.Step()) {
                for (int i = clip.DisplayStart; i < clip.DisplayEnd; i++) {
                    UI::PushID(i);
                    g_GhostFinder.ForLBRecord(i, LBRecordMapF(this.DrawRecordRow));
                    UI::PopID();
                }
            }

            UI::EndTable();
        }
        UI::PopStyleColor();

    }

    void DrawRecordRow(uint rank, uint time, Json::Value@ j) {
        UI::TableNextRow();
        UI::TableNextColumn();
        UI::AlignTextToFramePadding();
        UI::Text(tostring(rank) + ".");

        UI::TableNextColumn();
        Cache::DrawPlayerFavButton(j['login']);

        UI::TableNextColumn();

        string name = j['name'];
        UI::Text(name);

        UI::TableNextColumn();
        UI::Text(Time::Format(time));

        UI::TableNextColumn();
        UI::BeginDisabled(IsCurrLoadingGhost(j['accountId'])); //  || IsGhostLoaded(j)
        if (UI::Button("Load##" + rank)) {
            startnew(CoroutineFuncUserdata(this.LoadRecord), j);
        }
        UI::EndDisabled();
    }

    string[] loading;
    void LoadRecord(ref@ refJson) {
        auto j = cast<Json::Value>(refJson);
        auto wsid = j['accountId'];
        bool doNotLoad = IsCurrLoadingGhost(wsid) || IsGhostLoaded(j);
        loading.InsertLast(wsid);
        if (doNotLoad) {
            Notify("Ghost already loaded: " + string(j['name']) + " / " + Time::Format(int(j['time'])));
            sleep(1000);
        } else {
            SendEvent_TMGame_Record_Toggle(wsid);
            // Cache::LoadGhostsForWsids({wsid}, s_currMap);
        }
        RemoveFromLoading(wsid);
    }

    void RemoveFromLoading(const string &in wsid) {
        auto ix = loading.Find(wsid);
        if (ix >= 0) loading.RemoveAt(ix);
    }

    bool IsCurrLoadingGhost(const string &in wsid) {
        return loading.Find(wsid) >= 0;
    }

    void OnMapChange() override {
        loading.RemoveRange(0, loading.Length);
    }
}

class UrlTab : Tab {
    UrlTab() {
        super("URL");
    }
    string m_URL = "";
    void DrawInner() override {
        UI::BeginDisabled(loading);
        bool pEnter;
        m_URL = UI::InputText("URL", m_URL, pEnter, UI::InputTextFlags::EnterReturnsTrue);
        UI::SameLine();
        pEnter = UI::Button("Load##url") || pEnter;
        if (pEnter) {
            startnew(CoroutineFunc(this.LoadURL));
        }
        UI::EndDisabled();
    }

    bool loading = false;
    void LoadURL() {
        loading = true;
        string url = m_URL;
        log_info("Loading ghost from URL: " + url);
        Core::LoadGhostFromUrl(url, url);
        m_URL = "";
        loading = false;
    }

    void OnMapChange() override {
        m_URL = "";
    }
}

class PBTab : Tab {
    int pbTime;

    PBTab() {
        super("Near PB");
        pbTime = -1;
    }

    void DrawInner() override {
        UI::Text("Ranks Below PB");
    }

    void OnMapChange() override {
        pbTime = PlayerPBTime;
    }
}

class NearTime : Tab {
    NearTime() {
        super("Time");
    }

    void DrawInner() override {
        UI::Text(Name + "...");
    }
}

class AroundRank : Tab {
    AroundRank() {
        super("Rank");
    }

    void DrawInner() override {
        UI::Text(Name + "...");
    }
}

class Intervals : Tab {
    Intervals() {
        super("Between");
    }

    void DrawInner() override {
        UI::Text(Name + "...");
    }
}

bool isLoadingGhosts = false;

void LoadGhostsNear(uint time, uint nbGhosts) {
    isLoadingGhosts = true;
    startnew(_LoadGhostsNear, array<uint> = {time, nbGhosts});
}

void _LoadGhostsNear(ref@ r) {
    auto args = cast<array<uint>>(r);
    auto time = args[0];
    auto nbGhosts = args[1];
    if (g_GhostFinder is null) return;
    auto wsids = g_GhostFinder.FindAroundTime(time, nbGhosts);
    for (int i = 0; i < Math::Min(wsids.Length, nbGhosts); i++) {
        SendEvent_TMGame_Record_Toggle(wsids[i]);
    }
    // Cache::LoadGhostsForWsids(wsids, s_currMap);
    isLoadingGhosts = false;
}


bool IsGhostLoaded(Json::Value@ j) {
    int time = int(j['time']);
    auto mgr = GhostClipsMgr::Get(GetApp());
    for (uint i = 0; i < mgr.Ghosts.Length; i++) {
        auto gm = mgr.Ghosts[i].GhostModel;
        if (int(gm.RaceTime) == time) {
            string name = j['name'];
            if (gm.GhostNickname == name) {
                return true;
            }
        }
    }
    return false;
}


bool IsWSID(const string &in wsid) {
    if (wsid.Length != 36) return false;
    // check dashes assume the best (we error later in case of problem)
    if (wsid[8] != 0x2d) return false;
    if (wsid[13] != 0x2d) return false;
    if (wsid[18] != 0x2d) return false;
    if (wsid[23] != 0x2d) return false;
    return true;
}


// ! This only controls visuals for moving items. Not surfaces/physics.
// Copied from E++

const uint16 O_GAMESSCENE_TIME = GetOffset("ISceneVis", "ScenePhy") - 0xC; // offset at 0xD04, ScenePhy at 0xD10

namespace KinematicsControl {
    MemPatcher kinematicsControlPatch("89 91 04 0D 00 00 8B 05 ?? ?? ?? ?? 48 89 7C 24 28 4C 89 7C 24 20 85 C0 74 2D 8B FD 8B F0", {0}, {"90 90 90 90 90 90"});

    bool IsApplied {
        get {
            return kinematicsControlPatch.IsApplied;
        }
        set {
            kinematicsControlPatch.IsApplied = value;
        }
    }

    void SetKinematicsTime(CGameCtnApp@ app, uint newSceneTime) {
        if (app is null || app.GameScene is null) return;
        Dev::SetOffset(app.GameScene, O_GAMESSCENE_TIME, newSceneTime);
    }
}


AnimMgr@ lbAnimMgr;

void UpdateDrawLetterboxBars() {
    if (lbAnimMgr is null) @lbAnimMgr = AnimMgr(false, 250.);
    if (lbAnimMgr.Update(IsSpectatingGhost())) {
        nvg_DrawLetterbox(lbAnimMgr.Progress);
    }
}

const float lbPctFromEdge = 0.10;

void nvg_DrawLetterbox(float t) {
    float screenH = Display::GetHeight();
    float screenW = Display::GetWidth();
    float lbHeight = lbPctFromEdge * screenH;
    float lbTopPos = Math::Lerp(-lbHeight, 0, t);
    float lbBottomPos = Math::Lerp(screenH, screenH - lbHeight, t);
    nvg::Reset();

    nvg::BeginPath();
    nvg::FillColor(vec4(0, 0, 0, 1));
    nvg::Rect(vec2(0, lbTopPos), vec2(screenW, lbHeight));
    nvg::Fill();
    nvg::ClosePath();

    nvg::BeginPath();
    nvg::FillColor(vec4(0, 0, 0, 1));
    nvg::Rect(vec2(0, lbBottomPos), vec2(screenW, lbHeight));
    nvg::Fill();
    nvg::ClosePath();

    nvg::BeginPath();
    nvg::Rect(vec2(-100), vec2(0));
    nvg::ClosePath();
}

class AnimMgr {
    float t = 0.0;
    float animOut = 0.0;
    float animDuration;
    bool lastGrowing = false;
    uint lastGrowingChange = 0;
    uint lastGrowingCheck = 0;

    AnimMgr(bool startOpen = false, float duration = 250.0) {
        t = startOpen ? 1.0 : 0.0;
        animOut = t;
        animDuration = duration;
    }

    void SetAt(float newT) {
        t = newT;
        lastGrowingChange = Time::Now;
    }

    // return true if
    bool Update(bool growing, float clampMax = 1.0) {
        if (lastGrowingChange == 0) lastGrowingChange = Time::Now;
        if (lastGrowingCheck == 0) lastGrowingCheck = Time::Now;

        float delta = float(int(Time::Now) - int(lastGrowingCheck)) / animDuration;
        delta = Math::Min(delta, 0.2);
        lastGrowingCheck = Time::Now;

        float sign = growing ? 1.0 : -1.0;
        t = Math::Clamp(t + sign * delta, 0.0, 1.0);
        if (lastGrowing != growing) {
            lastGrowing = growing;
            lastGrowingChange = Time::Now;
        }

        // QuadOut
        animOut = -(t * (t - 2.));
        animOut = Math::Min(clampMax, animOut);
        return animOut > 0.;
    }

    float Progress {
        get {
            return animOut;
        }
    }

    bool IsDone {
        get {
            return animOut >= 1.0;
        }
    }
}


enum LogLevel {
    Error,
    Warning,
    Info,
    Trace,
    Debug
}

void log_info(const string &in msg) {
    if (S_LogLevel >= LogLevel::Info)
        print("[INFO] " + msg);
}
void log_error(const string &in msg) {
    if (S_LogLevel >= LogLevel::Error)
        error("[ERROR] " + msg);
}
void log_warn(const string &in msg) {
    if (S_LogLevel >= LogLevel::Warning)
        warn("[WARNING] " + msg);
}
void log_trace(const string &in msg) {
    if (S_LogLevel >= LogLevel::Trace)
        trace("[TRACE] " + msg);
}
void log_debug(const string &in msg) {
    if (S_LogLevel >= LogLevel::Debug)
        trace("[DEBUG] " + msg);
}


// decayRate in [1, 25]; higher = snappier
// use like: a = SmoothFollow(a, b, dt, 8.0);
float SmoothFollow(float current, float target, float dt, float decayRate = 8.0) {
    return target + (current - target) * Math::Clamp(Math::Exp(decayRate * dt * -1.0), 0.0, 1.0);
}

namespace MathX {
    // alternate clamp that does not throw
    float Clamp(float value, float min, float max) {
        if (value < min) return min;
        if (value > max) return max;
        return value;
    }

    // alternate clamp that does not throw
    int Clamp(int value, int min, int max) {
        if (value < min) return min;
        if (value > max) return max;
        return value;
    }
}


// ! From E++

class MemPatcher {
    string patternDisplay;
    protected string[]@ patterns;
    protected string[]@ newBytes;
    protected string[] origBytes;
    protected string[]@ expected;
    protected uint16[]@ offsets;
    protected bool applied;
    uint64 ptr;

    MemPatcher(const string &in pattern, uint16[]@ offsets, string[]@ newBytes, string[]@ expected = {}) {
        Setup({pattern}, offsets, newBytes, expected);
    }

    // multiple patterns are for incompatible game updates
    MemPatcher(string[]@ patterns, uint16[]@ offsets, string[]@ newBytes, string[]@ expected = {}) {
        Setup(patterns, offsets, newBytes, expected);
    }

    protected void Setup(string[]@ patterns, uint16[]@ offsets, string[]@ newBytes, string[]@ expected = {}) {
        @this.patterns = patterns;
        patternDisplay = Json::Write(patterns.ToJson());
        @this.newBytes = newBytes;
        @this.offsets = offsets;
        @this.expected = expected;
        this.origBytes.Resize(newBytes.Length);
        FindPatternSetPtr();
        applied = false;
        if (ptr == 0) {
            NotifyError("MemPatcher: Pattern(s) not found: " + Json::Write(patterns.ToJson()));
        }
    }

    ~MemPatcher() {
        Unapply();
    }

    protected void FindPatternSetPtr() {
        origBytes.Resize(newBytes.Length);
        for (uint i = 0; i < patterns.Length; i++) {
            ptr = Dev::FindPattern(patterns[i]);
            if (ptr != 0) {
                trace('Found: ' + patterns[i] + ' at ' + Text::FormatPointer(ptr));
                for (uint j = 0; j < newBytes.Length; j++) {
                    origBytes[j] = Dev::Read(ptr + offsets[j], (newBytes[j].Trim().Length + 1) / 3);
                }
                break;
            }
        }
    }

    bool get_IsApplied() {
        return applied;
    }
    void set_IsApplied(bool value) {
        if (value) Apply();
        else Unapply();
    }

    void Apply() {
        if (applied || ptr == 0) return;
        applied = true;
        for (uint i = 0; i < newBytes.Length; i++) {
            // optional check for expected bytes
            if (expected.Length > i && expected[i] != "") {
                if (newBytes[i].Length == 0) {
                    throw("empty newBytes passed");
                }
                string orig = Dev::Read(ptr + offsets[i], (newBytes[i].Trim().Length + 1) / 3);
                if (orig != expected[i]) {
                    NotifyError("MemPatcher: Expected " + expected[i] + " at " + offsets[i] + " but found " + orig);
                    return;
                }
            }
            // we already read origBytes on initialization (prevents restoring a patched value if multiple plugins touch the same thing);
            auto expectedOrig = Dev::Patch(ptr + offsets[i], newBytes[i]);
            if (i >= origBytes.Length || origBytes[i] != expectedOrig) {
                warn("MemPatcher: Patching failed at +0x" + Text::Format("%04x", offsets[i]) + " with " + newBytes[i] + " (was " + expectedOrig + ", expected " + (origBytes.Length > i ? origBytes[i] : "UNKNOWN") + ")");
            }
            // origBytes[i] = Dev::Patch(ptr + offsets[i], newBytes[i]);
            log_trace('Patched: ' + patternDisplay + ' at +0x' + Text::Format("%04x", offsets[i]) + ' with ' + newBytes[i] + ' (was ' + origBytes[i] + ')');
        }
    }

    void Unapply() {
        if (!applied || ptr == 0) return;
        applied = false;
        for (uint i = 0; i < newBytes.Length; i++) {
            Dev::Patch(ptr + offsets[i], origBytes[i]);
        }
    }
}


void CleanupGhostScript(CGameGhostScript@ gs) {
    if (gs is null) return;
    Dev::SetOffset(gs, 0x20, uint64(0));
    gs.MwAddRef();
    gs.MwRelease();
}

CGameGhostScript@ CreateGhostScript(CGameCtnGhost@ g) {
    auto gs = CGameGhostScript();
    auto gPtr = Dev_GetPointerForNod(g);
    Dev::SetOffset(gs, 0x18, uint(-1));
    Dev::SetOffset(gs, 0x1C, uint(0));
    Dev::SetOffset(gs, 0x20, gPtr);
    // CTmRaceResultNod goes here, but keeping it null is fine for ghost upload.
    // The struct shrank from 0x58 to 0x38 (CGameGhostScript, per the reflection dump in
    // OpenplanetNext.json); zeroing out to 0x50 was writing 0x20 bytes past the end and
    // corrupting the heap (crash on 'Save ghost for later', issue #39). Only fields that
    // still exist are zeroed now.
    Dev::SetOffset(gs, 0x28, uint64(0));
    Dev::SetOffset(gs, 0x30, uint64(0));

#if DEV
    // auto ptr = Text::FormatPointer(Dev_GetPointerForNod(gs));
    // print(ptr);
    // IO::SetClipboard(ptr);
    // UI::ShowNotification("Copied: " + ptr);
#endif
    return gs;
}


/*

    size: 0x58

    0x18: MwId, 0x1C: junk
    0x20: CGameCtnGhost
    0x28: CTmRaceResultNod
    0x30: 0
    0x38: unused 0x58d00a;
    0x40: 0
    0x48: unused 0xf92064;
    0x50: 0
*/


class ResetHook : MLHook::HookMLEventsByType {
    ResetHook() {
        super("RaceMenuEvent_NextMap");
    }

    void OnEvent(MLHook::PendingEvent@ event) override {
        if (scrubberMgr !is null) {
            scrubberMgr.ResetAll();
        }
    }
}

class ToggleHook : MLHook::HookMLEventsByType {
    ToggleHook() {
        super("TMGame_Record_ToggleGhost");
        Meta::StartWithRunContext(Meta::RunContext::BeforeScripts, CoroutineFunc(this.ClearDebounce));
    }

    dictionary debounceToggles;
    void ClearDebounce() {
        while (true) {
            yield();
            debounceToggles.DeleteAll();
        }
    }

    void OnEvent(MLHook::PendingEvent@ event) override {
        log_debug('got event: ' + event.type);
        if (event.type.EndsWith("PB")) {
            OnTogglePB();
        } else {
            startnew(CoroutineFuncUserdataString(OnToggleGhost), event.data[0]);
        }
    }

    void OnTogglePB() {

    }

    void OnToggleGhost(const string &in wsid) {
        if (debounceToggles.Exists(wsid)) return;
        debounceToggles[wsid] = true;
        auto mgr = GhostClipsMgr::Get(GetApp());
        if (mgr is null) return;

        if (!ghostWsidsLoaded.Exists(wsid)) {
            // then we are adding it
            // Update_ML_SetGhostLoading(wsid);
            // log_debug("DEBUG toggling ghost loading: " + wsid);
            yield();
            startnew(Update_ML_SyncAll);
            return;
        }
        log_debug("DEBUG on toggle ghost: " + wsid);
        // we want to find the fastest ghost with this WSID so we can remove all instances of it
        int bestTime = -1;
        int[] bestIds;
        string login = NadeoServices::AccountIdToLogin(wsid);
        for (uint i = 0; i < mgr.Ghosts.Length; i++) {
            auto g = mgr.Ghosts[i].GhostModel;
            if (g.GhostLogin != login) continue;
            if (bestTime < 0 || int(g.RaceTime) < bestTime) {
                bestIds.RemoveRange(0, bestIds.Length);
                bestIds.InsertLast(GhostClipsMgr::GetInstanceIdAtIx(mgr, i));
            } else if (int(g.RaceTime) == bestTime) {
                bestIds.InsertLast(GhostClipsMgr::GetInstanceIdAtIx(mgr, i));
            }
        }
        // now remove all ghosts at these ixs but do it backwards
        auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
        for (int i = bestIds.Length - 1; i >= 0; i--) {
            ps.GhostMgr.Ghost_Remove(bestIds[i]);
        }
        Update_ML_SetGhostUnloaded(wsid);
        yield();
        startnew(Update_ML_SyncAll);
    }

    /**
     * research re finding ghost offset
     * from CPlugEntRecordData (0x911f000): 0x40,0x10
     *
     */
}

class SpectateHook : MLHook::HookMLEventsByType {
    SpectateHook() {
        super("TMGame_Record_Spectate");
    }

    void OnEvent(MLHook::PendingEvent@ event) override {
        print("TMGame_Record_Spectate: " + event.data[0]);
        startnew(CoroutineFuncUserdata(this.AfterSpectate), event);
    }

    uint lastLoadSpectate = Time::Now;
    string lastLoadWsid = "";
    void AfterSpectate(ref@ r) {
        if (g_SaveGhostTab is null) warn("AfterSpectate got null g_SaveGhostTab?!");
        else g_SaveGhostTab.StartWatchGhostsLoopLoop();

        if (true) return;

        // ! unreachable

        auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
        if (ps is null) return;

        auto mgr = GhostClipsMgr::Get(GetApp());
        auto nbGhosts = mgr.Ghosts.Length;

        auto event = cast<MLHook::PendingEvent>(r);
        if (event.data.Length < 1) return;
        string wsid = event.data[0];
        if (wsid.Length != 36) return;

        if (IsSpectatingGhost()) {
            auto currSpecId = GetCurrentlySpecdGhostInstanceId(ps);
            NGameGhostClips_SClipPlayerGhost@ g = GhostClipsMgr::GetGhostFromInstanceId(mgr, currSpecId);
            if (g !is null) {
                // we want to unspectate this player, but not load a ghost.
                if (NadeoServices::LoginToAccountId(g.GhostModel.GhostLogin) == wsid) {
                    // sleep(100);
                    // ExitSpectatingGhost();
                    if (scrubberMgr !is null) scrubberMgr.ResetAll();
                    return;
                }
            }
        }

        @mgr = null;

        if (Time::Now - lastLoadSpectate <= 100 && lastLoadWsid == wsid) return;

        lastLoadSpectate = Time::Now;
        lastLoadWsid = wsid;

        // since we got a request to spectate a ghost, we want to undo that and manage it ourselves
        // wait a bit to give ML time to process request
        // sleep(100);

        // this abadons the load + spectate ghost request on ML size; we then want to re-spectate the ghost
        auto currSpec = GetCurrentlySpecdGhostInstanceId(ps);
        if (IsSpectatingGhost()) {
            // g_BlockNextGhostsSetTimeReset = true;
            g_BlockNextGhostsSetTimeAny = true;
            g_BlockNextClearForcedTarget = true;
        }
        // ExitSpectatingGhost();


        // while (GetApp().PlaygroundScript !is null && mgr.Ghosts.Length == nbGhosts) yield();
        // Cache::LoadGhostsForWsids({wsid}, CurrentMap);
        // ghost was added
        auto mgr2 = GhostClipsMgr::Get(GetApp());
        auto ps2 = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
        if (mgr2 is null || ps2 is null) return;

        // return;
        // if (scrubberMgr !is null) {
        //     scrubberMgr.ResetAll();
        // }

        // todo: if doing PB detection in future, we cannot test the ghost name. We should instead use the name of the ghost in clip[0] which is always pb if it's loaded/shown.
        /*
        for (uint i = nbGhosts; i < mgr2.Ghosts.Length; i++) {
            if (mgr2.Ghosts[i].GhostModel.GhostNickname.StartsWith("$")) continue;
            if (wsid == LoginToWSID(mgr2.Ghosts[i].GhostModel.GhostLogin)) {
                g_SaveGhostTab.SpectateGhost(i);
                return;
            }
        }
        // test from 0 now instead of nbGhosts
        for (uint i = 0; i < mgr2.Ghosts.Length; i++) {
            if (mgr2.Ghosts[i].GhostModel.GhostNickname.StartsWith("$")) continue;
            if (wsid == LoginToWSID(mgr2.Ghosts[i].GhostModel.GhostLogin)) {
                g_SaveGhostTab.SpectateGhost(i);
                return;
            }
        }
        */

        dev_trace("g_AllowNextForceGhostDespiteNowBlock = true;");
        g_AllowNextForceGhostDespiteNowBlock = true;

        // otherwise keep current spec
        // startnew(CoroutineFuncUserdataUint64(this.FindAndSpec), uint64(currSpec));
    }

    // disabled / unused
    void FindAndSpec(uint64 instId64) {
        if (true) return;
        // yield();
        // yield();
        // yield();
        yield();
        auto id = uint(instId64);
        print("find inst id: " + id);
        if (id == 0x0FF00000) return;
        auto mgr = GhostClipsMgr::Get(GetApp());
        if (mgr is null) return;
        // scrubberMgr.SetProgress(lastExitPauseAt);
        for (uint i = 0; i < mgr.Ghosts.Length; i++) {
            if (GhostClipsMgr::GetInstanceIdAtIx(mgr, i) == id) {
                g_SaveGhostTab.SpectateGhost(i);
                print('inst id found at ix: ' + i);
                return;
            }
        }
        print('inst id not found');
    }
}

// disable this for now,
void Update_ML_SetSpectateID(const string &in wsid) {
    // MLHook::Queue_MessageManialinkPlayground(SetFocusedRecord_PageUID, {"SetSpectating", wsid});
}

dictionary ghostWsidsLoading;
dictionary ghostWsidsLoaded;

void Update_ML_SetGhostLoading(const string &in wsid) {
    if (ghostWsidsLoaded.Exists(wsid)) ghostWsidsLoaded.Delete(wsid);
    ghostWsidsLoading[wsid] = true;
    MLHook::Queue_MessageManialinkPlayground(SetFocusedRecord_PageUID, {"SetGhostLoading", wsid});
}

void Update_ML_SetGhostLoaded(const string &in wsid) {
    if (ghostWsidsLoading.Exists(wsid)) ghostWsidsLoading.Delete(wsid);
    ghostWsidsLoaded[wsid] = true;
    MLHook::Queue_MessageManialinkPlayground(SetFocusedRecord_PageUID, {"SetGhostLoaded", wsid});
}

void Update_ML_SetGhostUnloaded(const string &in wsid) {
    if (ghostWsidsLoaded.Exists(wsid)) ghostWsidsLoaded.Delete(wsid);
    MLHook::Queue_MessageManialinkPlayground(SetFocusedRecord_PageUID, {"SetGhostUnloaded", wsid});
}

// ! note: ML page disabled atm, so we're only maintaining ghostWsidsLoaded
void Update_ML_SyncAll() {
    ghostWsidsLoaded.DeleteAll();
    auto mgr = GhostClipsMgr::Get(GetApp());
    if (mgr is null) return;
    for (uint i = 0; i < mgr.Ghosts.Length; i++) {
        auto g = mgr.Ghosts[i].GhostModel;
        if (g.GhostNickname.StartsWith("$")) continue;
        auto wsid = NadeoServices::LoginToAccountId(g.GhostLogin);
        ghostWsidsLoaded[wsid] = true;
    }
    auto wsids = ghostWsidsLoaded.GetKeys();
    for (uint i = 0; i < wsids.Length; i++) {
        Update_ML_SetGhostLoaded(wsids[i]);
    }
}


// ! Near finishes cars can flicker due to predictions about where the car will be next frame (or something like that)
// We can avoid this by disabling some writes to +0x338
// Note: this looks like offset 0x328 in GhostClips.as (O_GHOSTCLIPPLAYER_CURR_TIME3)
namespace NoFlashCar {
    const string Set338Pattern1 = "03 00 00 F3 0F 11 91 ?? 03 00 00 76";
    const uint16 Set338P1Offset = 3;
    const string Set338Pattern2 = "CD CC 4C 3E F3 0F 11 89 ?? 03 00 00 C3";
    const uint16 Set338P2Offset = 4;

    MemPatcher MP_Set338Pattern1 = MemPatcher(Set338Pattern1, {Set338P1Offset}, {"90 90 90 90 90 90 90 90"});
    MemPatcher MP_Set338Pattern2 = MemPatcher(Set338Pattern2, {Set338P2Offset}, {"90 90 90 90 90 90 90 90"});

    bool IsApplied {
        get {
            return MP_Set338Pattern1.IsApplied && MP_Set338Pattern2.IsApplied;
        }
        set {
            MP_Set338Pattern1.IsApplied = value;
            MP_Set338Pattern2.IsApplied = value;
        }
    }
}



/*

Trackmania.exe.text+FFF869 - 0F28 D0               - movaps xmm2,xmm0
Trackmania.exe.text+FFF86C - F3 0F59 D1            - mulss xmm2,xmm1
Trackmania.exe.text+FFF870 - F3 0F59 91 B8010000   - mulss xmm2,[rcx+000001B8]
Trackmania.exe.text+FFF878 - F3 0F58 91 38030000   - addss xmm2,[rcx+00000338]
Trackmania.exe.text+FFF880 - F3 0F11 91 38030000   - movss [rcx+00000338],xmm2 { Nop this (1/2) to avoid writing predictively to 0x338
 }
Trackmania.exe.text+FFF888 - 76 17                 - jna Trackmania.exe.text+FFF8A1
Trackmania.exe.text+FFF88A - 0F2F 91 30030000      - comiss xmm2,[rcx+00000330]
Trackmania.exe.text+FFF891 - 72 0E                 - jb Trackmania.exe.text+FFF8A1
Trackmania.exe.text+FFF893 - E8 28F1FFFF           - call Trackmania.exe.text+FFE9C0

0F 28 D0 F3 0F 59 D1 F3 0F 59 91 B8 01 00 00 F3 0F 58 91 38 03 00 00 F3 0F 11 91 38 03 00 00 76 17
        v 3 bs   v mov xmm2 to 0x338
unique: 03 00 00 F3 0F 11 91 ?? 03 00 00 76
offset: 3, len: 8


Trackmania.exe.text+FFEA0B - F3 0F11 89 38030000   - movss [rcx+00000338],xmm1 {
 }
Trackmania.exe.text+FFEA13 - C7 81 3C030000 00000000 - mov [rcx+0000033C],00000000 { 0 }
Trackmania.exe.text+FFEA1D - C3                    - ret
Trackmania.exe.text+FFEA1E - 0F2F 15 2F8FCE00      - comiss xmm2,[Trackmania.exe.rdata+3AA954] { (0.20) }
Trackmania.exe.text+FFEA25 - 76 0A                 - jna Trackmania.exe.text+FFEA31
Trackmania.exe.text+FFEA27 - C7 81 3C030000 CDCC4C3E - mov [rcx+0000033C],3E4CCCCD { 0.20 }
Trackmania.exe.text+FFEA31 - F3 0F11 89 38030000   - movss [rcx+00000338],xmm1 { Nop this (2/2) to avoid writing predictively to 0x338
 }
Trackmania.exe.text+FFEA39 - C3                    - ret

F3 0F 11 89 38 03 00 00 C7 81 3C 03 00 00 00 00 00 00 C3 0F 2F 15 2F 8F CE 00 76 0A C7 81 3C 03 00 00 CD CC 4C 3E F3 0F 11 89 38 03 00 00 C3

v float     v write to 0x338
CD CC 4C 3E F3 0F 11 89 ?? 03 00 00
unique: CD CC 4C 3E F3 0F 11 89 ?? 03 00 00
offset: 4,

*/



const double TAU = 6.28318530717958647692;
// this does not seem to be expensive
const float nTextStrokeCopies = 32;

void DrawTextWithStroke(const vec2 &in pos, const string &in text, vec4 textColor, float strokeWidth, vec4 strokeColor = vec4(0, 0, 0, 1)) {
    nvg::FillColor(strokeColor);
    for (float i = 0; i < nTextStrokeCopies; i++) {
        float angle = TAU * float(i) / nTextStrokeCopies;
        vec2 offs = vec2(Math::Sin(angle), Math::Cos(angle)) * strokeWidth;
        nvg::Text(pos + offs, text);
    }
    nvg::FillColor(textColor);
    nvg::Text(pos, text);
}

// int g_nvgFont = nvg::LoadFont("DroidSans-Bold.ttf");
// const float TAU = 6.283185307179586;

const vec4 c_black = vec4(0, 0, 0, 1);
const vec4 c_transparent = vec4(0);
const vec4 c_half_transparent = vec4(1, 1, 1, .5);
const vec4 c_white = vec4(1);
const vec4 c_red = vec4(1, 0, 0, 1);
const vec4 c_green = vec4(0, 1, 0, 1);
const vec4 c_blue = vec4(0, 0, 1, 1);

void DrawDebugRect(vec2 pos, vec2 size, vec4 col = vec4(1, .5, 0, 1)) {
    nvg::BeginPath();
    nvg::Rect(pos, size);
    nvg::StrokeColor(col);
    nvg::Stroke();
    nvg::ClosePath();
}

void DrawDebugCircle(vec2 pos, vec2 size, vec4 col = vec4(1, .5, 0, 1)) {
    nvg::BeginPath();
    nvg::Ellipse(pos, size.x, size.y);
    nvg::StrokeColor(col);
    nvg::Stroke();
    nvg::FillColor(col * c_half_transparent);
    nvg::Fill();
    nvg::ClosePath();
}


CMwNod@ Dev_GetOffsetNodSafer(CMwNod@ nod, uint16 offset) {
    uint64 ptr = Dev::GetOffsetUint64(nod, offset);
    if (ptr > 0 && ptr % 8 == 0) {
        return Dev::GetOffsetNod(nod, offset);
    }
    return null;
}


CGameScoreAndLeaderBoardManagerScript@ GetScoreMgr(CGameCtnApp@ app) {
    try {
        return app.Network.ClientManiaAppPlayground.ScoreMgr;
    } catch { return null; }
}

MwId UserId {
    get {
        auto userMgr = GetApp().Network.ClientManiaAppPlayground.UserMgr;
        if (userMgr is null || userMgr.Users.Length < 1) return MwId(256);
        return userMgr.Users[0].Id;
    }
}

int PlayerPBTime {
    get {
        auto app = GetApp();
        auto map = app.RootMap;
        if (map is null) return -1;
        auto mapInfo = map.MapInfo;
        auto scoreMgr = GetScoreMgr(app);
        if (scoreMgr is null) return -1;
        return scoreMgr.Map_GetRecord_v2(UserId, mapInfo.MapUid, "PersonalBest", "", "TimeAttack", "");
    }
}


[Setting category="Scrubber Size / Pos" name="Show when UI off"]
bool S_ScrubberWhenUIOff = true;

[Setting category="Scrubber Size / Pos" name="Show when Overlay off"]
bool S_ScrubberWhenOverlayOff = true;

[Setting category="Scrubber Size / Pos" name="Center Scrubber (X axis; \\$f80Overrides X Position\\$z)"]
bool S_ScrubberCenterX = true;

[Setting category="Scrubber Size / Pos" name="X position (relative to screen)" min=0 max=1]
float S_XPosRel = 0.25;

[Setting category="Scrubber Size / Pos" name="Y position (relative to screen)" min=0 max=1]
float S_YPosRel = 0.94;

[Setting category="Scrubber Size / Pos" name="Width (relative to screen)" min=0 max=1]
float S_XWidth = 0.65;

[Setting category="Scrubber Size / Pos" name="Background Alpha" min=0 max=1]
float S_ScrubberBgAlpha = 1.0;

[Setting category="Scrubber Size / Pos" name="Text Color" color]
vec4 S_TextColor = vec4(1);

enum Font {
    Std = 0, Bold = 1, Large = 2, Larger = 3, Mono = 4
}

[Setting category="Scrubber Size / Pos" name="Font Size"]
Font S_FontSize = Font::Large;

[Setting category="Scrubber Size / Pos" name="Show the advanced tools above the scrubber"]
bool S_ForceShowAdvOnTop = false;

[Setting category="Scrubber Size / Pos" name="Always show advanced tools"]
bool S_AlwaysShowAdv = false;

[Setting category="Scrubber Size / Pos" name="After hover hide delay" min=0 max=10000 description="When driving, the scrubber will auto-disappear after this many miliseconds."]
uint S_HoverHideDelay = 2500;

[Setting category="Scrubber Size / Pos" name="Never hide the scrubber" description="Overrides hover hide delay"]
bool S_NeverHideScrubber = false;




bool g_ThrowOnDoPause = false;



UI::Font@ GetCurrFont() {
    if (S_FontSize == Font::Std) return g_fontStd;
    if (S_FontSize == Font::Bold) return g_fontBold;
    if (S_FontSize == Font::Large) return g_fontLarge;
    if (S_FontSize == Font::Larger) return g_fontLarger;
    if (S_FontSize == Font::Mono) return g_fontMono;
    return g_fontStd;
}

float GetCurrFontSize() {
    if (S_FontSize == Font::Std) return 16.;
    if (S_FontSize == Font::Bold) return 16.;
    if (S_FontSize == Font::Large) return 20.;
    if (S_FontSize == Font::Larger) return 26.;
    if (S_FontSize == Font::Mono) return 16.;
    return 16.;
}


bool IsPauseMenuOpen() {
    auto net = GetApp().Network;
    try {
        return net.PlaygroundClientScriptAPI.IsInGameMenuDisplayed;
    } catch {}
    return false;
}


namespace ScrubberWindow {
    vec2 screen;
    vec2 screenScaled;
    vec2 spacing;
    // frame padding
    vec2 fp;
    vec2 pos;
    vec2 size;
    float ySize;

    const int WindowFlags = UI::WindowFlags::NoTitleBar | UI::WindowFlags::NoResize;

    // pushes font, updates variables for screen stuff
    void BeforeRender() {
        UI::PushFont(GetCurrFont());

        screen = vec2(Display::GetWidth(), Display::GetHeight());
        screenScaled = screen / UI::GetScale();
        spacing = UI::GetStyleVarVec2(UI::StyleVar::ItemSpacing);
        fp = UI::GetStyleVarVec2(UI::StyleVar::FramePadding);
        ySize = (UI::GetFrameHeightWithSpacing() + spacing.y + fp.y) / UI::GetScale();
        pos = (screenScaled - vec2(S_XWidth * screenScaled.x, ySize)) * vec2(S_ScrubberCenterX ? 0.5 : S_XPosRel, S_YPosRel);
        size = screenScaled * vec2(S_XWidth, 0);
        size.y = ySize;
    }

    void SetUpWindow() {
        auto bgCol = UI::GetStyleColor(UI::Col::WindowBg);
        auto frameBgCol = UI::GetStyleColor(UI::Col::FrameBg);
        auto frameABgCol = UI::GetStyleColor(UI::Col::FrameBgActive);
        auto frameHBgCol = UI::GetStyleColor(UI::Col::FrameBgHovered);
        bgCol.w *= S_ScrubberBgAlpha;
        frameBgCol.w *= S_ScrubberBgAlpha;
        frameHBgCol.w *= S_ScrubberBgAlpha;
        frameABgCol.w *= S_ScrubberBgAlpha;
        UI::PushStyleColor(UI::Col::WindowBg, bgCol);
        UI::PushStyleColor(UI::Col::Text, S_TextColor);
        UI::PushStyleColor(UI::Col::FrameBg, frameBgCol);
        UI::PushStyleColor(UI::Col::FrameBgActive, frameABgCol);
        UI::PushStyleColor(UI::Col::FrameBgHovered, frameHBgCol);
        UI::SetNextWindowSize(int(size.x), 0 /*int(size.y)*/, UI::Cond::Always);
        UI::SetNextWindowPos(int(pos.x), int(pos.y), UI::Cond::Always);
    }

    void AfterWindowEnd() {
        UI::PopStyleColor(5);
        UI::PopFont();
    }
}


void DrawInputsForVisId(uint targetVisId) {
    CSceneVehicleVis@[] viss = VehicleState::GetAllVis(GetApp().GameScene);
    CSceneVehicleVis@ found;
    for (uint i = 0; i < viss.Length; i++) {
        auto vis = viss[i];
        auto visId = Dev::GetOffsetUint32(vis, 0);
        if (visId == targetVisId) {
            @found = vis;
            break;
        }
    }
    if (found !is null) {
        auto inputsSize = vec2(S_InputsHeight * 2, S_InputsHeight) * ScrubberWindow::screen.y;
        auto inputsPos = (ScrubberWindow::screen - inputsSize) * vec2(S_InputsPosX, S_InputsPosY);
        inputsPos += inputsSize;
        nvg::Translate(inputsPos);
        Inputs::DrawInputs(found.AsyncState, inputsSize);
        nvg::ResetTransform();
    }
}


double maxTime = 0.;
double maxTimePre = 0.;
uint lastHover;
bool showAdvanced = false;
uint lastDraw_StartTime = 0;

void DrawScrubber() {
    // check visibility before branching for GPS scrubbing
    if (!S_ScrubberWhenOverlayOff && !UI::IsOverlayShown()) return;
    if (!S_ScrubberWhenUIOff && !UI::IsGameUIVisible()) return;
    // we'll need to refer to a bunch of things in the app
    auto app = GetApp();
    // curr pg first -- required for normal and gps scrubbing
    auto cp = cast<CSmArenaClient>(app.CurrentPlayground);
    if (cp is null) return;
    // don't show any scrubber if we're in a menu
    if (IsPauseMenuOpen()) return;

    // if we are in an active GPS clip, we want to show the special GPS scrubber (reduced features)
    if (GPSScrubbing::Active) {
        // trace("GPS Scrubber Active");
        GPSScrubbing::DrawScrubber();
        return;
    }
    // if we're not in a GPS clip, we can proceed with the normal scrubber
    // ... which only works in solo
    auto ps = cast<CSmArenaRulesMode>(app.PlaygroundScript);
    if (ps is null) return;

    if (S_AutoUnlockTimelineSolo) CheckUpdateAutoUnlockTimelineSolo(ps, app.Editor);

    bool isSpectating = IsSpectatingGhost();

    auto player = cp.Players.Length > 0 ? cast<CSmPlayer>(cp.Players[0]) : null;
    auto playerStartTime = player !is null ? player.StartTime : 0;
    // don't show during finish sequence
    if (ps.UIManager.UIAll.UISequence == CGamePlaygroundUIConfig::EUISequence::Finish) return;
    if (UI::CurrentActionMap() == "MenuInputsMap") return;

    ScrubberWindow::BeforeRender();

    if (S_NeverHideScrubber || scrubberMgr.isScrubbing || (
        // check that we are hovering the scrubber area BUT we are not interacting with another imgui element
        int(app.InputPort.MouseVisibility) == 0 // 0 = Auto; 1 = ForceHidden; 2 = ForceShow
        && Within(UI::GetMousePos() / UI::GetScale(), vec4(ScrubberWindow::pos, ScrubberWindow::size))
    )) {
        lastHover = Time::Now;
    }

    bool showBeforeStart = S_ShowScrubberBeforeStart && (
        (int(ps.StartTime) - ps.Now) > 0
        || uint(playerStartTime) > ps.Now
    );
    bool showScrubber = isSpectating || showBeforeStart || (Time::Now - lastHover) < S_HoverHideDelay;
    auto @mgr = GhostClipsMgr::Get(app);
    showScrubber = showScrubber && scrubberMgr !is null;
    showScrubber = showScrubber && mgr !is null;
    if (!showScrubber) {
        UI::PopFont();
        return;
    }

    auto nbGhosts = mgr.Ghosts.Length;

    bool showInputs = isSpectating && S_ShowInputsWhileSpectatingGhosts
        && (UI::IsGameUIVisible() || S_ShowInputsWhenUIHidden)
        && (!S_HideInputsIfOnlyGhost || nbGhosts > 1)
        && nbGhosts > 0 && ps !is null;
    if (showInputs) {
        auto instId = GetCurrentlySpecdGhostInstanceId(ps);
        auto g = GhostClipsMgr::GetGhostFromInstanceId(mgr, instId);
        if (g !is null) {
            auto ghostVisId = Dev::GetOffsetUint32(g, 0x0);
            if (ghostVisId < 0x0F000000 && ghostVisId & 0x04000000 != 0) {
#if DEPENDENCY_DASHBOARD && ENABLE_NEW_DASHBOARD
                if (Meta::GetPluginFromID("Dashboard").Enabled) {
                    Dashboard::InformCurrentEntityId(ghostVisId);
                }
#else
                DrawInputsForVisId(ghostVisId);
#endif
            }
        }
    }

    bool drawAdvOnTop = S_ForceShowAdvOnTop || (ScrubberWindow::pos.y + (ScrubberWindow::ySize * 2.) / UI::GetScale() > ScrubberWindow::screen.y);
    if (drawAdvOnTop && ShowAdvancedTools()) ScrubberWindow::pos.y -= (ScrubberWindow::ySize - (ScrubberWindow::spacing.y + ScrubberWindow::fp.y) / UI::GetScale());

    ScrubberWindow::SetUpWindow();

    if (UI::Begin("scrubber", ScrubberWindow::WindowFlags)) {
        bool ghostsNotVisible = !GetGhostVisibility();

        double startTime = Math::Max(playerStartTime, lastGhostsStartOrSpawnTime);
        lastDraw_StartTime = uint(startTime);
        // need double precision everywhere here to avoid last digit flicker (ps.Now is often in the millions)
        double t = (double(ps.Now) - startTime) + double(scrubberMgr.subSecondOffset);
        // auto setProg = UI::ProgressBar(t, vec2(-1, 0), Text::Format("%.2f %%", t * 100));
        auto btnWidth = Math::Lerp(40., 50., Math::Clamp(Math::InvLerp(1920., 3440., ScrubberWindow::screen.x), 0., 1.))
            * (GetCurrFontSize() / 16.) * UI::GetScale();
        auto btnWidthFull = btnWidth + ScrubberWindow::spacing.x;
        float setProg = scrubberMgr.pauseAt;
        // if the scrubber is in the reset position, just use the current time.
        // this can happen when spectating ghosts + unlock timeline at the same time.
        if (scrubberMgr.pauseAt == 0.0) setProg = MaxD(t, -2000.0);
        if (Math::Abs(t - setProg) > 2.0) {
            log_debug('t and setprog differet at init: ' + vec2(t, setProg).ToString() + "; " + ps.Now + ", " + playerStartTime + ", " + lastGhostsStartOrSpawnTime);
            // setProg = t;
        }

        if (ShowAdvancedTools() && drawAdvOnTop) {
            setProg = DrawAdvancedScrubberExtras(ps, btnWidth, isSpectating, setProg);
        }

        bool clickTogglePause = false;


#if DEV
        nvg::StrokeWidth(4.0);
        // DrawDebugRect(UI::GetWindowPos() + UI::GetCursorPos(), vec2(btnWidth, GetCurrFontSize() + fp.y * 2.), c_red);
        nvg::StrokeWidth(2.0);
#endif
        bool expand = UI::Button(Icons::Expand + "##scrubber-expand", vec2(btnWidth, 0));
        UI::SameLine();
        clickTogglePause = DrawPlayPauseButton(btnWidth) || clickTogglePause;
        UI::SameLine();

        auto nbBtns = 4;

        if (lastLoadedGhostRaceTime == 0 && mgr.Ghosts.Length > 0) {
            lastLoadedGhostRaceTime = mgr.Ghosts[0].GhostModel.RaceTime;
        }

        float scrubberWidth = (UI::GetCursorPos().x + UI::GetContentRegionAvail().x - btnWidthFull * nbBtns - ScrubberWindow::spacing.x);
#if DEV
        nvg::StrokeWidth(4.0);
        // DrawDebugRect(UI::GetWindowPos() + UI::GetCursorPos(), vec2(scrubberWidth, GetCurrFontSize() + fp.y * 2.), c_red);
        nvg::StrokeWidth(2.0);
#endif
        UI::SetNextItemWidth(scrubberWidth / UI::GetScale());
        UpdateMaxScrubberTime(ps);
        string labelTime = Time::Format(int64(Math::Max(t, setProg)) + int64(lastSetGhostOffset));
        // if (t < 0) labelTime = "-" + labelTime;
        auto fmtString = labelTime + " / " + Time::Format(int64(maxTime + lastSetGhostOffset))
            + (ghostsNotVisible ? " (Ghosts Off)" : "")
            ;
        float minTime = Math::Min(0.0, float(int(ps.Now)) - float(playerStartTime) - 10.0);
        minTime = Math::Max(minTime, -1600.0); // we don't expect the player to have a curr time < -1.5s since that is the start delay.
        auto progBefore = setProg;
        setProg = UI::SliderFloat("##ghost-scrub", setProg, minTime, Math::Max(maxTime, t), fmtString, UI::SliderFlags::NoInput);
        bool startedScrub = UI::IsItemClicked();
        clickTogglePause = (UI::IsItemHovered() && !scrubberMgr.isScrubbing && UI::IsMouseClicked(UI::MouseButton::Right)) || clickTogglePause;
        // if we hold a button we might wany to modify how the scrubber behaves.
        if (progBefore != setProg && scrubberMgr.isScrubbing) {
            // hold left shift while scrubbing, it'll go slower:
            if (UI::IsKeyDown(UI::Key::LeftShift)) {
                setProg = (setProg - progBefore) * 0.1 + progBefore;
            }
            // holding left ctrl handled in ScrubberMgr::SetProgress
        }

        UI::SameLine();
        bool changeCurrSpeed = UI::Button(currSpeedLabel + "##scrubber-next-speed", vec2(btnWidth, 0));
        bool currSpeedBw = UI::IsItemHovered() && UI::IsMouseClicked(UI::MouseButton::Right);
        // bool currSpeedCtx = UI::IsItemHovered() && UI::IsMouseDown(UI::MouseButton::Middle);

        UI::SameLine();

        // bool clickCamera = UI::Button(Icons::Camera + "##scrubber-toggle-cam", vec2(btnWidth, 0));
        UI::BeginDisabled(S_AlwaysShowAdv);
        bool toggleAdv = UI::Button(Icons::Cogs + "##scrubber-toggle-adv", vec2(btnWidth, 0));
        UI::EndDisabled();

#if DEV
        // dev label below
        UI::PushFont(g_fontMono);
        UI::Text("[DEV] lsgrt:" + lastSpectatedGhostRaceTime
            + ", llgrt:" + lastLoadedGhostRaceTime
            + ", lsst:" + lastSetStartTime
            + ", lgsost:" + lastGhostsStartOrSpawnTime
            + ", startTime: " + int64(startTime)
            + ", mtp:" + maxTimePre
            + ", pauseAt: " + scrubberMgr.pauseAt
            + ", setProg: " + setProg
            + ", ps.Now: " + ps.Now
            + ", isScb'g: " + scrubberMgr.isScrubbing
            + ", isStdPbk: " + (scrubberMgr.IsStdPlayback ? Icons::Check : Icons::Times)
            );
        // g_ThrowOnDoPause = UI::Checkbox("Throw on DoPause", g_ThrowOnDoPause);
        UI::PopFont();
#endif

        bool shouldSoftenEngineSounds = scrubberMgr.IsPaused || scrubberMgr.playbackSpeed <= 0.5 || scrubberMgr.isScrubbing;
        if (shouldSoftenEngineSounds && S_SoftenEngineSounds) {
            if (EngineSounds::Apply()) EngineSounds::SetEngineSoundVdB_SpawnCoro_Debounced((Math::Clamp(scrubberMgr.playbackSpeed, 0.1, 0.8) - 0.1));
        } else {
            EngineSounds::Unapply();
        }

        if (toggleAdv) {
            showAdvanced = !showAdvanced;
        }
        if (ShowAdvancedTools()) {
            if (!drawAdvOnTop)
                setProg = DrawAdvancedScrubberExtras(ps, btnWidth, isSpectating, setProg);
            else if (toggleAdv) {
                // draw an empty line when we toggle to avoid flash
                UI::AlignTextToFramePadding();
                UI::Text("");
            }
        }

        if (startedScrub) {
            scrubberMgr.StartScrubWatcher();
        }

        if (expand) {
            if (S_ShowWindow && !UI::IsOverlayShown()) {
                UI::ShowOverlay();
            } else {
                S_ShowWindow = !S_ShowWindow;
                if (S_ShowWindow && !UI::IsOverlayShown()) {
                    UI::ShowOverlay();
                }
            }
        }
        // } else if (dragDelta.y > 0) {
        //     float dragY = Math::Clamp(dragDelta.y, -100., 100.);
        //     print('' + dragY);
        //     float sign = dragY >= 0 ? 1.0 : -1.0;
        //     dragY = Math::Max(1, Math::Abs(dragY));
        //     auto dyl = sign * Math::Pow(Math::Log(dragY) / Math::Log(100.), 10.);
        //     scrubberMgr.SetPlaybackSpeed(dyl, !scrubberMgr.IsPaused);
        if (clickTogglePause && !scrubberMgr.isScrubbing) {
            // makes pausing smoother
            // t += 10 * scrubberMgr.playbackSpeed;
            scrubberMgr.TogglePause(scrubberMgr.pauseAt + 5.0 * scrubberMgr.playbackSpeed);
        } else if (lastSetStartTime < 0 && !scrubberMgr.isScrubbing) {
            // do nothing b/c auto time, but update pauseAt so scrubber shows time correctly
            scrubberMgr.pauseAt = t;
        } else if (((t*setProg == 0. && t != setProg) || (t > 0.)) && Math::Abs(t - setProg) > 0.01f) {
            // check if we have a new setProg; or t/setProg is 0
            log_debug('t and setProg different: ' + vec2(t, setProg).ToString() + "; " + ps.Now + ", " + playerStartTime + ", " + lastGhostsStartOrSpawnTime);
            scrubberMgr.SetProgress(setProg, scrubberMgr.isScrubbing);
            t = setProg;
        }
        if (changeCurrSpeed || currSpeedBw) {
            scrubberMgr.CyclePlaybackSpeed(currSpeedBw);
        }

        // update hover with actual window size to cover advanced being open

        auto wpos = UI::GetWindowPos();
        auto wsize = UI::GetWindowSize();
        if (Within(UI::GetMousePos(), vec4(wpos, wsize))) {
#if DEV
            DrawDebugRect(wpos, wsize, c_red);
            DrawDebugCircle(UI::GetMousePos(), vec2(10.), c_green);
#endif
            lastHover = Time::Now;
        }
    }
    UI::End();
    ScrubberWindow::AfterWindowEnd();
}

bool DrawPlayPauseButton(float btnWidth) {
    return UI::Button((scrubberMgr.IsPaused ? Icons::Play : Icons::Pause) + "##scrubber-toggle", vec2(btnWidth, 0));
}

bool DrawResetButton(float btnWidth) {
    return UI::Button(Icons::Refresh + "##scrubber-toggle", vec2(btnWidth, 0));
}

int m_NewGhostOffset = 0;
uint lastSetGhostOffset = 0;

float DrawAdvancedScrubberExtras(CSmArenaRulesMode@ ps, float btnWidth, bool isSpectating, float setProg) {
    // 0: cinematic?, 1: normal, 2: freecam
    auto forcedCamType = ps.UIManager.UIAll.SpectatorForceCameraType;

    UI::BeginDisabled(!isSpectating);
    bool exit = UI::Button(Icons::Reply + "##scrubber-back", vec2(btnWidth, 0));
    UI::EndDisabled();
    UI::SameLine();
    bool reset = DrawResetButton(btnWidth);
    UI::SameLine();
    bool stepBack = UI::Button(scrubberMgr.IsPaused ? Icons::StepBackward : Icons::Backward + "##scrubber-step-back", vec2(btnWidth, 0));
    UI::SameLine();
    bool stepFwd = UI::Button((scrubberMgr.IsPaused ? Icons::StepForward : Icons::Forward) + "##scrubber-step-fwd", vec2(btnWidth, 0));
    UI::SameLine();
    bool clickCamera = UI::Button(ScrubCameraModeIcon(forcedCamType) + "##scrubber-toggle-cam", vec2(btnWidth, 0));
    bool rmbCamera = UI::IsItemHovered() && UI::IsMouseClicked(UI::MouseButton::Right);
    AddSimpleTooltip("While spectating, cycle between cinematic cam, free cam, and the player camera.");
    UI::SameLine();
    bool clickCycleCams = UI::Button(CurrCamLabel() + "##scrubber-spec-cam", vec2(btnWidth, 0));
    AddSimpleTooltip("Force the camera you spectate ghosts with (1, 2, 3) -- does not override mediatracker.");
    if (UI::BeginPopupContextItem("ctx-ghost-cams")) {
        if (UI::MenuItem("None", "", S_SpecCamera == ScrubberSpecCamera::None)) S_SpecCamera = ScrubberSpecCamera::None;
        if (UI::MenuItem("Cam1", "", S_SpecCamera == ScrubberSpecCamera::Cam1)) S_SpecCamera = ScrubberSpecCamera::Cam1;
        if (UI::MenuItem("Cam2", "", S_SpecCamera == ScrubberSpecCamera::Cam2)) S_SpecCamera = ScrubberSpecCamera::Cam2;
        if (UI::MenuItem("Cam3", "", S_SpecCamera == ScrubberSpecCamera::Cam3)) S_SpecCamera = ScrubberSpecCamera::Cam3;
        if (UI::MenuItem("BW", "", S_SpecCamera == ScrubberSpecCamera::BW)) S_SpecCamera = ScrubberSpecCamera::BW;
        UI::EndPopup();
    }
    UI::BeginDisabled(S_SpecCamera == ScrubberSpecCamera::None);
    // UI::SameLine();
    // m_UseAltCam = UI::Checkbox("Alt", m_UseAltCam);
    UI::EndDisabled();
    UI::SameLine();
    DrawUnlockTimelineButton(ps);
    // UI::SameLine();
    // S_AutoUnlockTimelineSolo = UI::Checkbox("Auto-Unlock", S_AutoUnlockTimelineSolo);
    // AddSimpleTooltip("Automatically unlock the timeline when you load a map.\n\n\\$iNote: 'unlock timeline' button is disabled while you are driving.");
    UI::SameLine();
    DrawGhostOpacityControls();

    bool clickSetOffset = false;
    // S_HideSetOffset is const true to permanently disable setting offsets
    if (!S_HideSetOffset) {
        // UI::SameLine();
        // UI::Dummy(vec2(10, 0));
        // UI::SameLine();
        // UI::AlignTextToFramePadding();
        // UI::Text("Set Ghosts Offset");
        // AddSimpleTooltip("This can be used to exceed the usual limits on ghosts.");
        // UI::SameLine();
        // UI::SetNextItemWidth(btnWidth * 3.0);
        // m_NewGhostOffset = UI::InputInt("##set-ghost-offset", m_NewGhostOffset, lastLoadedGhostRaceTime == 0 ? 10000 : Math::Min(lastLoadedGhostRaceTime / 10, 60000));
        // m_NewGhostOffset = MathX::Clamp(m_NewGhostOffset, 0, int(lastLoadedGhostRaceTime) <= 0 ? 9999999 : (lastLoadedGhostRaceTime * 2));
        // UI::SameLine();
        // clickSetOffset = UI::Button("Set Offset: " + Time::Format(m_NewGhostOffset));
        // UI::SameLine();
        // m_KeepGhostsWhenOffsetting = UI::Checkbox("Keep Existing?", m_KeepGhostsWhenOffsetting);
        // UI::SameLine();
        // UI::Dummy(vec2(10, 0));
    }
    // UI::SameLine();

    if (exit) {
        scrubberMgr.SetPlayback();
        ExitSpectatingGhostAndCleanUp();
    }
    if (reset) setProg = 0.0001;
    if (stepBack || stepFwd) {
        if (scrubberMgr.IsPaused) {
            float progDelta = 10.0 * Math::Abs(scrubberMgr.playbackSpeed);
            // auto newT = t + progDelta * (stepBack ? -1. : 1.);
            // trace('newT: ' + newT + '; t: ' + t + "; diff: " + (newT - t) + ' pauseat: ' + scrubberMgr.pauseAt);
            scrubberMgr.SetPaused(scrubberMgr.pauseAt + progDelta * (stepBack ? -1. : 1.), true);
        } else {
            scrubberMgr.SetProgress(scrubberMgr.pauseAt + 5000.0 * Math::Abs(scrubberMgr.playbackSpeed) * (stepBack ? -1. : 1.));
        }
    }
    if (clickCycleCams) {
        S_SpecCamera =
            S_SpecCamera == ScrubberSpecCamera::None ? ScrubberSpecCamera::Cam1
            : S_SpecCamera == ScrubberSpecCamera::Cam1 ? ScrubberSpecCamera::Cam2
            : S_SpecCamera == ScrubberSpecCamera::Cam2 ? ScrubberSpecCamera::Cam3
            : S_SpecCamera == ScrubberSpecCamera::Cam3 ? ScrubberSpecCamera::BW
            : ScrubberSpecCamera::None
            ;
    } else if (clickCamera || rmbCamera) {
        bool fwd = !rmbCamera;
        auto newCam = forcedCamType;
        // we use 0x3 instead of 0x1 b/c it's the same but avoids ghost scrubber blocking our calls to Ghosts_SetStartTime
        if (forcedCamType == 0) newCam = fwd ? 2 : 3; // cinematic
        if (forcedCamType == 1) newCam = fwd ? 0 : 2; // normal
        if (forcedCamType == 2) newCam = fwd ? 3 : 0; // cam7 / free
        if (forcedCamType >= 3) newCam = fwd ? 0 : 2; // normal (3) or unknown ( gt 3 )
        ps.UIManager.UIAll.SpectatorForceCameraType = lastSetForcedCamera = newCam;
        if (newCam == 2) {
            auto gt = GetApp().CurrentPlayground.GameTerminals[0];
            SetDrivableCamFlag(gt, false);
        }
    } else if (clickSetOffset) {
        startnew(UpdateGhostsSetOffsets);
    }

    return setProg;
}

bool ShowAdvancedTools() {
    return showAdvanced || S_AlwaysShowAdv;
}

string ScrubCameraModeIcon(int forcedCamType) {
    if (forcedCamType == 0) return Icons::VideoCamera;
    if (forcedCamType == 2) return Icons::Arrows;
    return Icons::Camera;
}

uint lastSetForcedCamera = 1;

void UpdateGhostsSetOffsets() {
    warn("DEPRECATED FUNCTION CALLED: UpdateGhostsSetOffsets");
    warn("Disabled to prevent cheating with ghost offsets");
    return;
    /*
    auto app = GetApp();
    CSmArenaRulesMode@ ps = cast<CSmArenaRulesMode>(app.PlaygroundScript);
    dictionary seenGhosts;
    auto mgr = GhostClipsMgr::Get(app);
    uint[] instanceIds;
    uint spectatingId = GetCurrentlySpecdGhostInstanceId(ps);
    string spectating;
    for (uint i = 0; i < mgr.Ghosts.Length; i++) {
        auto gm = mgr.Ghosts[i].GhostModel;
        seenGhosts[gm.GhostNickname + "|" + gm.RaceTime] = true;
        auto _id = GhostClipsMgr::GetInstanceIdAtIx(mgr, i);
        instanceIds.InsertLast(_id);
        if (spectatingId == _id) {
            spectating = gm.GhostNickname + "|" + gm.RaceTime;
        }
    }
    CGameGhostScript@[] ghosts;
    auto cmap = GetApp().Network.ClientManiaAppPlayground;
    for (uint i = 0; i < cmap.DataFileMgr.Ghosts.Length; i++) {
        ghosts.InsertLast(cmap.DataFileMgr.Ghosts[i]);
    }
    for (uint i = 0; i < ps.DataFileMgr.Ghosts.Length; i++) {
        ghosts.InsertLast(ps.DataFileMgr.Ghosts[i]);
    }

    scrubberMgr.ForceUnpause();
    scrubberMgr.SetPlayback();

    for (uint i = 0; i < ghosts.Length; i++) {
        auto g = ghosts[i];
        auto key = string(g.Nickname) + "|" + g.Result.Time;
        bool spectateThisGhost = spectating == key;
        if (spectateThisGhost || seenGhosts.Exists(key)) {
            // this can be quite expensive time-wise
            auto _id = ps.GhostMgr.Ghost_Add(g, S_UseGhostLayer, int(m_NewGhostOffset) * -1);
        }
        if (spectateThisGhost) {
            g_SaveGhostTab.SpectateGhost(mgr.Ghosts.Length - 1);
        }
        yield();
        yield();
        if (GetApp().PlaygroundScript is null) return;
    }
    if (!m_KeepGhostsWhenOffsetting) {
        for (uint i = 0; i < instanceIds.Length; i++) {
            ps.GhostMgr.Ghost_Remove(MwId(instanceIds[i]));
            yield();
            yield();
            if (GetApp().PlaygroundScript is null) return;
        }
    }
    lastSetGhostOffset = m_NewGhostOffset;
    */
}


string CurrCamLabel() {
    return tostring(S_SpecCamera);
}


string get_currSpeedLabel() {
    if (Math::Abs(scrubberMgr.playbackSpeed) < 0.5)
        return Text::Format("%.2fx", scrubberMgr.playbackSpeed);
    return Text::Format("%.1fx", scrubberMgr.playbackSpeed);
}

enum ScrubberMode {
    Playback,
    Paused,
    CustomSpeed,
}

enum ScrubberSpecCamera {
    None = 0x0, Cam1 = 0x12, Cam2 = 0x13, Cam3 = 0x14, BW = 0x15
}

[Setting category="Camera" name="Force Ghost Camera"]
ScrubberSpecCamera S_SpecCamera = ScrubberSpecCamera::None;


class ScrubberMgr {
    ScrubberMode mode = ScrubberMode::Playback;
    // measured in ms since ghost start
    double pauseAt = 0;
    float playbackSpeed = 1.0;
    float subSecondOffset = 0.0;

    ScrubberMgr() {
        startnew(CoroutineFunc(this.InitScrubberMgr));
    }

    void InitScrubberMgr() {
        auto app = GetApp();
        if (app is null) return;
        auto ps = app.PlaygroundScript;
        if (ps is null) return;
        auto mgr = GhostClipsMgr::Get(app);
        if (mgr is null) return;
        auto lastGhostStartTime = GhostClipsMgr::GetCurrentGhostTime(mgr);
        if (lastGhostStartTime > 0) pauseAt = ps.Now - lastGhostStartTime;
        log_debug("ScubberMgr init pauseAt: " + pauseAt);
    }

    bool get_IsPaused() {
        return mode == ScrubberMode::Paused;
    }

    bool get_IsStdPlayback() {
        return mode == ScrubberMode::Playback;
    }

    bool get_IsCustPlayback() {
        return mode == ScrubberMode::CustomSpeed || playbackSpeed != 1.0;
    }

    void ResetAll() {
        // trace("Scrubber: ResetAll");
        m_NewGhostOffset = 0;
        lastSetGhostOffset = 0;
        pauseAt = 0;
        isScrubbing = false;
        isScrubbingShouldUnpause = false;
        _pbSpeed = PlaybackSpeeds::x1;
        SetPlaybackSpeed(1.0, true);
        if (IsPaused) TogglePause(0);
        ForceUnpause();
        SetProgress(-1);
        DoUnpause();
        // warn("Reset, playback speed: " + Text::Format("%.7f", playbackSpeed));
        NoFlashCar::IsApplied = false;
        KinematicsControl::IsApplied = false;
        CameraPolish::Hook_CameraUpdatePos.Unapply();
    }

    void ForceUnpause() {
        if (!IsPaused) return;
        TogglePause(pauseAt);
    }

    void TogglePause(double setProg) {
        trace("TogglePause: " + setProg);
        pauseAt = setProg;
        if (IsPaused) {
            mode = playbackSpeed == 1.0 ? ScrubberMode::Playback : ScrubberMode::CustomSpeed;
            // Always restore clip TOTAL_TIME / motion interp. Custom speed still
            // needs unpausedFlag=false so Update() drives AdvanceClipPlayersByDelta.
            DoUnpause();
            if (!IsStdPlayback) unpausedFlag = false;
        } else {
            SetPaused(setProg, true);
        }
    }

    void SetProgress(double setProg, bool allowEasing = false) {
        // trace("SetProgress: " + setProg);
        auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
        // disable easing for long (>4min) ghosts (bad experience)
        allowEasing = allowEasing && MaxTime < 240. * 1000.;
        // Either A: update pauseAt directly, or B: smoothly approach it
        // A: pauseAt = setProg;
        // B: smoothly approach provided ctrl isn't down
        if (allowEasing && S_ApplyScrubEasing && !UI::IsKeyDown(UI::Key::LeftCtrl)) {
            auto diff = setProg - pauseAt;
            diff = diff < 0.0 ? -diff : diff;
            // milliseconds
            if (diff > 0.01) {
                auto decay = S_ScrubEasingDecay;
                if (setProg <= 0.0) decay *= 4.0;
                pauseAt = SmoothFollow(pauseAt, setProg, g_DT_sec, decay);
            } else {
                pauseAt = setProg;
            }
        } else {
            pauseAt = setProg;
        }

        // setting to -1 will sync to player
        auto newStartTime = setProg >= 0.0 ? ps.Now - pauseAt : -1.0; // pauseAt == 0.0 ? -1.0;
        if (pauseAt < 0.0) pauseAt = 0.0;
        if (ps !is null) {
            Call_Ghosts_SetStartTime(ps, int(newStartTime));
        }
        if (!IsStdPlayback || !unpausedFlag) {
            log_debug("pause via setprog: " + IsStdPlayback + ", " + unpausedFlag);
            auto mgr = GhostClipsMgr::Get(GetApp());
            if (mgr !is null) GhostClipsMgr::PauseClipPlayers(mgr, pauseAt / 1000.);
            else log_debug("ScrubberMgr::SetProgress: mgr is null !?");
        } else {
            // auto mgr = GhostClipsMgr::Get(GetApp());
            // GhostClipsMgr::UnpauseClipPlayers(mgr, pauseAt / 1000.);
        }
        subSecondOffset = pauseAt > 0
                        ? pauseAt - Math::Floor(pauseAt)
                        : Math::Ceil(pauseAt) - pauseAt;
    }

    void SetPlayback() {
        _pbSpeed = PlaybackSpeeds::x1;
        UpdatePlaybackSpeed();
    }

    // this flag is for Update() -- it should not advance car positions if unpausedFlag == true. We start with it true as it's only false when paused or custom speed
    bool unpausedFlag = true;
    void DoUnpause() {
        log_debug("DoUnpause");
        auto mgr = GhostClipsMgr::Get(GetApp());
        if (mgr is null) return;
        GhostClipsMgr::UnpauseClipPlayers(mgr, pauseAt / 1000., float(GhostClipsMgr::GetMaxGhostDuration(mgr)) / 1000.);
        unpausedFlag = true;
    }

    void DoPause() {
        log_debug("DoPause");
        // if (g_ThrowOnDoPause) throw("g_ThrowOnDoPause");
        auto mgr = GhostClipsMgr::Get(GetApp());
        if (mgr is null) return;
        GhostClipsMgr::PauseClipPlayers(mgr, pauseAt / 1000.);
        unpausedFlag = false;
    }

    void SetPaused(double pgGhostProgTime, bool setMode = false) {
        log_debug("SetPaused: " + pgGhostProgTime);
        pauseAt = pgGhostProgTime;
        if (setMode) {
            mode = ScrubberMode::Paused;
            DoPause();
        }
    }

    void SetPlaybackSpeed(float custSpeed, bool setMode = false) {
        playbackSpeed = custSpeed;
        // UpdatePBSpeedEnum();
        if (setMode) {
            bool wasPlayback = IsStdPlayback;
            mode = custSpeed == 1.0 ? ScrubberMode::Playback : ScrubberMode::CustomSpeed;
            // check if we changed modes
            if (wasPlayback != IsStdPlayback) {
                if (wasPlayback) DoPause();
                else DoUnpause();
            }
        }
    }

    PlaybackSpeeds _pbSpeed = PlaybackSpeeds::x1;

    void CyclePlaybackSpeed(bool backwards = false) {
        _pbSpeed = PlaybackSpeeds((int(_pbSpeed) + int(PlaybackSpeeds::LAST) + (backwards ? -1 : 1)) % int(PlaybackSpeeds::LAST));
        UpdatePlaybackSpeed();
    }

    void UpdatePlaybackSpeed() {
        if (_pbSpeed == PlaybackSpeeds::x2) SetPlaybackSpeed(2.0, !IsPaused);
        else if (_pbSpeed == PlaybackSpeeds::x4) SetPlaybackSpeed(4.0, !IsPaused);
        else if (_pbSpeed == PlaybackSpeeds::x0_01) SetPlaybackSpeed(0.01, !IsPaused);
        else if (_pbSpeed == PlaybackSpeeds::x0_1) SetPlaybackSpeed(0.1, !IsPaused);
        else if (_pbSpeed == PlaybackSpeeds::x0_3) SetPlaybackSpeed(0.3, !IsPaused);
        else if (_pbSpeed == PlaybackSpeeds::x0_5) SetPlaybackSpeed(0.5, !IsPaused);
        else if (_pbSpeed == PlaybackSpeeds::x0_7) SetPlaybackSpeed(0.7, !IsPaused);
        else if (_pbSpeed == PlaybackSpeeds::x1) SetPlaybackSpeed(1.0, !IsPaused);
        else if (_pbSpeed == PlaybackSpeeds::nx2) SetPlaybackSpeed(-2.0, !IsPaused);
        else if (_pbSpeed == PlaybackSpeeds::nx0_01) SetPlaybackSpeed(-0.01, !IsPaused);
        else if (_pbSpeed == PlaybackSpeeds::nx0_1) SetPlaybackSpeed(-0.1, !IsPaused);
        else if (_pbSpeed == PlaybackSpeeds::nx0_5) SetPlaybackSpeed(-0.5, !IsPaused);
        else if (_pbSpeed == PlaybackSpeeds::nx1) SetPlaybackSpeed(-1.0, !IsPaused);
        else SetPlaybackSpeed(1.0, !IsPaused);
    }

    void Update() {
        auto app = cast<CTrackMania>(GetApp());
        auto ps = cast<CSmArenaRulesMode>(app.PlaygroundScript);
        if (ps is null) return;

        // check for the quit trackmania dialog, if present, reset
        auto nbActiveMenus = app.ActiveMenus.Length;
        if (nbActiveMenus > 0) {
            auto currFrame = app.ActiveMenus[nbActiveMenus - 1].CurrentFrame;
            if (currFrame !is null && currFrame.IdName == "DialogConfirmClose") {
                ResetAll();
            }
        }

        bool isSpectating = IsSpectatingGhost();
        if (isSpectating && S_SpecCamera != ScrubberSpecCamera::None) {
            GameCamera().ActiveCam = uint(S_SpecCamera);
            // GameCamera().AltCam = m_UseAltCam;
        }

        if (!isSpectating) {
            lastSetForcedCamera = 1;
            lastSpectatedGhostInstanceId.Value = uint(-1);
        }


        auto mgr = GhostClipsMgr::Get(app);
        // auto specId = GetCurrentlySpecdGhostInstanceId(ps);
        // auto ghost = GhostClipsMgr::GetGhostFromInstanceId(mgr, specId);
        // only set in some branches
        auto newStartTime = ps.Now - int(pauseAt);

        // if we're spectating a ghost, update kinematics time
        KinematicsControl::IsApplied = isSpectating;
        if (isSpectating) {
            auto currDur = ps.Now - newStartTime;
            if (currDur > 0) {
                KinematicsControl::SetKinematicsTime(app, currDur);
            }
        }

        // the patch needs to be async otherwise the function won't be found (since we are running out of MLHook context)
        CameraPolish::Hook_CameraUpdatePos.SetAppliedSoon(isSpectating);
        NoFlashCar::IsApplied = (pauseAt > 50.0) && (IsPaused || (!unpausedFlag)); //  && 0.0 < playbackSpeed && playbackSpeed < 0.4

        if (IsPaused || isScrubbing) {
            Call_Ghosts_SetStartTime(ps, newStartTime);
        } else if (!unpausedFlag && !isScrubbing && IsCustPlayback) {
            auto td = GhostClipsMgr::AdvanceClipPlayersByDelta(mgr, playbackSpeed);
            if (td.x < 0) {
                pauseAt = 0.0;
                DoPause();
                log_debug("td.x < 0: setting pause to ps.Now: " + pauseAt);
            } else {
                pauseAt = double(td.x) * 1000.;
                subSecondOffset = pauseAt - Math::Floor(pauseAt);
                log_debug("td.x >= 0: setting pause to: " + pauseAt);
            }
            Call_Ghosts_SetStartTime(ps, newStartTime);
        } else {
            if (lastGhostsStartOrSpawnTime > 0 && lastSetStartTime > 0) {
                pauseAt = ps.Now - Math::Min(ps.Now, lastGhostsStartOrSpawnTime);
                if (false) {
                    log_debug("lastGhostsStartOrSpawnTime: " + lastGhostsStartOrSpawnTime);
                    log_debug("lastSetStartTime: " + lastSetStartTime);
                    log_debug("setting pause at at end of scrubber update loop: " + pauseAt);
                }
            }
        }
    }

    bool isScrubbing = false;
    bool isScrubbingShouldUnpause = false;
    // enable smooth scrubbing
    void StartScrubWatcher() {
        // if (IsPaused) return;
        isScrubbing = true;
        isScrubbingShouldUnpause = IsStdPlayback;
        if (isScrubbingShouldUnpause) DoPause();
        startnew(CoroutineFunc(this.ScrubWatcher));
    }

    protected void ScrubWatcher() {
        while (UI::IsMouseDown(UI::MouseButton::Left)) yield();
        if (isScrubbingShouldUnpause)
            DoUnpause();
        isScrubbing = false;
    }

    // returns units in milliseconds
    float get_MaxTime() {
        return maxTime;
    }
}

ScrubberMgr@ scrubberMgr = ScrubberMgr();

enum PlaybackSpeeds {
    x4 = 0, x2, x1, x0_7, x0_5, x0_3, x0_1, x0_01,
    nx0_01, nx0_1, nx0_5, nx1, nx2, nx4,
    LAST,
}

void ML_PG_Callback(ref@ r) {
    if (scrubberMgr is null) return;
    if (GetApp().CurrentPlayground is null) return;
    GPSScrubbing::Update();
    if (GetApp().PlaygroundScript is null) return;
    scrubberMgr.Update();
}




double UpdateMaxScrubberTime(CSmArenaRulesMode@ ps = null, bool resetBeforeUpdate = false) {
    if (resetBeforeUpdate) {
        maxTime = 0.0;
    }
    maxTime = Math::Max(maxTime, lastSpectatedGhostRaceTime + 60);
    maxTime = Math::Max(maxTime, lastLoadedGhostRaceTime + 60);
    maxTimePre = maxTime;
    // maxTime = Math::Max(maxTime, scrubberMgr.pauseAt);
    if (ps !is null) {
        // scrubbing past ps.Now causes ghosts to disappear.
        if (IsSpectatingGhost()) UnlockPlaygroundTimer(ps);
        // maxTime = Math::Min(maxTime, double(ps.Now));
    }
    return maxTime;
}

class ScrubberDebugTab : Tab {
    ScrubberDebugTab() {
        super("[D] Scrubber");
    }

    void DrawInner() override {
        auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
        UI::Columns(2);
        DrawValLabel(tostring(scrubberMgr.mode), "scrubberMgr.mode");
        DrawValLabel(scrubberMgr.pauseAt, "scrubberMgr.pauseAt");
        DrawValLabel(scrubberMgr.playbackSpeed, "scrubberMgr.playbackSpeed");
        DrawValLabel(scrubberMgr.subSecondOffset, "scrubberMgr.subSecondOffset");
        DrawValLabel(scrubberMgr.unpausedFlag, "scrubberMgr.unpausedFlag");
        DrawValLabel(lastSpectatedGhostRaceTime, "lastSpectatedGhostRaceTime");
        DrawValLabel(lastLoadedGhostRaceTime, "lastLoadedGhostRaceTime");
        DrawValLabel(lastDraw_StartTime, "lastDraw_StartTime");
        if (ps !is null)
            DrawValLabel(ps.Now, "ps.Now");
        UI::Columns(1);
    }
}

bool Within(vec2 &in pos, vec4 &in rect) {
    return pos.x >= rect.x && pos.x < (rect.x + rect.z)
        && pos.y >= rect.y && pos.y < (rect.y + rect.w);
}

double MaxD(double a, double b) {
    return a > b ? a : b;
}



[Setting hidden]
bool S_ShowWindow = true;

// does this do anything?
[Setting hidden]
bool S_UseGhostLayer = true;

[Setting category="General" name="Log Level"]
#if DEV
LogLevel S_LogLevel = LogLevel::Debug;
#else
LogLevel S_LogLevel = LogLevel::Info;
#endif

[Setting category="General" name="Show scrubber during race countdown?"]
bool S_ShowScrubberBeforeStart = true;

[Setting category="General" name="Show Ghost Save Notifications?"]
bool S_ShowSaveNotifications = true;

[Setting category="General" name="Enable in Editor"]
bool S_EnableInEditor = false;

[Setting category="General" name="Draw Letterbox Bars (hides glitched gfx)"]
bool S_DrawLetterboxBars = false;

[Setting category="General" name="Mute / Soften Engine Sounds when Scrubbing"]
bool S_SoftenEngineSounds = true;

[Setting category="General" name="Volume DB: Engine Sounds when Scrubbing" min=-60 max=0]
float S_EngineSoundsDB = -20.;

// [Setting category="General" name="Swap the play/pause button with the reset ghosts button"]
// bool S_SwapPauseAndRestart = false;

// [Setting category="General" name="Automatically unlock the timeline in Solo"]
bool S_AutoUnlockTimelineSolo = false;

[Setting category="General" name="Suppress unlock timeline prompt"]
bool S_SuppressUnlockTimelinePrompt = false;

// DISABLE THIS SETTING SO THAT USERS CANNOT SET OFFSETS
// USED TO CHEAT BY SETTING AN OFFSET OF e.g., 500 MS FOR WR GHOSTS
// also: function disabled and button/ui stuff commented.
// [Setting category="General" name="Hide set offset in advanced tools"]
const bool S_HideSetOffset = true;

[Setting category="General" name="Autoload favorited players?" description="Automatically load ghosts from favorited players when entering a map"]
bool S_AutoloadFavoritedPlayers = false;

[Setting category="General" name="Number to autoload?" description="Will limit the number of automatically loaded ghosts from favorited players. More ghosts = more lag loading a map." min=0 max=20]
uint S_AutoloadFavoritedPlayersNb = 6;

[Setting category="General" name="Scrubber Easing: Enable (\\$<\\$4f4New!\\$>)"]
bool S_ApplyScrubEasing = true;

[Setting category="General" name="Scrubber Easing: Strength (default: 10) (\\$<\\$4f4New!\\$>)" min=1 max=25 drag]
float S_ScrubEasingDecay = 10.0f;

enum KeyboardShape
{
	Rectangle,
	Ellipse,
	Compact,
}

[Setting category="Ghost Inputs" name="Show Inputs while Spectating Ghosts?"]
bool S_ShowInputsWhileSpectatingGhosts = true;

[Setting category="Ghost Inputs" name="Show Ghost Inputs when UI is hidden?"]
bool S_ShowInputsWhenUIHidden = false;

[Setting category="Ghost Inputs" name="Show Steering %?"]
bool S_ShowSteeringPct = true;

[Setting category="Ghost Inputs" name="Hide Ghost Inputs when only 1 ghost is loaded?" description="Because Dashboard already shows it in this case."]
bool S_HideInputsIfOnlyGhost = true;

[Setting category="Ghost Inputs" name="Height (relative to screen)" min=0 max=1 drag]
float S_InputsHeight = 0.147;

[Setting category="Ghost Inputs" name="Position X (relative to screen)" min=0 max=1 drag]
float S_InputsPosX = 0.5;

[Setting category="Ghost Inputs" name="Position Y (relative to screen)" min=0 max=1 drag]
float S_InputsPosY = 0.03;

[Setting category="Ghost Inputs" name="Shape"]
KeyboardShape Setting_Keyboard_Shape = KeyboardShape::Rectangle;

[Setting category="Ghost Inputs" name="Empty fill color" color]
vec4 Setting_Keyboard_EmptyFillColor = vec4(0, 0, 0, 0.7f);

[Setting category="Ghost Inputs" name="Fill color" color]
vec4 Setting_Keyboard_FillColor = vec4(1, 0.2f, 0.6f, 1);

[Setting category="Ghost Inputs" name="Border color" color]
vec4 Setting_Keyboard_BorderColor = vec4(1, 1, 1, 1);

[Setting category="Ghost Inputs" name="Border width" drag min=0 max=10]
float Setting_Keyboard_BorderWidth = 1.0f;

[Setting category="Ghost Inputs" name="Border radius" drag min=0 max=50]
float Setting_Keyboard_BorderRadius = 2.0f;

[Setting category="Ghost Inputs" name="Spacing" drag min=0 max=100]
float Setting_Keyboard_Spacing = 10.0f;

[Setting category="Ghost Inputs" name="Inactive alpha" drag min=0 max=1]
float Setting_Keyboard_InactiveAlpha = 0.4f;

[Setting category="Ghost Opacity" name="Solo: Set Ghost Opacity?"]
bool S_SetGhostAlphaTo1 = false;

[Setting category="Ghost Opacity" name="Online: Set Ghost Opacity?"]
bool S_GhostOpacityOverrideOnline = false;

[Setting category="Ghost Opacity" name="Ghost Opacity Override (TimeAttack)" min=0 max=1 drag]
float S_GhostOpacityTimeAttack = 0.9;

[Setting category="Ghost Opacity" name="Ghost Opacity Override (Solo)" min=0 max=1 drag]
float S_GhostOpacitySolo = 0.9;

void DrawGhostOpacityControls(bool compact = false) {
	S_GhostOpacityOverrideOnline = UI::Checkbox(compact ? "##setghostopac" : "Set Ghost Opacity", S_GhostOpacityOverrideOnline);
	if (compact) AddSimpleTooltip("Set Ghost Opacity");
	UI::SameLine();
	UI::PushItemWidth(75);
	UI::BeginDisabled(!S_GhostOpacityOverrideOnline);
	S_GhostOpacitySolo = UI::SliderFloat("##ghostopac", S_GhostOpacitySolo, 0, 1);
	UI::EndDisabled();
	UI::PopItemWidth();
	// if (S_GhostOpacityOverrideOnline) S_GhostOpacityTimeAttack = S_GhostOpacitySolo;
}


// borrowed from multidash borrowed from Dashboard

namespace Inputs {
    int g_NvgFont = nvg::LoadFont("DroidSans.ttf");
    int g_NvgFontBold = nvg::LoadFont("DroidSans-bold.ttf");
    float padding = -1;

    void DrawInputs(CSceneVehicleVisState@ vis, const vec2 &in size) {
        if (padding < 0) padding = float(Display::GetHeight()) * 0.004;
        // float _padding =

        float steerLeft = vis.InputSteer < 0 ? Math::Abs(vis.InputSteer) : 0.0f;
        float steerRight = vis.InputSteer > 0 ? vis.InputSteer : 0.0f;

        vec2 keySize = vec2((size.x - padding * 2) / 3, (size.y - padding) / 2);
        vec2 sideKeySize = keySize;

        vec2 upPos = vec2(keySize.x + padding, 0);
        vec2 downPos = vec2(keySize.x + padding, keySize.y + padding);
        vec2 leftPos = vec2(0, keySize.y + padding);
        vec2 rightPos = vec2(keySize.x * 2 + padding * 2, keySize.y + padding);

        nvg::Translate(size * -1);
        RenderKey(upPos, keySize, Icons::AngleUp, vis.InputGasPedal);
        RenderKey(downPos, keySize, Icons::AngleDown, vis.InputIsBraking ? 1.0f : vis.InputBrakePedal);

        RenderKey(leftPos, sideKeySize, Icons::AngleLeft, steerLeft, -1, S_ShowSteeringPct);
        RenderKey(rightPos, sideKeySize, Icons::AngleRight, steerRight, 1, S_ShowSteeringPct);
    }

    void RenderKey(const vec2 &in pos, const vec2 &in size, const string &in text, float value, int fillDir = 0, bool drawPct = false) {
        // float orientation = Math::ToRad(float(int(ty)) * Math::PI / 2.0);
        vec4 borderColor = Setting_Keyboard_BorderColor;
        if (fillDir == 0) {
            borderColor.w *= Math::Abs(value) > 0.1f ? 1.0f : Setting_Keyboard_InactiveAlpha;
        } else {
            borderColor.w *= Math::Lerp(Setting_Keyboard_InactiveAlpha, 1.0f, value);
        }

        nvg::BeginPath();
        nvg::StrokeWidth(Setting_Keyboard_BorderWidth);

        switch (Setting_Keyboard_Shape) {
            case KeyboardShape::Rectangle:
            case KeyboardShape::Compact:
                nvg::RoundedRect(pos.x, pos.y, size.x, size.y, Setting_Keyboard_BorderRadius);
                break;
            case KeyboardShape::Ellipse:
                nvg::Ellipse(pos + size / 2, size.x / 2, size.y / 2);
                break;
        }

        nvg::FillColor(Setting_Keyboard_EmptyFillColor);
        nvg::Fill();

        if (fillDir == 0) {
            if (Math::Abs(value) > 0.1f) {
                nvg::FillColor(Setting_Keyboard_FillColor);
                nvg::Fill();
            }
        } else if (value > 0) {
            if (fillDir == -1) {
                float valueWidth = value * size.x;
                nvg::Scissor(size.x - valueWidth, pos.y, valueWidth, size.y);
            } else if (fillDir == 1) {
                float valueWidth = value * size.x;
                nvg::Scissor(pos.x, pos.y, valueWidth, size.y);
            }
            nvg::FillColor(Setting_Keyboard_FillColor);
            nvg::Fill();
            nvg::ResetScissor();
        }

        nvg::StrokeColor(borderColor);
        nvg::Stroke();

        drawPct = drawPct && value > 0.005 && value < 0.995;
        auto fontSize = size.x / (drawPct ? 4.0 : 2.0);

        nvg::BeginPath();
        nvg::FontFace(g_NvgFont);
        nvg::FontSize(fontSize);
        nvg::FillColor(borderColor);
        nvg::TextAlign(nvg::Align::Middle | nvg::Align::Center);
        nvg::TextBox(pos.x, pos.y + size.y / 2, size.x, drawPct ? Text::Format("%.0f%%", value * 100.) : text);
    }
}


bool g_ShowUnlockTimerPrompt = false;


void DrawUnlockTimelinePromptWindow() {
    if (!g_ShowUnlockTimerPrompt) return;

    auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
    if (IsTimerUnlocked(ps)) {
        g_ShowUnlockTimerPrompt = false;
        return;
    }

    if (UI::Begin("G++ Timeline Unlock", g_ShowUnlockTimerPrompt)) {
        UI::TextWrapped("You can unlock the timeline to skip forward in a ghost. \\$f80Experimental.\n\n\\$iNote: The button is disabled while you are driving. Spectate a ghost to enable the unlock button.\n");
        if (IsTimerUnlocked(ps)) {
            if (UI::Button("Close Window")) {
                g_ShowUnlockTimerPrompt = false;
            }
        } else {
            if (DrawUnlockTimelineButton(ps)) {
                g_ShowUnlockTimerPrompt = false;
            }
        }
        // UI::Separator();
        // S_AutoUnlockTimelineSolo = UI::Checkbox("Automatically unlock the timeline in Solo", S_AutoUnlockTimelineSolo);
        UI::Separator();
        S_SuppressUnlockTimelinePrompt = UI::Checkbox("Don't remind me again?", S_SuppressUnlockTimelinePrompt);
    }
    UI::End();
}

bool DrawUnlockTimelineButton(CSmArenaRulesMode@ ps) {
    // disable while player is driving to avoid changing race duration.
    UI::BeginDisabled(IsTimerUnlocked(ps) || IsPlayerDriving());
    auto ret = UI::Button("Unlock Timeline");
    if (ret) {
        UnlockPlaygroundTimer(ps);
    }
    UI::EndDisabled();
    return ret;
}

void CheckUpdateAutoUnlockTimelineSolo(CSmArenaRulesMode@ ps, CGameCtnEditor@ editor) {
    if (!S_AutoUnlockTimelineSolo) return;
    if (ps is null) return;
    if (editor !is null) return;
    if (IsTimerUnlocked(ps)) return;
    if (ps.UIManager.UIAll.UISequence == 0) return; // Seq == None
    if (ps.UIManager.UIAll.UISequence == CGamePlaygroundUIConfig::EUISequence::Finish) return;
    if (ps.UIManager.UIAll.UISequence == CGamePlaygroundUIConfig::EUISequence::UIInteraction) return;
    if (ps.UIManager.UIAll.UISequence == CGamePlaygroundUIConfig::EUISequence::EndRound) return;
    if (IsPlayerDriving()) return;
    if (!IsSpectatingGhost(ps)) return;
    if (int(ps.Now) < 0) return;
    if (ps.Now < 3500) return;
    // log_info("[PRE ] Auto-unlocking timeline; ps.Now: " + ps.Now + "; ps.StartTime: " + ps.StartTime + "; ps.UIManager.UIAll.UISequence: " + ps.UIManager.UIAll.UISequence);
    log_info("Auto-unlocking timeline; ps.Now: " + ps.Now + "; ps.StartTime: " + ps.StartTime + "; ps.UIManager.UIAll.UISequence: " + ps.UIManager.UIAll.UISequence);
    UnlockPlaygroundTimer(ps);
    startnew(ManuallyAdvanceScrubberAfterAutoUnlock);
#if DEV
    // UI::ShowNotification("Timeline unlocked!", "The timeline has been unlocked automatically.");
#endif
}

bool _MASAAU_Running = false;
void ManuallyAdvanceScrubberAfterAutoUnlock() {
    if (_MASAAU_Running) return;
    _MASAAU_Running = true;
    // wait a few frames for stuff to happen
    yield(5);

    // set _MASAAU_Running false before maybe returning
    _MASAAU_Running = false;
    if (scrubberMgr is null) return;
    _MASAAU_Running = true;

    // wait for scrubber to show that it's working
    double startProg = scrubberMgr.pauseAt;
    double prog = 0.0;
    scrubberMgr.SetProgress(prog);
    uint i = 0;
    for (; i < 100; i++) {
        yield();
        if (scrubberMgr is null) return;
        if (scrubberMgr.pauseAt > 200.0 && scrubberMgr.pauseAt > prog && scrubberMgr.pauseAt != startProg) {
            dev_trace("ManuallyAdvanceScrubberAfterAutoUnlock:breaking since pauseAt advanced: " + scrubberMgr.pauseAt);
            break;
        }
        UpdateMaxScrubberTime();
        scrubberMgr.SetProgress((prog += g_DT), false);
        if (i > 20 && prog > 1000.0) break; // don't timeout without at least 10 iters
    }
    _MASAAU_Running = false;
    dev_trace("ManuallyAdvanceScrubberAfterAutoUnlock: i=" + i + ", after auto-unlock; scrubberMgr.pauseAt: " + scrubberMgr.pauseAt + "; prog: " + prog + "; startProg: " + startProg);
}


/* tooltips */

void AddSimpleTooltip(const string &in msg) {
    if (UI::IsItemHovered()) {
        UI::SetNextWindowSize(400, 0, UI::Cond::Appearing);
        UI::BeginTooltip();
        UI::TextWrapped(msg);
        UI::EndTooltip();
    }
}

// /* button */

void DisabledButton(const string &in text, const vec2 &in size = vec2 ( )) {
    UI::BeginDisabled();
    UI::Button(text, size);
    UI::EndDisabled();
}

bool MDisabledButton(bool disabled, const string &in text, const vec2 &in size = vec2 ( )) {
    if (disabled) {
        DisabledButton(text, size);
        return false;
    } else {
        return UI::Button(text, size);
    }
}

namespace UI {
    void TextATFP(const string &in text) {
        UI::AlignTextToFramePadding();
        UI::Text(text);
    }
}

const string SETFOCUSEDRECORD_SCRIPT_TXT = """
 #Const C_PageUID "SetFocusedRecord"
 #Include "TextLib" as TL

 #Const C_RecordStatus_Loading 0
 #Const C_RecordStatus_Loaded 1
 #Const C_RecordStatus_Followed 2

Void MLHookLog(Text _Msg) {
    SendCustomEvent("MLHook_LogMe_" ^ C_PageUID, [_Msg]);
}

Void CheckIncoming() {
    declare Text[][] MLHook_Inbound_SetFocusedRecord for ClientUI = [];
    foreach (Event in MLHook_Inbound_SetFocusedRecord) {
        MLHookLog("Inbound: " ^ TL::Join(", ", Event));
        if (Event.count < 2) continue;
        if (Event[0] == "SetSpectating") {
            declare Text TMGame_Record_SpectatorTargetAccountId for ClientUI = "";
            TMGame_Record_SpectatorTargetAccountId = Event[1];
        } else if (Event[0] == "SetGhostLoading") {
            declare Integer[Text] TMGame_Record_RecordsStatus for ClientUI = [];
            declare Integer TMGame_Record_RecordsStatusUpdate for ClientUI = 0;
            TMGame_Record_RecordsStatus[Event[1]] = C_RecordStatus_Loading;
            TMGame_Record_RecordsStatusUpdate += 1;
        } else if (Event[0] == "SetGhostLoaded") {
            declare Integer[Text] TMGame_Record_RecordsStatus for ClientUI = [];
            declare Integer TMGame_Record_RecordsStatusUpdate for ClientUI = 0;
            TMGame_Record_RecordsStatus[Event[1]] = C_RecordStatus_Loaded;
            TMGame_Record_RecordsStatusUpdate += 1;
        } else if (Event[0] == "SetGhostUnloaded") {
            declare Integer[Text] TMGame_Record_RecordsStatus for ClientUI = [];
            declare Integer TMGame_Record_RecordsStatusUpdate for ClientUI = 0;
            TMGame_Record_RecordsStatus.removekey(Event[1]);
            TMGame_Record_RecordsStatusUpdate += 1;
        }
    }
    MLHook_Inbound_SetFocusedRecord = [];
}

main() {
    declare Boolean ShouldRun = TL::EndsWith("_Local", Playground.ServerInfo.ModeName);
    while (ShouldRun) {
        CheckIncoming();
        yield;
    }
}
// declare Text TMGame_Record_SpectatorTargetAccountId for ClientUI = "";
""".Replace('_"_"_"_', '"""');

FunctionHookHelper@ Hook_UpdateMediatrackerClipCurrentTime = FunctionHookHelper(
    "F3 0F ?? ?? F3 0F ?? ?? E8 ?? ?? ?? ?? 0F 2F", 8, 0, "After_UpdateMTClipCurrTime", Dev::PushRegisters::SSE, true
);

string _debug_AfterUpdateMTClipCurrTime_ClipDebug = "";
void After_UpdateMTClipCurrTime(CMwNod@ rbx) {
    if (!GPSScrubbing::Active) return;
    if (GPSScrubbing::ShouldSetClipPlayerTime()) {
        if (rbx is null) warn("rbx null");
        auto clipPlayer = cast<CGameCtnMediaClipPlayer>(rbx);
        if (clipPlayer is null) warn("clipPlayer null");
        _debug_AfterUpdateMTClipCurrTime_ClipDebug = Text::Join(GetGhostClipPlayerDebugValues(clipPlayer), " ");
        ClipPlayer_SetCurrSeconds3(clipPlayer, GPSScrubbing::TakeClipPlayerTimeToSet());
    }
}


[Setting category="GPS Scrubber" name="Enable scrubber when watching GPS?"]
bool S_EnableGPSScrubbing = true;

void OnUpdatedGpsScrubbingSetting() {
    Hook_UpdateMediatrackerClipCurrentTime.SetApplied(S_EnableGPSScrubbing);
    if (!S_EnableGPSScrubbing) {
        GPSScrubbing::_SetActiveClip(null);
    }
}

namespace GPSScrubbing {
    CGameCtnMediaClip@ _activeClip;
    bool _lastActiveClipWasGPS;
    float _activeClipDuration;

    void _SetActiveClip(CGameCtnMediaClip@ clip) {
        if (clip is _activeClip) return;
        // update active clip with ref counting
        if (_activeClip !is null) _activeClip.MwRelease();
        @_activeClip = clip;
        if (_activeClip !is null) _activeClip.MwAddRef();
        // update other cached data
        _lastActiveClipWasGPS = CanFindGPSInClip(_activeClip, true);
        _activeClipDuration = Clip_GetDuration(_activeClip);
#if DEV
        trace("Active clip: " + (_lastActiveClipWasGPS ? "GPS" : "No GPS") + " | " + _activeClipDuration + "ms");
#endif
    }

    bool get_Active() {
        if (!S_EnableGPSScrubbing) return false;
        auto app = GetApp();
        if (!CheckMapHasGPS(app.RootMap)) return false;
        if (!IsPlayerDriving()) return false;
        auto clipPlayer = GetCurrPgMediaClipPlayer(app);
        if (clipPlayer is null) return false;
        auto clip = clipPlayer.Clip;
        if (clip is null) return false;
        if (ClipPlayer_GetTimeSpeed3(clipPlayer) == 0.0) {
            _SetActiveClip(null);
            return false;
        }
        if (clip is _activeClip) return _lastActiveClipWasGPS;
        _SetActiveClip(clip);
        return _lastActiveClipWasGPS;
    }

    CGameCtnMediaClipPlayer@ GetCurrPgMediaClipPlayer(CGameCtnApp@ app) {
        if (app.CurrentPlayground is null) return null;
        if (app.CurrentPlayground.GameTerminals.Length < 1) return null;
        return app.CurrentPlayground.GameTerminals[0].MediaClipPlayer;
    }

    bool _hasClipTimeToSet = false;
    float _clipTimeToSet = 0;

    bool ShouldSetClipPlayerTime() {
        return _hasClipTimeToSet;
    }

    float TakeClipPlayerTimeToSet() {
        _hasClipTimeToSet = false;
        return _clipTimeToSet;
    }

    void RequestSetClipPlayerTime(float time) {
        _hasClipTimeToSet = true;
        _clipTimeToSet = time;
    }

    float ActiveClipDuration {
        get {
            return _activeClipDuration;
        }
    }

    float Clip_GetDuration(CGameCtnMediaClip@ clip) {
        if (clip is null) return 0;
        float maxEnd = 0;
        for (uint i = 0; i < _activeClip.Tracks.Length; i++) {
            auto track = _activeClip.Tracks[i];
            if (track is null || track.Blocks.Length == 0) continue;
            maxEnd = Math::Max(track.Blocks[track.Blocks.Length - 1].End, maxEnd);
        }
        return maxEnd;
    }


    uint _lastMapMwIdVal = 0;
    uint _lastMapAuthorTime = 0;
    bool _lastMapHasGPSCheck = false;

    bool CheckMapHasGPS(CGameCtnChallenge@ map) {
        if (map is null) {
            _lastMapMwIdVal = 0;
            _lastMapHasGPSCheck = false;
            _SetActiveClip(null);
        } else if (map.Id.Value != _lastMapMwIdVal) {
            _lastMapMwIdVal = map.Id.Value;
            _lastMapAuthorTime = map.TMObjective_AuthorTime;
            _lastMapHasGPSCheck = _DoesMapHaveGPS(map);
        }
        return _lastMapHasGPSCheck;
    }

    bool _DoesMapHaveGPS(CGameCtnChallenge@ map) {
        if (map is null) return false;
        return CanFindInGameMTForGPS(map.ClipGroupInGame);
    }

    bool CanFindInGameMTForGPS(CGameCtnMediaClipGroup@ clipGroup) {
        if (clipGroup is null) return false;
        for (uint i = 0; i < clipGroup.Clips.Length; i++) {
            auto clip = clipGroup.Clips[i];
            if (clip is null) continue;
            if (CanFindGPSInClip(clip)) {
                return true;
            }
        }
        return false;
    }

    bool CanFindGPSInClip(CGameCtnMediaClip@ clip, bool checkGhostAndCam = false) {
        if (clip is null) return false;
        if (checkGhostAndCam) {
            if (!ClipHasBothGhostAndCam(clip)) {
                return false;
            }
        }
        if (string(clip.Name).ToLower().Contains("gps")) {
            return true;
        }
        // todo: MUST have a ghost with camera somewhere
        for (uint i = 0; i < clip.Tracks.Length; i++) {
            auto track = clip.Tracks[i];
            if (track is null) continue;
            //
            bool trackNameIncludesGPS = string(track.Name).ToLower().Contains("gps");
            if (trackNameIncludesGPS) {
                return true;
            }
            //
            if (CanFindGPSInTrack(clip, track)) {
                return true;
            }
        }
        return false;
    }

    bool CanFindGPSInTrack(CGameCtnMediaClip@ clip, CGameCtnMediaTrack@ track) {
        if (track is null) return false;
        for (uint i = 0; i < track.Blocks.Length; i++) {
            auto block = track.Blocks[i];
            if (block is null) continue;
            auto textBlock = cast<CGameCtnMediaBlockText>(block);
            auto entBlock = cast<CGameCtnMediaBlockEntity>(block);
            if (CanFindGPSInTextBlock(textBlock)) {
                return true;
            }
            if (CanFindGPSInEntityBlock(entBlock, clip)) {
                return true;
            }
        }
        return false;
    }

    bool CanFindGPSInTextBlock(CGameCtnMediaBlockText@ block) {
        if (block is null) return false;
        return string(block.Text).ToLower().Contains("gps");
    }

    bool CanFindGPSInEntityBlock(CGameCtnMediaBlockEntity@ block, CGameCtnMediaClip@ clip) {
        if (block is null) return false;
        // ghost nickname at 0x68
        auto nickName = Dev::GetOffsetString(block, 0x68);
        if (string(nickName).ToLower().Contains("gps")) {
            return true;
        }
        float nnAsFloat;
        if (Text::TryParseFloat(nickName, nnAsFloat)) {
            // ghost name is a float, true if <= AT + 5;
            auto ghostTimeLtEqAuthorTime = uint(nnAsFloat) <= _lastMapAuthorTime + 5000;
            if (ghostTimeLtEqAuthorTime) {
                return true;
            }
        }
        // race time at 0x7C
        auto raceTimeLtEqAuthorTime = Dev::GetOffsetUint32(block, 0x7C) <= _lastMapAuthorTime + 5000;
        if (raceTimeLtEqAuthorTime) {
            return true;
        }
        return false;
    }

    bool ClipHasBothGhostAndCam(CGameCtnMediaClip@ clip) {
        if (!ClipHasGhost(clip)) return false;
        if (!ClipHasCam(clip)) return false;
        return true;
    }

    bool ClipHasGhost(CGameCtnMediaClip@ clip) {
        if (clip is null) return false;
        for (uint i = 0; i < clip.Tracks.Length; i++) {
            auto track = clip.Tracks[i];
            if (track is null) continue;
            for (uint j = 0; j < track.Blocks.Length; j++) {
                auto block = track.Blocks[j];
                if (block is null) continue;
                auto entBlock = cast<CGameCtnMediaBlockEntity>(block);
                // not a ghost/entity track
                if (entBlock is null) break;
                return true;
            }
        }
        return false;
    }

    bool ClipHasCam(CGameCtnMediaClip@ clip) {
        if (clip is null) return false;
        for (uint i = 0; i < clip.Tracks.Length; i++) {
            auto track = clip.Tracks[i];
            if (track is null) continue;
            for (uint j = 0; j < track.Blocks.Length; j++) {
                auto block = track.Blocks[j];
                if (block is null) continue;
                auto camBlock = cast<CGameCtnMediaBlockCamera>(block);
                // not a camera track
                if (camBlock is null) break;
                return true;
            }
        }
        return false;
    }

    uint GetVehicleVisId(CGameCtnMediaBlockEntity@ block) {
        throw('unused');
        // 0x158 ptr -> struct (+0x4 = visId)
        // 0x160 visId+1 ??
        // 0x164 visId+2 ??
        uint64 ptr = Dev::GetOffsetUint64(block, 0x158);
        if (ptr == 0) return 0x0FF00000;
        if (ptr % 8 != 0) return 0x0FF00000;
        if (Dev_PointerLooksBad(ptr)) return 0x0FF00000;
        return Dev::ReadUInt32(ptr + 0x4);
    }
}


// Bit reader that reads directly from the ghost's input buffer in game memory.
// Changed architecture due to https://github.com/anjo76/angelscript/issues/91.
class GhostBitReader {
    uint64 basePtr;
    int Length;   // bits
    int Position;

    GhostBitReader(uint64 _basePtr, int numBits) {
        basePtr = _basePtr;
        Length = numBits;
        Position = 0;
    }

    uint8 ReadBit() {
        if (Position >= Length) {
            return 0;
        }
        auto result = (Dev::ReadUInt8(basePtr + (Position >> 3)) & (1 << (Position & 7))) != 0;
        Position++;
        return result ? 1 : 0;
    }

    uint64 ReadNumber(int bits) {
        uint64 res = 0;
        for (int i = 0; i < bits; i++) {
            res |= ReadBit() << i;
        }
        return res;
    }

    int8 ReadSByte() {
        return int8(ReadNumber(8));
    }

    uint8 ReadByte() {
        return uint8(ReadNumber(8));
    }

    uint16 ReadUInt16() {
        return uint16(ReadNumber(16));
    }
}

GhostBitReader@ GetRawGhostInputDataReader(CGameCtnGhost@ ghost) {
    if (ghost is null) throw("GetRawGhostInputDataReader: null ghost");
    auto g = DGameCtnGhost(ghost);
    auto inputs = g.Inputs.GetPlayerInput(0);
    auto dataPtr = inputs.GetUint64(0x10);
    if (dataPtr == 0) throw("ghost has no input data pointer");
    auto data = DGameCtnGhost_PlayerInputData(dataPtr);
    auto ptr = data.BytesPtr;
    uint len = data.BytesLen;
    if (ptr == 0 || len == 0 || len > 4 * 1024 * 1024) {
        throw("ghost input data buffer looks invalid (ptr/len)");
    }
    return GhostBitReader(ptr, int(len) * 8);
}
    // dev_trace("GetRawGhostInputData");
enum EStart {
    NotStarted, Character, Vehicle, VehicleMix
}

// namespace Ghosts_PP {
//     shared interface IInputChange {
//         int32 get_Tick();
//         uint64 get_States();
//         uint16 get_MouseAccuX();
//         uint16 get_MouseAccuY();
//         int8 get_Steer();
//         bool get_Gas();
//         bool get_Brake();
//         bool get_Horn();
//         uint8 get_CharacterStates();
//         int64 get_Time();
//         bool get_FreeLook();
//         bool get_ActionSlot1();
//         bool get_ActionSlot2();
//         bool get_ActionSlot3();
//         bool get_ActionSlot4();
//         bool get_ActionSlot5();
//         bool get_ActionSlot6();
//         bool get_ActionSlot7();
//         bool get_ActionSlot8();
//         bool get_ActionSlot9();
//         bool get_ActionSlot0();
//         bool get_Respawn();
//         bool get_SecondaryRespawn();
//         string ToString();
//     }


//     shared class CheckpointIxTime {
//         uint32 CheckpointIndex;
//         int64 Time;

//         CheckpointIxTime(uint ix, int64 t) {
//             CheckpointIndex = ix;
//             Time = t;
//         }
//     }
// }

class TmInputChange : Ghosts_PP::IInputChange {
    int tick;
    uint64 states;
    uint16 mouseAccuX;
    uint16 mouseAccuY;
    int8 steer;
    bool gas;
    bool brake;
    bool horn;
    uint8 characterStates;

    TmInputChange(int tick, uint64 states, uint16 mouseAccuX, uint16 mouseAccuY, int8 steer, bool gas, bool brake, bool horn, uint8 characterStates) {
        this.tick = tick;
        this.states = states;
        this.mouseAccuX = mouseAccuX;
        this.mouseAccuY = mouseAccuY;
        this.steer = steer;
        this.gas = gas;
        this.brake = brake;
        this.horn = horn;
        this.characterStates = characterStates;
    }

    int32 get_Tick() { return tick; }
    uint64 get_States() { return states; }
    uint16 get_MouseAccuX() { return mouseAccuX; }
    uint16 get_MouseAccuY() { return mouseAccuY; }
    int16 get_MouseX() { return int16(mouseAccuX); }
    int16 get_MouseY() { return int16(mouseAccuY); }
    int8 get_Steer() { return steer; }
    bool get_Gas() { return gas; }
    bool get_Brake() { return brake; }
    bool get_Horn() { return horn; }
    uint8 get_CharacterStates() { return characterStates; }

    // InputQuant_* inverses. Steer is a signed byte; gas/brake are 0 or 1.
    float get_SteerF() { return float(steer) / 127.0f; }
    float get_GasF() { return gas ? 1.0f : 0.0f; }
    float get_BrakeF() { return brake ? 1.0f : 0.0f; }
    // Character / generic path: four InputQuant_Ternary codes packed in one byte.
    float get_CharF0() { return _TernaryToFloat(characterStates & 3); }
    float get_CharF1() { return _TernaryToFloat((characterStates >> 2) & 3); }
    float get_CharF2() { return _TernaryToFloat((characterStates >> 4) & 3); }
    float get_CharF3() { return _TernaryToFloat((characterStates >> 6) & 3); }

    int64 get_Time() { return tick * 10; }
    uint get_InputType() { return uint(states) & 0xF; }
    // Packed state word. See research/tm2020/2026-09-25-GhostInputEncoding.md.
    bool get_FreeLook() { return (states & (1 << 4)) != 0; }
    bool get_StrafeLeft() { return (states & (1 << 7)) != 0; }
    bool get_Hop() { return (states & (1 << 10)) != 0; }
    bool get_GiveUp() { return (states & (1 << 11)) != 0; }
    // AK2 -> slot 6, AK4 -> slot 8.
    bool get_ActionSlot1() { return (states & (1 << 12)) != 0; }
    bool get_ActionSlot2() { return (states & (1 << 13)) != 0; }
    bool get_ActionSlot3() { return (states & (1 << 14)) != 0; }
    bool get_ActionSlot4() { return (states & (1 << 15)) != 0; }
    bool get_ActionSlot5() { return (states & (1 << 16)) != 0; }
    bool get_ActionSlot6() { return (states & (1 << 17)) != 0; }
    bool get_ActionSlot7() { return (states & (1 << 18)) != 0; }
    bool get_ActionSlot8() { return (states & (1 << 19)) != 0; }
    bool get_ActionSlot9() { return (states & (1 << 20)) != 0; }
    bool get_ActionSlot0() { return (states & (1 << 21)) != 0; }
    bool get_RearView() { return (states & (1 << 24)) != 0; }
    bool get_Respawn() { return (states & (uint64(1) << 31)) != 0; }
    bool get_SecondaryRespawn() { return (states & (uint64(1) << 33)) != 0; }
    bool get_ActionLatch() { return SecondaryRespawn; }

    float _TernaryToFloat(uint code) {
        if (code == 1) return 1.0f;
        if (code == 3) return -1.0f;
        return 0.0f;
    }

    string _repr;
    string ToString() {
        if (_repr.Length == 0) {
            _repr = "TmInputChange(tick=" + tick + ", time="+Time::Format(Time)+", states=" + states + ", mouseAccuX=" + mouseAccuX + ", mouseAccuY=" + mouseAccuY;
            _repr += ", steer=" + steer + ", gas=" + gas + ", brake=" + brake + ", horn=" + horn + ", freeLook=" + FreeLook;
            _repr += ", as1=" + ActionSlot1 + ", as2=" + ActionSlot2 + ", as3=" + ActionSlot3 + ", as4=" + ActionSlot4 + ", as5=" + ActionSlot5 + ", as6=" + ActionSlot6 + ", as7=" + ActionSlot7 + ", as8=" + ActionSlot8 + ", as9=" + ActionSlot9 + ", as0=" + ActionSlot0;
            _repr += ", respawn=" + Respawn + ", secondaryRespawn=" + SecondaryRespawn + ")";
        }
        return _repr;
    }
}


namespace Ghosts_PP {
    IInputChange@[]@ GetGhostInputData(CGameCtnGhost@ ghost) {
        auto data = GetProcessedGhostInputData(ghost);
        IInputChange@[] ret = array<IInputChange@>(data.Length);
        for (uint i = 0; i < data.Length; i++) {
            ret.InsertLast(data[i]);
        }
        return ret;
    }

    IInputChange@[]@ GetGhostInputDataAsync(CGameCtnGhost@ ghost, int budgetMs) {
        GhostInputsParser parser(ghost);
        parser.ParseAllAsync(budgetMs);
        IInputChange@[] ret = array<IInputChange@>(parser.inputs.Length);
        auto @data = parser.inputs;
        for (uint i = 0; i < data.Length; i++) {
            ret.InsertLast(data[i]);
        }
        return ret;
    }

    CheckpointIxTime@[]@ GetGhostCheckpoints(CGameCtnGhost@ ghost) {
        CheckpointIxTime@[] ret;
        auto g = DGameCtnGhost(ghost);
        auto cps = g.Checkpoints;
        for (uint i = 0; i < cps.Length; i++) {
            auto cp = cps.GetCP(i);
            ret.InsertLast(CheckpointIxTime(uint(cp.cpIndex), int64(cp.cpTime)));
        }
        return ret;
    }
}

// Bits 27–33 are one tick. The encoder compares the next sample with them clear,
// so a respawn pulse must not stay set on later rows.
uint64 GhostInputWithoutPulse(uint64 states) {
    return states & ~(uint64(0x7F) << 27);
}

class ReferencedGhost {
    CGameCtnGhost@ ghost;
    ReferencedGhost(CGameCtnGhost@ ghost_) {
        if (Reflection::GetRefCount(ghost_) < 1) throw("ghost has no ref count");
        ghost_.MwAddRef();
        @this.ghost = ghost_;
    }

    ~ReferencedGhost() {
        Release();
    }

    void Release() {
        if (ghost !is null) {
            ghost.MwRelease();
            @ghost = null;
        }
    }
}

// Incremental parser. Runs in chunks so we can yield.
// a ~208k-tick ghost takes >2s to parse.
class GhostInputsParser {
    ReferencedGhost@ rGhost;
    GhostBitReader@ buf;
    int ticks;   // total ticks in the recording
    int tickIx;  // next tick to parse
    TmInputChange@[] inputs;

    EStart started = EStart::NotStarted;
    bool sameChar = false;
    bool sameVech = false;
    // Carried sample. Each tick is a diff against this (the encoder's previous sample).
    uint64 curStates = 0;
    uint16 curMouseX = 0;
    uint16 curMouseY = 0;
    int8 curSteer = 0;
    bool curGas = false;
    bool curBrake = false;
    bool curHorn = false;
    uint8 curChar = 0;

    GhostInputsParser(CGameCtnGhost@ ghost) {
        @rGhost = ReferencedGhost(ghost);
        @buf = GetRawGhostInputDataReader(ghost);
        ticks = DGameCtnGhost(ghost).Inputs.GetPlayerInput(0).ticks;
        if (ticks < 0 || uint(ticks) > 4 * 1024 * 1024) {
            throw("ghost input tick count looks invalid (" + ticks + ")");
        }
    }

    ~GhostInputsParser() {
        if (rGhost !is null) {
            rGhost.Release();
            @rGhost = null;
        }
    }

    bool get_Done() { return tickIx >= ticks; }
    int get_TicksParsed() { return tickIx; }
    int get_TicksTotal() { return ticks; }

    // Synchronous: Parses without yielding
    void ParseAll() {
        while (!Done) ParseTick();
    }

    // Asynchronous: Parses all in chunks, yielding every budgetMs.
    void ParseAllAsync(int budgetMs) {
        while (!Done) {
            if (ParseChunk(budgetMs)) break;
            yield();
        }
    }

    // Asynchronous: Parses for up to budgetMs. Returns true when done.
    bool ParseChunk(int budgetMs) {
        int sliceStart = Time::Now;
        while (!Done) {
            ParseTick();
            if ((tickIx & 255) == 0 && Time::Now - sliceStart >= budgetMs) break;
        }
        return Done;
    }

    void ParseTick() {
        int i = tickIx;
        bool different = false;
        bool sameState = buf.ReadBit() == 1;

        if (!sameState) {
            bool onlyHorn = buf.ReadBit() > 0;
            // Ghost samples use a 34-bit state word. 33 bits desyncs the analog
            // block so the gas bit lands in the steer sign (always left).
            uint64 states = onlyHorn ? buf.ReadNumber(2) : buf.ReadNumber(34);

            if (started == EStart::NotStarted) {
                // uint() first: the AngelScript bytecode optimizer fuses Enum(u64expr)
                // into an 8-byte write that corrupts the adjacent local (the Inputs crash)
                started = EStart(uint(states) & 3);
                if (started == EStart::VehicleMix) started = EStart::Vehicle;
            }

            if (onlyHorn) {
                // dwButtons bit 0 then bit 1 → packed bits 5 and 6. Drop the previous pulse.
                curStates = (GhostInputWithoutPulse(curStates) & ~uint64(0x60)) | (states << 5);
            } else {
                curStates = states;
            }
            // Horn is dwButtons bits 0 and 1 (packed 5 and 6). The onlyHorn shortcut writes both.
            curHorn = (curStates & (0x3 << 5)) != 0;
            different = true;
        } else {
            curStates = GhostInputWithoutPulse(curStates);
        }

        bool sameMouse = buf.ReadBit() > 0;
        if (!sameMouse) {
            curMouseX = buf.ReadUInt16();
            curMouseY = buf.ReadUInt16();
            different = true;
        }

        switch (started) {
            case EStart::Character: {
                sameChar = buf.ReadBit() > 0;
                if (!sameChar) {
                    curChar = buf.ReadByte();
                    different = true;
                }
                break;
            }
            case EStart::Vehicle: {
                sameVech = buf.ReadBit() > 0;
                if (!sameVech) {
                    curSteer = buf.ReadSByte();
                    curGas = buf.ReadBit() > 0;
                    curBrake = buf.ReadBit() > 0;
                    different = true;
                }
                break;
            }
        }

        if (different) {
            inputs.InsertLast(TmInputChange(i, curStates, curMouseX, curMouseY, curSteer, curGas, curBrake, curHorn, curChar));
        }
        tickIx = i + 1;
    }
}

TmInputChange@[]@ GetProcessedGhostInputData(CGameCtnGhost@ ghost) {
    // dev_trace("GetProcessedGhostInputData");
    GhostInputsParser parser(ghost);
    parser.ParseAll();
    return parser.inputs;
}

#if DEV
// Diagnostic variant of the parse that builds the result as the shared interface type.
Ghosts_PP::IInputChange@[]@ GetProcessedGhostInputDataIIC(CGameCtnGhost@ ghost) {
    auto buf = GetRawGhostInputDataReader(ghost);
    Ghosts_PP::IInputChange@[] res;
    auto ticks = DGameCtnGhost(ghost).Inputs.GetPlayerInput(0).ticks;
    if (ticks < 0 || uint(ticks) > 4 * 1024 * 1024) {
        throw("ghost input tick count looks invalid (" + ticks + ")");
    }
    EStart started = EStart::NotStarted;
    bool different = false;
    uint64 states;
    uint16 mouseAccuX;
    uint16 mouseAccuY;
    int8 steer;
    bool gas;
    bool brake;
    bool horn;
    uint8 characterStates;
    bool sameChar = false;
    bool sameVech = false;

    for (int i = 0; i < ticks; i++) {
        different = false;
        bool sameState = buf.ReadBit() == 1;
        bool onlyHorn = false;
        states = 0;
        mouseAccuX = 0;
        mouseAccuY = 0;
        steer = 0;
        gas = false;
        brake = false;
        horn = false;
        characterStates = 0;
        if (!sameState) {
            onlyHorn = buf.ReadBit() > 0;
            states = onlyHorn ? buf.ReadNumber(2) : buf.ReadNumber(34);
            if (started == EStart::NotStarted) {
                // uint() first: the AngelScript bytecode optimizer fuses Enum(u64expr)
                // into an 8-byte write that corrupts the adjacent local (the Inputs crash)
                started = EStart(uint(states) & 3);
                if (started == EStart::VehicleMix) {
                    started = EStart::Vehicle;
                    horn = states & 64 != 0;
                }
            } else if (started == EStart::Vehicle) {
                horn = onlyHorn ? (states & 2 != 0) : (states & 64 != 0);
            }
            different = true;
        }
        bool sameMouse = buf.ReadBit() > 0;
        if (!sameMouse) {
            mouseAccuX = buf.ReadUInt16();
            mouseAccuY = buf.ReadUInt16();
            different = true;
        }
        switch (started) {
            case EStart::Character: {
                sameChar = buf.ReadBit() > 0;
                if (!sameChar) {
                    characterStates = buf.ReadByte();
                    different = true;
                }
                break;
            }
            case EStart::Vehicle: {
                sameVech = buf.ReadBit() > 0;
                if (!sameVech) {
                    steer = buf.ReadSByte();
                    gas = buf.ReadBit() > 0;
                    brake = buf.ReadBit() > 0;
                    different = true;
                }
                break;
            }
        }
        if (different) {
            if (res.Length == 0) trace("[INPUTS-DBG] V2: first change constructed, inserting");
            res.InsertLast(TmInputChange(i, states, mouseAccuX, mouseAccuY, steer, gas, brake, horn, characterStates));
            if (res.Length == 1) trace("[INPUTS-DBG] V2: first insert returned ok");
        }
    }
    trace("[INPUTS-DBG] V2 parse done: ticks = " + ticks + " changes = " + res.Length);
    return res;
}
#endif

#if DEV
// One-shot diagnostic: staged VM experiments to isolate the InsertLast crash.
// V0/V0b/V1 run in any game state; V2/V3 need a loaded ghost. Remove when done.
class _DbgDummy {
    int x;
}

// Minimal reproduction of the engine bug: the optimizer retargets the 64-bit
// BAND64 into the 4-byte enum slot, and the extra 4 bytes zero canary's low
// dword. Returns 42003 when the engine is correct, 3 when the bug is present.
int _V4EnumFusionProbe() {
    uint64 big = 3;
    uint64 canary = 42;
    EStart t = EStart(big & 3);
    return int(canary) * 1000 + int(t);
}

// Same shape with the plugin's workaround (32-bit AND); must always be 42003.
int _V4WorkaroundProbe() {
    uint64 big = 3;
    uint64 canary = 42;
    EStart t = EStart(uint(big) & 3);
    return int(canary) * 1000 + int(t);
}

// InputsParseAutoTest last run 2026-09-01 (Openplanet.log 03:21:12, ghosts-pp DEV):
//   V0 ok len=1
//   V0b ok len=1
//   V1 ok len=1
//   V4a enum-fusion probe = 3 (VM BUG PRESENT)
//   V4b workaround probe = 42003 (workaround safe)
//   Replay_Load attempts 0-2 (3 path variants), then Index out of bounds at
//   variants[toggles] — loop is `toggles <= 3` on a Length-3 array, so toggles==3
//   indexes off the end. V2/V3 never ran.
/*
void InputsParseAutoTest() {
    trace("[INPUTS-DBG] auto-test coro started");
    yield();
    yield();

    // V0: unrelated plain class, handle array — VM sanity baseline
    trace("[INPUTS-DBG] V0: plain dummy class handle-array insert");
    _DbgDummy@[] v0;
    v0.InsertLast(_DbgDummy());
    trace("[INPUTS-DBG] V0 ok len=" + v0.Length);

    // V0b: TmInputChange (implements shared interface) into its own concrete-type array
    trace("[INPUTS-DBG] V0b: TmInputChange handle-array insert");
    TmInputChange@[] v0b;
    v0b.InsertLast(TmInputChange(0, 0, 0, 0, 0, false, false, false, 0));
    trace("[INPUTS-DBG] V0b ok len=" + v0b.Length);

    // V1: TmInputChange handle into shared-interface-typed array
    trace("[INPUTS-DBG] V1: IInputChange handle-array insert");
    Ghosts_PP::IInputChange@[] v1;
    v1.InsertLast(TmInputChange(0, 0, 0, 0, 0, false, false, false, 0));
    trace("[INPUTS-DBG] V1 ok len=" + v1.Length);

    // V4: direct probe for the VM bug behind the Inputs crash. The bytecode
    // optimizer fuses Enum(u64expr) into an 8-byte write that zeroes the low
    // dword of the adjacent local (here: canary). 3 = bug present, 42003 = fixed.
    int v4a = _V4EnumFusionProbe();
    trace("[INPUTS-DBG] V4a enum-fusion probe = " + v4a + (v4a == 42003 ? " (engine fixed)" : v4a == 3 ? " (VM BUG PRESENT)" : " (unexpected)"));
    int v4b = _V4WorkaroundProbe();
    trace("[INPUTS-DBG] V4b workaround probe = " + v4b + (v4b == 42003 ? " (workaround safe)" : " (UNEXPECTED: workaround unsafe)"));

    // V2/V3 need a CGameCtnGhost. Try play ghosts first, then the menu's DataFileMgr
    // (loaded via Replay_Load; the menu manager persists in any game state).
    CGameCtnGhost@ g = null;
    uint waitedMs = 0;
    uint toggles = 0;
    while (waitedMs < 180000) {
        auto mgrCheck = GhostClipsMgr::Get(GetApp());
        if (mgrCheck !is null && mgrCheck.Ghosts.Length > 0) {
            @g = mgrCheck.Ghosts[0].GhostModel;
            break;
        }
        auto maniaPlanet = cast<CGameManiaPlanet>(GetApp());
        auto menuApp = (maniaPlanet !is null && maniaPlanet.MenuManager !is null) ? maniaPlanet.MenuManager.MenuCustom_CurrentManiaApp : null;
        if (menuApp !is null && menuApp.DataFileMgr !is null) {
            auto mGhosts = menuApp.DataFileMgr.Ghosts;
            if (mGhosts.Length > 0) {
                try {
                    @g = cast<CGameCtnGhost>(Dev::GetOffsetNod(mGhosts[0], 0x20));
                } catch {
                    trace("[INPUTS-DBG] menu ghost cast threw: " + getExceptionInfo());
                }
                trace("[INPUTS-DBG] menu ghost 0 ctnghost: " + (g is null ? string("null") : string(g.GhostNickname)));
                if (g !is null) break;
            }
            if (toggles <= 3) {
                string[] variants = {
                    "Autosaves/XertroV_Winter 2026 - 05_PersonalBest_TimeAttack.Replay.Gbx",
                    "Replays/Autosaves/XertroV_Winter 2026 - 05_PersonalBest_TimeAttack.Replay.Gbx",
                    "XertroV_Winter 2026 - 05_PersonalBest_TimeAttack.Replay.Gbx"
                };
                trace("[INPUTS-DBG] Replay_Load attempt " + toggles + ": " + variants[toggles]);
                try {
                    menuApp.DataFileMgr.Replay_Load(variants[toggles]);
                } catch {
                    trace("[INPUTS-DBG] Replay_Load threw: " + getExceptionInfo());
                }
                toggles++;
            }
        }
        yield();
        waitedMs += 16;
    }
    if (g is null) {
        trace("[INPUTS-DBG] auto-test: no ghost obtained within wait window; done");
        return;
    }
    trace("[INPUTS-DBG] running parse variants on ghost (" + g.GhostNickname + ", " + g.RaceTime + ")");

    // V2: parse with shared-interface-typed result array
    trace("[INPUTS-DBG] V2: parse with IInputChange@[] result");
    try {
        auto res2 = GetProcessedGhostInputDataIIC(g);
        trace("[INPUTS-DBG] V2 ok len=" + res2.Length);
    } catch {
        trace("[INPUTS-DBG] V2 threw: " + getExceptionInfo());
    }

    // V3: original parse (TmInputChange@[]) — expected crash site, run last
    trace("[INPUTS-DBG] V3: parse with TmInputChange@[] result (original)");
    try {
        auto res3 = GetProcessedGhostInputData(g);
        trace("[INPUTS-DBG] V3 ok len=" + res3.Length);
    } catch {
        trace("[INPUTS-DBG] V3 threw: " + getExceptionInfo());
    }
    trace("[INPUTS-DBG] auto-test done");
}
*/
#endif

const uint16 O_CTN_GHOST_CHECKPOINTS_BUF = GetOffset("CGameCtnGhost", "NbRespawns") + 0x8;
const uint16 O_CTN_GHOST_PLAYER_INPUTS_BUF = GetOffset("CGameCtnGhost", "Validate_GameModeCustomData") + (0x1A0 - 0x188);


/// ! This file is generated in editor++: codegen/Game/CGameCtnGhost.xtoml !
/// ! Do not edit this file manually !

class DGameCtnGhost : RawBufferElem {
	DGameCtnGhost(RawBufferElem@ el) {
		if (el.ElSize != 0x330) throw("invalid size for DGameCtnGhost");
		super(el.Ptr, el.ElSize);
	}
	DGameCtnGhost(uint64 ptr) {
		super(ptr, 0x330);
	}
	DGameCtnGhost(CGameCtnGhost@ nod) {
		if (nod is null) throw("not a CGameCtnGhost");
		super(Dev_GetPointerForNod(nod), 0x330);
	}
	CGameCtnGhost@ get_Nod() {
		return cast<CGameCtnGhost>(Dev_GetNodFromPointer(ptr));
	}

	DGameCtnGhost_CPs@ get_Checkpoints() { return DGameCtnGhost_CPs(this.GetBuffer(O_CTN_GHOST_CHECKPOINTS_BUF, 0x8, false)); }
	DGameCtnGhost_PlayerInputs@ get_Inputs() { return DGameCtnGhost_PlayerInputs(this.GetBuffer(O_CTN_GHOST_PLAYER_INPUTS_BUF, 0x18, false)); }
}

class DGameCtnGhost_CPs : RawBuffer {
	DGameCtnGhost_CPs(RawBuffer@ buf) {
		super(buf.Ptr, buf.ElSize, buf.StructBehindPtr);
	}
	DGameCtnGhost_CP@ GetCP(uint i) {
		return DGameCtnGhost_CP(this[i]);
	}
}


class DGameCtnGhost_PlayerInputs : RawBuffer {
	DGameCtnGhost_PlayerInputs(RawBuffer@ buf) {
		super(buf.Ptr, buf.ElSize, buf.StructBehindPtr);
	}
	DGameCtnGhost_PlayerInput@ GetPlayerInput(uint i) {
		return DGameCtnGhost_PlayerInput(this[i]);
	}
}

// might be bigger, unsure
class DGameCtnGhost_PlayerInput : RawBufferElem {
	DGameCtnGhost_PlayerInput(RawBufferElem@ el) {
		if (el.ElSize != 0x18) throw("invalid size for DGameCtnGhost_PlayerInput");
		super(el.Ptr, el.ElSize);
	}
	DGameCtnGhost_PlayerInput(uint64 ptr) {
		super(ptr, 0x18);
	}

	uint get_u01() { return (this.GetUint32(0x0)); }
	void set_u01(uint value) { this.SetUint32(0x0, value); }
	int get_startOffset() { return (this.GetInt32(0x4)); }
	void set_startOffset(int value) { this.SetInt32(0x4, value); }
	int get_version() { return (this.GetInt32(0x8)); }
	void set_version(int value) { this.SetInt32(0x8, value); }
	int get_ticks() { return (this.GetInt32(0xC)); }
	void set_ticks(int value) { this.SetInt32(0xC, value); }
	DGameCtnGhost_PlayerInputData@ get_InputData() { return DGameCtnGhost_PlayerInputData(this.GetUint64(0x10)); }
}


// could be bigger
class DGameCtnGhost_PlayerInputData : RawBufferElem {
	DGameCtnGhost_PlayerInputData(RawBufferElem@ el) {
		if (el.ElSize != 0x30) throw("invalid size for DGameCtnGhost_PlayerInputData");
		super(el.Ptr, el.ElSize);
	}
	DGameCtnGhost_PlayerInputData(uint64 ptr) {
		super(ptr, 0x30);
	}

	uint64 get_BytesPtr() { return (this.GetUint64(0x18)); }
	uint get_BytesLen() { return (this.GetUint32(0x20)); }
	DGameCtnGhost_InputData_Bytes@ get_Bytes() { return DGameCtnGhost_InputData_Bytes(this.GetBuffer(0x18, 0x1, false)); }
}

class DGameCtnGhost_InputData_Bytes : RawBuffer {
	DGameCtnGhost_InputData_Bytes(RawBuffer@ buf) {
		super(buf.Ptr, buf.ElSize, buf.StructBehindPtr);
	}
	DGameCtnGhost_InputData_Byte@ GetByte(uint i) {
		return DGameCtnGhost_InputData_Byte(this[i]);
	}
}

class DGameCtnGhost_CP : RawBufferElem {
	DGameCtnGhost_CP(RawBufferElem@ el) {
		if (el.ElSize != 0x8) throw("invalid size for DGameCtnGhost_CP");
		super(el.Ptr, el.ElSize);
	}
	DGameCtnGhost_CP(uint64 ptr) {
		super(ptr, 0x8);
	}

	int get_cpIndex() { return (this.GetInt32(0x0)); }
	int get_cpTime() { return (this.GetInt32(0x4)); }
}


class DGameCtnGhost_InputData_Byte : RawBufferElem {
	DGameCtnGhost_InputData_Byte(RawBufferElem@ el) {
		if (el.ElSize != 0x1) throw("invalid size for DGameCtnGhost_InputData_Byte");
		super(el.Ptr, el.ElSize);
	}
	DGameCtnGhost_InputData_Byte(uint64 ptr) {
		super(ptr, 0x1);
	}

	uint8 get_v() { return (this.GetUint8(0x0)); }
}

void dev_trace(const string &in msg) {
#if DEV
    trace(msg);
#endif
}


// Dev-only. build.sh omits *_Test.as from prerelease, unittest, and release.

namespace Tests {
    TmInputChange@ Sample(uint64 states, int8 steer, uint16 mouseX, bool gas, bool brake, bool horn, uint8 characterStates) {
        return TmInputChange(15, states, mouseX, 0, steer, gas, brake, horn, characterStates);
    }

    [Test]
    void GhostInput_SteerGasBrakeFloats(Tests::Context@ ctx) {
        auto fullRight = Sample(0, 127, 0, true, false, false, 0);
        ctx.AssertSame(fullRight.SteerF, 1.0f, "full right steer is +1");
        ctx.AssertSame(fullRight.GasF, 1.0f, "gas on is 1");
        ctx.AssertSame(fullRight.BrakeF, 0.0f, "brake off is 0");

        auto fullLeft = Sample(0, int8(-127), 0, false, true, false, 0);
        ctx.AssertSame(fullLeft.SteerF, -1.0f, "full left steer is -1");
        ctx.AssertSame(fullLeft.BrakeF, 1.0f, "brake on is 1");
        ctx.AssertSame(Sample(0, 0, 0, false, false, false, 0).SteerF, 0.0f, "center steer is 0");
    }

    [Test]
    void GhostInput_MouseIsSigned(Tests::Context@ ctx) {
        auto c = Sample(0, 0, 65535, false, false, false, 0);
        ctx.AssertSame(c.MouseX, int16(-1), "mouse accumulator 0xFFFF is -1");
        ctx.AssertSame(c.Time, int64(150), "tick 15 is 150 ms");
    }

    [Test]
    void GhostInput_HornRespawnLookBits(Tests::Context@ ctx) {
        auto horn = Sample(uint64(1) << 6, 0, 0, false, false, true, 0);
        ctx.AssertTrue(horn.Horn, "stored horn flag");
        ctx.AssertFalse(horn.Respawn, "horn bit is not respawn");
        ctx.AssertFalse(horn.SecondaryRespawn, "horn bit is not standing respawn");

        auto respawn = Sample(uint64(1) << 31, 0, 0, false, false, false, 0);
        ctx.AssertTrue(respawn.Respawn, "checkpoint respawn is packed bit 31");
        ctx.AssertFalse(respawn.Horn, "respawn bit does not set horn");

        auto hornBit0 = Sample(uint64(1) << 5, 0, 0, false, false, true, 0);
        ctx.AssertTrue(hornBit0.Horn, "dwButtons bit 0 is the other horn bit");
        ctx.AssertFalse(hornBit0.Respawn, "horn bit 0 is not checkpoint respawn");
        ctx.AssertTrue(Sample(uint64(1) << 17, 0, 0, false, false, false, 0).ActionSlot6, "slot 6 is packed bit 17");
        ctx.AssertTrue(Sample(uint64(1) << 19, 0, 0, false, false, false, 0).ActionSlot8, "slot 8 is packed bit 19");
        ctx.AssertTrue(Sample(uint64(1) << 21, 0, 0, false, false, false, 0).ActionSlot0, "slot 0 is packed bit 21");

        uint64 pulsed = (uint64(1) << 6) | (uint64(1) << 31) | (uint64(1) << 33);
        uint64 kept = GhostInputWithoutPulse(pulsed);
        ctx.AssertSame(kept, uint64(1) << 6, "pulse bits 27-33 clear and horn bit 6 stays");

        auto standing = Sample(uint64(1) << 33, 0, 0, false, false, false, 0);
        ctx.AssertTrue(standing.SecondaryRespawn, "standing respawn is packed bit 33");
        ctx.AssertFalse(standing.Respawn, "standing respawn is not checkpoint respawn");

        auto look = Sample(uint64(1) << 24, 0, 0, false, false, false, 0);
        ctx.AssertTrue(look.RearView, "look-back is button bit 19, packed bit 24");
        ctx.AssertFalse(look.FreeLook, "rear view is not the free-look flag");
        ctx.AssertTrue(Sample(uint64(1) << 4, 0, 0, false, false, false, 0).FreeLook, "free look is packed bit 4");
    }

    [Test]
    void GhostInput_CharacterTernary(Tests::Context@ ctx) {
        // Low pair is code 1 (+1), next pair is code 3 (-1).
        auto c = Sample(0, 0, 0, false, false, false, uint8(1 | (3 << 2)));
        ctx.AssertSame(c.CharF0, 1.0f, "first ternary code is +1");
        ctx.AssertSame(c.CharF1, -1.0f, "second ternary code is -1");
        ctx.AssertSame(c.CharF2, 0.0f, "unset ternary code is 0");
        ctx.AssertSame(c.CharF3, 0.0f, "unset high ternary code is 0");
    }
}


const string MM_API_PROD_ROOT = "https://map-monitor.xk.io";
const string MM_API_DEV_ROOT = "http://localhost:8000";

#if DEV
[Setting category="[DEV] Debug" name="Local Dev Server"]
bool S_LocalDev = true;
#else
bool S_LocalDev = false;
#endif

const string MM_API_ROOT {
    get {
        if (S_LocalDev) return MM_API_DEV_ROOT;
        else return MM_API_PROD_ROOT;
    }
}

namespace MapMonitor {
    Json::Value@ GetNbPlayersForMap(const string &in mapUid) {
        return CallMapMonitorApiPath('/map/' + mapUid + '/nb_players/refresh');
    }

    // https://webservices.openplanet.dev/live/leaderboards/surround
    Json::Value@ GetMapLbSurround(const string &in mapUid, int score) {
        return CallMapMonitorApiPath('/map/' + mapUid + '/' + score + '/refresh');
    }
}


namespace Live {
    /* example ret val:
            RetVal = {"monthList": MonthObj[], "itemCount": 23, "nextRequestTimestamp": 1654020000, "relativeNextRequest": 22548}
            MonthObj = {"year": 2022, "month": 5, "lastDay": 31, "days": DayObj[], "media": {...}}
            DayObj = {"campaignId": 3132, "mapUid": "fJlplQyZV3hcuD7T1gPPTXX7esd", "day": 4, "monthDay": 31, "seasonUid": "aad0f073-c9e0-45da-8a70-c06cf99b3023", "leaderboardGroup": null, "startTimestamp": 1596210000, "endTimestamp": 1596300000, "relativeStart": -57779100, "relativeEnd": -57692700}
        as of 2022-05-31 there are 23 items, so limit=100 will give you all data till 2029.
    */
    Json::Value@ GetTotdByMonth(uint length = 100, uint offset = 0) {
        return CallLiveApiPath("/api/token/campaign/month?" + LengthAndOffset(length, offset));
    }

    /* use Personal_Best for seasonUid for global leaderboards; <https://webservices.openplanet.dev/live/leaderboards/top> */
    Json::Value@ GetMapRecords(const string &in seasonUid, const string &in mapUid, bool onlyWorld = true, uint length=5, uint offset=0) {
        // Personal_Best
        string qParams = onlyWorld ? "?onlyWorld=true" : "";
        if (onlyWorld) qParams += "&" + LengthAndOffset(length, offset);
        return CallLiveApiPath("/api/token/leaderboard/group/" + seasonUid + "/map/" + mapUid + "/top" + qParams);
    }

    /* use Personal_Best for seasonUid for global leaderboards; <https://webservices.openplanet.dev/live/leaderboards/top> */
    Json::Value@ GetMapRecordsMeat(const string &in seasonUid, const string &in mapUid, bool onlyWorld = true, uint length=5, uint offset=0) {
        auto resp = GetMapRecords(seasonUid, mapUid, onlyWorld, length, offset);
        return resp['tops'][0]['top'];
    }
}


const uint16 O_CTNGHOST_PRESTIGE = GetOffset("CGameCtnGhost", "LightTrailColor") - 0x10;
const uint16 O_CTNGHOST_SKINPACKDESC = GetOffset("CGameCtnGhost", "ModelIdentAuthor") + 0x20;

string CGameCtnGhost_GetPrestigeOpts(CGameCtnGhost@ g) {
    if (g is null) return "";
    if (!LooksLikeString(g, O_CTNGHOST_PRESTIGE)) return "";
    return Dev::GetOffsetString(g, O_CTNGHOST_PRESTIGE);
}

CSystemPackDesc@ CGameCtnGhost_GetSkin(CGameCtnGhost@ g) {
    if (!LooksLikePtr(g, O_CTNGHOST_SKINPACKDESC)) return null;
    auto nod = Dev::GetOffsetNod(g, O_CTNGHOST_SKINPACKDESC);
    if (nod !is null) return cast<CSystemPackDesc>(nod);
    return null;
}


bool LooksLikePtr(CMwNod@ nod, uint offset) {
    auto ptr = Dev::GetOffsetUint64(nod, offset);
    return ptr > 0xFFFFFFFFFF && ptr < 0x0000030FFEEDDCC
        && ptr & 0xF == 0;
}

bool LooksLikeString(CMwNod@ nod, uint offset) {
    auto strPtr = Dev::GetOffsetUint64(nod, offset);
    auto strLen = Dev::GetOffsetUint32(nod, offset + 0xC);
    return (strPtr == 0 && strLen == 0
        || (strLen < 12)
        || (strLen >= 12 && strLen < 128
            && strPtr > 0xFFFFFFFFFF && strPtr < 0x0000030FFEEDDCC)
        );
}

// string GhostLogoToStr(CGameCtnGhost::EGhostNameLogoType lt) {
//     switch (lt) {
//         case CGameCtnGhost::EGhostNameLogoType::None: return Icons::CircleO;
//         case CGameCtnGhost::EGhostNameLogoType::LocalPlateform: return Icons::CircleO;
//     }
// }


const uint16 O_APP_CURR_PG = GetOffset("CTrackMania", "CurrentPlayground");

const uint16 O_CSMARENARULES_MAXGHOSTALPHA = GetOffset("CSmArenaRules", "RulesStateEndTime") + 0x8;

float CSmArenaRules_GetGhostAlpha(CSmArenaRules@ arenaRules) {
    return Dev::GetOffsetFloat(arenaRules, O_CSMARENARULES_MAXGHOSTALPHA);
}

void CSmArenaRules_SetGhostAlpha(CSmArenaRules@ arenaRules, float maxGhostAlpha) {
    Dev::SetOffset(arenaRules, O_CSMARENARULES_MAXGHOSTALPHA, maxGhostAlpha);
}


const string CACHE_LOGINS_FILE = IO::FromStorageFolder("player_names.jsons");
const string CACHE_FAVORITES_FILE = IO::FromStorageFolder("favorite_players.jsons");
const string INDEX_GHOSTS_FILE = IO::FromStorageFolder("ghost_index.jsons");
const string CACHE_MAPS_FILE = IO::FromStorageFolder("maps.jsons");
const string GHOSTS_DIR = IO::FromStorageFolder("ghosts/");

namespace Cache {
    dictionary Logins;
    dictionary LoginNames;
    Json::Value@[] LoginsArr;
    dictionary Favorites;
    Json::Value@[] FavoritesArr;
    dictionary Maps;
    Json::Value@[] MapsArr;
    dictionary Ghosts;
    Json::Value@[] GhostsArr;

    bool hasDoneInit = false;
    bool isLoading = false;
    bool get_IsInitialized() { return hasDoneInit && !isLoading; }
    void Initialize() {
        if (hasDoneInit) return;
        hasDoneInit = true;
        isLoading = true;
        if (!IO::FolderExists(GHOSTS_DIR)) IO::CreateFolder(GHOSTS_DIR);
        PopulateFromFile(Logins, LoginsArr, CACHE_LOGINS_FILE);
        PopulateFromFile(Favorites, FavoritesArr, CACHE_FAVORITES_FILE, true);
        PopulateFromFile(Ghosts, GhostsArr, INDEX_GHOSTS_FILE);
        PopulateFromFile(Maps, MapsArr, CACHE_MAPS_FILE);
        PopulateLoginNames();
        StartHttpServer();
        isLoading = false;
    }

    void PopulateFromFile(dictionary@ d, Json::Value@[]@ arr, const string &in path, bool checkRemoved = false) {
        if (!IO::FileExists(path)) return;
        IO::File f(path, IO::FileMode::Read);
        while (!f.EOF()) {
            auto l = f.ReadLine().Trim();
            if (l.Length == 0) continue;
            // trace('loading json: ' + l);
            auto j = Json::Parse(l);
            string key = string(j['key']);
            if (d.Exists(key)) {
                int ix = int(d[key]);
                @arr[ix] = j;
            } else {
                d[key] = arr.Length;
                arr.InsertLast(j);
            }
        }
    }

    void CheckForNameToAddSoon(const string &in name, uint time) {
        startnew(_CheckForNameToAddSoon, array<string> = {name, tostring(time)});
    }

    void _CheckForNameToAddSoon(ref@ r) {
        auto args = cast<string[]>(r);
        string name = args[0];
        uint time = Text::ParseUInt(args[1]);
        auto mgr = GhostClipsMgr::Get(GetApp());
        if (mgr is null) return;
        for (uint i = 0; i < mgr.Ghosts.Length; i++) {
            auto g = mgr.Ghosts[i].GhostModel;
            if (string(g.GhostNickname) == name && g.RaceTime == time) {
                AddLogin(NadeoServices::LoginToAccountId(g.GhostLogin), g.GhostLogin, name);
                break;
            }
        }
    }

    void AddLogin(const string &in wsid, const string &in login, const string &in _name) {
        Json::Value@ j;
        string name = _name;
        // names of the format "XertroV #2", archivist also makes ghosts like "XertroV (partial) or (segmented)"
        if (name.Contains(" #")) {
            name = name.Split(" ")[0];
        }
        if (LoginNames.Exists(login + name)) return;
        if (Logins.Exists(login)) {
            @j = GetLogin(login);
            j['names'][name] = 1;
        } else {
            @j = Json::Object();
            j['names'] = Json::Object();
            j['names'][name] = 1;
            j['wsid'] = wsid;
            j['key'] = login;
            Logins[login] = LoginsArr.Length;
            LoginsArr.InsertLast(j);
        }
        LoginNames[login+name] = true;
        SaveToLoginCache(j);
        // g_Players.OnUpdatedPlayers
        g_Players.OnPlayerAdded();
    }

    void PopulateLoginNames() {
        for (uint i = 0; i < LoginsArr.Length; i++) {
            auto j = LoginsArr[i];
            string login = j['key'];
            // log_trace('login name obj: ' + Json::Write(j));
            auto names = j['names'].GetKeys();
            for (uint n = 0; n < names.Length; n++) {
                string name = names[n];
                LoginNames[login+name] = true;
            }
        }
    }

    Json::Value@ GetLogin(const string &in login) {
        int ix = int(Logins[login]);
        return LoginsArr[ix];
    }

    void GetPlayersFromNameFilter(const string &in filter, Json::Value@[]@ arr) {
        string fLower = filter.ToLower();
        for (uint i = 0; i < LoginsArr.Length; i++) {
            auto j = LoginsArr[i];
            auto names = j['names'].GetKeys();
            for (uint n = 0; n < names.Length; n++) {
                if (MatchFilter(fLower, string(names[n]))) {
                    arr.InsertLast(j);
                    break;
                }
            }
        }
    }

    void GetFavoritesFromNameFilter(const string &in filter, Json::Value@[]@ arr) {
        string fLower = filter.ToLower();
        for (uint i = 0; i < FavoritesArr.Length; i++) {
            auto j = FavoritesArr[i];
            if (!bool(j['f'])) continue;
            string key = j['key'];
            if (!Logins.Exists(key)) {
                warn("Missing login finding favs: " + key);
                continue;
            }
            auto login = GetLogin(key);
            auto names = login['names'].GetKeys();
            for (uint n = 0; n < names.Length; n++) {
                if (MatchFilter(fLower, string(names[n]))) {
                    arr.InsertLast(login);
                    break;
                }
            }
        }
    }

    void DrawPlayerFavButton(const string &in login) {
        bool exists = Favorites.Exists(login);
        bool isFav = exists && bool(FavoritesArr[int(Favorites[login])]['f']);
        if (isFav) {
            if (UI::ButtonColored(Icons::Star + "##" + login, .3)) {
                RemoveFromFavorites(login);
            }
        } else {
            if (UI::Button(Icons::StarO + "##" + login)) {
                AddToFavorites(login);
            }
        }
    }

    void RemoveFromFavorites(const string &in login) {
        if (!Favorites.Exists(login)) return;
        auto j = FavoritesArr[int(Favorites[login])];
        Favorites.Delete(login);
        j['f'] = false;
        SaveFavoriteToCache(j);
        g_Favorites.OnFavAdded();
    }

    void AddToFavorites(const string &in login) {
        auto j = Json::Object();
        j['key'] = login;
        j['f'] = true;
        if (Favorites.Exists(login)) {
            @j = FavoritesArr[int(Favorites[login])];
            j['f'] = true;
        } else {
            Favorites[login] = FavoritesArr.Length;
            FavoritesArr.InsertLast(j);
        }
        SaveFavoriteToCache(j);
        g_Favorites.OnFavAdded();
    }

    void GetGhostsForMap(const string &in uid, Json::Value@[]@ arr) {
        if (uid.Length == 0) return;
        for (uint i = 0; i < GhostsArr.Length; i++) {
            auto j = GhostsArr[i];
            if (uid == string(j['uid'])) {
                arr.InsertLast(j);
            }
        }
    }

    void AddSavedGhost(CGameCtnGhost@ g, const string &in fileName) {
        auto login = g.GhostLogin;
        auto wsid = NadeoServices::LoginToAccountId(login);
        auto name = g.GhostNickname;
        auto time = g.RaceTime;
        auto stamp = Time::Stamp;
        auto uid = g.Validate_ChallengeUid.GetName();
        auto displayName = NadeoServices::GetDisplayNameAsync(wsid);

        // auto RecId = CalcRecId(wsid, uid, time, stamp);

        auto j = Json::Object();
        j['wsid'] = wsid;
        j['uid'] = uid;
        j['time'] = time;
        j['timestamp'] = stamp;
        j['date'] = Time::FormatString("%Y-%m-%d", stamp);
        j['fileName'] = fileName;
        j['replayUrl'] = GetGhostLocalURL(fileName);
        j['key'] = fileName;
        j['name'] = name;
        AddLogin(wsid, login, displayName);
        Ghosts[fileName] = GhostsArr.Length;
        GhostsArr.InsertLast(j);
        SaveToGhostsCache(j);
        g_Saved.OnNewGhostSaved();
    }

    void AddRecord(CMapRecord@ rec, const string &in login, const string &in nickname) {
        auto RecId = CalcRecId(rec.WebServicesUserId, rec.MapUid.GetName(), rec.Time, rec.Timestamp);
        auto gs = Ghosts;
        auto time = Time::Format(rec.Time);
        if (gs.Exists(RecId)) {
            Notify("Ghost is alredy cached: " + nickname + " / " + time);
            return;
        }
        auto j = Json::Object();
        j['wsid'] = rec.WebServicesUserId;
        j['uid'] = rec.MapUid.GetName();
        j['time'] = rec.Time;
        j['timestamp'] = rec.Timestamp;
        j['date'] = Time::FormatString("%Y-%m-%d", rec.Timestamp);
        // j['accountId'] = rec.AccountId;
        j['fileName'] = rec.FileName;
        j['replayUrl'] = rec.ReplayUrl;
        j['key'] = RecId;
        j['name'] = nickname;
        AddLogin(rec.WebServicesUserId, login, nickname);
        SaveAndProcessRecord(j);
        NotifySuccess("Saved ghost: " + nickname + " / " + time);
        g_Saved.OnNewGhostSaved();
    }

    string CalcRecId(const string &in wsid, const string &in uid, uint time, uint stamp) {
        return Crypto::MD5(Crypto::MD5(wsid) + Crypto::MD5(uid + tostring(time) + tostring(stamp)));
    }

    void SaveAndProcessRecord(Json::Value@ j) {
        string url = j['replayUrl'];
        auto req = Net::HttpGet(url);
        while (!req.Finished()) yield();
        if (req.ResponseCode() > 299) {
            warn("Bad response downloading ghost: " + req.ResponseCode() + "; " + req.Body);
        }
        NotifySuccess("Downloaded ghost from Nadeo");
        IO::SetClipboard(url);
        auto buf = req.Buffer();
        string key = j['key'];
        SaveGhostFile(key, buf);
        Ghosts[key] = GhostsArr.Length;
        GhostsArr.InsertLast(j);
        SaveToGhostsCache(j);
    }

    string GetGhostFilename(const string &in key) {
        auto r = GHOSTS_DIR + key;
        if (!key.EndsWith(".ghost.gbx")) r += ".ghost.gbx";
        return r;
    }

    void SaveGhostFile(const string &in key, MemoryBuffer@ buf) {
        buf.Seek(0);
        IO::File f(GetGhostFilename(key), IO::FileMode::Write);
        f.Write(buf);
        f.Close();
    }

    void LoadGhost(const string &in key) {
        if (Ghosts.Exists(key)) {
            // Core::LoadGhost(GetGhostFilename(key));
            auto j = GetGhost(key);
            Update_ML_SetGhostLoading(j['wsid']);
            Core::LoadGhostFromUrl(j['fileName'], GetGhostLocalURL(key));
            Update_ML_SetGhostLoaded(j['wsid']);
            NotifySuccess("Loaded ghost.");
        } else {
            NotifyWarning("Ghost not in cache.");
        }
    }

    void LoadGhostsForWsids(string[]@ wsids, const string &in uid) {
        for (uint i = 0; i < wsids.Length; i++) {
            Update_ML_SetGhostLoading(wsids[i]);
        }
        Core::LoadGhostOfPlayers(wsids, uid);
        for (uint i = 0; i < wsids.Length; i++) {
            Update_ML_SetGhostLoaded(wsids[i]);
        }
    }

    Json::Value@ GetGhost(const string &in key) {
        int ix = int(Ghosts[key]);
        return GhostsArr[ix];
    }

    MemoryBuffer@ ReadGhost(const string &in key) {
        auto fname = GetGhostFilename(key);
        if (!IO::FileExists(fname) && IO::FileExists(fname.Replace('.ghost.gbx', '.replay.gbx'))) {
            fname = fname.Replace('.ghost.gbx', '.replay.gbx');
        }
        IO::File f(fname, IO::FileMode::Read);
        return f.Read(f.Size());
    }

    string GetGhostLocalURL(const string &in key) {
        return HTTP_BASE_URL + "get_ghost/" + key;
    }



    void SaveToGhostsCache(Json::Value@ j) {
        IO::File f(INDEX_GHOSTS_FILE, IO::FileMode::Append);
        f.WriteLine(Json::Write(j));
        f.Close();
    }

    void SaveToLoginCache(Json::Value@ j) {
        IO::File f(CACHE_LOGINS_FILE, IO::FileMode::Append);
        f.WriteLine(Json::Write(j));
        f.Close();
    }

    void SaveFavoriteToCache(Json::Value@ j) {
        IO::File f(CACHE_FAVORITES_FILE, IO::FileMode::Append);
        f.WriteLine(Json::Write(j));
        f.Close();
    }
}


bool MatchFilter(const string &in filter, const string &in text) {
    return filter.Length == 0 || text.ToLower().Contains(filter);
}


// When near the end of a replay, the camera can unpleasantly skip to a thumbnail/spectator view
// Function that updates camera iso4 at 0x578 in system cameras:
// E8 ?? ?? ?? ?? 8B F0 85 C0 74 ?? 8B 43 08

namespace CameraPolish {
    iso4 lastLoc;
    vec2 lastFov;

    const string Pattern_CameraUpdatePosCall = "E8 ?? ?? ?? ?? 8B F0 85 C0 74 ?? 8B 43 08";
    FunctionHookHelperAsync@ Hook_CameraUpdatePos = FunctionHookHelperAsync(Pattern_CameraUpdatePosCall, 0x0, 0, "CameraPolish::_OnCameraUpdatePos", Dev::PushRegisters::Basic, true);

    void _OnCameraUpdatePos(uint64 rdx) {
        // quickest way to check if we want to bail is playground script
        auto app = GetApp();
        auto pg = cast<CSmArenaRulesMode>(app.PlaygroundScript);
        if (pg is null) return;

        // rdx = SysCameras + 0x578
        if (scrubberMgr is null || !IsSpectatingGhost(pg)) return;
        if (rdx < 0x0FFFFFFF) {
            warn_every_60_s("Very low pointer value: " + Text::FormatPointer(rdx));
            return;
        }

        auto mgr = GhostClipsMgr::Get(app);
        if (pg is null || mgr is null) return;
        auto ghost = GhostClipsMgr::GetGhostFromInstanceId(mgr, GetCurrentlySpecdGhostInstanceId(pg));
        auto entId = Ghosts_PP::GetGhostVisEntityId(ghost);
        // if there's no ghost, we want to keep the last camera pos.
        if (entId == 0x0FF00000) {
            // only set the camera if we have sensible values.
            if (Math::Abs(lastLoc.tx * lastLoc.ty * lastLoc.tz) > 0.0001) {
                Dev::Write(rdx, lastLoc);
                Dev::Write(rdx + 0x30, lastFov);
            }
        } else if (entId & 0x04000000 != 0) {
            // if we have a ghost, update the camera pos.
            lastLoc = Dev::ReadIso4(rdx);
            lastFov = Dev::ReadVec2(rdx + 0x30);
        } else {
            warn_every_60_s("CameraPolish: entId is not valid: " + FmtHexUint32(entId));
        }
    }
}


class ClearTask {
    CWebServicesTaskResult@ task;
    CMwNod@ nod;
    bool released = false;

    CGameUserManagerScript@ userMgr { get { return cast<CGameUserManagerScript>(nod); } }
    CGameDataFileManagerScript@ dataFileMgr { get { return cast<CGameDataFileManagerScript>(nod); } }
    CGameScoreAndLeaderBoardManagerScript@ scoreMgr { get { return cast<CGameScoreAndLeaderBoardManagerScript>(nod); } }

    ClearTask(CWebServicesTaskResult@ task, CMwNod@ owner) {
        @this.task = task;
        @nod = owner;
    }

    void Release() {
        if (released) return;
        released = true;
        if (userMgr !is null) userMgr.TaskResult_Release(task.Id);
        else if (dataFileMgr !is null) dataFileMgr.TaskResult_Release(task.Id);
        else if (scoreMgr !is null) scoreMgr.TaskResult_Release(task.Id);
        else warn("ClearTask.Release called but I don't know how to handle this type: " + Reflection::TypeOf(nod).Name);
    }
}

ClearTask@[] tasksToClear = {};

// Wait for the task to finish processing, then add it to the list of tasks to be cleared later. Execution returns immediately, so you should consume all data in the task before yielding.
void WaitAndClearTaskLater(CWebServicesTaskResult@ task, CMwNod@ owner) {
    while (task.IsProcessing) yield();
    tasksToClear.InsertLast(ClearTask(task, owner));
}

void ClearTaskCoro() {
    while (true) {
        yield();
        if (tasksToClear.Length == 0) continue;
        for (uint i = 0; i < tasksToClear.Length; i++) {
            tasksToClear[i].Release();
        }
        tasksToClear.RemoveRange(0, tasksToClear.Length);
    }
}


namespace Core {
    // Do not keep handles to these objects around
    CNadeoServicesMap@ GetMapFromUid(const string &in mapUid) {
        auto app = cast<CGameManiaPlanet>(GetApp());
        auto userId = app.MenuManager.MenuCustom_CurrentManiaApp.UserMgr.Users[0].Id;
        auto resp = app.MenuManager.MenuCustom_CurrentManiaApp.DataFileMgr.Map_NadeoServices_GetFromUid(userId, mapUid);
        WaitAndClearTaskLater(resp, app.MenuManager.MenuCustom_CurrentManiaApp.DataFileMgr);
        if (resp.HasFailed || !resp.HasSucceeded) {
            log_warn('GetMapFromUid failed: ' + resp.ErrorCode + ", " + resp.ErrorType + ", " + resp.ErrorDescription);
            return null;
        }
        return resp.Map;
    }

    // uses playground script because we only care about local
    array<CMapRecord@>@ GetMapPlayerListRecordList(string[]@ wsids, const string &in mapUid) {
        auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
        auto scoreMgr = ps.ScoreMgr;
        auto userMgr = ps.UserMgr;
        MwFastBuffer<wstring> wsidsBuf;
        for (uint i = 0; i < wsids.Length; i++) {
            wsidsBuf.Add(wsids[i]);
        }
        auto resp = scoreMgr.Map_GetPlayerListRecordList(userMgr.Users[0].Id, wsidsBuf, mapUid, "PersonalBest", "", "TimeAttack", "");
        WaitAndClearTaskLater(resp, scoreMgr);
        if (resp.HasFailed || !resp.HasSucceeded) {
            log_warn('GetMapPlayerListRecordList failed: ' + resp.ErrorCode + ", " + resp.ErrorType + ", " + resp.ErrorDescription);
            return null;
        }
        CMapRecord@[] ret;
        log_debug('GetMapPlayerListRecordList found ' + resp.MapRecordList.Length + ' records for ' + wsidsBuf.Length + ' players.');
        log_debug('wsids: ' + Text::Join(wsids, ','));
        for (uint i = 0; i < resp.MapRecordList.Length; i++) {
            ret.InsertLast(resp.MapRecordList[i]);
        }
        return ret;
    }

    void LoadGhostOfPlayer(const string &in wsid, const string &in uid, const string &in name = "") {
        LoadingGhosts_New(1);
        auto recs = GetMapPlayerListRecordList({wsid}, uid);
        if (recs is null || recs.Length == 0) {
            NotifyWarning("Could not load ghost of " + (name.Length > 0 ? name : wsid) + ". (It might not exist.)");
            LoadingGhosts_GhostError(1);
        } else {
            auto rec = recs[0];
            LoadGhostFromUrl(rec.FileName, rec.ReplayUrl);
        }
        LoadingGhosts_LodingDone();
    }

    void LoadGhostOfPlayers(string[]@ wsids, const string &in uid) {
        LoadingGhosts_New(wsids.Length);
        log_trace('Getting ghosts for ' + wsids.Length + ' players');
        auto recs = GetMapPlayerListRecordList(wsids, uid);
        if (recs is null || recs.Length == 0) {
            NotifyWarning("Could not load ghosts for " + Text::Join(wsids, ', '));
            LoadingGhosts_GhostError(wsids.Length);
        } else {
            log_trace('Found ' + recs.Length + ' ghosts for ' + wsids.Length + ' players');
            LoadGhostsAsync(recs);
        }
        LoadingGhosts_LodingDone();
    }

    void LoadGhostsAsync(CMapRecord@[]@ recs) {
        awaitable@[] coros;
        for (uint i = 0; i < recs.Length; i++) {
            coros.InsertLast(startnew(LoadGhostAsync, array<string> = {string(recs[i].FileName), recs[i].ReplayUrl}));
        }
        await(coros);
    }

    void LoadGhostAsync(ref@ r) {
        auto args = cast<string[]>(r);
        LoadGhostFromUrl(args[0], args[1]);
    }

    // increments done counter
    void LoadGhostFromUrl(const string &in filename, const string &in url) {
        auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
        auto dfm = ps.DataFileMgr;
        auto gm = ps.GhostMgr;
        auto task = dfm.Ghost_Download(filename, url);
        WaitAndClearTaskLater(task, dfm);
        if (task.HasFailed || !task.HasSucceeded) {
            log_warn('Ghost_Download failed: ' + task.ErrorCode + ", " + task.ErrorType + ", " + task.ErrorDescription);
            LoadingGhosts_GhostError(1);
            return;
        }
        auto instId = gm.Ghost_Add(task.Ghost, S_UseGhostLayer);
        print('Instance ID: ' + instId.GetName() + " / " + Text::Format("%08x", instId.Value));
        LoadingGhosts_GhostDone(1);
    }

    void LoadGhost_Replay(const string &in filename, bool onlyFirst = false) {
        auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
        auto dfm = ps.DataFileMgr;
        auto gm = ps.GhostMgr;
        auto task = dfm.Replay_Load(filename);
        WaitAndClearTaskLater(task, dfm);
        if (task.HasFailed || !task.HasSucceeded) {
            log_warn('Replay_Load failed: ' + task.ErrorCode + ", " + task.ErrorType + ", " + task.ErrorDescription);
            return;
        }
        for (uint i = 0; i < task.Ghosts.Length; i++) {
            auto instId = gm.Ghost_Add(task.Ghosts[i], S_UseGhostLayer);
            print('Instance ID: ' + instId.GetName() + " / " + Text::Format("%08x", instId.Value));
            if (onlyFirst) break;
        }
    }
}

int LoadingGhosts_Loading = 0;
int LoadingGhosts_NbTotal = 0;
int LoadingGhosts_NbDone = 0;
int LoadingGhosts_NbError = 0;

void LoadingGhosts_New(uint nbGhosts) {
    LoadingGhosts_Loading++;
    LoadingGhosts_NbTotal += nbGhosts;
}
void LoadingGhosts_GhostDone(uint nbGhosts) {
    LoadingGhosts_NbDone += nbGhosts;
}
void LoadingGhosts_GhostError(uint nbGhosts) {
    LoadingGhosts_NbError += nbGhosts;
    LoadingGhosts_NbTotal -= nbGhosts;
}
void LoadingGhosts_LodingDone() {
    startnew(_LoadingDoneCoro);
}

void _LoadingDoneCoro() {
    yield();
    LoadingGhosts_Loading--;
    if (LoadingGhosts_Loading == 0) {
        LoadingGhosts_NbDone = 0;
        LoadingGhosts_NbError = 0;
        LoadingGhosts_NbTotal = 0;
    } else if (LoadingGhosts_Loading < 0) {
        warn_every_60_s('calculated negative number of ghost loading coros!');
    }
}

uint lastRenderLoadingInProg = 0;
nat3 lastRenderLoadingCounts;
void RenderLoadingGhostsMsg() {
    if (LoadingGhosts_Loading > 0) {
        lastRenderLoadingInProg = Time::Now;
        lastRenderLoadingCounts = nat3(LoadingGhosts_NbDone, LoadingGhosts_NbTotal, LoadingGhosts_NbError);
    }
    if (LoadingGhosts_Loading <= 0 && Time::Now > lastRenderLoadingInProg + 500) return;

    auto screen = vec2(Display::GetWidth(), Display::GetHeight());
    auto pos = screen * vec2(.5, .2);

    string _loadingStr = "Loading: " + lastRenderLoadingCounts.x + " / " + lastRenderLoadingCounts.y;
    if (lastRenderLoadingCounts.z > 0) {
        _loadingStr += " (Failed: "+lastRenderLoadingCounts.z+")";
    }
    float fs = 0.03 * screen.y;

    nvg::Reset();
    nvg::BeginPath();

    nvg::FontFace(Inputs::g_NvgFontBold);
    nvg::FontSize(fs);
    nvg::TextAlign(nvg::Align::Center | nvg::Align::Middle);

    DrawTextWithStroke(pos, _loadingStr, vec4(1), fs / 10.);
}



class DebugClipsTab : Tab {
    DebugClipsTab() {
        super("[D] Clips");
    }

    void DrawInner() override {
        auto mgr = GhostClipsMgr::Get(GetApp());
        if (mgr is null) return;
        auto clip1 = GhostClipsMgr::GetMainClipPlayer(mgr);
        auto clip2 = GhostClipsMgr::GetPBClipPlayer(mgr);
        uint64 clip1Ptr = Dev::GetOffsetUint64(mgr, GhostClipsMgr::O_GhostClipsMgr_ClipPlayer1);
        uint64 clip2Ptr = Dev::GetOffsetUint64(mgr, GhostClipsMgr::O_GhostClipsMgr_ClipPlayer2);
        auto debug1 = GetGhostClipPlayerDebugValues(clip1);
        auto debug2 = GetGhostClipPlayerDebugValues(clip2);

        DrawClip("clip1", clip1, clip1Ptr, debug1);
        UI::Separator();
        DrawClip("clip2 (PB clip)", clip2, clip2Ptr, debug2);

        if (clip2 !is null && clip2.Clip !is null) {
            UI::Text("Tracks: " + clip2.Clip.Tracks.Length);
        }
        if (clip2 !is null && UI::Button("Explore PB Clip")) {
            ExploreNod("PB Clip", clip2);
        }
    }

    void DrawClip(const string &in name, CGameCtnMediaClipPlayer@ clip, uint64 ptr, string[]@ debugVals) {
        UI::Text(name);
        UI::Indent();
        CopiableLabel("ptr: " + Text::FormatPointer(ptr), Text::FormatPointer(ptr));
        UI::Text("Debug vals: " + Text::Join(debugVals, ", "));
        if (UI::Button("Pause " + name)) {
            SetGhostClipPlayerPaused(clip, 3.0);
        }
        if (UI::Button("Unpause " + name)) {
            SetGhostClipPlayerUnpaused(clip, 3.0, float(GhostClipsMgr::GetMaxGhostDuration(GetApp())) / 1000.);
        }
        UI::Unindent();
    }
}
class DebugGhostsTab : Tab {
    DebugGhostsTab() {
        super("[D] Ghosts");
    }

    void DrawInner() override {
        auto mgr = GhostClipsMgr::Get(GetApp());
        if (mgr is null) return;
        // UI::Text(GetReplaySpeed_Debug());
        for (uint i = 0; i < mgr.Ghosts.Length; i++) {
            DrawDebugGhost(mgr.Ghosts[i], i);
        }
    }

    void DrawDebugGhost(NGameGhostClips_SClipPlayerGhost@ gc, uint i) {
        auto gm = gc.GhostModel;
        auto gmPtr = Dev::GetOffsetUint64(gc, GetOffset("NGameGhostClips_SClipPlayerGhost", "GhostModel"));
        auto zcc = gc.GhostZoneCountryCache;
        auto clip = gc.Clip;
        if (UI::TreeNode(gm.GhostNickname + "( "+Time::Format(gm.RaceTime)+" )" + "##" + i, UI::TreeNodeFlags::None)) {
            if (zcc is null) {
                UI::Text("GhostZoneCountryCache is null");
            } else {
                if (UI::TreeNode("GhostZoneCountryCache##" + i, UI::TreeNodeFlags::DefaultOpen)) {
                    UI::Columns(2);
                    DrawValLabel(zcc.Description, "Description");
                    DrawValLabel(zcc.IdName, "IdName");
                    DrawValLabel(tostring(zcc.IsGroup), "IsGroup");
                    DrawValLabel(zcc.Name, "Name");
                    DrawValLabel(zcc.Login, "Login");
                    DrawValLabel(zcc.Path, "Path");
                    UI::Columns(1);
                    UI::TreePop();
                }
            }
            if (UI::TreeNode("CGameCtnMediaClip##" + i, UI::TreeNodeFlags::DefaultOpen)) {
                UI::Columns(2);
                DrawValLabel(clip.LocalPlayerClipEntIndex, "LocalPlayerClipEntIndex");
                DrawValLabel(clip.Compat_IntroRelativeToBlock, "Compat_IntroRelativeToBlock");
                DrawValLabel(clip.IdName, "IdName");
                DrawValLabel(clip.Name, "Name");
                DrawValLabel(clip.StopOnRespawn, "StopOnRespawn");
                DrawValLabel(clip.StopWhenLeave, "StopWhenLeave");
                DrawValLabel(clip.StopWhenRespawn, "StopWhenRespawn");
                DrawValLabel(clip.TriggersBeforeRaceStart, "TriggersBeforeRaceStart");
                DrawValLabel(clip.Tracks.Length, "Tracks.Length");
                UI::Columns(1);
                if (UI::Button("Explore Clip##"+i)) {
                    ExploreNod("Clip", clip);
                }
                UI::TreePop();
            }
            if (UI::TreeNode("Model##" + i, UI::TreeNodeFlags::DefaultOpen)) {
                UI::Columns(2);
                CopiableLabel("ptr", Text::FormatPointer(gmPtr), true);
                DrawValLabel(gm.Size, "Size");
                DrawValLabel(gm.Duration, "Duration");
                DrawValLabel(gm.RaceTime, "RaceTime");
                DrawValLabel(gm.NbRespawns, "NbRespawns");
                DrawValLabel(gm.StuntsScore, "StuntsScore");
                DrawValLabel(gm.ModelIdentAuthor.GetName(), "ModelIdentAuthor");
                DrawValLabel(gm.ModelIdentName.GetName(), "ModelIdentName");
                DrawValLabel(gm.GhostAvatarName, "GhostAvatarName");
                DrawValLabel(gm.GhostCountryPath, "GhostCountryPath");
                DrawValLabel(gm.GhostLogin, "GhostLogin");
                DrawValLabel(gm.GhostNickname, "GhostNickname");
                DrawValLabel(gm.GhostTrigram, "GhostTrigram");
                DrawValLabel(gm.LightTrailColor.ToString(), "LightTrailColor");
                DrawValLabel(tostring(gm.m_GhostNameLogoType), "m_GhostNameLogoType");
                DrawValLabel(gm.Validate_ChallengeUid.GetName(), "Validate_ChallengeUid");
                DrawValLabel(gm.Validate_CpuKind, "Validate_CpuKind");
                DrawValLabel(gm.Validate_ExeChecksum, "Validate_ExeChecksum");
                DrawValLabel(gm.Validate_ExeVersion, "Validate_ExeVersion");
                DrawValLabel(gm.Validate_ExtraTool_Info, "Validate_ExtraTool_Info");
                DrawValLabel(gm.Validate_GameMode, "Validate_GameMode");
                DrawValLabel(gm.Validate_GameModeCustomData, "Validate_GameModeCustomData");
                DrawValLabel(gm.Validate_OsKind, "Validate_OsKind");
                DrawValLabel(gm.Validate_ScopeId, "Validate_ScopeId");
                DrawValLabel(gm.Validate_ScopeType, "Validate_ScopeType");
                DrawValLabel(gm.Validate_TitleId, "Validate_TitleId");
                UI::Columns(1);
                if (UI::Button("Explore Ghost##"+i)) {
                    ExploreNod("Ghost "+i, gm);
                }
                UI::TreePop();
            }

            UI::TreePop();
        }

    }
}
class DebugCacheTab : Tab {
    DebugCacheTab() {
        super("[D] Cache");
    }

    void DrawInner() override {
        UI::Columns(2);
        DrawValLabel(Cache::isLoading, "isLoading");
        DrawValLabel(Cache::hasDoneInit, "hasDoneInit");
        DrawValLabel(Cache::IsInitialized, "IsInitialized");
        DrawValLabel(Cache::GhostsArr.Length, "GhostsArr.Length");
        DrawValLabel(Cache::LoginsArr.Length, "LoginsArr.Length");
        DrawValLabel(Cache::FavoritesArr.Length, "FavoritesArr.Length");
        DrawValLabel(Cache::MapsArr.Length, "MapsArr.Length");
        UI::Separator();
        DrawValLabel(lastSetStartTime, "lastSetStartTime");
        DrawValLabel(lastSpectatedGhostInstanceId.Value, "lastSpectatedGhostInstanceId.Value");
        DrawValLabel(lastSpectatedGhostRaceTime, "lastSpectatedGhostRaceTime");

        UI::Columns(1);
    }
}

class DebugLaunchedPbGhostTab : Tab {
    DebugLaunchedPbGhostTab() {
        super("[D] PB Ghost");
    }

    void DrawInner() override {
        auto mgr = GhostClipsMgr::Get(GetApp());
        if (mgr is null) UI::Text(Icons::ExclamationTriangle + " GhostClipsMgr is null");
        auto ix = Ghosts_PP::GetLaunchedCpGhostIx(mgr);
        auto instanceId = Ghosts_PP::GetLaunchedCpGhostInstanceId(mgr);
        auto pbGhost = Ghosts_PP::GetLaunchedCpGhost(mgr);

        UI::Columns(2);
        DrawValLabel(ix, "PB Ghost Index");
        DrawValLabel(FmtHexUint32(instanceId), "PB Ghost InstanceId");
        DrawValLabel(pbGhost !is null, "PB Ghost not null");
        UI::Columns(1);
    }
}


string FmtHexUint32(uint v) {
    return Text::Format("%08x", v);
}


void DrawValLabel(const string &in v, const string &in l) {
    UI::Text(l + ": ");
    UI::NextColumn();
    UI::Text(v);
    UI::NextColumn();
}

void DrawValLabel(uint v, const string &in l) {
    DrawValLabel(tostring(v), l);
}
void DrawValLabel(float v, const string &in l) {
    DrawValLabel(tostring(v), l);
}
void DrawValLabel(bool v, const string &in l) {
    DrawValLabel(tostring(v), l);
}



uint64 Dev_GetPointerForNod(CMwNod@ nod) {
    if (nod is null) throw('nod was null');
    auto tmpNod = CMwNod();
    uint64 tmp = Dev::GetOffsetUint64(tmpNod, 0);
    Dev::SetOffset(tmpNod, 0, nod);
    uint64 ptr = Dev::GetOffsetUint64(tmpNod, 0);
    Dev::SetOffset(tmpNod, 0, tmp);
    return ptr;
}

void CopiableLabel(const string &in label, const string &in copy, bool useCols = false) {
    bool clicked;
    if (useCols) {
        UI::Text(label);
        UI::NextColumn();
        UI::Text(copy);
        clicked = UI::IsItemClicked();
        UI::NextColumn();
    } else {
        UI::Text(label + ": " + copy);
        clicked = UI::IsItemClicked();
    }
    if (clicked) {
        IO::SetClipboard(copy);
        Notify("Copied: " + copy);
    }
}


uint16 GetOffset(const string &in className, const string &in memberName) {
    // throw exception when something goes wrong.
    auto ty = Reflection::GetType(className);
    auto memberTy = ty.GetMember(memberName);
    return memberTy.Offset;
}

uint16 GetOffset(CMwNod@ nod, const string &in memberName) {
    // throw exception when something goes wrong.
    auto ty = Reflection::TypeOf(nod);
    auto memberTy = ty.GetMember(memberName);
    return memberTy.Offset;
}






// copied from E++ for dev structs



// 88""Yb    db    Yb        dP     88""Yb 88   88 888888 888888 888888 88""Yb
// 88__dP   dPYb    Yb  db  dP      88__dP 88   88 88__   88__   88__   88__dP
// 88"Yb   dP__Yb    YbdPYbdP       88""Yb Y8   8P 88""   88""   88""   88"Yb
// 88  Yb dP"'""Yb    YP  YP        88oodP `YbodP' 88     88     888888 88  Yb


// A class to safely access raw buffers
class RawBuffer {
    // location in memory of the buffer struct (ptr, len, cap)
    protected uint64 ptr;
    protected uint size;
    protected bool structBehindPtr = false;

    RawBuffer(CMwNod@ nod, uint16 offset, uint structSize = 0x8, bool structBehindPointer = false) {
        _Setup(Dev_GetPointerForNod(nod) + offset, structSize, structBehindPointer);
    }
    RawBuffer(uint64 bufPtr, uint structSize = 0x8, bool structBehindPointer = false) {
        _Setup(bufPtr, structSize, structBehindPointer);
    }

    private void _Setup(uint64 bufPtr, uint structSize, bool structBehindPtr) {
        if (Dev_PointerLooksBad(bufPtr)) throw("Bad buffer pointer: " + Text::FormatPointer(bufPtr));
        this.ptr = bufPtr;
        size = structSize;
        this.structBehindPtr = structBehindPtr;
    }

    uint64 get_Ptr() { return ptr; }
    uint64 get_ElSize() { return size; }
    bool get_StructBehindPtr() { return structBehindPtr; }

    uint get_Length() {
        return Dev::ReadUInt32(ptr + 0x8);
    }
    uint get_Reserved() {
        return Dev::ReadUInt32(ptr + 0xC);
    }

    RawBufferElem@ opIndex(uint i) {
        if (i >= Length) throw("RawBufferElem out of range!");
        uint64 ptr2 = Dev::ReadUInt64(ptr);
        uint elStartOffset = i * size;
        if (structBehindPtr) {
            ptr2 = ptr2 + i * 0x8;
            ptr2 = Dev::ReadUInt64(ptr2);
            elStartOffset = 0;
        }
        return RawBufferElem(ptr2 + elStartOffset, size);
    }
}

// Can be the elements of a raw buffer, or arbitrary struct
class RawBufferElem {
    protected uint64 ptr;
    protected uint size;
    RawBufferElem(uint64 ptr, uint size) {
        this.ptr = ptr;
        this.size = size;
    }

    uint64 get_Ptr() { return ptr; }
    uint64 get_ElSize() { return size; }

    void CheckOffset(uint o, uint len) {
        if (o+len > size) throw("index out of range: " + o + " + " + len);
    }
    uint64 opIndex(uint i) {
        uint o = i * 0x8;
        CheckOffset(o, 8);
        return ptr + o;
    }

    RawBuffer@ GetBuffer(uint o, uint size, bool behindPointer = false) {
        CheckOffset(o, 16);
        return RawBuffer(ptr + o, size, behindPointer);
    }

    string GetString(uint o) {
        CheckOffset(o, 16);
        auto nod = Dev_GetNodFromPointer(ptr + o);
        return Dev::GetOffsetString(nod, 0);
    }
    void SetString(uint o, const string &in val) {
        CheckOffset(o, 16);
        auto nod = Dev_GetNodFromPointer(ptr + o);
        Dev::SetOffset(nod, 0, val);
    }

    CMwNod@ GetNod(uint o) {
        return Dev_GetNodFromPointer(GetUint64(o));
    }
    void SetNod(uint o, CMwNod@ nod) {
        CheckOffset(o, 8);
        Dev::SetOffset(Dev_GetNodFromPointer(ptr), o, nod);
    }
    uint64 GetUint64(uint o) {
        CheckOffset(o, 8);
        return Dev::ReadUInt64(ptr + o);
    }
    void SetUint64(uint o, uint64 value) {
        CheckOffset(o, 8);
        Dev::Write(ptr + o, value);
    }
    string GetMwIdValue(uint o) {
        CheckOffset(o, 4);
        return GetMwIdName(Dev::ReadUInt32(ptr + o));
    }
    void SetMwIdValue(uint o, const string &in value) {
        CheckOffset(o, 4);
        Dev::Write(ptr + o, GetMwId(value));
    }
    uint32 GetUint32(uint o) {
        CheckOffset(o, 4);
        return Dev::ReadUInt32(ptr + o);
    }
    void SetUint32(uint o, uint value) {
        CheckOffset(o, 4);
        Dev::Write(ptr + o, value);
    }
    uint16 GetUint16(uint o) {
        CheckOffset(o, 2);
        return Dev::ReadUInt16(ptr + o);
    }
    uint8 GetUint8(uint o) {
        CheckOffset(o, 1);
        return Dev::ReadUInt8(ptr + o);
    }
    void SetUint8(uint o, uint8 value) {
        CheckOffset(o, 1);
        Dev::Write(ptr + o, value);
    }
    bool GetBool(uint o) {
        CheckOffset(o, 1);
        return Dev::ReadUInt8(ptr + o) != 0;
    }
    void SetBool(uint o, bool value) {
        CheckOffset(o, 1);
        Dev::Write(ptr + o, uint8(value ? 1 : 0));
    }
    float GetFloat(uint o) {
        CheckOffset(o, 4);
        return Dev::ReadFloat(ptr + o);
    }
    void SetFloat(uint o, float value) {
        CheckOffset(o, 4);
        Dev::Write(ptr + o, value);
    }
    int32 GetInt32(uint o) {
        CheckOffset(o, 4);
        return Dev::ReadInt32(ptr + o);
    }
    void SetInt32(uint o, int value) {
        CheckOffset(o, 4);
        Dev::Write(ptr + o, value);
    }
    nat3 GetNat3(uint o) {
        CheckOffset(o, 12);
        return Dev::ReadNat3(ptr + o);
    }
    void SetNat3(uint o, const nat3 &in value) {
        CheckOffset(o, 12);
        Dev::Write(ptr + o, value);
    }
    int3 GetInt3(uint o) {
        CheckOffset(o, 12);
        return Dev::ReadInt3(ptr + o);
    }
    void SetInt3(uint o, const int3 &in value) {
        CheckOffset(o, 12);
        Dev::Write(ptr + o, value);
    }
    vec2 GetVec2(uint o) {
        CheckOffset(o, 8);
        return Dev::ReadVec2(ptr + o);
    }
    void SetVec2(uint o, vec2 value) {
        CheckOffset(o, 8);
        Dev::Write(ptr + o, value);
    }
    vec3 GetVec3(uint o) {
        CheckOffset(o, 12);
        return Dev::ReadVec3(ptr + o);
    }
    void SetVec3(uint o, vec3 value) {
        CheckOffset(o, 12);
        Dev::Write(ptr + o, value);
    }
    vec4 GetVec4(uint o) {
        CheckOffset(o, 16);
        return Dev::ReadVec4(ptr + o);
    }
    void SetVec4(uint o, const vec4 &in value) {
        CheckOffset(o, 16);
        Dev::Write(ptr + o, value);
    }
    mat3 GetMat3(uint o) {
        CheckOffset(o, 36);
        return mat3(Dev::ReadVec3(ptr + o), Dev::ReadVec3(ptr + o + 12), Dev::ReadVec3(ptr + o + 24));
    }
    iso4 GetIso4(uint o) {
        CheckOffset(o, 48);
        return Dev::ReadIso4(ptr + o);
        // return iso4(Dev::ReadVec3(ptr + o), Dev::ReadVec3(ptr + o + 12), Dev::ReadVec3(ptr + o + 24), Dev::ReadVec3(ptr + o + 36));
        // return iso4(mat4(vec4(Dev::ReadVec3(ptr + o), 0), vec4(Dev::ReadVec3(ptr + o + 12), 0), vec4(Dev::ReadVec3(ptr + o + 24), 0), vec4(Dev::ReadVec3(ptr + o + 36), 0)));
    }
    mat4 GetMat4(uint o) {
        CheckOffset(o, 64);
        return mat4(Dev::ReadVec4(ptr + o), Dev::ReadVec4(ptr + o + 16), Dev::ReadVec4(ptr + o + 32), Dev::ReadVec4(ptr + o + 48));
    }
    void SetMat3(uint o, const mat3 &in value) {
        CheckOffset(o, 36);
        Dev::Write(ptr + o, vec4(value.xx, value.xy, value.xz, value.yx));
        Dev::Write(ptr + o + 16, vec4(value.yy, value.yz, value.zx, value.zy));
        Dev::Write(ptr + o + 32, value.zz);
    }
    void SetIso4(uint o, const iso4 &in value) {
        CheckOffset(o, 48);
        Dev::Write(ptr + o, value);
        // Dev::Write(ptr + o, vec4(value.xx, value.xy, value.xz, value.yx));
        // Dev::Write(ptr + o + 16, vec4(value.yy, value.yz, value.zx, value.zy));
        // Dev::Write(ptr + o + 32, vec4(value.zz, value.tx, value.ty, value.tz));
    }
    void SetMat4(uint o, const mat4 &in value) {
        CheckOffset(o, 64);
        Dev::Write(ptr + o, vec4(value.xx, value.xy, value.xz, value.xw));
        Dev::Write(ptr + o + 16, vec4(value.yx, value.yy, value.yz, value.yw));
        Dev::Write(ptr + o + 32, vec4(value.zx, value.zy, value.zz, value.zw));
        Dev::Write(ptr + o + 48, vec4(value.tx, value.ty, value.tz, value.tw));
    }

    // void DrawResearchView() {
    //     UI::PushFont(g_MonoFont);
    //     g_RV_RenderAs = DrawComboRV_ValueRenderTypes("Render Values##"+ptr, g_RV_RenderAs);

    //     auto nbSegments = size / RV_SEGMENT_SIZE;
    //     for (uint i = 0; i < nbSegments; i++) {
    //         DrawSegment(i);
    //     }
    //     auto remainder = size - (nbSegments * RV_SEGMENT_SIZE);
    //     if (remainder >= RV_SEGMENT_SIZE) throw("Error caclulating remainder size");
    //     DrawSegment(nbSegments, remainder);

    //     UI::PopFont();
    // }

    // void DrawSegment(uint n, int limit = -1) {
    //     if (limit == 0) return;
    //     limit = limit < 0 ? RV_SEGMENT_SIZE : limit;
    //     auto segPtr = ptr + RV_SEGMENT_SIZE * n;
    //     UI::AlignTextToFramePadding();
    //     UI::Text("\\$888" + Text::Format("0x%03x  ", n * RV_SEGMENT_SIZE));
    //     if (UI::IsItemClicked()) {
    //         SetClipboard(Text::FormatPointer(segPtr));
    //     }
    //     UI::SameLine();
    //     string mem;
    //     for (int o = 0; o < RV_SEGMENT_SIZE; o += 4) {
    //         mem = o >= limit ? "__ __ __ __" : Dev::Read(segPtr + o, Math::Min(limit, 4));
    //         UI::Text(mem);
    //         UI::SameLine();
    //         if (o % 8 != 0) {
    //             UI::Dummy(vec2(10, 0));
    //         }
    //         UI::SameLine();
    //     }
    //     DrawRawValues(segPtr, limit);
    //     UI::Dummy(vec2());
    // }

    // void DrawRawValues(uint64 segPtr, int bytesToRead) {
    //     switch (g_RV_RenderAs) {
    //         case RV_ValueRenderTypes::Float: DrawRawValuesFloat(segPtr, bytesToRead); return;
    //         case RV_ValueRenderTypes::Uint32: DrawRawValuesUint32(segPtr, bytesToRead); return;
    //         case RV_ValueRenderTypes::Uint32D: DrawRawValuesUint32D(segPtr, bytesToRead); return;
    //         case RV_ValueRenderTypes::Uint64: DrawRawValuesUint64(segPtr, bytesToRead); return;
    //         case RV_ValueRenderTypes::Uint16: DrawRawValuesUint16(segPtr, bytesToRead); return;
    //         case RV_ValueRenderTypes::Uint16D: DrawRawValuesUint16D(segPtr, bytesToRead); return;
    //         case RV_ValueRenderTypes::Uint8: DrawRawValuesUint8(segPtr, bytesToRead); return;
    //         case RV_ValueRenderTypes::Uint8D: DrawRawValuesUint8D(segPtr, bytesToRead); return;
    //         // case RV_ValueRenderTypes::Int32: DrawRawValuesInt32(segPtr, bytesToRead); return;
    //         case RV_ValueRenderTypes::Int32D: DrawRawValuesInt32D(segPtr, bytesToRead); return;
    //         // case RV_ValueRenderTypes::Int16: DrawRawValuesInt16(segPtr, bytesToRead); return;
    //         case RV_ValueRenderTypes::Int16D: DrawRawValuesInt16D(segPtr, bytesToRead); return;
    //         // case RV_ValueRenderTypes::Int8: DrawRawValuesInt8(segPtr, bytesToRead); return;
    //         case RV_ValueRenderTypes::Int8D: DrawRawValuesInt8D(segPtr, bytesToRead); return;
    //         default: {}
    //     }
    //     UI::Text("no impl: " + tostring(g_RV_RenderAs));
    // }

    // void DrawRawValuesFloat(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 4) {
    //         _DrawRawValueFloat(segPtr + i);
    //     }
    // }
    // void DrawRawValuesUint32(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 4) {
    //         _DrawRawValueUint32(segPtr + i);
    //     }
    // }
    // void DrawRawValuesUint32D(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 4) {
    //         _DrawRawValueUint32D(segPtr + i);
    //     }
    // }
    // void DrawRawValuesUint64(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 8) {
    //         _DrawRawValueUint64(segPtr + i);
    //     }
    // }
    // void DrawRawValuesUint16(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 2) {
    //         _DrawRawValueUint16(segPtr + i);
    //     }
    // }
    // void DrawRawValuesUint16D(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 2) {
    //         _DrawRawValueUint16D(segPtr + i);
    //     }
    // }
    // void DrawRawValuesUint8(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 1) {
    //         _DrawRawValueUint8(segPtr + i);
    //     }
    // }
    // void DrawRawValuesUint8D(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 1) {
    //         _DrawRawValueUint8D(segPtr + i);
    //     }
    // }
    // void DrawRawValuesInt32(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 4) {
    //         _DrawRawValueInt32(segPtr + i);
    //     }
    // }
    // void DrawRawValuesInt32D(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 4) {
    //         _DrawRawValueInt32D(segPtr + i);
    //     }
    // }
    // void DrawRawValuesInt16(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 2) {
    //         _DrawRawValueInt16(segPtr + i);
    //     }
    // }
    // void DrawRawValuesInt16D(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 2) {
    //         _DrawRawValueInt16D(segPtr + i);
    //     }
    // }
    // void DrawRawValuesInt8(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 1) {
    //         _DrawRawValueInt8(segPtr + i);
    //     }
    // }
    // void DrawRawValuesInt8D(uint64 segPtr, int bytesToRead) {
    //     for (int i = 0; i < bytesToRead; i += 1) {
    //         _DrawRawValueInt8D(segPtr + i);
    //     }
    // }

    // void _DrawRawValueFloat(uint64 valPtr) {
    //     RV_CopiableValue(tostring(Dev::ReadFloat(valPtr)));
    // }
    // void _DrawRawValueUint32(uint64 valPtr) {
    //     RV_CopiableValue(Text::Format("0x%x", Dev::ReadUInt32(valPtr)));
    // }
    // void _DrawRawValueUint32D(uint64 valPtr) {
    //     RV_CopiableValue(tostring(Dev::ReadUInt32(valPtr)));
    // }
    // void _DrawRawValueUint16(uint64 valPtr) {
    //     RV_CopiableValue(Text::Format("0x%x", Dev::ReadUInt16(valPtr)));
    // }
    // void _DrawRawValueUint16D(uint64 valPtr) {
    //     RV_CopiableValue(tostring(Dev::ReadUInt16(valPtr)));
    // }
    // void _DrawRawValueUint8(uint64 valPtr) {
    //     RV_CopiableValue(Text::Format("0x%x", Dev::ReadUInt8(valPtr)));
    // }
    // void _DrawRawValueUint8D(uint64 valPtr) {
    //     RV_CopiableValue(tostring(Dev::ReadUInt8(valPtr)));
    // }
    // void _DrawRawValueInt32(uint64 valPtr) {
    //     RV_CopiableValue(Text::Format("0x%x", Dev::ReadInt32(valPtr)));
    // }
    // void _DrawRawValueInt32D(uint64 valPtr) {
    //     RV_CopiableValue(tostring(Dev::ReadInt32(valPtr)));
    // }
    // void _DrawRawValueInt16(uint64 valPtr) {
    //     RV_CopiableValue(Text::Format("0x%x", Dev::ReadInt16(valPtr)));
    // }
    // void _DrawRawValueInt16D(uint64 valPtr) {
    //     RV_CopiableValue(tostring(Dev::ReadInt16(valPtr)));
    // }
    // void _DrawRawValueInt8(uint64 valPtr) {
    //     RV_CopiableValue(Text::Format("0x%x", Dev::ReadInt8(valPtr)));
    // }
    // void _DrawRawValueInt8D(uint64 valPtr) {
    //     RV_CopiableValue(tostring(Dev::ReadInt8(valPtr)));
    // }
    // void _DrawRawValueUint64(uint64 valPtr) {
    //     RV_CopiableValue(Text::FormatPointer(Dev::ReadUInt64(valPtr)));
    // }

    // bool RV_CopiableValue(const string &in value) {
    //     auto ret = CopiableValue(value);
    //     if (UI::IsItemHovered()) {
    //         if (UI::IsMouseClicked(UI::MouseButton::Middle)) {
    //             g_RV_RenderAs = RV_ValueRenderTypes((int(g_RV_RenderAs) - 1) % RV_ValueRenderTypes::LAST);
    //         }
    //         if (UI::IsMouseClicked(UI::MouseButton::Right)) {
    //             g_RV_RenderAs = RV_ValueRenderTypes((int(g_RV_RenderAs) + 1) % RV_ValueRenderTypes::LAST);
    //         }
    //         // auto scrollDelta = Math::Clamp(g_ScrollThisFrame.x, -1, 1);
    //         // g_RV_RenderAs = RV_ValueRenderTypes(Math::Clamp(int(g_RV_RenderAs) + scrollDelta, 0, RV_ValueRenderTypes::LAST - 1));
    //     }
    //     UI::SameLine();
    //     return ret;
    // }
}


// // Research View segment size
// const uint RV_SEGMENT_SIZE = 0x10;

// enum RV_ValueRenderTypes {
//     Float = 0,
//     Uint64,
//     Uint32,
//     Uint32D,
//     Uint16,
//     Uint16D,
//     Uint8,
//     Uint8D,
//     Int32D,
//     Int16D,
//     Int8D,
//     LAST
// }

// RV_ValueRenderTypes g_RV_RenderAs = RV_ValueRenderTypes::Float;


string GetMwIdName(uint id) {
    return MwId(id).GetName();
}

uint GetMwId(const string &in name) {
    MwId id;
    id.SetName(name);
    return id.Value;
}


bool Dev_PointerLooksBad(uint64 ptr) {
    #if WINDOWS_WINE
        if (ptr < 0x1000000) return true;
    #else
        // normal windows
        if (ptr < 0x10000000000) return true;
    #endif
    if (ptr > 0x40000000000) return true;
    if (ptr % 8 != 0) return true;
    if (ptr == 0) return true;
    return false;
}

const uint64 BASE_ADDR_END = Dev::BaseAddressEnd();



namespace NodPtrs {
    void InitializeTmpPointer() {
        g_TmpPtrSpace = Dev::Allocate(0x1000, false);
        auto nod = CMwNod();
        uint64 tmp = Dev::GetOffsetUint64(nod, 0);
        Dev::SetOffset(nod, 0, g_TmpPtrSpace);
        @g_TmpSpaceAsNod = Dev::GetOffsetNod(nod, 0);
        Dev::SetOffset(nod, 0, tmp);
    }

    void Unload() {
        @g_TmpSpaceAsNod = null;
        if (g_TmpPtrSpace > 0) {
            Dev::Free(g_TmpPtrSpace);
            g_TmpPtrSpace = 0;
        }
    }

    uint64 g_TmpPtrSpace = 0;
    CMwNod@ g_TmpSpaceAsNod = null;
}

CMwNod@ Dev_GetArbitraryNodAt(uint64 ptr) {
    if (NodPtrs::g_TmpPtrSpace == 0) {
        NodPtrs::InitializeTmpPointer();
    }
    if (ptr == 0) throw('null pointer passed');
    Dev::SetOffset(NodPtrs::g_TmpSpaceAsNod, 0, ptr);
    return Dev::GetOffsetNod(NodPtrs::g_TmpSpaceAsNod, 0);
}


const bool IS_MEMORY_ALWAYS_ALIGNED = true;
CMwNod@ Dev_GetNodFromPointer(uint64 ptr) {
#if WINDOWS_WINE
    print("get nod from ptr: " + Text::FormatPointer(ptr));
    if (ptr < 0x1000000 || (IS_MEMORY_ALWAYS_ALIGNED && ptr % 8 != 0) || ptr >> 48 > 0) {
        print("get nod from ptr failed: " + Text::FormatPointer(ptr));
        return null;
    }
#else
    if (ptr < 0xFFFFFFFF || (IS_MEMORY_ALWAYS_ALIGNED && ptr % 8 != 0) || ptr >> 48 > 0) {
        print("get nod from ptr failed: " + Text::FormatPointer(ptr));
        return null;
    }
#endif
    return Dev_GetArbitraryNodAt(ptr);
}


GhostFinder@ g_GhostFinder;

funcdef void LBRecordMapF(uint rank, uint time, Json::Value@ j);

class GhostFinder {
    bool gotNbPlayers = false;
    bool gotTopRecords = false;
    int nbPlayers = -1;
    int worstTime = -1;
    string uid;
    // (rank, time)
    nat2[] knownTimes;
    Json::Value@[] apiRespForTimes;


    GhostFinder() {
        trace('GhostFinder init');
        uid = CurrentMap;
        if (uid.Length == 0) return;
    }

    int get_NbRecords() {
        return knownTimes.Length;
    }

    void ForEachLBRecord(LBRecordMapF@ f) {
        for (uint i = 0; i < knownTimes.Length; i++) {
            auto rt = knownTimes[i];
            auto j = apiRespForTimes[i];
            f(rt.x, rt.y, j);
        }
    }
    void ForLBRecord(uint index, LBRecordMapF@ f) {
        auto rt = knownTimes[index];
        auto j = apiRespForTimes[index];
        f(rt.x, rt.y, j);
    }

    void EnsureLoaded() {
        if (!initStarted) startnew(CoroutineFunc(this.Init));
    }

    // using reset can lead to race conditions, better to replace it
    // void Reset() {
    //     uid = s_currMap;
    //     gotNbPlayers = false;
    //     gotTopRecords = false;
    //     knownTimes.RemoveRange(0, knownTimes.Length);
    //     startnew(CoroutineFunc(this.Init));
    // }

    private bool initStarted = false;
    void Init() {
        if (initStarted) return;
        initStarted = true;
        log_trace('GhostFinder.Init');
        while (!S_ShowWindow) yield();
        if (uid != s_currMap) return;
        log_trace('GhostFinder.Init running');
        // get nb players for searching purposes later if needed
        // get top records for loading ghosts anywhere on LB
        await({
            startnew(CoroutineFunc(this.LoadNbPlayers)),
            startnew(CoroutineFunc(this.LoadTopRecords))
        });

        log_trace('GhostFinder.Init complete');
    }

    bool get_IsInitialized() {
        return gotNbPlayers && gotTopRecords;
    }

    void LoadNbPlayers() {
        // auto resp = MapMonitor::GetNbPlayersForMap(uid);
        // // log_trace(Json::Write(resp));
        // if (resp.GetType() != Json::Type::Object) {
        //     log_warn("unknown nb players response: " + Json::Write(resp));
        // }
        // nbPlayers = resp['nb_players'];
        // worstTime = resp["last_highest_score"];
        gotNbPlayers = true;
        // // if (nbPlayers > 0)
        //     // AddTime(nbPlayers, worstTime);
        log_trace('done load nb players');
    }

    void LoadTopRecords() {
        auto records = Live::GetMapRecordsMeat("Personal_Best", uid, true, 100);
        AddJsonTimes(records);
        gotTopRecords = true;
        log_trace('done load top records');
    }

    void AddJsonTimes(Json::Value@ arr) {
        awaitable@[] coros;
        for (uint i = 0; i < arr.Length; i++) {
            coros.InsertLast(startnew(CoroutineFuncUserdata(AddJsonTime), arr[i]));
        }
        await(coros);
    }

    void AddJsonTime(ref@ jsonObj) {
        auto j = cast<Json::Value>(jsonObj);
        uint rank = j['position'];
        uint time = j['score'];
        j['time'] = time;
        string accountId = j['accountId'];
        string login = NadeoServices::AccountIdToLogin(accountId);
        string name = NadeoServices::GetDisplayNameAsync(accountId);
        j['login'] = login;
        j['name'] = name;
        Cache::AddLogin(accountId, login, name);
        AddTime(rank, time, j);
    }

    void AddTime(uint rank, uint time, Json::Value@ j) {
        bool inserted = false;
        if (knownTimes.Length > 0 && rank < knownTimes[knownTimes.Length-1].x) {
            // todo: optimize to use binary search
            for (uint i = 0; i < knownTimes.Length; i++) {
                if (rank > knownTimes[i].x) continue;
                knownTimes.InsertAt(i, nat2(rank, time));
                apiRespForTimes.InsertAt(i, j);
                inserted = true;
                break;
            }
        }
        if (!inserted) {
            knownTimes.InsertLast(nat2(rank, time));
            apiRespForTimes.InsertLast(j);
        }
    }

    bool isLoading = false;

    // returns wsids
    string[]@ FindAroundRank(uint rank, uint nbGhosts) {
        int rankToGet = int(rank) - nbGhosts / 2;
        return GetWsidsForRankAndNb(rankToGet, nbGhosts);
    }

    // will return 2 options if it can
    string[]@ FindAroundTime(uint time, uint nb) {
        auto found = SearchForRanks(time, nb);
        string[] ret;
        for (uint i = 0; i < found.Length; i++) {
            if (!IsGhostLoaded(found[i]))
                ret.InsertLast(found[i]['accountId']);
        }
        log_trace('FindAroundTime ('+time+', '+nb+'): ' + Text::Join(ret, ", "));
        return ret;
        // if (wsids.Length < 1) {
        //     NotifyWarning('Failed to find times around ' + time);
        //     return {};
        // }
        // return GetWsidsForRankAndNb(rank, nb);
        // return SearchForRanks(time, nb);
    }

    string[]@ GetWsidsForRankAndNb(uint rank, uint nbGhosts) {
        auto recs = Live::GetMapRecordsMeat("Personal_Best", uid, true, nbGhosts, rank - 1);
        AddJsonTimes(recs);
        isLoading = false;
        string[] ret;
        for (int i = 0; i < Math::Min(nbGhosts, recs.Length); i++) {
            ret.InsertLast(recs[i]['accountId']);
        }
        return ret;
    }

    bool LbRespLooksGood(Json::Value@ resp) {
        if (resp.GetType() != Json::Type::Object) return false;
        if (resp['tops'].GetType() != Json::Type::Array) return false;
        if (resp['tops'].Length == 0) return false;
        if (resp['tops'][0].GetType() != Json::Type::Object) return false;
        if (resp['tops'][0]['top'].GetType() != Json::Type::Array) return false;
        return true;
    }

    // ignores nb param
    Json::Value@[]@ SearchForRanks(uint time, uint nb) {
        auto resp = MapMonitor::GetMapLbSurround(uid, time);
        if (!LbRespLooksGood(resp)) {
            NotifyWarning('Failed to find ghosts around ' + Time::Format(time));
            return {};
        }
        auto recs = resp['tops'][0]['top'];
        log_debug('SearchForRanks found: ' + Json::Write(recs));
        Json::Value@[] ret;
        for (uint i = 0; i < recs.Length; i++) {
            auto j = recs[i];
            auto accountId = string(j['accountId']);
            auto login = NadeoServices::AccountIdToLogin(accountId);
            j['time'] = int(j['score']);
            j['login'] = login;
            j['name'] = NadeoServices::GetDisplayNameAsync(accountId);
            // accountId for medal times via surround LB
            if (recs[i]['accountId'] == "07386a4c-f744-40f6-82a6-7b8a037f3500") continue;
            ret.InsertLast(recs[i]);
        }
        return ret;
        // if (nb == 1) return {}
        // Json::Value@[] ret;
        // int min_time = recs[0]['score'];
        // int min_rank = recs[0]['position'];
        // int max_time = recs[recs.Length - 1]['score'];
        // int max_rank = recs[recs.Length - 1]['position'];
        // // while (ret.Length < rankBuffer) {
        // // }
        // for (uint i = 0; i < recs.Length; i++) {
        //     if (int(recs[i]['score']) == time) {
        //         return recs[i]['position'];
        //     }
        // }
        // return recs[0]['position'];
    }

    int SearchForRank(uint time, uint rankBuffer, uint depth = 0) {
        throw('deprecated');
        if (depth > 20) throw('depth too deep!');
        while (!IsInitialized) yield();
        if (knownTimes.Length < 2) PrepareBasicKnownTimes();
        if (uid != s_currMap) return -1;
        int ix = -1;
        for (uint i = 0; i < knownTimes.Length; i++) {
            if (time <= knownTimes[i].y) {
                ix = i;
                break;
            }
        }
        auto rankBufferMin1 = Math::Max(rankBuffer * 2, 1);
        if (ix < 0) {
            // todo: handle not found cause
            log_debug('returning ix < 0; nbPlayers: ' + nbPlayers);
            return nbPlayers > 0 ? Math::Max(1, nbPlayers - rankBuffer * 2) : -1;
        } else if (ix == 0) {
            // todo: handle case where best time is > time
            log_debug('returning b/c ix==0');
            return 1;
        // } else if (ix == knownTimes.Length - 1) {
        //     // todo: handle case where time is last time
        } else {
            auto before = knownTimes[ix-1];
            auto after = knownTimes[ix];
            if (before.x == 10000) {
                // we maxed out accuracy
                NotifyWarning("Ghost searching maxed out accuracy at rank 10k");
                return 10000;
            }
            log_debug('before: ' + before.ToString() + ', after: ' + after.ToString());
            if (after.x - before.x > 0) {
                // todo: gap in rankings index, should drill deeper
                // the lerping didn't work very well and was very slow to approach on more-played maps
                // auto t = Math::InvLerp(before.y, after.y, time);
                // uint guess = Math::Lerp(before.x, after.x, t);
                // print('b.y, a.y, time, b.x, a.x, t, guess' + Text::Join({
                //     tostring(before.y), tostring(after.y), tostring(time), tostring(before.x), tostring(after.x), tostring(t), tostring(guess)
                // }, ", "));
                uint guess = (before.x + after.x) / 2;
                if (guess == before.x) return guess;
                if (guess == after.x) guess = after.x - rankBuffer;
                guess = Math::Min(guess, 10000);
                trace('rank guess: ' + guess);
                auto arr = Live::GetMapRecordsMeat("Personal_Best", uid, true, rankBufferMin1, guess - 1);
                AddJsonTimes(arr);
                return SearchForRank(time, rankBuffer, depth + 1);
            } else {
                log_debug('returning b/c adjacent: ' + before.ToString() + ' and ' + after.ToString());
                return after.x - rankBuffer;
            }
        }
    }

    void PrepareBasicKnownTimes() {
        throw('todo');
    }
}


// does not override mediatracker
const uint16 O_GAMECAM_ACTIVE_CAM_TYPE = 0x1A8;
// 0x24: c1, 0x25: c2, 0x26: c3
const uint16 O_GAMECAM_USE_ALT = 0x24;
const uint16 O_APP_GAMECAM = GetOffset("CGameCtnApp", "GameScene") + 0x10;
// appears at 0x5C, 0xDC, with custom cameras, visId can be at 0x220, 0x2c8
// (220 & 2c8 work for driving, custom cams, ghost spec, normal gps cam, but not 12/12/24 prizzly ghost)
const uint16 O_GAMECAM_CURR_VEHICLE_VIS_ID = 0x2C8;
// const uint16 O_GAMECAM_CURR_VEHICLE_VIS_ID = 0x5C;

class GameCamera {
    GameCamera() {}

    protected CMwNod@ GetSelf() {
        return Dev::GetOffsetNod(GetApp(), O_APP_GAMECAM);
    }

    uint get_CurrVehicleVisId() {
        auto gc = GetSelf();
        if (gc is null) return 0x0FF00000;
        return Dev::GetOffsetUint32(gc, O_GAMECAM_CURR_VEHICLE_VIS_ID);
    }

    uint get_ActiveCam() {
        auto gc = GetSelf();
        if (gc is null) return uint(-1);
        auto ac = Dev::GetOffsetUint32(gc, O_GAMECAM_ACTIVE_CAM_TYPE);
        if (0 < ac && ac < 0x2E) return ac;
        warn_every_60_s("Active cam value on GameCamera struct seems wrong: " + Text::Format("0x%08x", ac));
        return uint(-1);
    }

    // does not override mediatracker, works for spectators
    void set_ActiveCam(uint value) {
        if (value < 0x12 || 0x15 < value) throw("Invalid active cam: range is 0x12 - 0x14 inclusive");
        auto gc = GetSelf();
        if (gc is null) return;
        auto ac = Dev::GetOffsetUint32(gc, O_GAMECAM_ACTIVE_CAM_TYPE);
        // check the value looks right
        if (0 < ac && ac < 0x2E) {
            Dev::SetOffset(gc, O_GAMECAM_ACTIVE_CAM_TYPE, value);
        } else {
            warn_every_60_s("Active cam value on GameCamera struct seems wrong: " + Text::Format("0x%08x", ac));
        }
    }

    void set_AltCam(bool alt) {
        _SetAltCam(alt, Math::Clamp(ActiveCam - 0x11, 1, 3));
    }

    // set alt status on cam 1, 2, or 3 -- 0 will set on all
    void _SetAltCam(bool alt, int cam123) {
        if (cam123 < 0 || cam123 > 3) throw('out of range');
        if (cam123 == 0) {
            _SetAltCam(alt, 1);
            _SetAltCam(alt, 2);
            _SetAltCam(alt, 3);
            return;
        }
        auto gc = GetSelf();
        if (gc is null) return;
        auto offset = O_GAMECAM_USE_ALT + cam123 - 1;
        auto _alt = Dev::GetOffsetUint8(gc, offset);
        if (_alt > 2) {
            warn_every_60_s("Alt cam value on GameCamera struct seems wrong: " + Text::Format("0x%02x", _alt));
        } else {
            Dev::SetOffset(gc, offset, uint8(alt ? 0x2 : 0x1));
        }
    }

    // void SetOffset(uint16 offset, uint value) {
    //     auto gc = GetSelf();
    //     if (gc is null) return;
    //     Dev::SetOffset(gc, offset, value);
    // }
}


dictionary warnTracker;
void warn_every_60_s(const string &in msg) {
    if (warnTracker is null) return;
    if (warnTracker.Exists(msg)) {
        uint lastWarn = uint(warnTracker[msg]);
        if (Time::Now - lastWarn < 60000) return;
    } else {
        NotifyWarning(msg);
    }
    warnTracker[msg] = Time::Now;
    warn(msg);
}

// We need to set this false to make free cam work properly in forced spectate mode
void SetDrivableCamFlag(CGameTerminal@ gt, bool canDrive) {
    if (gt is null) return;
    Dev::SetOffset(gt, GetOffset(gt, "GUIPlayer") + 0x40, canDrive ? 0x0 : 0x1);
}

// void SetAltCamFlag(CGameTerminal@ gt, bool isAlt) {
//     if (gt is null) return;
//     Dev::SetOffset(gt, GetOffset(gt, "GUIPlayer") + 0x10, isAlt ? 0x0 : 0x1);
// }


bool GameVersionSafe = false;
bool KnownSafe = false;
const string[] KnownSafeVersions = {
    "2024-07-02_14_35", "2024-08-08_14_58", "2024-08-30_17_09", "2024-09-17_11_17", "2024-10-04_11_08",
    "2024-12-04_12_20", "2024-12-12_15_15",
    "2025-07-04_14_15", // "2025-11-07_18_33",
    "2025-12-17_20_05", "2025-12-19_19_41",
    "2026-02-02_17_51", "2026-07-22_18_27",
    "2026-12-01_21_31"
};
const string configUrl = "https://openplanet.dev/plugin/ghosts-pp/config/version-compat";

[Setting hidden]
string S_SavedOkayGameVersion = "";

/**
 * New version checklist:
 * - Update KnownSafeVersions
 * - Update JSON config on site
 * - Update info toml min version
 */

void CheckAndSetGameVersionSafe() {
    EnsureGameVersionCompatibility();
    if (!GameVersionSafe) {
        WarnBadGameVersion();
    }
}

string GetGameExeVersion() {
    return GetApp().SystemPlatform.ExeVersion;
}

string TmGameVersion = "";
void EnsureGameVersionCompatibility() {
    if (GameVersionSafe) return;
    TmGameVersion = GetGameExeVersion();
    GameVersionSafe = KnownSafeVersions.Find(TmGameVersion) > -1;
    KnownSafe = GameVersionSafe;
    if (GameVersionSafe) return;
    bool fromOpenplanet = GetStatusFromOpenplanet();
    trace("Got GameVersionSafe status: " + fromOpenplanet);
    GameVersionSafe = GameVersionSafe
        || fromOpenplanet
        || TmGameVersion == S_SavedOkayGameVersion;
}

void WarnBadGameVersion() {
    NotifyWarning(
        "This plugin has not been verified to work properly with this game version (" + TmGameVersion + "), "
        "therefore it's currently disabled.\n\nThere's nothing you need to do - checking new game updates is a "
        "manual process done by the developer that avoids crashing your game.\n\nTo use the plugin anyway, "
        "check the last tab of its settings.",
        20000
    );
}

bool requestStarted = true;
bool requestEnded = true;

bool GetStatusFromOpenplanet() {
    // string configUrl = "https://openplanet.dev/plugin/" + Meta::ExecutingPlugin().ID + "/config/version-compat";
    trace('Version Compat URL: ' + configUrl);
    auto req = Net::HttpGet(configUrl);
    requestStarted = true;
    requestEnded = false;
    while (!req.Finished()) yield();
    if (req.ResponseCode() != 200) {
        warn('getting plugin enabled status: code: ' + req.ResponseCode() + '; error: ' + req.Error() + '; body: ' + req.String());
        return RetryGetStatus(2000);
    }
    requestEnded = true;
    try {
        auto j = Json::Parse(req.String());
        auto myVer = Meta::ExecutingPlugin().Version;
        if (!j.HasKey(myVer) || j[myVer].GetType() != Json::Type::Object) return false;
        // if we have this key, then it's okay
        return j[myVer].HasKey(TmGameVersion);
    } catch {
        warn("exception: " + getExceptionInfo());
        return RetryGetStatus(2000);
    }
}

uint retries = 0;

bool RetryGetStatus(uint delay) {
    trace('retrying GetStatusFromOpenplanet in ' + delay + ' ms');
    sleep(delay);
    retries++;
    if (retries > 5) {
        warn('not retying anymore, too many failures.');
        return false;
    }
    trace('retrying...');
    return GetStatusFromOpenplanet();
}

[SettingsTab name="Game Version Check" icon="ExclamationTriangle" order=99]
void OverrideGameSafetyCheck_Settings() {
    UI::Text("Game version safe? " + tostring(GameVersionSafe));
    UI::Text("Check request started: " + tostring(requestStarted));
    UI::Text("Check request ended: " + tostring(requestEnded));
    if (!GameVersionSafe) {
        if (UI::Button("Disable safety features and run anyway")) {
            OverrideGameSafetyCheck_GhostsPP();
        }
        UI::SetItemTooltip("Temporary. Lasts until you restart the game.");

        if (UI::Button("Disable safety features and run and remember game version")) {
            OverrideGameSafetyCheck_GhostsPP();
            S_SavedOkayGameVersion = TmGameVersion;
        }
        UI::SetItemTooltip("Permanent. Lasts until the game is updated.");
    }

    if (GameVersionSafe && S_SavedOkayGameVersion == TmGameVersion) {
        if (UI::Button("Forget remembered game version")) {
            S_SavedOkayGameVersion = "";
            NotifyWarning("Reload plugin!");
        }
    }
}

void OverrideGameSafetyCheck_GhostsPP(bool safe = true) {
    GameVersionSafe = safe;
}

bool IsGameVersionSafe_GhostsPP() {
    return GameVersionSafe;
}


NGameGhostClips_SMgr@ GetGhostClipsMgr(CGameCtnApp@ app) {
    if (app.GameScene is null) return null;
    if (GhostClipsMgrOffset == 0) {
        TryReadingGhostClipsMgrOffset();
        if (GhostClipsMgrOffset == 0) return null;
    }
    auto nod = Dev::GetOffsetNod(app.GameScene, GhostClipsMgrOffset);
    if (nod is null) return null;
    return Dev::ForceCast<NGameGhostClips_SMgr@>(nod).Get();
}

uint16 GhostClipsMgrOffset = 0;
void TryReadingGhostClipsMgrOffset() {
    if (GhostClipsMgrOffset != 0) return;
    auto gcMgrClsId = Reflection::GetType("NGameGhostClips_SMgr").ID;
    auto desc = FindManager(gcMgrClsId);
    if (desc is null) return;
    GhostClipsMgrOffset = desc.Offset;
#if DEV
    dev_trace("Found GhostClipsMgrOffset: " + Text::Format("0x%04x", GhostClipsMgrOffset) + " from manager: " + desc.name);
    auto d2 = FindManager(0x6016000); // hms mgr vis dyna
    if (d2 is null) {
        dev_trace("Could not find HMS mgr vis dyna");
    } else {
        dev_trace("Found HMS mgr vis dyna at index " + d2.index + " name: " + d2.name);
    }
#endif
}

uint16 GameSceneOffset = GetOffset("CGameCtnApp", "GameScene");
const uint16 O_ISceneVis_HackScene = GetOffset("ISceneVis", "HackScene");

ManagerDesc@ FindManager(uint wantedTypeId) {
	auto app = GetApp();
	if (app.GameScene is null) return null;
	auto mgrsListOff = O_ISceneVis_HackScene - 0x18;
    auto mgrs = Dev::GetOffsetNod(app.GameScene, mgrsListOff);
    if (mgrs is null) return null;
	// auto mgrPtr = Dev::GetOffsetUint64(app.GameScene, mgrsListOff);
	auto mgrCount = Dev::GetOffsetUint32(app.GameScene, mgrsListOff + 0x8);
	for (uint i = 0; i < mgrCount; i++) {
		auto typeId = Dev::GetOffsetUint32(mgrs, i * 0x18);
        if (typeId != wantedTypeId) continue;
		auto ptr = Dev::GetOffsetUint64(mgrs, i * 0x18 + 0x8);
		auto mgrIx = Dev::GetOffsetUint32(mgrs, i * 0x18 + 0x10);
        auto ty = Reflection::GetType(typeId);
        auto name = (ty is null ? "Unknown" : ty.Name) + " ("+Text::Format("%08x", typeId)+")";
        return ManagerDesc(name, typeId, ptr, mgrIx);
    }
    return null;
}

class ManagerDesc {
    string name;
    uint32 typeId;
    uint64 ptr;
    uint32 index;
    ManagerDesc(const string &in name, uint32 typeId, uint64 ptr, uint32 index) {
        this.name = name;
        this.typeId = typeId;
        this.ptr = ptr;
        this.index = index;
    }
    uint16 get_Offset() {
        return index * 0x8 + 0x10;
    }
}


namespace GhostClipsMgr {
    const uint16 GhostsOffset = GetOffset("NGameGhostClips_SMgr", "Ghosts");
    const uint16 GhostInstIdsOffset = GhostsOffset + 0x10;

    NGameGhostClips_SMgr@ Get(CGameCtnApp@ app) {
        return GetGhostClipsMgr(app);
    }

    uint GetMaxGhostDuration(CGameCtnApp@ app) {
        return GetMaxGhostDuration(GhostClipsMgr::Get(app));
    }
    uint GetMaxGhostDuration(NGameGhostClips_SMgr@ mgr) {
        uint maxTime = 0;
        for (uint i = 0; i < mgr.Ghosts.Length; i++) {
            maxTime = Math::Max(mgr.Ghosts[i].GhostModel.RaceTime, maxTime);
        }
        return maxTime;
    }

    NGameGhostClips_SClipPlayerGhost@ Find(NGameGhostClips_SMgr@ mgr, uint32 entUid) {
        for (uint i = 0; i < mgr.Ghosts.Length; i++) {
            auto @pghost = mgr.Ghosts[i];
            if (Dev::GetOffsetUint32(pghost, 0x0) == entUid) {
                return pghost;
            }
        }
        return null;
    }

    NGameGhostClips_SClipPlayerGhost@ Find(NGameGhostClips_SMgr@ mgr, const string &in loginOrName) {
        for (uint i = 0; i < mgr.Ghosts.Length; i++) {
            auto @pghost = mgr.Ghosts[i];
            if (pghost.GhostModel.GhostLogin == loginOrName || pghost.GhostModel.GhostNickname == loginOrName) {
                return pghost;
            }
        }
        return null;
    }

    // matches index of .Ghosts
    uint GetInstanceIdAtIx(NGameGhostClips_SMgr@ mgr, uint ix) {
        if (mgr is null) return uint(-1);
        auto bufOffset = GhostInstIdsOffset;
        auto bufPtr = Dev::GetOffsetUint64(mgr, bufOffset);
        auto nextIdOrSomething = Dev::GetOffsetUint32(mgr, bufOffset + 0x8);
        auto bufLen = Dev::GetOffsetUint32(mgr, bufOffset + 0xC);
        auto bufCapacity = Dev::GetOffsetUint32(mgr, bufOffset + 0x10);

        if (bufLen == 0 || bufCapacity == 0) return uint(-1);

        // A bunch of trial and error to figure this out >.<
        if (bufLen <= ix) return uint(-1);
        if (bufPtr == 0 or bufPtr % 8 != 0) return uint(-1);
        auto slot = Dev::ReadUInt32(bufPtr + (bufCapacity*4) + ix * 4);
        auto msb = Dev::ReadUInt32(bufPtr + slot * 4) & 0xFF000000;
        return msb + slot;

        // auto lsb = Dev::ReadUInt32(bufPtr + slot * 4) & 0x00FFFFFF;
        // if (lsb >= bufCapacity) {
        //     warn('lsb outside expected range: ' + lsb + " should be < " + bufCapacity);
        // }
        // auto msb = Dev::ReadUInt32(bufPtr + (bufCapacity*4*2) + slot * 4) & 0xFF000000;
        // trace('msb: ' + msb);
    }

    NGameGhostClips_SClipPlayerGhost@ GetGhostFromInstanceId(NGameGhostClips_SMgr@ mgr, uint instanceId) {
        auto lsb = instanceId & 0x000FFFFF;
        auto bufOffset = GhostInstIdsOffset;
        // auto bufPtr = Dev::GetOffsetUint64(mgr, bufOffset);
        // auto nextIdOrSomething = Dev::GetOffsetUint32(mgr, bufOffset + 0x8);
        // auto bufLen = Dev::GetOffsetUint32(mgr, bufOffset + 0xC);
        auto bufCapacity = Dev::GetOffsetUint32(mgr, bufOffset + 0x10);
        if (lsb > bufCapacity) {
            warn('unexpectedly high ghost instance ID: ' + Text::Format("0x%08x", lsb));
            return null;
        }
        for (uint i = 0; i < bufCapacity; i++) {
            if (GetInstanceIdAtIx(mgr, i) == instanceId) {
                return mgr.Ghosts[i];
            }
        }
        return null;
    }

    // this is the result of the last call to Ghosts_SetStartTime
    uint GetCurrentGhostTime(NGameGhostClips_SMgr@ mgr) {
        if (mgr.Ghosts.Length == 0) return uint(-1);
        auto clipPlayer = GetMainClipPlayer(mgr);
        if (clipPlayer is null) {
            @clipPlayer = GetPBClipPlayer(mgr);
        }
        if (clipPlayer is null) {
            warn("no loaded ghosts");
            return uint(-1);
        }
        // this nod is 0x350 bytes large => memory will always be allocated
        return Dev::GetOffsetUint32(clipPlayer, O_GHOSTCLIPPLAYER_START_TIME);
    }

    void PauseClipPlayers(NGameGhostClips_SMgr@ mgr, float currTime) {
        SetGhostClipPlayerPaused(GetMainClipPlayer(mgr), currTime);
        SetGhostClipPlayerPaused(GetPBClipPlayer(mgr), currTime);
    }

    void UnpauseClipPlayers(NGameGhostClips_SMgr@ mgr, float currTime, float totalTime) {
        SetGhostClipPlayerUnpaused(GetMainClipPlayer(mgr), currTime, totalTime);
        SetGhostClipPlayerUnpaused(GetPBClipPlayer(mgr), currTime, totalTime);
    }
    // if total time is not provided, (!) then the current values are used. -- but it's set to -100 when pausing...
    void UnpauseClipPlayers(NGameGhostClips_SMgr@ mgr, float currTime) {
        auto tmp = GetMainClipPlayer(mgr);
        if (tmp is null) @tmp = GetPBClipPlayer(mgr);
        if (tmp is null) return;
        auto totalTime = ClipPlayer_GetTotalTime(tmp);
        if (totalTime < 0.0) totalTime = lastClipLength;
        SetGhostClipPlayerUnpaused(GetMainClipPlayer(mgr), currTime, totalTime);
        SetGhostClipPlayerUnpaused(GetPBClipPlayer(mgr), currTime, totalTime);
    }

    // void SetClipPlayersDeltaTime(NGameGhostClips_SMgr@ mgr, float deltaTime) {
    //     SetGhostClipPlayerSmallDeltaTime(GetMainClipPlayer(mgr));
    //     SetGhostClipPlayerSmallDeltaTime(GetPBClipPlayer(mgr));
    // }

    // 2025 briefly used +0x20; current layout (2024 and 2026) is +0x30.
    const uint16 O_GhostClipsMgr_ClipPlayer1 = 0x30;
    const uint16 O_GhostClipsMgr_ClipPlayer2 = O_GhostClipsMgr_ClipPlayer1 + 0x20;

    // all ghosts but 1 PB ghost, null if there are no ghosts
    CGameCtnMediaClipPlayer@ GetMainClipPlayer(NGameGhostClips_SMgr@ mgr) {
        return cast<CGameCtnMediaClipPlayer>(Dev::GetOffsetNod(mgr, O_GhostClipsMgr_ClipPlayer1));
    }

    // One ghost only, always PB (PBs can also be in the other clip player tho too). Can be null if you unload PB ghosts
    CGameCtnMediaClipPlayer@ GetPBClipPlayer(NGameGhostClips_SMgr@ mgr) {
        return cast<CGameCtnMediaClipPlayer>(Dev::GetOffsetNod(mgr, O_GhostClipsMgr_ClipPlayer2));
    }

    vec2 AdvanceClipPlayersByDelta(NGameGhostClips_SMgr@ mgr, float playbackSpeed = 1.0) {
        auto ret = ClipPlayer_AdvanceByDelta(GetPBClipPlayer(mgr), playbackSpeed);
        auto mainClip = GetMainClipPlayer(mgr);
        if (mainClip !is null) {
            ret = ClipPlayer_AdvanceByDelta(mainClip, playbackSpeed);
        }
        return ret;
    }
}

// Utils for CGameCtnMediaClipPlayer

float ClipPlayer_GetCurrSeconds(CGameCtnMediaClipPlayer@ player) {
    return Dev::GetOffsetFloat(player, O_GHOSTCLIPPLAYER_CURR_TIME);
}

float ClipPlayer_GetCurrSeconds2(CGameCtnMediaClipPlayer@ player) {
    return Dev::GetOffsetFloat(player, O_GHOSTCLIPPLAYER_CURR_TIME2);
}

float ClipPlayer_GetCurrSeconds3(CGameCtnMediaClipPlayer@ player) {
    return Dev::GetOffsetFloat(player, O_GHOSTCLIPPLAYER_CURR_TIME3);
}

void ClipPlayer_SetCurrSeconds(CGameCtnMediaClipPlayer@ player, float t) {
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_CURR_TIME, t);
}

void ClipPlayer_SetCurrSeconds2(CGameCtnMediaClipPlayer@ player, float t) {
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_CURR_TIME2, t);
}

void ClipPlayer_SetCurrSeconds3(CGameCtnMediaClipPlayer@ player, float t) {
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_CURR_TIME3, t);
}

float ClipPlayer_GetFrameDelta(CGameCtnMediaClipPlayer@ player) {
    return Dev::GetOffsetFloat(player, O_GHOSTCLIPPLAYER_FRAME_DELTA);
}

float ClipPlayer_GetFrameDelta2(CGameCtnMediaClipPlayer@ player) {
    return Dev::GetOffsetFloat(player, O_GHOSTCLIPPLAYER_FRAME_DELTA2);
}

float ClipPlayer_GetTotalTime(CGameCtnMediaClipPlayer@ player) {
    return Dev::GetOffsetFloat(player, O_GHOSTCLIPPLAYER_TOTAL_TIME);
}

uint ClipPlayer_GetStartTime(CGameCtnMediaClipPlayer@ player) {
    return Dev::GetOffsetUint32(player, O_GHOSTCLIPPLAYER_START_TIME);
}

void ClipPlayer_SetStartTime(CGameCtnMediaClipPlayer@ player, uint t) {
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_START_TIME, t);
}

float ClipPlayer_GetTimeSpeed3(CGameCtnMediaClipPlayer@ player) {
    return Dev::GetOffsetFloat(player, O_GHOSTCLIPPLAYER_TIME_SPEED_3);
}

// returns vec2(time, delta)
vec2 ClipPlayer_AdvanceByDelta(CGameCtnMediaClipPlayer@ player, float playbackSpeed = 1.0) {
    if (player is null) return vec2();
    auto d = ClipPlayer_GetFrameDelta(player) * playbackSpeed;
    auto t = ClipPlayer_GetCurrSeconds(player) + d;
    ClipPlayer_SetCurrSeconds(player, t);
    return vec2(t, d);
}


// CGameCtnMediaClipPlayer

// 0x50 - CgameCtnMediaBlockEntity
// - CGameCtnInterfaceViewer
// - CGameCtnMediaClip



// 0x1ac - float time
// 0x1b0 - some scaling thing? 1.0 normally
// 0x1b8 - CPlugAudioBalance

// 0x2f8 - CGameEditorMediaTrackerPluginAPI

// 0x308 - CPlugAudiobalance

// 0x310, delta?
// 0x314, ?
// 0x318 - time speed
// 0x320 - ghost start time
// 0x324 - flag 2?
// 0x328 - CGameEditorMediaTracker

  // set to 0 (1 does motion interpolation or something)
// 0x328 - flag? (test rdx,rdx)
// 0x330 - test
// --- both above pass then
// 0x338 - total len
// 0x33c - time speed
// 0x340 - time float
// 0x348 - flag 1? (nonzero)
  // set to 1? (invis if not f2 also 1)
  // hides other ghosts?
// 0x364 - apply custom time?
// set 0x1b0 to -1?

// load tiem speed, mov to xmm2, mulss x2 x0, mulss x2 0x1b0 (scaling), addss 0x340 (time)


// set 338 to -100
// set 324 to 0
// set 348 to 1
// set 1ac to set the position of the ghost
// set 33c > 0

// ! Game update 2023-11-21
// size ? -> 840 or 0x348
// 0x1AC -> 0x1A4
// 0x308 -> 0x300 (Audio Balance)
// expect: offsets to decrease by 0x8
// ! 2024-01-10_12_53
// size 840 -> 824 (0x338)
// 0x1A4 stays the same
// 0x330 -> 0x320
// expect upper offsets to decrease by 0x10
// ! 2024-02-26_11_36
// size 824 -> 832
// seems like +8 from early on
// ! 2024-06-20_19_53
// size 832 -> 840
// +8 from after EdMediaTracks

// Was 0x60 in 2024-01-10;
const uint16 O_GHOSTCLIPPLAYER_EDMEDIATRACKS = GetOffset("CGameCtnMediaClipPlayer", "EdMediaTracks");
// const int16 O_GCP_CONSTS_OFF = (O_GHOSTCLIPPLAYER_EDMEDIATRACKS - 0x60) + 0x8;
// -0x60 for orig size. +8 for 2024-06-20_19_53 added values but before the stuff we care about

int16 _o_gcp_consts_off = 0;
int16 O_GCP_CONSTS_OFF {
    get {
        if (_o_gcp_consts_off == 0) {
            _o_gcp_consts_off = int16(O_GHOSTCLIPPLAYER_EDMEDIATRACKS) - 0x60;
            if (TmGameVersion.Length == 0) TmGameVersion = GetGameExeVersion();
            if (TmGameVersion >= "2024-06-20_19_53") {
                _o_gcp_consts_off += 0x8;
                warn("Adjusting GCP consts offset for version since >= 24-6-20: " + TmGameVersion + "; new offset: " + _o_gcp_consts_off);
            } else {
                warn(TmGameVersion + " is not >= 2024-06-20_19_53; using old offset: " + _o_gcp_consts_off);
            }
            warn("O_GHOSTCLIPPLAYER_CURR_TIME: " + Text::Format("0x%04x", O_GHOSTCLIPPLAYER_CURR_TIME));
        }
        return _o_gcp_consts_off;
    }
}

// 2025 helper: O_GCP_CONSTS_OFF = 0x10.
// main offsets we touch
uint16 O_GHOSTCLIPPLAYER_CURR_TIME { get { return 0x1A4 + O_GCP_CONSTS_OFF; } }
// the game calculates `delta t * this + currentTime3` (maybe position for future?)
uint16 O_GHOSTCLIPPLAYER_DT_COEF_1A8 { get { return 0x1A8 + O_GCP_CONSTS_OFF; } }
// not correctly labeled, something to do with this but not exactly as named
uint16 O_GHOSTCLIPPLAYER_DO_MOTION_INTERP { get { return 0x30C + O_GCP_CONSTS_OFF; } }
uint16 O_GHOSTCLIPPLAYER_TOTAL_TIME { get { return 0x320 + O_GCP_CONSTS_OFF; } }
uint16 O_GHOSTCLIPPLAYER_TIME_SPEED_3 { get { return 0x324 + O_GCP_CONSTS_OFF; } }
// +0x340 int: DoDeltaAdvance. ctor default 1, ghosts force 0.
// Nonzero -> Advance does cursor += speed * dt * scale. Previously misnamed SMOOTH_PAUSE.
uint16 O_GHOSTCLIPPLAYER_DO_DELTA_ADVANCE { get { return 0x330 + O_GCP_CONSTS_OFF; } }

// other offsets
uint16 O_GHOSTCLIPPLAYER_FRAME_DELTA { get { return 0x2F8 + O_GCP_CONSTS_OFF; } }
uint16 O_GHOSTCLIPPLAYER_CURR_TIME2 { get { return 0x2FC + O_GCP_CONSTS_OFF; } }
uint16 O_GHOSTCLIPPLAYER_TIME_SPEED_1 { get { return 0x1A8 + O_GCP_CONSTS_OFF; } }
uint16 O_GHOSTCLIPPLAYER_TIME_SPEED_2 { get { return 0x300 + O_GCP_CONSTS_OFF; } }
uint16 O_GHOSTCLIPPLAYER_START_TIME { get { return 0x308 + O_GCP_CONSTS_OFF; } }
// editing this toggles the play/pause button in MT but does not actually pause playback. maybe it is a flat like CanPause
uint16 O_GHOSTCLIPPLAYER_IS_PLAYING { get { return 0x30C + O_GCP_CONSTS_OFF; } }
// these needed for GPS scrubbing
uint16 O_GHOSTCLIPPLAYER_CURR_TIME3 { get { return 0x328 + O_GCP_CONSTS_OFF; } }
uint16 O_GHOSTCLIPPLAYER_FRAME_DELTA2 { get { return 0x32C + O_GCP_CONSTS_OFF; } }


string[] GetGhostClipPlayerDebugValues(CGameCtnMediaClipPlayer@ player) {
    if (player is null) return {"not found"};
    float curTime = Dev::GetOffsetFloat(player, O_GHOSTCLIPPLAYER_CURR_TIME);
    float totalTime = Dev::GetOffsetFloat(player, O_GHOSTCLIPPLAYER_TOTAL_TIME);
    uint8 doMotionInterp = Dev::GetOffsetUint32(player, O_GHOSTCLIPPLAYER_DO_MOTION_INTERP);
    uint8 doDeltaAdvance = Dev::GetOffsetUint32(player, O_GHOSTCLIPPLAYER_DO_DELTA_ADVANCE);
    float timeSpeed_33C = Dev::GetOffsetFloat(player, O_GHOSTCLIPPLAYER_TIME_SPEED_3);
    float timeSpeed_318 = Dev::GetOffsetFloat(player, O_GHOSTCLIPPLAYER_TIME_SPEED_2);
    float timeSpeed_1B0 = Dev::GetOffsetFloat(player, O_GHOSTCLIPPLAYER_TIME_SPEED_1);
    float isPlayingFlag = Dev::GetOffsetUint32(player, O_GHOSTCLIPPLAYER_IS_PLAYING);
    return {"totalTime:", tostring(totalTime), "curTime:", tostring(curTime), "doMotionInterp:", tostring(doMotionInterp), "doDeltaAdvance:", tostring(doDeltaAdvance), "1B0: " + timeSpeed_1B0, "318: " + timeSpeed_318, "33C: " + timeSpeed_33C, "CanPause:", tostring(isPlayingFlag)};
}

void SetGhostClipPlayerPaused(CGameCtnMediaClipPlayer@ player, float timestamp) {
    if (player is null) return;
    CacheLastClipLength(player);
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_CURR_TIME, timestamp);
    // also set curr time 3 b/c NoFlashCar patch doesn't always update it.
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_CURR_TIME3, timestamp);
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_TOTAL_TIME, float(-100.0));
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_DO_MOTION_INTERP, uint8(0));
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_DO_DELTA_ADVANCE, uint8(0));
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_TIME_SPEED_3, float(1.0));
}

float lastClipLength = 1.0;
void CacheLastClipLength(CGameCtnMediaClipPlayer@ player) {
    if (player is null) return;
    auto _lastClipLength = Dev::GetOffsetFloat(player, O_GHOSTCLIPPLAYER_TOTAL_TIME);
    if (_lastClipLength > 0.0) {
        lastClipLength = _lastClipLength;
    }
}

// void SetGhostClipPlayerSmallDeltaTime(CGameCtnMediaClipPlayer@ player) {
//     Dev::SetOffset(player, O_GHOSTCLIPPLAYER_FRAME_DELTA, float(0.0001));
//     Dev::SetOffset(player, O_GHOSTCLIPPLAYER_FRAME_DELTA2, float(0.0001));
// }

void SetGhostClipPlayerUnpaused(CGameCtnMediaClipPlayer@ player, float timestamp, float totalTime) {
    if (player is null) return;
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_CURR_TIME, timestamp);
    // isn't always updated b/c of NoFlashCar patch, so set it if it matters.
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_CURR_TIME3, timestamp);
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_TOTAL_TIME, float(totalTime));
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_DO_MOTION_INTERP, uint8(1));
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_DO_DELTA_ADVANCE, uint8(0));
    Dev::SetOffset(player, O_GHOSTCLIPPLAYER_TIME_SPEED_3, uint32(0));
}

// To get clip from EditorMediaTracker
// offsets: 0x228, 0x80 (maybe 0x0 then?)


// CGameCtnMediaBlockEntity
// 0xB8: changes with skin

CGameCtnGhost@ GetCtnGhost(CGameGhostScript@ ghost) {
    return cast<CGameCtnGhost>(Dev::GetOffsetNod(ghost, 0x20));
}


const string CAudioSourceEngine_SetVolumeDB_Pattern = "F3 0F 11 3F F3 0F 11 83 ?? 00 00 00 F3 0F 11 73 ?? E9 ?? ?? ?? ?? 48 8B 03 48 8D 7B ?? BA 00 30 01 10";

namespace EngineSounds {
    uint64 setVolumePtr;
    string setVolumeOrigBytes;
    bool applied;

    bool Apply() {
        if (applied) return true;
        if (setVolumePtr == 0) setVolumePtr = Dev::FindPattern(CAudioSourceEngine_SetVolumeDB_Pattern);
        if (setVolumePtr == 0) return false;
        setVolumeOrigBytes = Dev::Patch(setVolumePtr, "90 90 90 90");
        applied = true;
        return applied;
    }

    void Unapply() {
        if (!applied) return;
        if (setVolumePtr == 0) throw("setVolumePtr == 0");
        Dev::Patch(setVolumePtr, setVolumeOrigBytes);
        applied = false;
        SetEngineSoundVolumeDB(0.0);
    }

    void SetEngineSoundVolumeDB(double volumeDb) {
        auto volumeDbF = Math::Clamp(float(volumeDb), -60., 0.);
        auto app = GetApp();
        auto audio = app.AudioPort;
        CAudioSourceEngine@ engineSource = null;
        for (uint i = 0; i < audio.Sources.Length; i++) {
            if ((@engineSource = cast<CAudioSourceEngine>(audio.Sources[i])) !is null) {
                engineSource.VolumedB = volumeDbF;
            }
        }
        auto wheelSurf = GetSoundSurf_CommonCarWheels();
        if (wheelSurf !is null) {
            // by default, defaultWheelSurfVolume = -9.;
            // do this to maintain compatibility with the game tho
            if (defaultWheelSurfVolume < -999.0) defaultWheelSurfVolume = wheelSurf.VolumedB;
            wheelSurf.VolumedB = volumeDb + defaultWheelSurfVolume;
        }

        auto boostSound = GetSound_SpecialBoostLoop();
        if (boostSound !is null) {
            if (defaultSpecialBoostVolume < -999.0) defaultSpecialBoostVolume = boostSound.VolumedB;
            boostSound.VolumedB = volumeDb + defaultSpecialBoostVolume;
        }
    }

    void SetEngineSoundVdBFromSettings_SpawnCoro() {
        startnew(EngineSounds::SetEngineSoundVolumeDB, S_EngineSoundsDB);
    }

    uint lastSetEngineSounds = 0;
    void SetEngineSoundVdB_SpawnCoro_Debounced(float lerp_t) {
        if (lastSetEngineSounds + 100 < Time::Now) {
            double setDb = Math::Lerp(S_EngineSoundsDB, 0.0, Math::Clamp(lerp_t * lerp_t, 0.0, 1.0));
            lastSetEngineSounds = Time::Now;
            startnew(EngineSounds::SetEngineSoundVolumeDB, setDb);
        }
    }

    float defaultWheelSurfVolume = -999.9;
    float defaultSpecialBoostVolume = -999.9;

    CPlugSoundSurface@ GetSoundSurf_CommonCarWheels() {
        auto wheelSurfFid = Fids::GetGame("GameData/Vehicles/Cars/CommonMedia/Audio/WheelSurface.SoundSurface.Gbx");
        if (wheelSurfFid is null) throw("GetSoundSurf_CommonCarWheels: wheelSurfFid is null");
        auto wheelSurf = cast<CPlugSoundSurface>(Fids::Preload(wheelSurfFid));
        if (wheelSurf is null) throw("GetSoundSurf_CommonCarWheels: wheelSurf is null");
        return wheelSurf;
    }

    // CPlugSound at GameData/Vehicles/Cars/CommonMedia/Audio/SpecialBoost_Loop.Sound.gbx
    CPlugSound@ GetSound_SpecialBoostLoop() {
        auto boostSoundFid = Fids::GetGame("GameData/Vehicles/Cars/CommonMedia/Audio/SpecialBoost_Loop.Sound.Gbx");
        if (boostSoundFid is null) throw("GetSound_SpecialBoostLoop: boostSoundFid is null");
        auto boostSound = cast<CPlugSound>(Fids::Preload(boostSoundFid));
        if (boostSound is null) throw("GetSound_SpecialBoostLoop: boostSound is null");
        return boostSound;
    }

    // could also do whoosh sound, wind, mb some other impact sounds?
}


// ! From Autohide Opponents (cut down for just ghost visibility stuff)

/**
 * offsets for special user profile and user profile wrapper
 *
 * 2023-03-28: {rootMapM.Offset + 0x48, 0, 0x20, 0xA8}, {.., .., 0x18, 0x98}
 * 2023-04-28: {rootMapM.Offset + 0x48, 0, 0x28, 0xA8}, {.., .., 0x20, 0x98}
 *
 * For special interface UI
 *
 * 2023-03-28: app.Network, 0x158, (Names: 0x28, UI: 0x1c, 0x3c, 0x40)
 *
 */

// user profile
uint GhostVisOffset = 0xA8;

// updated 2024-04-28: +0x8.
uint SpecialUserProfileOffset = 0x28;


CGameUserProfile@ GetSpecialUserProfile(CGameCtnApp@ app) {
    if (!GameVersionSafe) throw("Call to unsafe dev method");
    auto appTy = Reflection::GetType("CTrackMania");
    auto rootMapM = appTy.GetMember("RootMap");
    // orig 0x3a0 = 0x358 + 0x48
    auto off1 = rootMapM.Offset + 0x48;
    int[] offsets = {off1, 0, SpecialUserProfileOffset, GhostVisOffset};
    auto fakeNod1 = Dev::GetOffsetNod(app, offsets[0]);
    auto fakeNod2 = Dev::GetOffsetNod(fakeNod1, offsets[1]);
    auto nod3 = Dev::GetOffsetNod(fakeNod2, offsets[2]);
    return cast<CGameUserProfile>(nod3);
}

// Special User Profile

bool GetGhostVisibility() {
    if (!GameVersionSafe) throw("Call to unsafe dev method");
    return Dev::GetOffsetUint32(GetSpecialUserProfile(GetApp()), GhostVisOffset) == 1;
}


namespace GPSScrubbing {
    float _debugSetTimeTo = 10.0;
    bool _debugKeepRequestingSetTime = false;

    void DrawScrubber() {
        auto clipPlayer = GetCurrPgMediaClipPlayer(GetApp());

#if DEV
        // Draw_Debug_GpsScrubber(clipPlayer);
#endif

        ScrubberWindow::BeforeRender();
        ScrubberWindow::SetUpWindow();
        if (UI::Begin("gpsscrub", ScrubberWindow::WindowFlags)) {
            DrawGpsScrubber_Inner(clipPlayer);
        }
        UI::End();
        ScrubberWindow::AfterWindowEnd();

        // inputs maybe
        bool showInputs = S_ShowInputsWhileSpectatingGhosts
            && (UI::IsGameUIVisible() || S_ShowInputsWhenUIHidden)
            ;
        if (showInputs) {
            auto visId = GameCamera().CurrVehicleVisId;
            if (visId < 0x0F000000 && visId & 0x04000000 != 0) {
                DrawInputsForVisId(visId);
            }
        }

    }

    float _lastScrub_t = 0;
    float _lastScrub_max = 0;

    void DrawGpsScrubber_Inner(CGameCtnMediaClipPlayer@ clipPlayer) {
        double startTime = ClipPlayer_GetStartTime(clipPlayer);
        uint pgNow = Network_GetPlaygroundTime();
        double t = pgNow - startTime;
        float scrubberWidth = UI::GetContentRegionAvail().x;
        float setWidth = scrubberWidth / UI::GetScale();
        UI::SetNextItemWidth(setWidth);
        int64 maxTime = int64(ActiveClipDuration * 1000.0);
        string labelTime = Time::Format(int64(Math::Abs(t)));
        if (t < 0) labelTime = "-" + labelTime;
        auto fmtString = labelTime + " / " + Time::Format(maxTime);
        float t_ms = t;
        _lastScrub_t = t_ms;
        _lastScrub_max = maxTime;
        auto setProg = UI::SliderFloat("##scrb-gps", t_ms, 0.0, float(maxTime), fmtString, UI::SliderFlags::NoInput);
        bool startedScrub = UI::IsItemClicked();
        if (startedScrub || setProg != t_ms) {
            auto setProgUint = uint(setProg);
            if (setProgUint > pgNow) setProgUint = pgNow;
            auto newStartTime = pgNow - setProgUint;
            ClipPlayer_SetStartTime(clipPlayer, newStartTime);
            // we need to do this too to avoid glitchy/framey scrubbing while holding down a value.
            GPSScrubbing::RequestSetClipPlayerTime(setProg / 1000.0);
        }
    }

    void Draw_Debug_GpsScrubber(CGameCtnMediaClipPlayer@ clipPlayer) {
        if (UI::Begin("GPS Scrubber", UI::WindowFlags::NoCollapse | UI::WindowFlags::AlwaysAutoResize)) {
            UI::Text("-- GPS SCRUBBER WOULD BE ACTIVE --");
            UI::Text("Active: " + (Active ? "Yes" : "No"));
            UI::Text("_clipTimeToSet: " + _clipTimeToSet);
            UI::Text("_hasClipTimeToSet: " + _hasClipTimeToSet);
            UI::Text("Duration: " + ActiveClipDuration + " s");

            UI::Text("_lastScrub_t" + _lastScrub_t);
            UI::Text("_lastScrub_max" + _lastScrub_max);

            if (clipPlayer is null) {
                UI::Text("No clip player");
            } else {
                UI::Text(_debug_AfterUpdateMTClipCurrTime_ClipDebug);
                UI::Text(Text::Join(GetGhostClipPlayerDebugValues(clipPlayer), " "));
                _debugSetTimeTo = UI::InputFloat("Set time to", _debugSetTimeTo, 0.25);
                _debugSetTimeTo = Math::Clamp(_debugSetTimeTo, 0.0, ActiveClipDuration);

                UI::Text("_clipTimeToSet: " + _clipTimeToSet);
                UI::Text("_hasClipTimeToSet: " + _hasClipTimeToSet);

                // if (UI::Button("Pause")) {
                //     SetGhostClipPlayerPaused(clipPlayer, _debugSetTimeTo);
                // }
                if (UI::Button("Set time")) {
                    RequestSetClipPlayerTime(_debugSetTimeTo);
                    // ClipPlayer_SetCurrSeconds(clipPlayer, _debugSetTimeTo);
                    // ClipPlayer_SetCurrSeconds2(clipPlayer, _debugSetTimeTo);
                    // ClipPlayer_SetCurrSeconds3(clipPlayer, _debugSetTimeTo);
                }
                UI::SameLine();
                _debugKeepRequestingSetTime = UI::Checkbox("Auto-set time", _debugKeepRequestingSetTime);
                if (_debugKeepRequestingSetTime) {
                    RequestSetClipPlayerTime(_debugSetTimeTo);
                }

                UI::Text(Text::Join(GetGhostClipPlayerDebugValues(clipPlayer), " "));
            }
        }
        UI::End();

    }

    void Update() {
        return;
        // if (!Active) return;
        // auto clipPlayer = GetCurrPgMediaClipPlayer(GetApp());
        // if (clipPlayer is null) return;
        // auto time = TakeClipPlayerTimeToSet();
        // ClipPlayer_SetCurrSeconds(clipPlayer, time);
        // ClipPlayer_SetCurrSeconds2(clipPlayer, time);
        // ClipPlayer_SetCurrSeconds3(clipPlayer, time);
    }
}



uint Network_GetPlaygroundTime() {
    auto pcsapi = GetApp().Network.PlaygroundClientScriptAPI;
    if (pcsapi is null) return 0;
    return pcsapi.GameTime;
}


// 88  88  dP"Yb   dP"Yb  88  dP 88  88 888888 88     88""Yb 888888 88""Yb
// 88  88 dP   Yb dP   Yb 88odP  88  88 88__   88     88__dP 88__   88__dP
// 888888 Yb   dP Yb   dP 88"Yb  888888 88""   88  .o 88"'"  88""   88"Yb
// 88  88  YbodP   YbodP  88  Yb 88  88 888888 88ood8 88     888888 88  Yb


// Wrapper around Dev::Hook for safety and easy usage; findPtrEarly = find pointer immediately, e.g., if bytes around that location might be patched later.
class HookHelper {
    protected Dev::HookInfo@ hookInfo;
    protected uint64 patternPtr;

    // protected string name;
    protected string pattern;
    protected int offset;
    protected uint padding;
    protected string functionName;
    protected Dev::PushRegisters pushReg;

    // const string &in name,
    HookHelper(const string &in pattern, int offset, uint padding, const string &in functionName, Dev::PushRegisters pushRegs = Dev::PushRegisters::SSE, bool findPtrEarly = false) {
        this.pattern = pattern;
        this.offset = offset;
        this.padding = padding;
        this.functionName = functionName;
        this.pushReg = pushRegs;
        startnew(CoroutineFunc(_RegisterUnhookCall));
        if (findPtrEarly) startnew(CoroutineFunc(FindPatternPtr));
    }

    ~HookHelper() {
        Unapply();
    }

    void _RegisterUnhookCall() {
        RegisterUnhookFunction(UnapplyHookFn(this.Unapply));
    }

    void FindPatternPtr() {
        if (patternPtr == 0) patternPtr = Dev::FindPattern(pattern);
    }

    bool Apply() {
        if (hookInfo !is null) return false;
        if (patternPtr == 0) patternPtr = Dev::FindPattern(pattern);
        if (patternPtr == 0) {
            warn_every_60_s("Failed to apply hook for " + functionName + " (pattern ptr == 0)");
            return false;
        }
        @hookInfo = Dev::Hook(uint64(int64(patternPtr) + offset), padding, functionName, pushReg);
        if (hookInfo is null) {
            warn_every_60_s("Failed to apply hook for " + functionName + " (hookInfo == null)");
            return false;
        }
        log_debug("Hook applied for " + functionName + " at " + Text::FormatPointer(patternPtr + offset));
        return true;
    }

    bool Unapply() {
        if (hookInfo is null) return false;
        Dev::Unhook(hookInfo);
        @hookInfo = null;
        return true;
    }

    bool IsApplied() {
        return hookInfo !is null;
    }

    void SetApplied(bool v) {
        if (v && hookInfo !is null) return;
        if (!v && hookInfo is null) return;
        if (v) Apply();
        else Unapply();
    }

    void Toggle() {
        SetApplied(!IsApplied());
    }
}


// A hook helper for a function hook
class FunctionHookHelper : HookHelper {
    protected uint64 functionPtr;
    protected int32 callOffset;
    protected int32 origCallRelOffset;
    protected uint64 cavePtr;

    FunctionHookHelper(const string &in pattern, uint offset, uint padding, const string &in functionName, Dev::PushRegisters pushRegs = Dev::PushRegisters::SSE, bool findPtrEarly = false) {
        super(pattern, offset, padding, functionName, pushRegs, findPtrEarly);
    }

    bool Apply() override {
        if (IsApplied()) return true;
        if (!HookHelper::Apply()) return false;
        log_debug("FunctionHookHelper::Apply for " + functionName);
        // read offset assuming jmp [offset]; 5 bytes
        auto caveRelOffset = Dev::ReadInt32(patternPtr + offset + 1);
        dev_trace("caveRelOffset: " + caveRelOffset);
        // calculate the address of the cave
        cavePtr = patternPtr + offset + 5 + caveRelOffset;
        dev_trace("cavePtr: " + Text::FormatPointer(cavePtr));
        // read offset assuming call [offset]; 5 bytes
        origCallRelOffset = Dev::ReadInt32(cavePtr + 1);
        dev_trace("origCallRelOffset: " + origCallRelOffset);
        // calculate the address of the original function
        functionPtr = patternPtr + offset + 5 + origCallRelOffset;
        dev_trace("functionPtr: " + Text::FormatPointer(functionPtr));
        // calculate the offset of the call instruction and write it
        auto newCallRelOffset = int32(functionPtr - cavePtr - 5);
        dev_trace("newCallRelOffset: " + newCallRelOffset);
        if (cavePtr + 5 + newCallRelOffset != patternPtr + offset + 5 + origCallRelOffset) {
            NotifyWarning("bad new call offset. cavePtr: " + cavePtr + ", newCallRelOffset: " + newCallRelOffset + ", origCallRelOffset: " + origCallRelOffset + ", functionPtr: " + functionPtr + ", patternPtr: " + patternPtr + ", offset: " + offset);
            HookHelper::Unapply();
            return false;
        }
        Dev::Write(cavePtr + 1, newCallRelOffset);
        return true;
    }

    bool Unapply() override {
        if (!IsApplied()) return true;
        if (functionPtr == 0 || cavePtr == 0) {
            NotifyWarning("bad function ptr or cave ptr. function ptr: " + functionPtr + ", cave ptr: " + cavePtr + ". Failed to unapply hook for " + functionName);
            return false;
        }
        // write the original call offset back
        Dev::Write(cavePtr + 1, origCallRelOffset);
        if (!HookHelper::Unapply()) return false;
        return true;
    }
}


class FunctionHookHelperAsync : FunctionHookHelper {
    // whether we want to turn this on/off
    bool setAppliedFlag = false;
    // true = turn on, false = turn off
    bool setAppliedVal = false;

    FunctionHookHelperAsync(const string &in pattern, uint offset, uint padding, const string &in functionName, Dev::PushRegisters pushRegs = Dev::PushRegisters::SSE, bool findPtrEarly = false) {
        super(pattern, offset, padding, functionName, pushRegs, findPtrEarly);
        startnew(CoroutineFunc(_InnerLoop));
    }

    void Stop() {
        keepLooping = false;
        Unapply();
    }

    bool keepLooping = true;
    protected void _InnerLoop() {
        while (keepLooping) {
            yield();
            if (setAppliedFlag) {
                setAppliedFlag = false;
                SetApplied(setAppliedVal);
            }
        }
    }

    void SetAppliedSoon(bool v) {
        setAppliedFlag = true;
        setAppliedVal = v;
    }
}


funcdef bool UnapplyHookFn();

UnapplyHookFn@[] unapplyHookFns;
void RegisterUnhookFunction(UnapplyHookFn@ fn) {
    if (fn is null) throw("null fn passted to reg unhook fn");
    unapplyHookFns.InsertLast(fn);
}

void CheckUnhookAllRegisteredHooks() {
    for (uint i = 0; i < unapplyHookFns.Length; i++) {
        unapplyHookFns[i]();
    }
}


Json::Value@ FetchLiveEndpoint(const string &in route) {
    NadeoServices::AddAudience("NadeoLiveServices");
    while (!NadeoServices::IsAuthenticated("NadeoLiveServices")) yield();

    log_trace("[FetchLiveEndpoint] Requesting: " + route);
    auto req = NadeoServices::Get("NadeoLiveServices", route);
    req.Start();
    while(!req.Finished()) { yield(); }
    return Json::Parse(req.String());
}

Json::Value@ CallLiveApiPath(const string &in path) {
    AssertGoodPath(path);
    return FetchLiveEndpoint(NadeoServices::BaseURLLive() + path);
}

Json::Value@ CallMapMonitorApiPath(const string &in path) {
    AssertGoodPath(path);
    // auto token = MM_Auth::GetCachedToken();
    auto url = MM_API_ROOT + path;
    log_trace("[CallMapMonitorApiPath] Requesting: " + url);
    Net::HttpRequest@ req = Net::HttpRequest();
    req.Url = MM_API_ROOT + path;
    // req.Headers['Authorization'] = 'openplanet ' + token;
    req.Method = Net::HttpMethod::Get;
    req.Start();
    while(!req.Finished()) { yield(); }
    return Json::Parse(req.String());
}

// Ensure we aren't calling a bad path
void AssertGoodPath(string &in path) {
    if (path.Length <= 0 || !path.StartsWith("/")) {
        throw("API Paths should start with '/'!");
    }
}

// Length and offset get params helper
const string LengthAndOffset(uint length, uint offset) {
    return "length=" + length + "&offset=" + offset;
}


Net::HttpRequest@ PluginRequest(const string &in url) {
    Net::HttpRequest@ r = Net::HttpRequest();
    r.Url = url;
    r.Headers['User-Agent'] = "TM_Plugin:" + Meta::ExecutingPlugin().Name + " / contact=@XertroV,m@xk.io / client_version=" + Meta::ExecutingPlugin().Version;
    return r;
}

Net::HttpRequest@ PluginPostRequest(const string &in url) {
    auto r = PluginRequest(url);
    r.Method = Net::HttpMethod::Post;
    return r;
}

Net::HttpRequest@ PluginGetRequest(const string &in url) {
    auto r = PluginRequest(url);
    r.Method = Net::HttpMethod::Get;
    return r;
}



#if DEV
// DEV-only test hook (never in release builds): parse a replay's ghost inputs
// without ImGui access. Loads the replay into the race's DataFileMgr (the
// ghost is not added to the race) and opens the Ghost Inputs window on its
// first ghost. Path is relative to the Replays folder, URL-encoded.
HttpResponse@ HandleDevParseReplay(const string &in type, const string &in route, dictionary@ headers, MemoryBuffer@ body) {
    if (type != "GET") return HttpResponse(405, "Must be a GET request.");
    auto path = Net::UrlDecode(route.Replace("/dev/parse_replay/", ""));
    if (path.Length == 0 || path.Contains("../")) return HttpResponse(400, "bad replay path");
    startnew(_DevParseReplayCoro, path);
    return HttpResponse(200, "ok: parse_replay " + path);
}

void _ReleaseTaskSafe(ClearTask@ task) {
    if (task is null) return;
    try {
        task.Release();
    } catch {
        warn("[dev] parse_replay: task release threw: " + getExceptionInfo());
    }
}

void _DevParseReplayCoro(const string &in path) {
    yield(); // let the HTTP response flush before the parse starts
    auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
    if (ps is null) {
        warn("[dev] parse_replay: no playground script");
        return;
    }
    auto dfm = ps.DataFileMgr;
    // path convention is relative-to-Replays or user-dir "Replays/..." — try both
    string[] variants = {path, "Replays/" + path};
    CGameCtnGhost@ ghost;
    ClearTask@ keptTask; // successful load's task; ownership passes to the loader
    for (uint v = 0; v < variants.Length && ghost is null; v++) {
        ClearTask@ taskHolder = null;
        try {
            auto task = dfm.Replay_Load(variants[v]);
            // keep the task alive ourselves: releasing it can free its ghost,
            // so ownership passes to the loader on success
            @taskHolder = ClearTask(task, dfm);
            while (task.IsProcessing) yield();
            if (task.HasFailed || !task.HasSucceeded) {
                warn("[dev] parse_replay: Replay_Load('" + variants[v] + "') failed: " + task.ErrorCode + ", " + task.ErrorDescription);
            } else if (task.Ghosts.Length == 0) {
                warn("[dev] parse_replay: no ghosts in replay ('" + variants[v] + "')");
            } else {
                // task.Ghosts is CGameGhostScript[]; unwrap to the CGameCtnGhost
                @ghost = GetCtnGhost(task.Ghosts[0]);
                if (ghost is null) warn("[dev] parse_replay: ghost had no CGameCtnGhost model ('" + variants[v] + "')");
            }
        } catch {
            warn("[dev] parse_replay: '" + variants[v] + "' threw: " + getExceptionInfo());
        }
        if (ghost is null) {
            _ReleaseTaskSafe(taskHolder);
        } else {
            @keptTask = taskHolder;
        }
    }
    if (ghost is null) {
        warn("[dev] parse_replay: no usable ghost found");
        return;
    }
    g_SaveGhostTab.ShowInputs(ghost, GhostInputsSource::DevDataFileMgr, keptTask);
}
#endif

namespace Ghosts_PP {
    void Call_Ghosts_SetStartTime(CSmArenaRulesMode@ ps, uint startTime) {
        ::Call_Ghosts_SetStartTime(ps, startTime);
    }

    // unfortunately can't make these const b/c things like `.RaceTime` are non-const
    // require app so GetApp() must be used.
    array<CGameCtnGhost@>@ GetCurrentGhosts(CGameCtnApp@ app) {
        auto mgr = GhostClipsMgr::Get(app);
        if (mgr is null) return null;
        array<CGameCtnGhost@> ghosts;
        for (uint i = 0; i < mgr.Ghosts.Length; i++) {
            ghosts.InsertLast(mgr.Ghosts[i].GhostModel);
        }
        return ghosts;
    }

    bool IsSpectatingGhost() {
        return ::IsSpectatingGhost();
    }
    uint GetSpectatingGhostInstanceId(CGameCtnApp@ app) {
        return GetCurrentlySpecdGhostInstanceId(cast<CSmArenaRulesMode>(app.PlaygroundScript));
    }
    NGameGhostClips_SClipPlayerGhost@ GetGhostFromInstanceId(CGameCtnApp@ app, uint instanceId) {
        auto mgr = GhostClipsMgr::Get(app);
        if (mgr is null) return null;
        return GhostClipsMgr::GetGhostFromInstanceId(mgr, instanceId);
    }
    uint GetGhostVisEntityId(NGameGhostClips_SClipPlayerGhost@ g) {
        if (g is null) return 0x0FF00000;
        return ::Dev::GetOffsetUint32(g, 0x0);
    }

    // PB ghost that respawns at CPs with you; returns -1 if null issue or not found
    int GetLaunchedCpGhostIx(NGameGhostClips_SMgr@ mgr) {
        if (mgr is null) return -1;
        auto pbClip = GhostClipsMgr::GetPBClipPlayer(mgr);
        if (pbClip is null || pbClip.Clip is null) return -1;
        auto clip = pbClip.Clip;
        if (clip.Tracks.Length == 0) return -1;

        // this track will let us identify the ghost.
        auto pbTrack = clip.Tracks[0];

        auto nbGhosts = mgr.Ghosts.Length;
        for (uint i = 0; i < nbGhosts; i++) {
            auto ghost = mgr.Ghosts[i];
            auto track = ghost.Clip.Tracks[0];
            if (track is pbTrack) {
                return int(i);
            }
        }
        return -1;
    }

    // PB ghost that respawns at CPs with you; returns -1 if null issue or not found
    int GetLaunchedCpGhostInstanceId(NGameGhostClips_SMgr@ mgr) {
        auto ix = GetLaunchedCpGhostIx(mgr);
        if (ix > -1) return int(GhostClipsMgr::GetInstanceIdAtIx(mgr, ix));
        return -1;
    }

    // PB ghost that respawns at CPs with you
    NGameGhostClips_SClipPlayerGhost@ GetLaunchedCpGhost(NGameGhostClips_SMgr@ mgr) {
        auto ix = GetLaunchedCpGhostIx(mgr);
        if (ix <= -1) return null;
        return mgr.Ghosts[ix];
    }

    namespace Dev {
        Json::Value@ GetWatchDebugState() { // lsp: ignore unused
#if DEV
            return BuildWatchDebugState();
#else
            return null;
#endif
        }
    }
}
