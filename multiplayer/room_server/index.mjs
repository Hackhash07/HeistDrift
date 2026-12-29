// Original anonymous signaling service. WebRTC data channels carry gameplay.
// No room listings, private messages, payment, persistent accounts or trackers.
const ORIGIN = "https://hackhash07.github.io";
const ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const MAX_BODY = 32000;
const MAX_AGE = 2 * 60 * 60;
const PEER_AGE = 90;
const SIGNAL_AGE = 180;
const rand = n => Array.from(crypto.getRandomValues(new Uint8Array(n)), value => value.toString(16).padStart(2,"0")).join("");
const code = () => Array.from(crypto.getRandomValues(new Uint8Array(6)), value => ALPHABET[value % ALPHABET.length]).join("");
const normCode = s => typeof s === "string" ? s.toUpperCase().trim() : "";
const nowSec = () => Math.floor(Date.now()/1000);
const clampInt = (n,lo,hi,def) => Number.isFinite(n) ? Math.max(lo,Math.min(hi,Math.round(n))) : def;
const playerName = s => String(s ?? "").replace(/[\u0000-\u001f\u007f]/g,"").trim().slice(0,22) || "Driver";
function allowed(origin) {
 return !origin || origin === ORIGIN || /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(origin);
}
function output(req, data, status=200) {
 const origin=req.headers.get("origin");
 const h={"Content-Type":"application/json; charset=utf-8","Cache-Control":"no-store","Vary":"Origin","X-Content-Type-Options":"nosniff"};
 if(origin && allowed(origin))h["Access-Control-Allow-Origin"]=origin;
 h["Access-Control-Allow-Methods"]="POST, OPTIONS, GET";
 h["Access-Control-Allow-Headers"]="Content-Type";
 return new Response(JSON.stringify(data),{status,headers:h});
}
const err = (req,error,status=400) => output(req,{ok:false,error},status);
const sha = async str => Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(str))),x=>x.toString(16).padStart(2,"0")).join("");
const get = (db,sql,...v) => db.prepare(sql).bind(...v).first();
const all = async (db,sql,...v) => (await db.prepare(sql).bind(...v).all()).results || [];
const run = (db,sql,...v) => db.prepare(sql).bind(...v).run();
const changes = r => r?.meta?.changes ?? 0;
async function activeRoom(db,c,now){
 return get(db,"SELECT r.* FROM rooms r JOIN players p ON p.code=r.code AND p.id=r.host WHERE r.code=? AND r.created>? AND p.seen>?",c,now-MAX_AGE,now-PEER_AGE);
}
async function clean(db,now){
 // Remove stale signal rows and abandoned sessions, no private data kept.
 // Amortize cleanup rather than making every poll write.
 await run(db,"DELETE FROM signals WHERE created<?",now-SIGNAL_AGE);
 await run(db,"DELETE FROM rooms WHERE created<? OR (created<? AND NOT EXISTS (SELECT 1 FROM players WHERE players.code=rooms.code AND players.id=rooms.host AND players.seen>?))",now-MAX_AGE,now-10,now-PEER_AGE);
 await run(db,"DELETE FROM players WHERE seen<?",now-PEER_AGE);
}
async function response(req,db,room,id,token,cursor=0,readSignals=false){
 const stamp=nowSec();
 const players=await all(db,"SELECT id,name FROM players WHERE code=? AND seen>? ORDER BY created,id",room.code,stamp-PEER_AGE);
 const roster=players.map(p=>({id:p.id,name:p.name,host:p.id===room.host}));
 const messages=readSignals?await all(db,"SELECT id,sender AS \"from\",type,payload FROM signals WHERE code=? AND recipient=? AND id>? ORDER BY id LIMIT 128",room.code,id,cursor):[];
 let next=cursor;
 const signals=messages.map(m=>{next=Math.max(next,m.id);return {id:m.id,from:m.from,type:m.type,payload:JSON.parse(m.payload)};});
 const result={ok:true,code:room.code,id,host:room.host,players:roster,signals,cursor:next,started:!!room.started,max_players:room.max_players,round_seconds:room.round_seconds,score_limit:room.score_limit,settings:{max_players:room.max_players,round_seconds:room.round_seconds,score_limit:room.score_limit}};
 if(token)result.token=token;
 return output(req,result);
}
export default {
 async fetch(req,env){
  const origin=req.headers.get("origin");
  if(!allowed(origin))return err(req,"Origin not authorized.",403);
  const u=new URL(req.url);
  if(req.method==="OPTIONS")return new Response(null,{status:204,headers:{"Access-Control-Allow-Origin":origin||ORIGIN,"Access-Control-Allow-Methods":"POST, OPTIONS, GET","Access-Control-Allow-Headers":"Content-Type","Access-Control-Max-Age":"600","Vary":"Origin"}});
  if(req.method==="GET" && (u.pathname==="/" || u.pathname==="/health")){
    try {await get(env.DB,"SELECT 1 AS ok");return output(req,{ok:true,service:"Heist Drift Arena signaling",version:1});} catch {return err(req,"Room service initializing.",503);}
  }
  if(req.method!=="POST" || u.pathname!=="/room")return err(req,"Not found.",404);
  if(Number(req.headers.get("content-length"))>MAX_BODY)return err(req,"Message too large.",413);
  try {
   const data=await req.text();
   if(data.length>MAX_BODY)return err(req,"Message too large.",413);
   let b;try{b=JSON.parse(data);}catch{return err(req,"Invalid JSON.");}
   if(!b||typeof b!=="object")return err(req,"Invalid request.");
   const db=env.DB, now=nowSec(), op=b.op;
   if(op==="create"){
    await clean(db,now);
    const count=await get(db,"SELECT COUNT(*) AS n FROM rooms");
    if(count.n>=500)return err(req,"Room service busy. Try later.",503);
    const id=rand(12),token=rand(24),hash=await sha(token);
    const max=clampInt(b.max_players,2,8,8),seconds=clampInt(b.round_seconds,60,300,180),score=clampInt(b.score_limit,1,20,5);
    let c;
    for(let i=0;i<8;i++){c=code();if(changes(await run(db,"INSERT OR IGNORE INTO rooms(code,host,created,max_players,round_seconds,score_limit) VALUES(?,?,?,?,?,?)",c,id,now,max,seconds,score))>0)break;c=null;}
    if(!c)return err(req,"Try creating a room again.",503);
    await run(db,"INSERT INTO players(code,id,token_hash,name,seen,created) VALUES(?,?,?,?,?,?)",c,id,hash,playerName(b.name),now,now);
    return response(req,db,await activeRoom(db,c,now),id,token);
   }
   const c=normCode(b.code);
   if(!/^[A-HJ-NP-Z2-9]{6}$/.test(c))return err(req,"Enter a six-character room code.");
   const room=await activeRoom(db,c,now);
   if(!room)return err(req,"Room not found or host left.",404);
   if(op==="join"){
    if(room.started)return err(req,"The round already started. Ask the host for a new room.",409);
    const id=rand(12),token=rand(24),hash=await sha(token);
    // The conditional INSERT is atomic: simultaneous joins never exceed limit.
    const result=await run(db,"INSERT INTO players(code,id,token_hash,name,seen,created) SELECT ?,?,?,?,?,? WHERE EXISTS (SELECT 1 FROM rooms WHERE code=? AND started=0 AND max_players>(SELECT COUNT(*) FROM players WHERE code=? AND seen>?))",c,id,hash,playerName(b.name),now,now,c,c,now-PEER_AGE);
    if(changes(result)!==1)return err(req,"Room full or already started.",409);
    return response(req,db,room,id,token);
   }
   const id=typeof b.id==="string"?b.id:"",token=typeof b.token==="string"?b.token:"";
   if(!/^[a-f0-9]{24}$/.test(id)||!/^[a-f0-9]{48}$/.test(token))return err(req,"Invalid session.",401);
   const p=await get(db,"SELECT id,seen FROM players WHERE code=? AND id=? AND token_hash=? AND seen>?",c,id,await sha(token),now-PEER_AGE);
   if(!p)return err(req,"Session expired. Rejoin room.",401);
   if(now-p.seen>=8)await run(db,"UPDATE players SET seen=? WHERE code=? AND id=?",now,c,id);
   if(op==="poll"){
    const cursor=clampInt(b.cursor,0,Number.MAX_SAFE_INTEGER,0);
    return response(req,db,room,id,null,cursor,true);
   }
   if(op==="signal"){
    const to=typeof b.to==="string"?b.to:"";
    if(!/^[a-f0-9]{24}$/.test(to)||to===id||(to!==room.host&&id!==room.host))return err(req,"Invalid signal recipient.");
    if(!["offer","answer","ice","candidate"].includes(b.type)||!b.payload||typeof b.payload!=="object")return err(req,"Invalid signal.");
    const payload=JSON.stringify(b.payload);
    if(payload.length>24000)return err(req,"Signal too large.",413);
    const other=await get(db,"SELECT id FROM players WHERE code=? AND id=? AND seen>?",c,to,now-PEER_AGE);
    if(!other)return err(req,"Player left.",404);
    const rate=await get(db,"SELECT COUNT(*) AS n FROM signals WHERE code=? AND sender=? AND created>?",c,id,now-30);
    if(rate.n>=250)return err(req,"Too many connection messages.",429);
    await run(db,"INSERT INTO signals(code,sender,recipient,type,payload,created) VALUES(?,?,?,?,?,?)",c,id,to,b.type,payload,now);
    return output(req,{ok:true});
   }
   if(op==="start"){
    if(id!==room.host)return err(req,"Only the host can start.",403);
    if(!room.started){
      const active=await get(db,"SELECT COUNT(*) AS n FROM players WHERE code=? AND seen>?",c,now-PEER_AGE);
      if(active.n<2)return err(req,"At least two players must join.",409);
      await run(db,"UPDATE rooms SET started=1 WHERE code=? AND host=?",c,id);
    }
    return response(req,db,await activeRoom(db,c,now),id,null);
   }
   if(op==="leave"){
    if(id===room.host)await run(db,"DELETE FROM rooms WHERE code=?",c);
    else {await run(db,"DELETE FROM signals WHERE code=? AND (sender=? OR recipient=?)",c,id,id);await run(db,"DELETE FROM players WHERE code=? AND id=?",c,id);}
    return output(req,{ok:true});
   }
   return err(req,"Unknown room operation.");
  }catch(e){console.error("room service",e?.message||"error");return err(req,"Room service temporarily unavailable.",503);}
 }
};
