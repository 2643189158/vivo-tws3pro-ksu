'use strict';
const $=id=>document.getElementById(id);
let serial=0,logs='',busy=false;
let page='statusPage';
const tabs=[...document.querySelectorAll('nav button')],track=document.querySelector('main');
const pages=tabs.map(t=>$(t.getAttribute('aria-controls')));
let target=-1,settle,logTimer,logBusy=false,moving=false;
let touching=false,quietTimer,quiet=false;
const interacting=()=>moving||touching||quiet;
const reduced=matchMedia('(prefers-reduced-motion: reduce)');
function selectPage(i){
 if(!pages[i]||page===pages[i].id)return;
 page=pages[i].id;
 tabs.forEach((t,n)=>{
  pages[n].inert=n!==i;
  if(n===i)t.setAttribute('aria-current','page');
  else t.removeAttribute('aria-current');
 });
 $('title').textContent=tabs[i].textContent;
 clearTimeout(logTimer);
}
function finishSlide(){
 clearTimeout(settle);
 const i=Math.round(track.scrollLeft/Math.max(1,track.clientWidth));
 target=-1;moving=false;selectPage(i);
 if(page==='logsPage')scheduleLogs();
}
function sliding(){
 moving=true;
 clearTimeout(settle);
 settle=setTimeout(finishSlide,140);
 if(target===-1)selectPage(Math.round(track.scrollLeft/Math.max(1,track.clientWidth)));
}
track.addEventListener('scroll',sliding,{passive:true});
// At the end of the track there may be no scroll event at all.
track.addEventListener('touchstart',()=>{
 target=-1;touching=true;clearTimeout(quietTimer);clearTimeout(logTimer);
},{passive:true});
function release(e){
 if(e.touches.length)return;
 touching=false;quiet=true;
 clearTimeout(quietTimer);
 quietTimer=setTimeout(()=>{quiet=false;scheduleLogs()},240);
}
for(const name of ['touchend','touchcancel'])track.addEventListener(name,release,{passive:true});
function logScrolled(){
 clearTimeout(logTimer);
 if(!touching&&!moving)logTimer=setTimeout(scheduleLogs,260);
}
$('raw').addEventListener('scroll',logScrolled,{passive:true});
$('logsPage').addEventListener('scroll',logScrolled,{passive:true});
tabs.forEach((t,i)=>t.onclick=()=>{
 if(i===target||(!moving&&page===pages[i].id))return;
 target=i;selectPage(i);sliding();
 track.scrollTo({left:i*track.clientWidth,behavior:reduced.matches?'instant':'smooth'});
});
window.addEventListener('resize',()=>{
 const i=pages.findIndex(p=>p.id===page);
 track.scrollTo({left:i*track.clientWidth,behavior:'instant'});
});
function scheduleLogs(){
 clearTimeout(logTimer);
 if(document.hidden||page!=='logsPage'||logBusy||interacting())return;
 logTimer=setTimeout(loadLogs,Math.max(0,6000-(Date.now()-lastLog)));
}
async function loadLogs(){
 if(document.hidden||page!=='logsPage'||logBusy||interacting())return;
 logBusy=true;
 try{
  const data=await run('logs');
  if(page!=='logsPage'||interacting()||document.hidden)return;
  lastLog=Date.now();
  if(logs===data||window.getSelection()?.toString())return;
  const raw=$('raw'),top=raw.scrollTop,follow=raw.scrollHeight-top-raw.clientHeight<40;
  logs=data;render(follow?null:top);
 }catch(e){lastLog=Date.now();$('copyMsg').textContent=e.message}
 finally{logBusy=false;scheduleLogs()}
}
function run(action){
 return new Promise((resolve,reject)=>{
  if(!window.ksu||!['status','logs','save_on','save_off','panel','reconnect','high','normal','low','prepare','case_on','case_off'].includes(action))return reject(Error('请从支持 WebUI 的 KernelSU 管理器打开'));
  const cb='tws_cb_'+(++serial);
  const timer=setTimeout(()=>{delete window[cb];reject(Error('读取超时，请检查管理器权限和模块目录'))},15000);
  window[cb]=(rc,out,err)=>{clearTimeout(timer);delete window[cb];Number(rc)?reject(Error(err||'脚本返回 '+rc)):resolve(out||'')};
  ksu.exec('sh /data/adb/modules/vivotws_ksu/diagnostics.sh '+action,'{}',cb);
 });
}
function render(top=null){
 const word=$('filter').value.toLowerCase();
 const text=!word?(logs||'暂无匹配记录'):logs.split('\n').filter(l=>l.toLowerCase().includes(word)).join('\n')||'暂无匹配记录';
 const raw=$('raw');
 if(raw.textContent!==text)raw.textContent=text;
 raw.scrollTop=top===null?1e9:top;
}
let counts='',canReconnect=false;
let lastLog=0,previous="",timer;
function feedback(action){
 if(action.startsWith('save'))return $('msg');
 const box=$(action).closest('.action,.choice');
 let msg=box.querySelector('.feedback');
 if(!msg){msg=document.createElement('p');msg.className='feedback';msg.setAttribute('role','status');box.append(msg)}
 return msg;
}
let canPrepare=false;
function choices(status){
 const rows=status.trim().split('\n').map(line=>line.split('|'));
 const get=(kind,key)=>rows.find(r=>r[0]===kind&&r[1]===key)?.[2];
 const media=get('choice','media'),guard=get('choice','guard');
 const names={high:'音质优先 · 124 kbps / 耳',low:'短帧优先 · 80 kbps / 耳',normal:'系统默认',case_on:'开启',case_off:'关闭'};
 for(const id of Object.keys(names)){
  const selected=id===media||id===guard;
  $(id).setAttribute('aria-pressed',String(selected));
  $(id).closest('article').classList.toggle('selected',selected);
 }
 $('mediaState').textContent='当前选择：'+(names[media]||'无法核实');
 $('guardState').textContent='当前选择：'+(names[guard]||'无法核实')+(guard==='case_on'?(get('ok','关盒保护')?' · 本次已加载':' · 本次尚未确认加载'):'');
 canPrepare=!!get('prepare','on');
 $('prepareState').textContent=get('prepare','off')||get('prepare','on')||'等待状态';
 $('prepareState').className='badge '+(canPrepare?'warn':'info');
 if(!canPrepare&&$('warning').open)$('warning').close('cancel');
}
async function refresh(action,auto=false){
 if(action==='prepare'&&!canPrepare)return;
 if(auto&&interacting()){clearTimeout(timer);timer=setTimeout(()=>refresh(null,true),220);return}
 if(busy){if(action)setTimeout(()=>refresh(action),250);return}
 clearTimeout(timer);
 busy=true;
 if(!auto)for(const e of document.querySelectorAll('main button:not(dialog button),#save'))e.disabled=true;
 try{
  if(action){const msg=feedback(action);msg.textContent='正在处理…';msg.textContent=(await run(action)).trim()||'操作完成'}
  const status=await run('status');
  if(auto&&(interacting()||document.hidden))return;
  const changed=previous!==status;previous=status;if(changed){choices(status);$('rows').replaceChildren()}
  let errors=0,warns=0;
  if(changed)for(const line of status.trim().split('\n')){
   const [kind,key,value]=line.split('|');
   if(kind==='route'){canReconnect=key==='on';$('routeHelp').textContent=value;continue}
   if(kind==='save'){$('save').checked=key==='1';$('path').textContent='归档位置 '+value+'/';continue}
   if(!['ok','info','bad','warn'].includes(kind))continue;
   errors+=kind==='bad';warns+=kind==='warn';
   if(!changed)continue;
   const row=document.createElement('div'),label=document.createElement('b'),v=document.createElement('span');
   row.className='row';label.textContent=key;v.textContent=value;v.className=kind;row.append(label,v);$('rows').append(row);
  }
  if(changed)counts=errors+' 项异常 · '+warns+' 项待确认 · ';
  $('summary').textContent=counts+new Date().toLocaleTimeString();
 }catch(e){canPrepare=false;previous='';$('summary').textContent=e.message;if(action)feedback(action).textContent=e.message;if(action?.startsWith('save'))$('save').checked=action==='save_off'}
 finally{busy=false;if(!document.hidden)timer=setTimeout(()=>refresh(null,true),1300);if(!auto)for(const e of document.querySelectorAll('main button:not(dialog button),#save'))e.disabled=false;$('reconnect').disabled=!canReconnect;$('prepare').disabled=!canPrepare}
}
const leActions=['normal','high','low','reconnect','prepare','case_on','case_off'];
for(const act of leActions)$(act).onclick=()=>{
 if(act==='prepare'){$('warning').returnValue='';$('warning').showModal();return}
 if(act==='reconnect'  && $('rows').textContent.includes('未找到已配置的耳机')){feedback(act).textContent='请先确认配对仍存在';return}
 refresh(act);
};
$('warning').onclose=()=>{if($('warning').returnValue==='apply')refresh('prepare')};
$('filter').oninput=()=>render();
$('copy').onclick=async()=>{try{await navigator.clipboard.writeText($('raw').textContent);$('copyMsg').textContent='已复制可见日志'}catch{window.getSelection().selectAllChildren($('raw'));$('copyMsg').textContent='日志已选中，请长按复制'}};
$('panel').onclick=()=>refresh('panel');
$('save').onchange=()=>refresh($('save').checked?'save_on':'save_off');
document.addEventListener('visibilitychange',()=>{clearTimeout(timer);clearTimeout(logTimer);clearTimeout(quietTimer);touching=quiet=false;if(!document.hidden){refresh(null,true);scheduleLogs()}});
refresh();