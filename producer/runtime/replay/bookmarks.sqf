// Timeline bookmarks: player deaths and destroyed vehicles, read from replay\bookmarks.sqf.
// Replays converted before this feature have no file; everything here then stays empty and idle.
// Each row: [time ms, id, name, class, kind, killer name, side]. Every entry point is called
// through isNil by its caller, so a fault here can never interrupt playback.
BRP_bookmarks = [];
BRP_bookmarkLead = 5000;
BRP_fnc_loadBookmarks = {
    private _rows = [];
    if (fileExists "replay\bookmarks.sqf") then {
        _rows = parseSimpleArray (["bookmarks.sqf"] call BR116_fnc_readPage);
    };
    // Placed props (sandbags, crates) also raise "killed" rows. Keep infantry and real vehicles.
    _rows = _rows select {count _x >= 7};
    _rows = _rows select {
        _x params ["","","","_class","_kind"];
        _kind == 0 || {!isClass (configFile >> "CfgVehicles" >> _class)} || {_class isKindOf "AllVehicles"}
    };
    _rows sort true;
    BRP_bookmarks = _rows;
};
BRP_fnc_bookmarkLine = {
    params ["_b"];
    _b params ["","","_name","_class","_kind","_killer"];
    if (_kind == 0) exitWith {
        if (_killer != "") then {format ["%1 killed by %2",_name,_killer]} else {format ["%1 died",_name]}
    };
    private _what = if (_name != "") then {_name} else {_class};
    if (_killer != "") then {format ["%1 destroyed by %2",_what,_killer]} else {format ["%1 destroyed",_what]}
};
BRP_fnc_bookmarkText = {
    params ["_b"];
    format ["%1  %2",[_b select 0] call BRP_fnc_clock,[_b] call BRP_fnc_bookmarkLine]
};
// Structured text needs & and < escaped; names come from players.
BRP_fnc_markup = {
    params ["_s"];
    (((_s splitString "&") joinString "&amp;") splitString "<") joinString "&lt;"
};
// Kill feed (control 360): the last few events from the previous 8 seconds, top right.
BRP_killFeedWindow = 8000;
BRP_killFeedLines = 5;
BRP_fnc_killFeedFrame = {
    params ["_d"];
    private _c = _d displayCtrl 360;
    if (isNull _c) exitWith {};
    private _slot = floor (BRP_time / 250);
    if (_slot == (_d getVariable ["BRP_feedSlot",-1])) exitWith {};
    _d setVariable ["BRP_feedSlot",_slot];
    private _recent = BRP_bookmarks select {(_x select 0) <= BRP_time && {BRP_time - (_x select 0) < BRP_killFeedWindow}};
    _recent = _recent select [(count _recent - BRP_killFeedLines) max 0,BRP_killFeedLines];
    private _text = "";
    {
        private _color = if ((_x select 4) == 0) then {"#ff7a6e"} else {"#ffc85a"};
        _text = _text + format ["<t align='right' size='0.9' color='%1'>%2</t><br/>",_color,[[_x] call BRP_fnc_bookmarkLine] call BRP_fnc_markup];
    } forEach _recent;
    _c ctrlSetStructuredText parseText _text;
};
BRP_fnc_bookmarkGo = {
    params ["_b"];
    [((_b select 0) - BRP_bookmarkLead) max 0] call BRP_fnc_seek;
    hintSilent ([_b] call BRP_fnc_bookmarkText);
};
// _dir 1 = next, -1 = previous, relative to where the playhead (or a pending seek) is.
BRP_fnc_bookmarkJump = {
    params ["_dir"];
    if (count BRP_bookmarks == 0) exitWith {hintSilent "No bookmarks in this replay";};
    private _now = call BRP_fnc_cursorTime;
    private _found = if (_dir > 0) then {
        BRP_bookmarks select {((_x select 0) - BRP_bookmarkLead) > (_now + 500)}
    } else {
        BRP_bookmarks select {((_x select 0) - BRP_bookmarkLead) < (_now - 1500)}
    };
    if (count _found == 0) exitWith {hintSilent (if (_dir > 0) then {"No later bookmark"} else {"No earlier bookmark"});};
    [if (_dir > 0) then {_found select 0} else {_found select (count _found - 1)}] call BRP_fnc_bookmarkGo;
};
// Ticks above the timeline bar (controls 300-359) and, in the controls dialog, an event list (118).
BRP_fnc_bookmarkUI = {
    params ["_d","_interactive"];
    if (count BRP_bookmarks == 0) exitWith {};
    private _feed = _d ctrlCreate ["RscStructuredText",360];
    _feed ctrlSetPosition [safeZoneX + 0.62 * safeZoneW,safeZoneY + 0.03 * safeZoneH,0.36 * safeZoneW,0.14 * safeZoneH];
    _feed ctrlSetBackgroundColor [0,0,0,0]; _feed ctrlCommit 0;
    for "_i" from 0 to 59 do {
        private _c = _d ctrlCreate ["RscText",300 + _i];
        _c ctrlSetPosition [0,0,0,0]; _c ctrlSetBackgroundColor [0,0,0,0]; _c ctrlCommit 0;
    };
    if (_interactive) then {
        private _list = _d ctrlCreate ["RscCombo",118];
        _list ctrlSetPosition [safeZoneX + 0.57 * safeZoneW,safeZoneY + 0.949 * safeZoneH,0.26 * safeZoneW,0.022 * safeZoneH];
        _list ctrlSetFontHeight (0.016 * safeZoneH);
        _list lbAdd format ["Events (%1)   [ previous   ] next",count BRP_bookmarks];
        {_list lbAdd ([_x] call BRP_fnc_bookmarkText);} forEach (BRP_bookmarks select [0,300]);
        _list lbSetCurSel 0;
        _list ctrlAddEventHandler ["LBSelChanged",{
            params ["_ctrl","_index"];
            if (_index > 0) then {
                isNil {[BRP_bookmarks select (_index - 1)] call BRP_fnc_bookmarkGo;};
                _ctrl lbSetCurSel 0;
            };
        }];
        _list ctrlSetTooltip "Jump to a player death or destroyed vehicle. Keys [ and ] jump to the previous and next event.";
        _list ctrlCommit 0;
    };
    _d setVariable ["BRP_bmKey",[]];
};
// Reposition the ticks only when the visible window changes.
BRP_fnc_bookmarkFrame = {
    params ["_d"];
    if (count BRP_bookmarks == 0) exitWith {};
    isNil {[_d] call BRP_fnc_killFeedFrame;};
    private _key = [BRP_window select 0,BRP_window select 1];
    if (_key isEqualTo (_d getVariable ["BRP_bmKey",[]])) exitWith {};
    _d setVariable ["BRP_bmKey",_key];
    private _from = _key select 0;
    private _span = ((_key select 1) - _from) max 1;
    private _left = safeZoneX + 0.037 * safeZoneW;
    private _width = 0.926 * safeZoneW;
    private _top = safeZoneY + 0.9035 * safeZoneH;
    private _used = 0;
    private _lastX = -1e9;
    {
        private _t = _x select 0;
        if (_used < 60 && {_t >= _from} && {_t <= _from + _span}) then {
            private _px = _left + _width * ((_t - _from) / _span);
            if (_px - _lastX >= 0.0035 * safeZoneW) then {
                private _c = _d displayCtrl (300 + _used);
                _c ctrlSetPosition [_px - 0.0012 * safeZoneW,_top,0.0025 * safeZoneW,0.0055 * safeZoneH];
                _c ctrlSetBackgroundColor (if ((_x select 4) == 0) then {[1,0.35,0.3,1]} else {[1,0.75,0.25,1]});
                _c ctrlSetTooltip ([_x] call BRP_fnc_bookmarkText);
                _c ctrlCommit 0;
                _used = _used + 1; _lastX = _px;
            };
        };
    } forEach BRP_bookmarks;
    for "_i" from _used to 59 do {
        private _c = _d displayCtrl (300 + _i);
        _c ctrlSetPosition [0,0,0,0]; _c ctrlCommit 0;
    };
};
isNil {call BRP_fnc_loadBookmarks;};
diag_log format ["Drewski Replay Mod: %1 timeline bookmarks",count BRP_bookmarks];
