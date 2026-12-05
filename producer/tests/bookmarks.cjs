'use strict';
// Checks the timeline bookmark file the converter writes. It needs Windows PowerShell and Node,
// but no Arma 3 install: only the decoder and the mission exporter run.
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {spawnSync} = require('node:child_process');
const assert = require('node:assert/strict');
const {parseData} = require('../bake/lib/sqf-data.cjs');

const chars = s => [...s].map(c => c.codePointAt(0));
const motion = id => id === 0
    ? t => ['rm',t,0,12000+t,12000,0,1000,0,0,0,10000,0,0,0,10000,0,10000,0,t,-1,1000,0,9000,-4400,1000,0]
    : t => ['rm',t,id,12000,12000,0,0,0,0,0,10000,0,0,0,10000,0,10000,0];
function recording() {
    const rows = [
        ['session',2,chars('VR'),chars('Bookmark test'),8192,[2026,1,2,3,4,5,6],0.5,true],
        ['replaySchema',1,0.1,15000,2],
        ['entity',0,0,0,1,chars('Alice'),chars('B_Soldier_F'),true],     // player
        ['entity',0,1,0,2,chars('Bot'),chars('O_Soldier_F'),false],      // AI infantry: no bookmark
        ['entity',0,2,1,2,chars('Hunter'),chars('B_MRAP_01_F'),false],   // vehicle
    ];
    for (let t = 0; t <= 9000; t += 100) for (const id of [0,1,2]) rows.push(motion(id)(t));
    rows.push(['killed',5000,0,2,true]);    // player killed by the vehicle
    rows.push(['killed',6000,1,0,true]);    // AI killed: must not appear
    rows.push(['killed',8000,2,0,true]);    // vehicle destroyed by the player
    rows.push(['killed',8500,2,-1,true]);   // unknown killer, same victim again
    rows.push(['end',16000,0]);
    return rows.map((row,i) => 'BAR1|' + JSON.stringify([i,row])).join('\n') + '\n';
}
const scratch = fs.mkdtempSync(path.join(os.tmpdir(),'DrewskiBookmarkTest-'));
try {
    const input = path.join(scratch,'bookmarks.rpt');
    fs.writeFileSync(input,recording());
    const result = spawnSync('powershell.exe',['-NoProfile','-ExecutionPolicy','Bypass','-File',
        path.join(__dirname,'Stage-Export.ps1'),'-Recording',input,'-Work',path.join(scratch,'work')],
        {encoding:'utf8',windowsHide:true});
    assert.equal(result.status,0,result.stderr || result.stdout);
    const stage = /^STAGE=(.+)$/m.exec(result.stdout);
    assert(stage,'No stage folder reported: ' + result.stdout);
    const file = path.join(stage[1].trim(),'replay','bookmarks.sqf');
    assert(fs.existsSync(file),'bookmarks.sqf was not written');
    const rows = parseData(fs.readFileSync(file,'utf8'));
    // [time ms, id, name, class, kind, killer name, side]; the AI death is excluded.
    assert.deepEqual(rows,[
        [5000,0,'Alice','B_Soldier_F',0,'Hunter',1],
        [8000,2,'Hunter','B_MRAP_01_F',1,'Alice',2],
        [8500,2,'Hunter','B_MRAP_01_F',1,'',2],
    ]);
    console.log('PASS: bookmark file lists the player death and vehicle kills, and skips AI infantry.');
} finally {
    if (path.dirname(scratch) !== path.resolve(os.tmpdir()) || !/^DrewskiBookmarkTest-[\w-]+$/.test(path.basename(scratch))) throw Error('Unexpected scratch path');
    fs.rmSync(scratch,{recursive:true,force:true});
}
