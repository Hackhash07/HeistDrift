import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import worker from './index.mjs';
const sql=new DatabaseSync(':memory:');
sql.exec(readFileSync(new URL('./drizzle/0000_rooms.sql',import.meta.url),'utf8'));
class DB {
 prepare(q){let args=[];let stmt=sql.prepare(q);let wrapper={
  bind(...v){args=v;return wrapper;},
  async first(){return stmt.get(...args)??null;},
  async all(){return {results:stmt.all(...args)};},
  async run(){return {meta:stmt.run(...args)};}
 };return wrapper;}
}
const env={DB:new DB()};
const origin='https://hackhash07.github.io';
let checks=0;
async function post(body,status=200){
 const req=new Request('https://test.invalid/room',{method:'POST',headers:{'content-type':'application/json',origin},body:JSON.stringify(body)});
 const r=await worker.fetch(req,env);const data=await r.json();
 assert.equal(r.status,status,JSON.stringify(data));
 assert.equal(r.headers.get('access-control-allow-origin'),origin);
 checks++;
 return data;
}
const host=await post({op:'create',name:'Host',max_players:2,round_seconds:120,score_limit:7});
assert.equal(host.host,host.id);assert.equal(host.players.length,1);assert.equal(host.settings.score_limit,7);
const auth=(p,op,extra={})=>({op,code:p.code,id:p.id,token:p.token,...extra});
await post(auth(host,'start'),409);
const guest=await post({op:'join',code:host.code,name:'Guest'});
assert.equal(guest.players.length,2);assert.notEqual(host.id,guest.id);
await post({op:'join',code:host.code,name:'Third'},409);
await post(auth(guest,'start'),403);
await post(auth(host,'signal',{to:guest.id,type:'offer',payload:{sdp:'test-offer'}}));
const pollGuest=await post(auth(guest,'poll',{cursor:0}));
assert.equal(pollGuest.signals[0].from,host.id);assert.equal(pollGuest.signals[0].payload.sdp,'test-offer');assert.ok(!pollGuest.token);
const empty=await post(auth(guest,'poll',{cursor:pollGuest.cursor}));assert.equal(empty.signals.length,0);
await post(auth(guest,'signal',{to:host.id,type:'answer',payload:{sdp:'test-answer'}}));
const pollHost=await post(auth(host,'poll',{cursor:0}));assert.equal(pollHost.signals[0].type,'answer');
await post({...auth(guest,'poll'),token:'0'.repeat(48)},401);
await post(auth(host,'signal',{to:host.id,type:'ice',payload:{}}),400);
assert.equal((await post(auth(host,'start'))).started,true);
await post({op:'join',code:host.code,name:'Late'},409);
await post(auth(guest,'leave'));
assert.equal((await post(auth(host,'poll'))).players.length,1);
await post(auth(host,'leave'));
await post(auth(host,'poll'),404);
console.log(checks,' room service HTTP checks passed, plus assertions on real SQLite records');
