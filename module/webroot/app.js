'use strict';
const $ = id => document.getElementById(id);
const track = document.querySelector('main');
const tabs = [...document.querySelectorAll('nav button')];
const pages = tabs.map(tab => $(tab.getAttribute('aria-controls')));
const protocols={le:'LC3',adaptive:'aptX Adaptive',aac:'AAC',sbc:'SBC'};
let available=[],currentProtocol='',nextProtocol=0;
const actions = [...Object.keys(protocols).map(x=>'media_'+x),'ase_repair','panel','normal','high','low','case_on','case_off',
  'adaptive_auto','adaptive_441','adaptive_48','adaptive_lossless'];
const controlActions = new Set([...actions,'save_on','save_off']);
const allowed = new Set([...controlActions,'shared_read','media_list','status','status_live','refresh_live','status_cache']);
const names = {normal:'系统默认',high:'音质优先',low:'短帧优先',case_on:'已开启',case_off:'已关闭',
  adaptive_lossless:'无损优先',adaptive_441:'44.1 kHz 优先',adaptive_48:'48 kHz 优先',adaptive_auto:'系统协商'};
let page=0, epoch=0, serial=0, refreshTimer, slideTimer, aiming=-1, scrolling=false;
let canLossless=false;
let canSave=false, valid=false, saved=false;
let inFlight=false, pending='', acting=false, forceCollect=true;
const FOREGROUND_MS=75, BACKGROUND_MS=10000, LIVE_MS=2900, OTHER_MS=5500, RETRY_MS=5000;
let nextCollect=0, lastCache=0, cacheRetryAt=0, retryAt=0, previousSnapshot='';
let sampleMs=0,sampleTtl=0,sampleKind='',ageTimer;
function stopAge(){
  clearTimeout(ageTimer);sampleMs=sampleTtl=0;sampleKind='';$('sampleAge').textContent='';
}
function updateAge(){
  clearTimeout(ageTimer);
  if(document.hidden||page!==0||!sampleMs||!sampleKind){$('sampleAge').textContent='';return}
  const age=Math.max(0,now()-sampleMs), sec=Math.floor(age/1000);
  if(sampleTtl>0&&age>=sampleTtl){
    stopAge();
    if(!$('losslessSummary').hidden)$('losslessInfo').textContent='待采样';
    rateDisplay('unknown','','上次样本已过期，等待新的传输数据');
    return;
  }
  $('sampleAge').textContent='样本 '+sec+' 秒前';
  ageTimer=setTimeout(updateAge,sampleTtl?Math.min(sampleTtl-age,1000-age%1000):1000-age%1000);
}
const now=()=>Date.now();
function run(action){
  return new Promise((resolve,reject)=>{
    if(!allowed.has(action)) return reject(Error('不支持的操作'));
    if(typeof window.ksu?.exec !== 'function') return reject(Error('请从支持 WebUI 的 KernelSU 管理器打开此页面。'));
    const cb='tws_cb_'+(++serial);
    const clean=()=>{clearTimeout(timeout);delete window[cb]};
    const timeout=setTimeout(()=>{clean();reject(Error('模块响应超时，请刷新后重试。'))},action==='ase_repair'?60000:15000);
    window[cb]=(rc,out,err)=>{
      clean();
      if(Number(rc)!==0) reject(Error(String(err||('执行失败，返回值 '+rc)).trim()));
      else resolve(String(out||''));
    };
    try{window.ksu.exec('sh /data/adb/modules/vivotws_ksu/diagnostics.sh '+action,'{}',cb)}
    catch(err){clean();reject(err)}
  });
}
function parseStatus(text){
  // Preserve pipes in a diagnostic value; never execute returned text or inject HTML.
  const rows=[];
  for(const line of text.split(/\r?\n/)){
    const first=line.indexOf('|'), last=line.indexOf('|',first+1);
    if(first<1 || last<=first+1) continue;
    rows.push([line.slice(0,first),line.slice(first+1,last),line.slice(last+1).trim()]);
  }
  return rows;
}
function visibleDiagnostic(value){
  return String(value||'').replace(/\s*[，,；;·]?\s*非空口速率/g,'').replace(/^[\s，,；;·]+/,'').trim();
}
function rateEvidence(value){
  return visibleDiagnostic(value)
    .replace(/\b\d+\s*帧\s*[/／]\s*(\d+(?:\.\d+)?)\s*ms\b/gi,'$1 ms 采样窗口')
    .replace(/^实测每路\s*\d+\s*次成功编码\s*[×x]\s*\d+\s*B\s*·\s*(\d+(?:\.\d+)?)\s*ms\s*内\s*/i,'LC3 编码采样 · $1 ms 采样窗口 · ');
}
function paintRows(id,rows){
  const box=$(id), key=JSON.stringify(rows);
  if(box._key===key) return;
  box._key=key;
  box.replaceChildren(...rows.map(([kind,k,text])=>{
    const row=document.createElement('div'), label=document.createElement('b'), value=document.createElement('span');
    row.className='row';label.textContent=k;value.textContent=visibleDiagnostic(text);value.className=kind;
    row.append(label,value);
    return row;
  }));
}
function rateDisplay(mode,value,reason){
  const unsupported=mode==='unsupported';
  const match=/^(\d{1,6}(?:\.\d{1,3})?)\s*kbps$/i.exec(value||'');
  if(!match || !(Number(match[1])>0) || !['measured','packet','estimated','frame','encoder','fixed'].includes(mode)) mode='unknown';
  const known=mode!=='unknown';
  $('rate').textContent=known?match[1]:'—';
  $('basis').className=mode;
  $('unit').hidden=!known;
  $('basis').textContent=unsupported?'不支持':mode==='encoder'?'DSP 目标':mode==='fixed'?'固定参数':mode==='frame'?'帧换算':mode==='measured'?'实测':mode==='packet'?'实测包速率':mode==='estimated'?'估算':'暂无数据';
  $('metricLabel').textContent=mode==='encoder'?'编码器设定码率':mode==='fixed'?'配置下行码率':mode==='frame'?'DSP 实时编码载荷':mode==='measured'?'实测下行载荷':mode==='packet'?'DSP 输出包速率':mode==='estimated'?'非实测码率':'下行码率';
  $('evidence').textContent=rateEvidence(reason)||(known?'等待来源说明':'播放音乐后等待新的传输数据');
  return known;
}
function losslessRatio(explicit,diagnostic){
  // Older builds expose this only in the verified DSP diagnostic. Never infer
  // a ratio from sample rate, bit rate, configured mode, or arbitrary digits.
  const plain=/^(\d{1,9})\s*\/\s*(\d{1,9})$/;
  const recorded=/^手机 DSP 采样末帧(?:无损|自适应) · 无损 (\d{1,9})\/(\d{1,9}) 帧 · 非耳机回读$/;
  const match=plain.exec(explicit||'')||recorded.exec(diagnostic||'');
  if(!match)return '';
  const yes=Number(match[1]),total=Number(match[2]);
  if(total<1||yes>total)return '';
  return yes+'/'+total;
}
function codecDisplay(source,a2dp,lossless,frames){
  $('codecTitle').textContent=a2dp?'系统 A2DP':'手机输出编码';
  const [codec,...details]=(a2dp||source||'等待音频输出').split(/\s*·\s*/);
  $('codec').textContent=a2dp?(codec||'等待音频输出'):(source||'等待音频输出');
  $('codecSpec').textContent=a2dp?details.join(' · '):'';
  $('codecSpec').hidden=!$('codecSpec').textContent;
  const adaptive=!!a2dp&&/44[.]1\s*kHz/i.test(a2dp)&&/aptx[\s_-]*adaptive\b/i.test(codec);
  $('losslessInfo').textContent=adaptive?(losslessRatio(frames,lossless)||'待采样'):'';
  $('losslessSummary').hidden=!adaptive;
}
const unknown='待耳机反馈';
const stateValue=value=>{
  const text=String(value||'').trim();
  return !text||/^(?:-1|--?|unknown|n\/a|null)$/i.test(text)?'':text;
};
function earbudDisplay(rows){
  const read=(key,lookup)=> {
    const s=stateValue(rows.find(r=>r[0]==='earbud'&&r[1]===key)?.[2]);
    return lookup&&Object.prototype.hasOwnProperty.call(lookup,s)?lookup[s]:s;
  };
  const yesNo={'0':'已关闭','1':'已开启'}, wear={'0':'未佩戴','1':'已佩戴'};
  const codec=read('codec'),left=read('wearLeft',wear),right=read('wearRight',wear),stamp=read('stamp');
  const field=(kind,key)=>rows.find(r=>r[0]===kind&&r[1]===key)?.[2]||'';
  const agreed=field('accepted','codec'), output=field('source','codec').split('·')[0].trim();
  const norm=s=>s.toLowerCase().replace(/[ _-]/g,'');
  const confirmed=agreed&&norm(agreed)===norm(output);
  const le=output==='LC3'&&rows.some(r=>r[0]==='ok'&&r[1].startsWith('系统 LE 组')&&r[2].includes('下行端点正在传输'));
  $('earbudCodec').textContent=codec||(confirmed?agreed+' · 耳机已接受':le?'LC3 · 系统下行传输中':read('codecStatus')||'暂无耳机编码回执');
  const mask=field('origin','mask'), stampSec=Number(field('origin','stamp'));
  const ageSec=Math.max(0,Math.floor(now()/1000)-stampSec);
  const fresh=mask!==''&&Number(mask)<16&&stampSec>0;
  let eventSeen=false;
  for(const [key,direct,bit] of [['wearLeft',left,1],['wearRight',right,2]]){
    const match=/^([01]),(\d+)$/.exec(field('event',key));
    const age=match?Number(match[2]):Infinity;
    if(match&&(!fresh||age<ageSec)&&(!direct||age<5)){
      eventSeen=true;
      $(key).textContent=wear[match[1]]+' · '+(age<60?age+' 秒前':Math.floor(age/60)+' 分钟前');
    }else if(fresh&&(!direct||ageSec<25)){
      $(key).textContent=(mask&bit)?'在盒中':wear[(mask&(bit<<2))?1:0];
    }else $(key).textContent=direct||'等待摘戴';
  }
  $('earbudSummary').textContent=eventSeen?'耳机最近上报':fresh?'上次回报 '+(ageSec<60?ageSec+' 秒前':Math.floor(ageSec/60)+' 分钟前'):left||right?stamp||'耳机回读':'暂无回报';
  const factory=[
    ['贴合度（上次回读）','fit'],['双设备连接','dual',yesNo],
    ['双设备会话','peers'],['空间音频','spatial',{'0':'关闭','1':'固定','2':'头部跟踪'}],['均衡器','eq'],['查找耳机','find']
  ].map(([label,key,lookup])=>{
    const v=field('origin',key);
    return ['info',label,v?(lookup?.[v]||v):read(key,lookup)];
  }).filter(r=>r[2]);
  $('factory').hidden=!factory.length;
  $('factoryStatus').textContent=factory.length+' 项';
  paintRows('factoryRows',factory);
}
function render(text){
  const rows=parseStatus(text);
  const of=kind=>rows.find(row=>row[0]===kind);
  const get=(kind,key)=>rows.find(r=>r[0]===kind&&r[1]===key)?.[2];
  const stable=rows.filter(([kind,key])=>kind!=='rate'&&!(kind==='source'&&/^(rate|losslessFrames)/.test(key)));
  const signature=JSON.stringify(stable);
  const changed=render.signature!==signature||!valid;
  render.signature=signature;
  const diagnostics=rows.filter(r=>['ok','info','warn','bad'].includes(r[0]));
  if(changed){
  earbudDisplay(rows);
  const sharedNames={'battery.left':'左耳电量','battery.right':'右耳电量','battery.case':'充电盒电量',ancMode:'噪声控制','extra.wearmonitor':'佩戴检测开关','extra.lowlatency':'低延迟','extra.antiwind':'抗风噪','gesture.left':'左耳手势','gesture.right':'右耳手势','gesture.hold':'长按手势'};
  const sharedRows=rows.filter(r=>r[0]==='shared'&&Object.hasOwn(sharedNames,r[1])).map(r=>['info',sharedNames[r[1]],r[2]]);
  paintRows('sharedRows',sharedRows);$('shared').hidden=!sharedRows.length;
  if(!diagnostics.length && !of('source') && !of('rate')) throw Error('模块没有返回状态，请确认已安装匹配的版本。');
  // The current bitrate belongs in the live card, not the diagnostics below it.
  const detailRows=diagnostics.filter(([,key])=>!['下行码率','系统 A2DP','aptX Lossless','Adaptive 协商'].includes(key));
  const issues=detailRows.filter(r=>r[0]==='warn'||r[0]==='bad');
  const important=r=>/耳机|下行|编解码|编码|链路|连接|配对|GATT|CSIS|PACS|ASCS|LC3|LE Audio|A2DP|SDU|码率|aptX|音频组|音量|延迟|回放|媒体/.test(r[1]);
  const rest=detailRows.filter(r=>r[0]==='ok'||r[0]==='info');
  const main=rest.filter(important), extra=rest.filter(r=>!important(r));
  paintRows('alerts',issues); $('issues').hidden=!issues.length;
  paintRows('primary',main); $('checks').hidden=!main.length;
  paintRows('rows',extra); $('rows').closest('details').hidden=!extra.length;
  $('summary').textContent=main.length+' 项';
  $('components').textContent=extra.length+' 项';
  const ear=diagnostics.find(r=>r[1]==='耳机');
  const bt=diagnostics.find(r=>r[1]==='蓝牙');
  $('connection').className=ear?.[0]||bt?.[0]||'info';
  $('connection').textContent=ear?.[0]==='ok'?'已连接':ear?.[0]==='warn'?'等待输出':bt?.[0]==='warn'?'检查蓝牙':ear?'待连接':'未确认';
  }
  const diag=key=>diagnostics.find(r=>r[1]===key)?.[2];
  codecDisplay(get('source','codec'),diag('系统 A2DP'),diag('aptX Lossless'),get('source','losslessFrames'));
  const rate=of('rate');
  const reason=get('source','rate')||diagnostics.find(r=>r[1]==='下行码率')?.[2];
  const rateKnown=rateDisplay(rate?.[1],rate?.[2],reason);
  stopAge();
  // Fast samples precede the full status metadata. Never attach the time of
  // the other source to this value (e.g. an LC3 configuration estimate).
  const snapshotBoundary=rows.findIndex(r=>r[0]==='uimeta');
  const rateRows=snapshotBoundary<0?rows:
    rows.indexOf(rate)<snapshotBoundary?rows.slice(0,snapshotBoundary):rows.slice(snapshotBoundary+1);
  const meta=key=>rateRows.find(r=>r[0]==='source'&&r[1]===key)?.[2];
  const rawEpoch=Number(meta('rateEpoch')), rawTtl=Number(meta('rateTtl'));
  const ms=rawEpoch>1e11?rawEpoch:rawEpoch*1000, elapsed=now()-ms;
  const ttl=rawTtl>0&&rawTtl<=300?rawTtl*1000:0;
  const sample=rate?.[1]==='measured'||(['packet','estimated','frame','encoder','fixed'].includes(rate?.[1])&&ttl>0);
  if(['frame','encoder'].includes(rate?.[1]) && (!ms||elapsed< -100||elapsed>=(rate[1]==='encoder'?150:300))){
    $('losslessInfo').textContent='待采样';
    rateDisplay('unknown','','等待新一批 DSP 帧');
  }else if(rateKnown&&sample&&Number.isFinite(ms)&&ms>0&&elapsed>=-2000&&elapsed<600000){
    sampleMs=ms;sampleKind=rate[1];sampleTtl=ttl;
    updateAge();
  }
  if(!changed)return;
  $('updated').textContent='更新于 '+new Date().toLocaleTimeString('zh-CN',{hour12:false});
  const repairable=get('feature','ase_repair')==='1';
  $('aseFix').hidden=!repairable&&!$('aseFix').querySelector('.feedback');
  $('ase_repair').hidden=!repairable;
  if(!repairable)$('aseAsk').hidden=true;
  canLossless=get('feature','adaptive_lossless')==='1';
  $('adaptive_lossless').hidden=!canLossless;$('losslessHelp').hidden=!canLossless;
  const adaptive=get('choice','adaptive'), media=get('choice','media'), guard=get('choice','guard');
  for(const id of Object.keys(names)){
    $(id).setAttribute('aria-pressed',String([adaptive,media,guard].includes(id)));
  }
  $('adaptiveState').textContent=names[adaptive]||'未确定';
  $('mediaState').textContent=names[media]||'未确定';
  $('guardState').textContent=(names[guard]||'未确定')+(guard==='case_on'?(get('ok','关盒保护')?' · 已加载':' · 等待加载'):'');
  const save=of('save');
  canSave=!!save && ['0','1'].includes(save[1]) && !!save[2];
  if(canSave) saved=save[1]==='1';
  $('save').checked=saved;
  $('saveState').textContent=canSave?(saved?'已开启':'已关闭'):'未能核实';
  $('path').textContent=canSave?save[2].replace(/\/+$/,'')+'/':'暂无归档路径';
  valid=true;$('problem').textContent='';$('problem').hidden=true;
}
function enable(){
  const key=[valid,acting,pending,canLossless,canSave,currentProtocol,...available].join('|');
  if(enable.last===key)return;
  enable.last=key;
  const ready=valid&&!acting&&!pending;
  for(const action of actions) if(!action.startsWith('media_'))$(action).disabled=!ready;
  for(const key of Object.keys(protocols)){
    const button=$('media_'+key);
    button.disabled=acting||!!pending||!available.includes(key)||key===currentProtocol;
    button.setAttribute('aria-pressed',String(key===currentProtocol));
  }
  $('adaptive_lossless').disabled=!ready||!canLossless;
  $('save').disabled=!ready||!canSave;
  $('refresh').disabled=acting||!!pending;
}
function feedback(action,message,failed=false){
  let out;
  if(action.startsWith('save_')) out=$('msg');
  else if(action==='panel') out=$('panelFeedback');
  else {
    const group=$(action).closest('section');
    out=group.querySelector('.feedback');
    if(!out){
      out=document.createElement('p');out.className='feedback';out.setAttribute('role','status');group.append(out);
    }
  }
  out.textContent=message;
  out.classList.toggle('failed',failed);
}
function clearDisplay(){
  stopAge();earbudDisplay([]);rateDisplay('unknown','','等待读取当前会话');
  codecDisplay('等待读取');$('connection').textContent='未确认';
  $('connection').className='info';$('updated').textContent='尚未刷新';
}
function request(action){
  if(!controlActions.has(action)||(!valid&&!action.startsWith("media_"))||acting||pending||document.hidden)return;
  if(action==='adaptive_lossless'&&!canLossless)return;
  pending=action;forceCollect=true;
  enable();feedback(action,'正在处理…');
  poll();
}
function schedule(delay){
  clearTimeout(refreshTimer);
  if(!scrolling||document.hidden) refreshTimer=setTimeout(poll,Math.max(0,delay));
}
function scheduleNext(){
  const delay=document.hidden?nextCollect-now()
    :forceCollect||pending?0
    :retryAt>now()?retryAt-now()
    :page===0?Math.max(10,(['frame','encoder'].includes(sampleKind)?FOREGROUND_MS:350)-(now()-lastCache)):Math.max(300,Math.min(nextCollect,page===1?nextProtocol:nextCollect)-now());
  schedule(delay);
}
async function poll(){
  if((scrolling&&!document.hidden)||inFlight) return;
  clearTimeout(refreshTimer);
  const hidden=document.hidden, tick=now();
  if(hidden&&tick<nextCollect){scheduleNext();return}
  // The fast UI cadence never runs full Android dumps or starts DSP sampling.
  // Collect on its own cap, and read the atomically updated snapshot in between.
  const action=hidden?'':pending, collect=hidden||forceCollect||!!action||tick>=nextCollect;
  if(!collect&&(tick<retryAt||tick<cacheRetryAt)){
    schedule(Math.min(nextCollect,Math.max(retryAt,cacheRetryAt))-tick);return;
  }
  if(!collect&&tick-lastCache<FOREGROUND_MS){schedule(FOREGROUND_MS-(tick-lastCache));return}
  inFlight=true;pending='';acting=!!action;
  if(collect)forceCollect=false;else lastCache=tick;
  enable();
  const ticket=epoch;
  const current=()=>ticket===epoch&&hidden===document.hidden&&(!scrolling||hidden);
  try{
    if(action){
      try{
        const reply=(await run(action)).trim();
        feedback(action,reply||'请求已发送');
        if(action.startsWith('save_')) saved=action==='save_on';
      }catch(err){
        feedback(action,err.message,true);
        if(action.startsWith('save_')) $('save').checked=saved;
      }
    }
    if(!current()) return;
    
    if(page===1&&!hidden&&(action?.startsWith('media_')||forceCollect||tick>=nextProtocol))loadProtocol();
    if(page===0&&collect&&!hidden)sharedRead(false);
    if(!collect&&page!==0)return;
    if(!hidden&&page===0&&collect&&valid&&!action){
      nextCollect=now()+LIVE_MS;
      const data=await run('refresh_live');
      if(current()&&!pending&&data.trim()&&data!==previousSnapshot){render(data);previousSnapshot=data}
      return;
    }
    const data=await run(collect?(hidden||page!==0?'status':valid&&['frame','encoder'].includes(sampleKind)?'refresh_live':'status_live'):'status_cache');
    if(!current()||pending) return;
    if(collect){nextCollect=now()+(hidden?BACKGROUND_MS:page===0?LIVE_MS:OTHER_MS);retryAt=0;cacheRetryAt=0}
    // Hidden refreshes only maintain the backend snapshot. A foreground refresh
    // is immediate on return; do not paint stale or hidden replies onto controls.
    if(!hidden&&(data!==previousSnapshot||!valid) && (collect||data.trim())){
      render(data);
      previousSnapshot=data;
    }
  }catch(err){
    if(!current())return;
    if(!collect){
      cacheRetryAt=now()+RETRY_MS;
      return; // A cache error cannot invalidate the last full status read.
    }
    if(hidden)return;
    retryAt=nextCollect=now()+RETRY_MS;
    valid=canSave=canLossless=false;
    $('adaptive_lossless').hidden=$('losslessHelp').hidden=true;
    previousSnapshot='';
    clearDisplay();
    $('problem').textContent=err.message;$('problem').hidden=false;
    $('save').checked=saved;$('saveState').textContent='未能核实';
    $('issues').hidden=$('checks').hidden=$('rows').closest('details').hidden=true;
  }finally{
    inFlight=acting=false;
    if(action?.startsWith('media_')){nextProtocol=0;loadProtocol()}
    enable();
    scheduleNext();
  }
}
function select(i){

  if(!pages[i]||page===i) return;
  if(pending){
    feedback(pending,'页面已切换，未执行该请求。',true);
    pending='';$('save').checked=saved;enable();
  }
  page=i;epoch++;forceCollect=!valid||now()>=nextCollect;
  if(i===1){nextProtocol=0;loadProtocol()}
  updateAge();
  tabs.forEach((tab,n)=>{
    pages[n].inert=n!==i;
    if(n===i)tab.setAttribute('aria-current','page');
    else tab.removeAttribute('aria-current');
  });
  $('title').textContent=tabs[i].textContent;
}
let loadingProtocol=false,lastRead=0;
async function loadProtocol(){
  if(loadingProtocol||page!==1||document.hidden||acting)return;
  loadingProtocol=true;nextProtocol=now()+1800;
  try{
    const reply=parseStatus(await run('media_list')).find(r=>r[0]==='protocol')||[];
    if(page!==1||document.hidden||acting||pending)return;
    currentProtocol=reply[1]||'';
    available=(reply[2]||'').split(',').filter(x=>Object.hasOwn(protocols,x));
    $('protocolState').textContent=protocols[currentProtocol]||'等待音频输出';
    enable();
  }catch{available=[];$('protocolState').textContent='暂未读到协议';enable()}
  finally{loadingProtocol=false}
}
async function sharedRead(manual){
  if(!manual&&now()-lastRead<20000)return;
  lastRead=now();
  const b=$('readEar');
  if(manual){b.disabled=true;b.textContent='正在读取…'}
  try{const r=await run('shared_read');if(manual&&r.trim()==='recent')b.textContent='刚刚已请求，读取最新结果'}catch{if(manual)b.textContent='读取失败'}
  if(manual)setTimeout(()=>{b.disabled=false;b.textContent='读取耳机状态';forceCollect=true;poll()},2100);
}
$('readEar').onclick=()=>sharedRead(true);
function settle(){
  clearTimeout(slideTimer);
  const i=Math.round(track.scrollLeft/Math.max(1,track.clientWidth));
  aiming=-1;scrolling=false;select(i);scheduleNext();
}
function sliding(){
  clearTimeout(refreshTimer);clearTimeout(slideTimer);
  scrolling=true;
  slideTimer=setTimeout(settle,85);
}
track.addEventListener('scrollend',()=>{if(scrolling)settle()},{passive:true});
track.addEventListener('scroll',sliding,{passive:true});
tabs.forEach((tab,i)=>tab.onclick=()=>{
  if(i===aiming||(!scrolling&&page===i))return;
  aiming=i;sliding();select(i);
  track.scrollTo({left:i*track.clientWidth,behavior:matchMedia('(prefers-reduced-motion: reduce)').matches?'auto':'smooth'});
});
window.addEventListener('resize',()=>{
  track.scrollTo({left:page*track.clientWidth,behavior:'auto'});
});
for(const action of actions) $(action).onclick=()=>request(action);
$('save').onchange=()=>request($('save').checked?'save_on':'save_off');
$('ase_repair').onclick=()=>{$('aseAsk').hidden=false};
$('aseCancel').onclick=()=>{$('aseAsk').hidden=true};
$('aseGo').onclick=()=>{
  if($('aseAsk').hidden||$('ase_repair').hidden||$('ase_repair').disabled)return;
  $('aseAsk').hidden=true;request('ase_repair');
};
document.addEventListener('visibilitychange',()=>{$('aseAsk').hidden=true});
$('refresh').onclick=()=>{forceCollect=true;poll()};
document.addEventListener('visibilitychange',()=>{
  epoch++;clearTimeout(refreshTimer);
  if(document.hidden){
    clearTimeout(ageTimer);
    if(pending){feedback(pending,'页面已隐藏，未执行该请求。',true);pending='';$('save').checked=saved}
    forceCollect=false;nextCollect=now()+BACKGROUND_MS;
    enable();scheduleNext();
  }else{
    forceCollect=true;previousSnapshot='';clearDisplay();settle();
  }
});
poll();
