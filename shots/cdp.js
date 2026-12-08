const fs = require('fs');
const url = process.argv[2];
const exprFile = process.argv[3];
const outFile = process.argv[4];
const expr = fs.readFileSync(exprFile, 'utf8');
const ws = new WebSocket(url);
const timer = setTimeout(() => { try { fs.writeFileSync(outFile, 'TIMEOUT'); } catch(e){}; process.exit(1); }, 10000);
ws.onopen = () => {
  ws.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression: expr, returnByValue: true, awaitPromise: true } }));
};
ws.onmessage = (ev) => {
  const data = typeof ev.data === 'string' ? ev.data : Buffer.from(ev.data).toString();
  fs.writeFileSync(outFile, data);
  clearTimeout(timer);
  try { ws.close(); } catch(e){}
  process.exit(0);
};
ws.onerror = (e) => {
  try { fs.writeFileSync(outFile, 'ERR ' + (e.message || 'unknown')); } catch(err){}
  clearTimeout(timer);
  process.exit(1);
};
