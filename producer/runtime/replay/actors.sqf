// All times are match milliseconds. Scrubbing evaluates the same collapse as playback.
DR365_falls=createHashMapFromArray (parseSimpleArray loadFile "replay\fall-cues.sqf");
DR365_fnc_fallPose={
    params ["_actor","_id","_a","_b","_f"];
    private _cues=DR365_falls get _id;
    if (isNil "_cues" || {!isNull objectParent _actor} || {_actor getVariable ["BRP_dead",false]}) exitWith {false};
    private _i=[_cues,BRP_time] call BR116_fnc_lastRow;
    if (_i<0) exitWith {false};
    (_cues select _i) params ["_start","_end","_duration","_from","_ground","_handoff"];
    if (BRP_time>=_end) exitWith {false};
        if (!BRP_playing && {_actor getVariable ["DR365_pauseStamp",-1]!=BRP_time}) then {
        _actor setVariable ["DR365_pauseStamp",BRP_time];
        _actor setVariable ["DR365_warmUntil",diag_frameNo+3];
    };
    private _age=BRP_time-_start;
    private _u=(_age/_duration) min 1;
    private _w=_u*_u*(3-2*_u);
    private _out=if (_handoff<=0) then {1} else {((_end-BRP_time)/_handoff) min 1};
    _out=_out*_out*(3-2*_out);
    private _states=configFile >> (_actor getVariable ["BRP_moves","CfgMovesMaleSdr"]) >> "States";
    if (!isClass (_states >> _ground)) then {_ground="UnconsciousReviveDefault"};
    if (_out<1 || {_u<1 && {!isClass (_states >> _from)}}) then {
        [_actor,_a,_b,_f] call BRP_fnc_animate;
    };
    _actor setAnimSpeedCoef 0;
    if (_u<1 && {isClass (_states >> _from)}) then {
        // Recover the departure phase from the recorded animation track even on a seek.
        private _phase=0;
        private _g=floor ((_start-1)/240000);
        if (_g>=0 && {_g<BRP_bakeGroups}) then {
            [_g] call BR117_fnc_loadMoves;
            private _pair=(BR117_pages get _g) getOrDefault [_id,[]];
            if (count _pair>0) then {
                private _moves=_pair select 0;
                private _mi=[_moves,_start-1] call BR116_fnc_lastRow;
                if (_mi>=0) then {_phase=[_moves select _mi,_start-1] call BR116_fnc_nativePhase};
            };
        };
        _actor switchMove [_from,_phase,_out,false];
    };
    _actor switchMove [_ground,0,_w*_out,false];
    if (_out>0.99) then {_actor switchGesture ["",0,1,false]};
    true
};

BRP_fnc_payload = {params ["_ref"]; BRP_payloads getOrDefault [_ref,[]]};
BRP_fnc_destroyActor = {
    params ["_id"];
    private _o = BRP_actors getOrDefault [_id,objNull];
    if (!isNull _o) then {
        if (!(_o isKindOf "CAManBase")) then {[_o] call BRP_fnc_stopPowertrain;} else {[_o] call BRP_fnc_releasePowerDriver;};
        [_o] call BRP_fnc_stopEngineAudio;
        [_o] call BRP_fnc_deleteWreckVisual;
        if (_o isKindOf "CAManBase") then {[_o] call BRP_fnc_releaseTurretPose;};
        deleteVehicle (_o getVariable ["BRP_aimTarget",objNull]);
        if (_o isKindOf "CAManBase") then {moveOut _o;}; deleteVehicle _o;
    };
    BRP_actors deleteAt _id; BRP_renderOrder=nil;
};
BRP_fnc_createActor = {
    params ["_id"];
    if (!isNull (BRP_actors getOrDefault [_id,objNull])) exitWith {};
    private _c = BRP_context getOrDefault [_id,[]];
    if (count _c != 6 || {count (_c select 1) == 0}) exitWith {};
    // Never fabricate a position at BRP_origin for an entity whose samples were lost.
    if (isNil "BRP_actorIssues") then {BRP_actorIssues=createHashMap;};
    private _issue=BRP_actorIssues getOrDefault [_id,[false,0]];
    if (count (_c select 2)==0) exitWith {
        if !(_issue select 0) then {diag_log format ["Drewski Replay Mod waiting for recorded position: id=%1 class=%2",_id,(_c select 1) select 3]; _issue set [0,true]; BRP_actorIssues set [_id,_issue];};
    };
    if (diag_tickTime<(_issue select 1)) exitWith {};
    private _def = _c select 1;
    private _class = _def select 3;
    private _man = (_def select 5) == 0;
    if (!isClass (configFile >> "CfgVehicles" >> _class)) then {
        if !(_class in BRP_missing) then {BRP_missing pushBack _class; diag_log format ["Drewski Replay Mod missing asset: %1",_class];};
        _class = if (_man) then {"B_Soldier_F"} else {"Land_VR_Block_01_F"};
    };
    private _pose = _c select 2;
    private _pos = [_pose select 3] call BRP_fnc_worldPosition;
    private _o = objNull;
    if (_man) then {
        private _side = ((_def select 6) - 1) max 0 min 3;
        _o = (BRP_groups select _side) createUnit [_class,ASLToAGL _pos,[],0,"CAN_COLLIDE"];
        _o disableAI "ALL"; _o enableAI "ANIM"; _o enableAI "WEAPONAIM"; _o enableStamina false;
        _o setAnimSpeedCoef 0;
        _o setCaptive true; _o enableReload false;
        _o addEventHandler ["FiredMan", {
            params ["_unit","_weapon","_muzzle","_mode","_ammo","_mag","_projectile"];
            if (!isNull objectParent _unit && {_weapon in ((vehicle _unit) weaponsTurret ((vehicle _unit) unitTurret _unit))}) exitWith {};
            // Replay-only puppets: preserve native muzzle/sound, remove the projectile immediately.
            _unit setVariable ["BRD_lastShotTime",BRP_time];
            // Measure the real native shot origin in a weapon-oriented basis.
            // Only plausible samples enable the occasional reverse muzzle camera.
            if (!isNull _projectile) then {
                private _d=vectorNormalized (_unit weaponDirection _weapon);
                private _r=vectorNormalized (_d vectorCrossProduct [0,0,1]); private _up=_r vectorCrossProduct _d;
                private _hand=_unit modelToWorldVisualWorld (_unit selectionPosition "righthand");
                private _delta=(getPosASL _projectile) vectorDiff _hand;
                _unit setVariable ["BRD_fireCue",[BRP_time,getPosASL _projectile,_d]];
                private _length=_delta vectorDotProduct _d;
                if (_length>0.1 && {_length<2} && {vectorMagnitude _delta<2.2} && {vectorMagnitude _r>0.5}) then {
                    _unit setVariable ["BRD_muzzleSample",[_weapon,_length,_delta vectorDotProduct _r,_delta vectorDotProduct _up]];
                };
            };
            deleteVehicle _projectile;
            _unit setVariable ["BRP_nativeShots",1+(_unit getVariable ["BRP_nativeShots",0])];
            _unit setAmmo [_weapon,10000];
            _unit disableAI "FIREWEAPON";
        }];
    } else {
        private _steerClass = "BR118_" + _class;
        private _recordedSteering = isClass (configFile >> "CfgVehicles" >> _steerClass);
        private _spawnClass = if (_recordedSteering) then {_steerClass} else {_class};
        _o = createVehicleLocal [_spawnClass,ASLToAGL _pos,[],0,"CAN_COLLIDE"];
        if (_recordedSteering) then {
            _o setVariable ["BR118_steerChannels",getArray ((configOf _o) >> "BR118_steerChannels")];
        };
        _o addEventHandler ["Fired",{
            private _p=_this select 6;
            private _cfg=configFile >> "CfgAmmo" >> (_this select 4);
            if (toLower getText (_cfg >> "simulation")=="shotcm" && {count BRP_fxTransient<120}) then {
                BRP_fxTransient pushBack [_p,diag_tickTime+(getNumber (_cfg >> "timeToLive") max 1)];
            } else {deleteVehicle _p};
            (_this select 0) setVariable ["BR89_firedFrame",diag_frameNo];
        }];
        _o enableSimulation false;
        if (_o isKindOf "LandVehicle") then {[_o] call BRP_fnc_prepareEngineAudio;};
    };
    if (isNull _o) exitWith {
        if ((_issue select 1)==0) then {diag_log format ["Drewski Replay Mod actor creation failed id=%1 class=%2",_id,_class];};
        _issue set [1,diag_tickTime+5]; BRP_actorIssues set [_id,_issue];
    };
    _o allowDamage false; _o hideObject true; _o setPosASL _pos;
    _o setVariable ["BRP_id",_id];
    _o setVariable ["BRP_simActive",_man];
    BRP_actors set [_id,_o]; BRP_renderOrder=nil;
    // Recorded transforms own contacts; replay geometry must not push walking puppets.
    {
        if (_y!=_o && {(_y isKindOf "CAManBase")!=_man}) then {
            _o disableCollisionWith _y;
            private _visual=if (_man) then {_y getVariable ["BRP_vehicleVisual",objNull]} else {_o getVariable ["BRP_vehicleVisual",objNull]};
            private _person=if (_man) then {_o} else {_y};
            if (!isNull _visual) then {_person disableCollisionWith _visual;};
        };
    } forEach BRP_actors;
};
BRP_fnc_syncNVG = {
    params ["_o"];
    if (!alive _o) exitWith {};
    private _hmd = hmd _o;
    if (_hmd == "") exitWith {};
    private _position = _o getVariable ["BRP_nvgPosition",-1];
    if (toLower _hmd in ["jas_gpnvg18_tan","br103_jas_up","br103_jas_down"] && {isClass (configFile >> "CfgPatches" >> "BR103_Goggles")}) exitWith {
        // The two inventory variants mount the original mesh on the native helmet proxy.
        // An unknown sample returns ownership to the original item.
        private _wanted = switch (_position) do {
            case 0: {"BR103_JAS_Up"};
            case 1: {"BR103_JAS_Down"};
            default {"JAS_GPNVG18_Tan"};
        };
        if (_wanted != _hmd) then {_o linkItem _wanted;};
    };
    if (_position in [0,1] && {currentVisionMode _o != _position}) then {
        _o action [if (_position == 1) then {"NVGoggles"} else {"NVGogglesOff"},_o];
    };
};

BRP_fnc_visual = {
    params ["_id"];
    private _o = BRP_actors getOrDefault [_id,objNull]; if (isNull _o) exitWith {};
    private _c = BRP_context get _id;
    private _v = [(_c select 3) select 0] call BRP_fnc_payload;
    private _dead = _c select 5;
    if (count _v >= 23) then {
        _dead = _dead || {!(_v select 0)};
        _o setVariable ["BRP_recordedHidden",_v select 21];
        private _visual=_o getVariable ["BRP_vehicleVisual",objNull];
        _o hideObject ((_v select 21) || {!isNull _visual});
        if (!isNull _visual) then {_visual hideObject (_v select 21);};
        if !(_o isKindOf "CAManBase") then {
            // Contained: a failure here loses the paint restore, never the actor update.
            isNil {
            // Restore the recorded paint; a random TextureSource would otherwise differ per spawn.
            private _tex = _v param [25,"",[""]];
            if (_tex!="" && {_tex!=(_o getVariable ["BRP_texSource",""])} && {isClass (configOf _o >> "TextureSources" >> _tex)}) then {
                [_o,_tex,[],true] call BIS_fnc_initVehicle;
                _o setVariable ["BRP_texSource",_tex];
            };
            // Hand-set textures (liveries, decals) that no TextureSource describes.
            private _skin = _v param [24,[],[[]]];
            if (count _skin>0 && {!(_skin isEqualTo (_o getVariable ["BRP_skin",[]]))}) then {
                private _have = getObjectTextures _o;
                {
                    if (_x isEqualType "" && {_x!=""} && {_forEachIndex<count _have} && {toLower _x!=toLower (_have select _forEachIndex)}) then {
                        _o setObjectTexture [_forEachIndex,_x];
                    };
                } forEach _skin;
                _o setVariable ["BRP_skin",_skin];
            };
            };
        };
        if (_o isKindOf "CAManBase") then {
            private _face = _v param [25,""]; if (_face!="" && {_face!=(_o getVariable ["BRP_face",""])}) then {_o setFace _face; _o setVariable ["BRP_face",_face];};
            private _speaker = _v param [26,""]; if (_speaker!="" && {_speaker!=(_o getVariable ["BRP_speaker",""])}) then {_o setSpeaker _speaker; _o setVariable ["BRP_speaker",_speaker];};
            private _weapon = _v select 12;
            // A selection request is an animation trigger, not a harmless state setter.
            // Do not restart it on every visual snapshot while the weapon is coming out.
            if (_weapon!="" && {(_v select 10)<0}) then {
                private _request=_o getVariable ["BRP_weaponRequest",["",-1]];
                if ((_request select 0)!=_weapon) then {
                    _o setVariable ["BRP_weaponRequest",[_weapon,BRP_time]];
                    if (currentWeapon _o!=_weapon) then {_o selectWeapon _weapon;};
                };
            };
            _o setVariable ["BRP_nvgPosition",_v param [28,-1,[0]]];
            [_o] call BRP_fnc_syncNVG;
            private _lights=[_v select 15,_v select 16];
            if !(_lights isEqualTo (_o getVariable ["BRP_lights",[]])) then {
                _o action [if (_v select 15) then {"GunLightOn"} else {"GunLightOff"},_o];
                _o action [if (_v select 16) then {"IRLaserOn"} else {"IRLaserOff"},_o];
                _o setVariable ["BRP_lights",_lights];
            };
        } else {
            _o setVariable ["BRP_recordedEngine",(_v select 17) && {!_dead}];
            private _beam=_v param [28,[]];
            if (_beam isEqualType [] && {count _beam==4} && {!(_beam isEqualTo (_o getVariable ["BR89_lastBeam",[]]))}) then {
                ["alessio"] call BR89_fnc_startLampRig;
                _o setVariable ["BR89_lastBeam",+_beam];
                _o setVariable ["C2A_longBeams",_beam select 0];
                _o setVariable ["C2_lightsUntil",if (_beam select 1) then {0} else {1e10}];
                _o animate ["lamp1",_beam select 2,true]; _o animate ["lamp2",_beam select 3,true];
            };
            private _tag=_v param [27,[]];
            if (_tag isEqualType [] && {count _tag>=2}) then {
                if ((_tag select 0)==1) then {
                    ["patrol"] call BR89_fnc_startLampRig;
                    BR89_patrol=BR89_patrol-[objNull]; BR89_patrol pushBackUnique _o;
                    _o setVariable ["BR89_beaconOffset",(_tag param [2,0])/1000];
                    _o setVariable ["C2_patrolLightsOn",!_dead && {_tag select 1}];
                } else {
                    ["flood"] call BR89_fnc_startLampRig; ["guns"] call BR89_fnc_startLampRig;
                    BR89_helis=BR89_helis-[objNull]; BR89_helis pushBackUnique _o;
                    _o setVariable ["C2_searchlightOn",!_dead && {_tag select 1}];
                    _o setVariable ["BR89_lit",if (_dead) then {[]} else {_tag select 2}];
                };
            } else {
                _o setVariable ["C2_patrolLightsOn",false]; _o setVariable ["C2_searchlightOn",false]; _o setVariable ["BR89_lit",[]];
            };
            _o setPilotLight (!_dead && {_v select 18}); _o setCollisionLight (!_dead && {_v select 19});
            if !(_o isKindOf "AllVehicles") then {
                isNil {
                // Placed lamps and fireplaces: restore their recorded light and fire state.
                private _lit = !_dead && {_v select 18};
                if (_lit != (_o getVariable ["BRP_lampOn",false])) then {_o switchLight (if (_lit) then {"ON"} else {"OFF"}); _o setVariable ["BRP_lampOn",_lit];};
                private _fire = !_dead && {_v param [26,false,[false]]};
                if (_fire != (_o getVariable ["BRP_inflamed",false])) then {_o inflame _fire; _o setVariable ["BRP_inflamed",_fire];};
                };
            };
        };
    } else {_o hideObject (!isNull (_o getVariable ["BRP_vehicleVisual",objNull]));};
    if (_o isKindOf "CAManBase") then {
        private _anim = if (count _v >= 23) then {_v select 4} else {"AmovPercMstpSnonWnonDnon"};
        // Prefer the actual recorded pose, including modded incapacitation animations.
        if (_anim=="" && {_dead || {count _v>=23 && {_v select 5}}}) then {_anim="Unconscious";};
        private _moves = getText (configFile >> "CfgVehicles" >> typeOf _o >> "moves");
        if (_moves == "") then {_moves = "CfgMovesMaleSdr";};
        if (!isClass (configFile >> _moves >> "States" >> _anim)) then {
            _anim=if (_dead || {count _v>=23 && {_v select 5}}) then {"Unconscious"} else {"AmovPercMstpSnonWnonDnon"};
        };
        if (_anim!=(_o getVariable ["BRP_animation",""])) then {
            _o setVariable ["BRP_animation",_anim];
            _o setVariable ["BRP_animationStart",BRP_time];
        };
        private _gesture=_v param [24,""];
        if (_gesture!=(_o getVariable ["BRP_gesture",""])) then {_o setVariable ["BRP_gestureStart",BRP_time];};
        _o setVariable ["BRP_gesture",_gesture];
        _o setVariable ["BRP_moves",_moves];
    };
    // Fallback for old/partial captures with only visual death state.
    if (_dead && {(_c select 4)<0}) then {_c set [4,BRP_time];};
    if (!_dead) then {_c set [4,-1];};
    _o setVariable ["BRP_dead",_dead];
};
BRP_fnc_loadout = {
    params ["_id"];
    private _o = BRP_actors getOrDefault [_id,objNull]; if (isNull _o || {!(_o isKindOf "CAManBase")}) exitWith {};
    private _c = BRP_context get _id;
    private _loadout = [(_c select 3) select 1] call BRP_fnc_payload;
    if (count _loadout == 10) then {
        // Ammunition changes must not rebuild a character's weapons during animation.
        // Inventory counts are irrelevant to presentation; class/attachment changes aren't.
        private _key=[];
        for "_slot" from 0 to 2 do {
            private _weapon=+(_loadout select _slot);
            {if (count _weapon>_x) then {private _mag=_weapon select _x; if (count _mag>0) then {_weapon set [_x,[_mag select 0]];};};} forEach [4,5];
            _key pushBack _weapon;
        };
        {_key pushBack ((_loadout select _x) param [0,""]);} forEach [3,4,5];
        _key append (_loadout select [6,4]);
        if !(_key isEqualTo (_o getVariable ["BRP_loadoutKey",[]])) then {
            [_o] call BRP_fnc_restoreMagazine;
            _o setVariable ["BRP_magazineAttempt",[]];
            _o setUnitLoadout [_loadout,true];
            [_o] call BRP_fnc_syncNVG;
            _o setVariable ["BRP_weaponRequest",["",-1]];
            _o setVariable ["BRP_loadoutKey",_key];
        };
    };
};
BRP_fnc_seat = {
    params ["_id"];
    private _o = BRP_actors getOrDefault [_id,objNull]; if (isNull _o || {!(_o isKindOf "CAManBase")}) exitWith {};
    private _c = BRP_context get _id;
    private _v = [(_c select 3) select 0] call BRP_fnc_payload;
    if (count _v < 23) exitWith {};
    private _parent = BRP_actors getOrDefault [_v select 10,objNull];
    if (isNull _parent) exitWith {
        [_o] call BRP_fnc_releaseTurretPose;
        [_o] call BRP_fnc_releasePowerDriver;
        if (!isNull objectParent _o) then {moveOut _o;};
        if (_o getVariable ["BRP_driverAimDisabled",false]) then {_o enableAI "WEAPONAIM"; _o setVariable ["BRP_driverAimDisabled",false];};
    };
    // Use the recorded parent immediately. Delaying it applied seated coordinates
    // to a standing world-space model, putting the actor on top of the vehicle.
    private _role = _v select 11;
    private _driver=toLower (_role param [0,"cargo"])=="driver";
    if (_driver!=(_o getVariable ["BRP_driverAimDisabled",false])) then {
        if (_driver) then {_o doWatch objNull; _o lookAt objNull; _o selectWeapon ""; _o setVariable ["BRP_weaponRequest",["",-1]]; _o disableAI "WEAPONAIM";} else {_o enableAI "WEAPONAIM";};
        _o setVariable ["BRP_driverAimDisabled",_driver];
    };
    private _seatKey = str [_v select 10,_role,_v param [23,-1]];
    if (objectParent _o == _parent && {_o getVariable ["BRP_seat",""] == _seatKey}) exitWith {};
    [_o] call BRP_fnc_releasePowerDriver;
    if (_driver) then {[_parent] call BRP_fnc_removePowerHelper;};
    [_o] call BRP_fnc_releaseTurretPose;
    moveOut _o;
    switch (toLower (_role param [0,"cargo"])) do {
        case "driver": {_o moveInDriver _parent;};
        case "commander": {_o moveInCommander _parent;};
        case "gunner": {_o moveInGunner _parent;};
        case "turret": {_o moveInTurret [_parent,_role param [1,[]]];};
        default {private _index=_v param [23,-1]; if (_index >= 0) then {_o moveInCargo [_parent,_index];} else {_o moveInCargo _parent;};};
    };
    private _actual=_parent unitTurret _o;
    if (count _actual>0 && {_actual select 0>=0}) then {[_parent,_actual,_v param [13,""]] call BR87_fnc_turretWeapon;};
    if (objectParent _o==_parent && {count _actual>0} && {_actual select 0>=0} && {_parent currentWeaponTurret _actual!=""}) then {[_o] call BRP_fnc_prepareTurretPose;};
    _o setVariable ["BRP_seat",_seatKey];
    _o switchGesture "";
    _o setVariable ["BRP_appliedAnimation",""];
};
// During seek, retain only the final environment; never force intermediate weather.
BRP_environmentPending=[];
BRP_fnc_environment = {
    params ["_ref"];
    private _v = [_ref] call BRP_fnc_payload;
    if (count _v != 8) exitWith {};
    BRP_recordedDate=+(_v select 0);
    BRP_environmentPending=+_v; BR91_recordedWeather=+_v;
    if (!BRP_loading) then {[false] call BRP_fnc_applyEnvironment;};
};
BRP_fnc_applyEnvironment = {
    params [["_snap",false]];
    private _v=BRP_environmentPending;
    if (count _v!=8) exitWith {};
    if (!BRP_lightOverride && {!(BRP_recordedDate isEqualTo (missionNamespace getVariable ["BRP_date",[]]))}) then {setDate BRP_recordedDate; BRP_date=+BRP_recordedDate;};
    if (count BR91_weatherOverride==3) then {
        _v=+_v;
        _v set [2,1000*(BR91_weatherOverride select 0)];
        _v set [4,1000*(BR91_weatherOverride select 1)];
        _v set [3,BR91_weatherOverride select 2];
    };
    if (isMultiplayer && {!isServer}) then {
        private _date=if (BRP_lightOverride) then {BRP_lightDate} else {BRP_recordedDate};
        private _sky=[_date,(_v select 2)/1000,(_v select 4)/1000,_v select 3,_v select 5,(_v select 6)/1000,(_v select 7)/1000,_snap];
        [0,0,_sky] remoteExecCall ["BR102_fnc_viewerSettings",2];
    };
    private _seconds=if (_snap) then {0} else {5};
    if (_snap || {(_v select 2)!=(missionNamespace getVariable ["BRP_overcast",-1])}) then {
        _seconds setOvercast ((_v select 2)/1000);
        BRP_overcast=_v select 2;
    };
    // A force is allowed only once after an explicit seek/initial load.
    if (_snap) then {forceWeatherChange; diag_log format ["Drewski Replay Mod weather snap t=%1",BRP_time];};
    private _weather=_v select [3,5];
    if (_snap || {!(_weather isEqualTo (missionNamespace getVariable ["BRP_weather",[]]))}) then {
        _seconds setFog (_v select 3); _seconds setRain ((_v select 4)/1000);
        private _wind = _v select 5; setWind [_wind select 0,_wind select 1,true];
        _seconds setWaves ((_v select 6)/1000); _seconds setLightnings ((_v select 7)/1000);
        BRP_weather=+_weather;
    };
};
BRP_fnc_renderActors = {
    // Membership changes invalidate this order; avoid sorting every display frame.
    if (isNil "BRP_renderOrder") then {
        BRP_renderOrder=[];
        {if (!isNull _y) then {BRP_renderOrder pushBack [if (_y isKindOf "CAManBase") then {1} else {0},_x,_y];};} forEach BRP_actors;
        BRP_renderOrder sort true; BR102_due=-1;
    };
    call BR102_fnc_refreshRange;
    private _now=diag_tickTime;
    // Full-rate nearby, selected and telephoto subjects. Distant small infantry
    // update their skeletons in six staggered slots. Translation stays at render rate.
    private _detailDistance=850/(BRP_fov max 0.06);
    private _detailSq=_detailDistance*_detailDistance;
    {
        private _id = _x select 1;
        private _o = _x select 2;
        if (isNull _o) then {continue};
        private _man = (_x select 0)==1;
        private _updatePose=true;
        if (_man && {BRP_playing} && {!BRP_loading} && {!(_x select 4)} && {(_x select 3)>_detailSq} && {(_o getVariable ["BRP_poseTime",-1])>=0}) then {
            private _slot=floor (_now*18+(_id mod 6)/6);
            _updatePose=(_o getVariable ["BR102_detailSlot",-1])!=_slot;
            if (_updatePose) then {_o setVariable ["BR102_detailSlot",_slot]};
        };
        private _track = BRP_tracks getOrDefault [_id,[[],0]];
        private _samples = _track select 0;
        private _freeze=diag_frameNo>(_o getVariable ["DR365_warmUntil",-1]) && {!BRP_playing} && {!BRP_loading} && {(_o getVariable ["BRP_poseTime",-1])==BRP_time};
        if (_man) then {
            if (!_freeze && {!(_o getVariable ["BRP_simActive",false])}) then {
                _o enableSimulation true; _o enableAI "ANIM"; _o setVariable ["BRP_simActive",true];
            };
        };
        if (!_freeze && {count _samples > 0} ) then {
            private _index = _track select 1;
            while {_index + 1 < count _samples && {((_samples select (_index+1)) select 1) <= BRP_time}} do {_index = _index+1;};
            _track set [1,_index];
            private _a = _samples select _index;
            private _b = _samples select ((_index+1) min (count _samples-1));
            private _gap = (_b select 1)-(_a select 1);
            private _f = if (_gap > 0 && {_gap <= 2000}) then {((BRP_time-(_a select 1))/_gap) max 0 min 1} else {0};
            if (_man && {_updatePose || {isNull objectParent _o}}) then {if !([_o,_id,_a,_b,_f] call DR365_fnc_fallPose) then {[_o,_a,_b,_f] call BRP_fnc_animate;};};
            if (isNull objectParent _o) then {
            private _dir = (_a select 4) vectorAdd (((_b select 4) vectorDiff (_a select 4)) vectorMultiply _f);
            private _up = (_a select 5) vectorAdd (((_b select 5) vectorDiff (_a select 5)) vectorMultiply _f);
            if (vectorMagnitude _dir < 0.01) then {_dir=_a select 4;};
            _dir=vectorNormalized _dir;
            private _right=_dir vectorCrossProduct _up;
            if (vectorMagnitude _right > 0.01) then {_up=vectorNormalized (_right vectorCrossProduct _dir);};
            if (!(_man)) then {
                private _curve=[];
                if (missionNamespace getVariable ["BRP_vehicleSmooth",true]) then {
                    _curve=[_o,_samples,_index,_f,_gap] call BRP_fnc_vehicleCurve;
                    _curve=[_o,_curve,_gap] call BRP_fnc_vehicleFilter;
                    _dir=_curve select 2; _up=_curve select 3;
                };
                _o setVariable ["BRP_vehiclePose",_curve];
                [_id,_o,_a,_b,_f] call BRP_fnc_vehicle;
            };
            [_o,_a,_b,_f,_gap,_dir,_up] call BRP_fnc_placeActor;
            if (!(_man)) then {[_o] call BRP_fnc_vehicleDestruction;};
            if (_man && {_updatePose} && {!(_o getVariable ["BRP_dead",false])}) then {
                private _eye=(_a select 7) vectorAdd (((_b select 7) vectorDiff (_a select 7)) vectorMultiply _f);
                private _wa=_a param [9,_a select 7]; private _wb=_b param [9,_b select 7];
                private _weapon=_wa vectorAdd ((_wb vectorDiff _wa) vectorMultiply _f);
                [_o,_weapon,_eye] call BRP_fnc_aimPose;
            };
        } else {
            if (!_updatePose) then {continue};
            private _mount=objectParent _o;
            private _path=_mount unitTurret _o;
            if (!(_o getVariable ["BRP_dead",false]) && {count _path>0} && {_path select 0>=0} ) then {
                private _visual=[((BRP_context get _id) select 3) select 0] call BRP_fnc_payload;
                private _field=if (count _visual>27) then {9} else {7};
                private _left=_a param [_field,_a select 7];
                private _right=_b param [_field,_left];
                [_o,_mount,_left vectorAdd ((_right vectorDiff _left) vectorMultiply _f)] call BRP_fnc_turretPose;
            } else {[_o] call BRP_fnc_releaseTurretPose;};
        };
        };
        if (_freeze && {!_man} && {simulationEnabled _o}) then {_o enableSimulation false; _o setVelocity [0,0,0];};
        if (diag_frameNo>(_o getVariable ["DR365_warmUntil",-1]) && {!BRP_playing} && {!BRP_loading} && {_o getVariable ["BRP_simActive",false]}) then {
            _o setVelocity [0,0,0];
            if (_man) then {_o setAnimSpeedCoef 0; _o disableAI "ANIM";};
            _o enableSimulation false;
            _o setVariable ["BRP_simActive",false];
        };
        _o setVariable ["BRP_poseTime",BRP_time];
    } forEach BR102_near;
};

