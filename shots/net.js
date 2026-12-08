const fs=require('fs');
const wsUrl=process.argv[2], out=process.argv[3], secs=parseInt(process.argv[4]||'15',10);
const ws=new WebSocket(wsUrl);
let id=0; const pending={}; const log=[];
const send=(method,params={})=>new Promise(res=>{const i=++id;pending[i]=res;ws.send(JSON.stringify({id:i,method,params}));});
const timer=setTimeout(()=>{try{fs.writeFileSync(out,JSON.stringify(log,null,1))}catch(e){};process.exit(0)}, secs*1000);
ws.onopen=async()=>{ await send('Network.enable'); await send('Page.enable'); setTimeout(()=>send('Page.reload',{ignoreCache:true}),800); };
ws.onmessage=ev=>{ const m=JSON.parse(ev.data); if(m.id&&pending[m.id]){pending[m.id](m.result);delete pending[m.id];} if(m.method==='Network.requestWillBeSent'){ const r=m.params.request; if(/campaign|checkin|landing/.test(r.url)) log.push({url:r.url,method:r.method,postData:r.postData,ctype:r.headers&&r.headers['Content-Type']}); } };
ws.onerror=()=>{ try{fs.writeFileSync(out,'ERR')}catch(e){}; process.exit(1); };
