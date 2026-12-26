// Renders frames of a take to JPEGs with the pre-installed Chromium.
//   node shoot.js <workdir> <take folder in it> <out folder> <map or -> <from> <to> <step> [w h]
// The workdir holds node_modules/three, assets (assets.py) and <map>.json (ground.luau).
const {chromium}=require('playwright'),http=require('http'),fs=require('fs'),path=require('path')
const [,,work,take,out,map,from,to,step,w=1280,h=720]=process.argv,repo=path.resolve(__dirname,'../..')
const type={'.html':'text/html','.js':'text/javascript','.json':'application/json','.png':'image/png'}
const server=http.createServer((q,r)=>{const u=decodeURIComponent(q.url.split('?')[0]);const f=u==='/page.html'?path.join(__dirname,'page.html'):u.startsWith('/repo/')?path.join(repo,u.slice(6)):path.join(work,u)
 fs.readFile(f,(e,d)=>{if(e){r.writeHead(404);r.end();return}r.writeHead(200,{'content-type':type[path.extname(f)]||'application/octet-stream'});r.end(d)})})
server.listen(0,async()=>{const port=server.address().port;fs.mkdirSync(out,{recursive:true})
 const b=await chromium.launch({args:['--use-angle=swiftshader','--use-gl=angle','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']}),p=await b.newPage({viewport:{width:+w,height:+h}})
 p.on('console',m=>/error|warn/i.test(m.type())&&!/GPU stall|GL Driver/.test(m.text())&&console.log(m.text().slice(0,600)));p.on('pageerror',e=>{console.log('page:',e.message);process.exit(1)})
 await p.goto(`http://localhost:${port}/page.html?take=/${take}&w=${w}&h=${h}${map==='-'?'':'&map='+map}`)
 await p.waitForFunction('window.ready',null,{timeout:120000})
 const total=await p.evaluate('film.total'),end=+to<0?total:Math.min(+to,total),t0=Date.now();let n=0,info
 for(let i=+from;i<end;i+=+step){const [d,s]=await p.evaluate(i=>{const s=film.draw(i);return [document.querySelector('canvas').toDataURL('image/jpeg',.93),s]},i);fs.writeFileSync(path.join(out,String(i).padStart(5,'0')+'.jpg'),Buffer.from(d.slice(23),'base64'));n++;info=s}
 console.log(`${n} frames, ${((Date.now()-t0)/Math.max(n,1)).toFixed(0)} ms each`,JSON.stringify(info));await b.close();server.close()})
