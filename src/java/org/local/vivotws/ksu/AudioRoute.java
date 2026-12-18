package org.local.vivotws.ksu;
import android.app.Application;
import android.bluetooth.*;
import android.os.*;
import android.util.Log;
import java.util.*;
final class AudioRoute extends Binder implements BluetoothProfile.ServiceListener {
 private String lastSample="";
 private android.media.session.MediaController pausedPlayer;
 private long quietSince;
 private boolean retriedClassic;
 // The TWS rejects AVDTP START immediately following CIS release. Pause only
 // the one playing media session and never dispatch global media keys.
 private void pauseForClassic(){
  try{
   if(pausedPlayer!=null||!"PJZ110".equals(Build.MODEL)||!"vivo TWS 3 Pro".equalsIgnoreCase(dev.getName())
       ||signals.port()!=RouteHandoff.LE)return;
   android.media.session.MediaController only=null;
   for(android.media.session.MediaController c:app.getSystemService(android.media.session.MediaSessionManager.class).getActiveSessions(null)){
    android.media.session.PlaybackState s=c.getPlaybackState();
    if(s==null||s.getState()!=android.media.session.PlaybackState.STATE_PLAYING)continue;
    if(only!=null||c.getPlaybackInfo()==null||c.getPlaybackInfo().getPlaybackType()!=1)return;
    only=c;
   }
   if(only!=null){
    only.getTransportControls().pause();
    pausedPlayer=only;quietSince=0;
    Log.i("TwsRoute","v73 waiting for LE media suspend");
   }
  }catch(Exception e){Log.w("TwsRoute","pause unavailable",e);}
 }
 private boolean resumeOriginal(boolean wantLe)throws Exception{
  if(pausedPlayer==null)return true;
  if(app.getSystemService(android.media.AudioManager.class).getMode()!=0||foreignActive())return false;
  if(wantLe?!leActive():!dev.equals(read(stereo,"getActiveDevice")))return false;
  android.media.session.MediaController c=pausedPlayer;
  android.media.session.PlaybackState state=c.getPlaybackState();
  pausedPlayer=null;
  if(state!=null&&state.getState()==android.media.session.PlaybackState.STATE_PAUSED){
   if(app.getSystemService(android.media.AudioManager.class).isMusicActive())return true;
   c.getTransportControls().play();Log.i("TwsRoute","v73 resumed original session");
  }
  return true;
 }
 private int requests;
 private long readyAt;
 private final RouteHandoff handoff=new RouteHandoff();
 private MediaHandoffSignals signals;
 private boolean crossing,closed;
 private long startedAt,activationAt,scheduledAt;
 private final Runnable tick=this::step;
 private int lastPort=Integer.MIN_VALUE;
 private synchronized void scheduleStep(long delay){
  if(closed||target==null)return;
  long due=SystemClock.elapsedRealtime()+delay;
  if(scheduledAt!=0&&scheduledAt<=due)return;
  handler.removeCallbacks(tick);scheduledAt=due;
  handler.postDelayed(tick,delay);
 }
 synchronized void onRouteSignal(){
  if(crossing&&target!=null&&!closed)scheduleStep(25);
 }
 private void stopSignals(){
  handler.removeCallbacks(tick);scheduledAt=0;
  if(signals!=null)signals.stop();
 }
 private boolean foreignActive()throws Exception{
  for(int profile:new int[]{BluetoothProfile.A2DP,BluetoothProfile.LE_AUDIO}){
   for(Object x:(List<?>)adapter.getClass().getMethod("getActiveDevices",int.class).invoke(adapter,profile))
    if(x!=null&&!dev.equals(x))return true;
  }
  return false;
 }
 private void logStage(String stage,int port){
  Log.i("TwsRoute","v63 handoff="+stage+" elapsedMs="+(SystemClock.elapsedRealtime()-startedAt)
       +" target="+target+" port="+port+" rollback="+rolling);
 }
 private void sample(String phase){
  try{
   android.media.AudioManager am=app.getSystemService(android.media.AudioManager.class);
   Object cfg=stereo!=null&&stereo.getConnectionState(dev)==2?read(deviceCall(stereo,"getCodecStatus"),"getCodecConfig"):null;
   String line="target="+target+" actual="+current()+" music="+am.isMusicActive()+" volume="+am.getStreamVolume(3)
    +" a2dp="+(stereo==null?-1:stereo.getConnectionState(dev))+" hfp="+(headset==null?-1:headset.getConnectionState(dev))
    +" le="+(le==null?-1:le.getConnectionState(dev))+" cfg="+cfg;
   if(!line.equals(lastSample)||!"step".equals(phase))Log.i("TwsRoute","v54 "+phase+" "+line);
   lastSample=line;
  }catch(Exception e){Log.w("TwsRoute","snapshot "+phase,e);}
 }
 final Application app;
 final BluetoothDevice dev;
 volatile BluetoothProfile stereo,le;
 final BluetoothAdapter adapter;
 AudioRoute(Application a,BluetoothDevice d){
  app=a;dev=d;signals=new MediaHandoffSignals(this);adapter=a.getSystemService(BluetoothManager.class).getAdapter();
  adapter.getProfileProxy(a,this,1);adapter.getProfileProxy(a,this,BluetoothProfile.A2DP);
  adapter.getProfileProxy(a,this,BluetoothProfile.LE_AUDIO);
 }
 synchronized void close(){
  if(closed)return;
  pausedPlayer=null;closed=true;handoff.clearQueue();stopSignals();
  if(target!=null){publish(app,dev,saved(app,dev));target=null;if(dev.getAddress().equals(busyAddress))busyAddress=null;}
  if(headset!=null)adapter.closeProfileProxy(1,headset);
  if(stereo!=null)adapter.closeProfileProxy(2,stereo);
  if(le!=null)adapter.closeProfileProxy(BluetoothProfile.LE_AUDIO,le);
 }
 public synchronized void onServiceConnected(int id,BluetoothProfile p){
  if(closed){adapter.closeProfileProxy(id,p);return;}
  if(id==1)headset=p;else if(id==2)stereo=p;else le=p;
  onRouteSignal();
 }
 public void onServiceDisconnected(int id){if(id==1)headset=null;else if(id==2)stereo=null;else le=null;}
 static Object read(Object o,String key)throws Exception{return o.getClass().getMethod(key).invoke(o);}
 static int num(Object o,String key)throws Exception{return (Integer)read(o,key);}
 Object deviceCall(Object o,String key)throws Exception{return o.getClass().getMethod(key,BluetoothDevice.class).invoke(o,dev);}
 @Override protected boolean onTransact(int code,Parcel in,Parcel out,int flags)throws RemoteException{
  if(code!=1)return super.onTransact(code,in,out,flags);
  int uid=getCallingUid();
  String pick=in.readString();
  long id=clearCallingIdentity();
  try{
   if(app.getPackageManager().getPackageUid("com.android.vivo.tws.vivotws",0)!=uid||dev.getBondState()!=12)throw new SecurityException();
   out.writeBundle(query(pick));
  }catch(Throwable e){Log.e("TwsRoute","request",e);out.writeBundle(new Bundle());}
  finally{restoreCallingIdentity(id);}
  return true;
 }
 final Handler handler=new Handler(Looper.getMainLooper());
 static volatile String busyAddress;
 volatile String target,previous,result="";
 long deadline,applyAfter,stable;
 boolean rolling,activated;
 volatile BluetoothProfile headset;
 static android.content.SharedPreferences prefs(Application app){return app.getSharedPreferences("local_vivo_routes",0);}
 private static String token(BluetoothDevice d){
  return java.util.UUID.nameUUIDFromBytes(d.getAddress().getBytes(java.nio.charset.StandardCharsets.US_ASCII)).toString();
 }
 private static final String PREF="vivotws_classic_media";
 static boolean classicPreference(Application app,BluetoothDevice d){
  return token(d).equals(android.provider.Settings.Global.getString(app.getContentResolver(),PREF));
 }
 static void publish(Application app,BluetoothDevice d,String choice){
  if(!"PJZ110".equals(android.os.Build.MODEL))return;
  try{
   if(!"vivo TWS 3 Pro".equalsIgnoreCase(d.getName()))return;
   String value=LeReconnect.classic(choice)?token(d):null;
   if(value==null&&!classicPreference(app,d))return;
   if(!android.provider.Settings.Global.putString(app.getContentResolver(),PREF,value))Log.w("TwsRoute","publish failed");
  }catch(Throwable t){Log.w("TwsRoute","publish preference",t);}
 }
 static String saved(Application app,BluetoothDevice d){return prefs(app).getString(d.getAddress(),"");}
 private int adaptiveType=-1;
 private String deferredRate;
 private boolean explicitAdaptiveRate;
 boolean adaptiveKey(String key){return adaptiveType>=0&&key!=null&&key.startsWith(adaptiveType+"-");}
 private void rememberType(Object cap)throws Exception{
  int id=num(cap,"getCodecType");
  String label=(String)cap.getClass().getMethod("getCodecName",int.class).invoke(null,id);
  if(CodecPlan.adaptive(label))adaptiveType=id;
 }
 int desiredRate(){
  if(new java.io.File(app.getCacheDir(),"vivotws-ksu/adaptive-441").isFile())return 1;
  return prefer48()?2:0;
 }
 String adaptiveRate(){return adaptiveType+"-"+desiredRate();}
 private String supportedRate(Map<String,String> rows){return adaptiveType+"-"+requestedRate(rows,0,true);}
 private int requestedRate(Map<String,String> rows,int picked,boolean auto){
  int mask=0;
  for(String key:rows.keySet())if(adaptiveKey(key))mask|=Integer.parseInt(key.split("-")[1]);
  return CodecPlan.selectRate(auto,picked,desiredRate(),mask);
 }
 private boolean isPlaying(){
  try{return stereo instanceof BluetoothA2dp && ((BluetoothA2dp)stereo).isA2dpPlaying(dev);}
  catch(RuntimeException ignored){return false;}
 }
 boolean prefer48(){
  return !new java.io.File(app.getCacheDir(),"vivotws-ksu/adaptive-auto").exists();
 }
 boolean leActive()throws Exception{
  return ((List<?>)adapter.getClass().getMethod("getActiveDevices",int.class).invoke(adapter,22)).contains(dev);
 }
 boolean guarded(){
  try{
   java.io.File live=new java.io.File(app.getCacheDir(),"vivotws-ksu/timing");
   if(!live.isFile()||Math.abs(System.currentTimeMillis()-live.lastModified())>15000||!java.nio.file.Files.readAllLines(live.toPath()).contains("guard "+dev.getAddress().substring(12)))return false;
   return dev.getAddress().equals(new String(java.nio.file.Files.readAllBytes(new java.io.File(app.getCacheDir(),"vivotws-ksu/case-auto").toPath()),"US-ASCII").trim());}
  catch(Exception ignored){return false;}
 }
 String current()throws Exception{
  boolean activeLe=le!=null&&le.getConnectionState(dev)==2&&leActive();
  // If both profiles briefly claim activation, use a verified player, not list order.
  if(activeLe){
   if(stereo==null||stereo.getConnectionState(dev)!=2||!dev.equals(read(stereo,"getActiveDevice")))return "le";
   int port=signals.port();
   if(port==RouteHandoff.LE)return "le";
   if(port!=RouteHandoff.CLASSIC)return "";
  }
  if(stereo!=null&&stereo.getConnectionState(dev)==2&&dev.equals(read(stereo,"getActiveDevice"))){
   Object cfg=read(deviceCall(stereo,"getCodecStatus"),"getCodecConfig");
   if(cfg!=null){
    try{rememberType(cfg);}catch(ReflectiveOperationException ignored){}
    return num(cfg,"getCodecType")+"-"+num(cfg,"getSampleRate");
   }
  }
  return "";
 }
 void allow(BluetoothProfile p,int n)throws Exception{
  if(p==null)return;
  int policy=(Integer)deviceCall(p,"getConnectionPolicy");
  if(policy!=n){
   Object ok=p.getClass().getMethod("setConnectionPolicy",BluetoothDevice.class,int.class).invoke(p,dev,n);
   Log.i("TwsRoute","policy "+p.getClass().getSimpleName()+" "+policy+" -> "+n+" "+ok);
   if(!Boolean.TRUE.equals(ok))throw new IllegalStateException("policy refused");
  }
 }
 void enable(BluetoothProfile p)throws Exception{
  if(p==null)throw new IllegalStateException("profile unavailable");
  if(p.getConnectionState(dev)==2)return;
  allow(p,100);
  if(p.getConnectionState(dev)==0)Log.i("TwsRoute","connect "+deviceCall(p,"connect"));
 }
 synchronized void begin(String pick,boolean rollback)throws Exception{
  if(closed)throw new IllegalStateException("route closed");
  stopSignals();
  handoff.clearQueue();
  deferredRate=null;
  LeReconnect.cancelRate(dev);
  requests=0;readyAt=0;rolling=rollback; target=pick;busyAddress=dev.getAddress();activated=false;stable=0;applyAfter=0;
  startedAt=SystemClock.elapsedRealtime();deadline=startedAt+35000;
  activationAt=0;lastPort=Integer.MIN_VALUE;
  boolean wantLe="le".equals(pick);
  crossing=rollback||"le".equals(pick)||"le".equals(previous);
  android.media.AudioManager am=app.getSystemService(android.media.AudioManager.class);
  if(dev.getBondState()!=12||!adapter.isEnabled()||am.getMode()!=android.media.AudioManager.MODE_NORMAL){
   handoff.clearQueue();finish("当前状态不允许切换");return;
  }
  if(crossing){
   int port=signals.port();
   if(foreignActive()||port==RouteHandoff.OTHER){
    handoff.clearQueue();finish("其他设备正在输出，已停止切换");return;
   }
   handoff.begin(wantLe,am.isMusicActive());
   signals.start();logStage("requested",port);
  }
  sample("begin");Log.i("TwsRoute","begin "+pick+" rollback="+rollback);
  if(!wantLe&&le!=null&&le.getConnectionState(dev)!=0)
  {
   if(!guarded()&&!Arrays.toString(dev.getUuids()).contains("00001846-"))throw new IllegalStateException("case guard unavailable");
   Log.i("TwsRoute","keeping LE policy during A2DP activation");
  }
  // Media selection must not change the phone/headset profile policy.
  retriedClassic=false;
  if(!wantLe&&!rollback&&"le".equals(previous))pauseForClassic();
  if(wantLe){publish(app,dev,"le");allow(le,100);}
  enable(wantLe?le:stereo);
  scheduleStep(crossing?60:350);
 }
 synchronized void finish(String message){
  handoff.clearQueue();stopSignals();crossing=false;explicitAdaptiveRate=false;
  sample("finish");Log.i("TwsRoute",message);
  pausedPlayer=null;result=message;target=null;busyAddress=null;publish(app,dev,saved(app,dev));
  if(VolumeSync.audio!=null)handler.post(()->VolumeSync.resumeCheck("route-ready"));
 }
 private void complete(String message){
  RouteHandoff.Choice next=handoff.take(SystemClock.elapsedRealtime());
  if(!rolling&&next==null&&deferredRate!=null&&!message.contains("未能")){
   LeReconnect.deferRate(app,dev,deferredRate);
   message="已选 Adaptive，播放后按耳机能力协商采样率";
  }
  finish(message);
  if(next==null||closed||rolling)return;
  try{
   if(dev.getBondState()!=12||!adapter.isEnabled()||foreignActive()
      ||app.getSystemService(android.media.AudioManager.class).getMode()!=0)return;
   Log.i("TwsRoute","v63 consuming latest media choice "+next.key);
   query(next.key,next.automatic);
  }catch(Exception e){Log.w("TwsRoute","v63 queued choice",e);}
 }
 synchronized void fail(Throwable t){
  handoff.clearQueue();
  Log.w("TwsRoute","route failed",t);
  explicitAdaptiveRate=false;
  if(!rolling&&previous!=null&&!previous.isEmpty())try{begin(previous,true);return;}catch(Throwable x){Log.w("TwsRoute","fallback failed",x);}
  finish("未能恢复，请检查蓝牙连接");
 }
 synchronized void step(){
  scheduledAt=0;handler.removeCallbacks(tick);
  if(target==null||closed)return;
  try{
   long now=SystemClock.elapsedRealtime();
   if(dev.getBondState()!=12||!adapter.isEnabled()){finish("设备已断开");return;}
   if(app.getSystemService(android.media.AudioManager.class).getMode()!=0){finish("通话期间停止切换");return;}
   // A transition may release one profile, but must never force a new ACL
   // after the user disconnects or closes the case. Require all signals.
   if(crossing&&previous!=null&&le!=null&&stereo!=null
      &&le.getConnectionState(dev)==BluetoothProfile.STATE_DISCONNECTED
      &&stereo.getConnectionState(dev)==BluetoothProfile.STATE_DISCONNECTED
      &&Boolean.FALSE.equals(read(dev,"isConnected"))){
    finish("耳机已断开，停止切换");return;
   }
   android.media.AudioManager audio=app.getSystemService(android.media.AudioManager.class);
   int port=crossing?signals.port():RouteHandoff.NONE;
   if(crossing&&(foreignActive()||port==RouteHandoff.OTHER)){
    handoff.clearQueue();logStage("other-output",port);finish("其他设备正在输出，已停止切换");return;
   }
   if(crossing&&lastPort!=port){logStage("player",port);lastPort=port;}
   sample("step");
   if(now>deadline)throw new IllegalStateException("timeout "+target);
   boolean wantLe=target.equals("le");
   BluetoothProfile p=wantLe?le:stereo;
   if(!wantLe&&!rolling&&"le".equals(previous)&&p!=null&&p.getConnectionState(dev)==0
       &&activationAt!=0&&now-activationAt>600&&!retriedClassic&&dev.isConnected(BluetoothDevice.TRANSPORT_BREDR)
       &&le!=null&&le.getConnectionState(dev)==2&&(Integer)deviceCall(p,"getConnectionPolicy")==100){
    retriedClassic=true;activated=false;activationAt=0;handoff.resetSamples();
    Log.i("TwsRoute","v73 retry classic profile on live BR "+deviceCall(p,"connect"));
    scheduleStep(300);return;
   }
   if(p!=null&&p.getConnectionState(dev)==2){
    if(!wantLe&&pausedPlayer!=null&&!activated){
     if(audio.isMusicActive()&&now-startedAt<1600){scheduleStep(75);return;}
     if(quietSince==0)quietSince=now;
     if(now-quietSince<850){scheduleStep(80);return;}
    }
    if(!activated&&(!wantLe||(Integer)deviceCall(p,"getGroupId")>=0)){
     boolean oldPort=crossing&&port==(wantLe?RouteHandoff.CLASSIC:RouteHandoff.LE);
     if(oldPort||(wantLe?!leActive():!dev.equals(read(p,"getActiveDevice")))){
      if(Boolean.FALSE.equals(deviceCall(p,"setActiveDevice")))throw new IllegalStateException("activation refused");
     }
     activated=true;activationAt=now;readyAt=now+1200;
     if(crossing)logStage("activation-requested",port);
    }
    if(activated&&pausedPlayer!=null){
     if(now-activationAt<550||!resumeOriginal(wantLe)){
      if(now-activationAt>4500)throw new IllegalStateException("output not ready for resume");
      scheduleStep(90);return;
     }
     scheduleStep(180);return;
    }
    String actual=current();
    if("br".equals(target)&&!actual.isEmpty()&&!actual.equals("le"))target=actual;
    if(target.endsWith("-0")&&actual.startsWith(target.substring(0,target.length()-1)))target=actual;
    boolean selected=activated&&target.equals(actual);
    if(crossing){
     int verdict=handoff.observe(now,selected,audio.isMusicActive(),port);
     if(verdict==RouteHandoff.WRONG_OUTPUT)throw new IllegalStateException("player remained on previous output");
     if(verdict==RouteHandoff.VERIFIED||verdict==RouteHandoff.IDLE){
      boolean verified=verdict==RouteHandoff.VERIFIED;
      logStage(verified?"media-port-confirmed":"idle-selected",port);
      if(!rolling)prefs(app).edit().putString(dev.getAddress(),target).apply();
      complete(rolling?(verified?"切换失败，原媒体路由已恢复":"原协议已选回，待播放核实"):
        verified?"媒体输出已切换":"已选目标协议，待播放核实");return;
     }
     if(verdict==RouteHandoff.UNKNOWN_OUTPUT){
      logStage("media-unverified",port);
      complete("已选目标协议，未能核实播放端口");return;
     }
     if(activated&&!selected&&now-activationAt>=RouteHandoff.OUTPUT_WAIT_MS
       && (wantLe||actual.equals("le")||actual.isEmpty()) && port!=(wantLe?RouteHandoff.LE:RouteHandoff.CLASSIC))
      throw new IllegalStateException("profile activation not confirmed");
    }
    if(selected){
     if(stable==0)stable=now;
     if(!crossing&&now-stable>=1800){
      if(!rolling)prefs(app).edit().putString(dev.getAddress(),target).apply();
      complete(rolling?"切换失败，已恢复原协议":"切换成功");return;
     }
    }else{
     stable=0;
     if(!wantLe&&!actual.isEmpty()&&!"le".equals(actual)&&now>=readyAt&&now>=applyAfter){
      if(adaptiveKey(target)&&adaptiveKey(actual)
         &&!explicitAdaptiveRate&&CodecPlan.defer(true,rolling,Integer.parseInt(actual.split("-")[1]),Integer.parseInt(target.split("-")[1]),isPlaying())){
       deferredRate=target;target=actual;
       Log.i("TwsRoute","v63 Adaptive rate pending playback "+deferredRate);
       scheduleStep(100);return;
      }
      if(requests==1&&adaptiveKey(target)&&adaptiveKey(actual)&&!rolling&&!explicitAdaptiveRate){
       Log.i("TwsRoute","Adaptive preference refused, accepting negotiated rate "+actual);
       target=actual;scheduleStep(200);return;
      }
      if(++requests>2)throw new IllegalStateException("codec negotiation stalled");
      applyAfter=now+4000;
      apply(target);
     }
    }
   }else{stable=0;activated=false;handoff.resetSamples();}
   scheduleStep(crossing?(activated?200:350):450);
  }catch(Throwable t){fail(t);}
 }
  void apply(String pick)throws Exception{
  Object status=deviceCall(stereo,"getCodecStatus");
  List<?> available=(List<?>)read(status,"getCodecsSelectableCapabilities");
  boolean mandatory=false;
  for(Object cap:available)if(num(cap,"getCodecType")==0)mandatory=true;
  if(!mandatory)throw new IllegalStateException("mandatory SBC capability not ready");
  for(Object cap:available){
   int type=num(cap,"getCodecType");
   if(!pick.startsWith(type+"-"))continue;
   int hz=Integer.parseInt(pick.split("-")[1]);
   if(hz!=0&&(num(cap,"getSampleRate")&hz)==0){
    if(adaptiveKey(pick)&&(hz==2||hz==1)&&!rolling&&!explicitAdaptiveRate){target=type+"-0";apply(target);return;}
    continue;
   }
   Class<?> c=cap.getClass();
   Object cfg=c.getConstructor(int.class,int.class,int.class,int.class,int.class,long.class,long.class,long.class,long.class)
    .newInstance(type,1000000,hz,hz==0||adaptiveKey(pick)?0:Integer.highestOneBit(num(cap,"getBitsPerSample")),hz==0||adaptiveKey(pick)?0:Integer.highestOneBit(num(cap,"getChannelMode")),0L,0L,0L,0L);
   if(adaptiveKey(pick))try{
    Object allowed=status.getClass().getMethod("isCodecConfigSelectable",c).invoke(status,cfg);
    if(Boolean.FALSE.equals(allowed)){
     if(hz!=0&&!rolling&&!explicitAdaptiveRate){target=type+"-0";apply(target);return;}
     throw new IllegalStateException("codec config not selectable");
    }
   }catch(NoSuchMethodException unavailable){Log.i("TwsRoute","v63 host exposes capability masks only");}
   stereo.getClass().getMethod("setCodecConfigPreference",BluetoothDevice.class,c).invoke(stereo,dev,cfg);
   Log.i("TwsRoute","codec request "+pick);return;
  }
  throw new IllegalArgumentException("codec not selectable");
 }
 void add(Map<String,String> rows,int type,int mask,String name){
  if(CodecPlan.adaptive(name))adaptiveType=type;
  String[] rates={"44.1","48","88.2","96","176.4","192","16","24","8","32"};
  for(int i=0;i<16;i++)if((mask&(1<<i))!=0){
   String label=(name.toLowerCase(Locale.ROOT).contains("adaptive")?"aptX Adaptive":name)+(i<6?" · "+rates[i]+" kHz":"");

   rows.put(type+"-"+(1<<i),label);
  }
 }
 synchronized Bundle query(String pick)throws Exception{return query(pick,false);}
 synchronized Bundle query(String pick,boolean autoRate)throws Exception{
  Bundle b=new Bundle();
   if("prepare".equals(pick)||"reconnect".equals(pick)){b.putString("result","该入口已移除，未执行任何操作");return b;}
  LinkedHashMap<String,String> rows=new LinkedHashMap<>();
  String actual=current();
  String ids=Arrays.toString(dev.getUuids()).toLowerCase(Locale.ROOT);
  boolean ascs=ids.contains("0000184e-");
  boolean safe=guarded()||ids.contains("00001846-");
  if(le!=null&&("le".equals(actual)||ascs&&safe)){
   int group=(Integer)deviceCall(le,"getGroupId");b.putInt("group",group);
   String label="LE Audio · LC3";
   if(group>=0&&le.getConnectionState(dev)==2)try{
    Object s=le.getClass().getMethod("getCodecStatus",int.class).invoke(le,group);
    Object cfg=read(s,"getOutputCodecConfig");
    String name=(String)read(cfg,"getCodecName");
    if(name!=null&&!name.contains("INVALID"))label="LE Audio · "+name;
    if("le".equals(actual)&&"LC3".equalsIgnoreCase(name)){
     int negotiated=CodecPlan.leSampleHz(num(cfg,"getSampleRate"));
     if(negotiated!=0)b.putInt("leSampleHz",negotiated);
    }
    int dur=num(cfg,"getFrameDuration"),bytes=num(cfg,"getOctetsPerFrame");
    if("LC3".equalsIgnoreCase(name)&&bytes>0&&(dur==1||dur==2)){
     double ms=dur==1?7.5:10;
     b.putString("timing","协商帧长 "+(dur==1?"7.5":"10")+" ms · "+(Math.round(bytes*80/ms)/10.0)+" kbps／声道");
    }
   }catch(Exception ignored){}
   rows.put("le",label);
  }
  boolean connected=stereo!=null&&stereo.getConnectionState(dev)==2;
  java.io.File file=new java.io.File(app.getCacheDir(),"vivotws-ksu/timing");
  String suffix=dev.getAddress().substring(12);
  int matches=0;
  for(BluetoothDevice d:adapter.getBondedDevices())if(d.getAddress().endsWith(suffix))matches++;
  if(matches==1&&file.isFile()&&Math.abs(System.currentTimeMillis()-file.lastModified())<15000)try{
   for(String line:java.nio.file.Files.readAllLines(file.toPath())){
    String[] f=line.split(" ");
    if(f.length<5||!suffix.equalsIgnoreCase(f[1]))continue;
    if(f[0].equals("cap")&&!connected&&safe&&stereo!=null)add(rows,Integer.parseInt(f[2]),Integer.decode(f[3]),f[4].replace('_',' '));
    if(f[0].equals("live")&&actual.equals("le")&&Integer.parseInt(f[4])>0){
     int us=Integer.parseInt(f[3]),oct=Integer.parseInt(f[2]);
     if(us>0)b.putString("timing",String.format(Locale.ROOT,"每路 %.1f kbps · 间隔 %.1f ms\n呈现延迟 %.1f ms（非端到端）",oct*8000.0/us,us/1000.0,Integer.parseInt(f[4])/1000.0).replace(".0 "," "));
    }
   }
  }catch(Exception x){Log.w("TwsRoute","read timing",x);}
  if(connected){
   Object s=deviceCall(stereo,"getCodecStatus"),cfg=read(s,"getCodecConfig");

   for(Object cap:(List<?>)read(s,"getCodecsSelectableCapabilities")){
    int t=num(cap,"getCodecType");
    add(rows,t,num(cap,"getSampleRate"),(String)cap.getClass().getMethod("getCodecName",int.class).invoke(null,t));
   }
   if(!rows.isEmpty()){
    StringBuilder cache=new StringBuilder();
    for(String key:rows.keySet())if(!key.equals("le"))cache.append(key).append('=').append(rows.get(key)).append('\n');
    if(cache.length()>0)prefs(app).edit().putString("caps"+dev.getAddress(),cache.toString()).apply();
   }
  }else if(safe&&stereo!=null&&rows.size()<=1){
   for(String line:prefs(app).getString("caps"+dev.getAddress(),"").split("\n")){
    String[] f=line.split("=",2);if(f.length==2&&f[0].matches("[0-9]+-[0-9]+")){
     rows.put(f[0],f[1]);
     if(CodecPlan.adaptive(f[1].split(" · ",2)[0]))adaptiveType=Integer.parseInt(f[0].split("-")[0]);
    }
   }
   if(rows.size()<=1&&ids.contains("0000110b-"))rows.put("br","经典蓝牙 · 自动协商");
  }
  boolean resumable=le!=null&&le.getConnectionState(dev)==2&&(Integer)deviceCall(le,"getGroupId")>=0;
  if(resumable&&actual.isEmpty()){
   b.putString("inactive","LE 已连接，未选为媒体输出");
  }
  if(pick!=null&&target!=null&&!rolling&&!closed&&rows.containsKey(pick)
       && dev.getBondState()==12&&dev.getAddress().equals(busyAddress)
       && app.getSystemService(android.media.AudioManager.class).getMode()==0){
   handoff.queue(pick,autoRate,SystemClock.elapsedRealtime());
   Log.i("TwsRoute","v63 queued latest media choice "+pick);
   b.putBoolean("queued",true);
  }
  if(pick!=null&&target==null&&!closed){
   Log.i("TwsRoute","v54 select "+pick+" actual="+actual);
   result="";
   if(!rows.containsKey(pick))result="请等待当前连接就绪";
   else if(pick.equals(actual)&&!(autoRate&&adaptiveKey(pick)&&!supportedRate(rows).endsWith("-0")&&!pick.equals(supportedRate(rows)))){
    LeReconnect.cancelRate(dev);prefs(app).edit().putString(dev.getAddress(),actual).apply();publish(app,dev,actual);
    result="当前已使用该协议";
   }
   else if(app.getSystemService(android.media.AudioManager.class).getMode()!=0)result="通话期间暂不切换";
   else if(busyAddress!=null)result="正在切换，请稍后再试";
   else if(!safe&&(resumable||"le".equals(actual)||"le".equals(pick)))result="请先启用关盒保护";
   else{previous=actual.isEmpty()?null:actual;try{String request=autoRate&&pick.contains("-")?pick.split("-")[0]+"-0":pick;
      explicitAdaptiveRate=adaptiveKey(pick)&&!autoRate;
      if(adaptiveKey(pick)){
       int desired=requestedRate(rows,Integer.parseInt(pick.split("-")[1]),autoRate);
       if(desired<0)throw new IllegalArgumentException("selected Adaptive rate not supported");
       request=adaptiveType+"-"+desired;
      }
      Log.i("TwsRoute","v65 selection "+pick+" -> "+request+" auto="+autoRate);
      begin(request,false);}catch(Throwable e){fail(e);}}
  }
  if(target!=null)b.putString("busy",b.getBoolean("queued")?"已记下最新选择，等待当前切换完成…":rolling?"正在恢复原协议…":"正在切换音频链路…");
  b.putString("result",result);b.putString("current",actual);
  b.putStringArray("keys",rows.keySet().toArray(new String[0]));
  b.putStringArray("labels",rows.values().toArray(new String[0]));
  return b;
 }
}
