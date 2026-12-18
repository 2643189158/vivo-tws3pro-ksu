package org.local.vivotws.ksu;
import android.app.Application;
import android.bluetooth.*;
import android.content.*;
import android.os.*;
import android.util.Log;
import java.io.File;
import java.util.*;
final class LeReconnect {
 static final String TAG="TwsRoute";
 static final Map<String,Long> attempts=new HashMap<>();
 static final Map<String,Long> opened=new HashMap<>();
 static final Map<String,Integer> restores=new HashMap<>();
 private static final class WaitingRate {
  final String key;final long at=SystemClock.elapsedRealtime();
  WaitingRate(String k){key=k;}
 }
 private static final java.util.concurrent.ConcurrentHashMap<String,WaitingRate> rates=new java.util.concurrent.ConcurrentHashMap<>();
 static void cancelRate(BluetoothDevice d){rates.remove(d.getAddress());}
 static void deferRate(Application app,BluetoothDevice d,String key){
  WaitingRate requested=new WaitingRate(key);
  rates.put(d.getAddress(),requested);
  Handler h=new Handler(Looper.getMainLooper());
  h.postDelayed(()->resumeRate(app,d),150);
  h.postDelayed(()->rates.remove(d.getAddress(),requested),300100);
 }
 private static void resumeRate(Application app,BluetoothDevice device){
  String address=device.getAddress();
  WaitingRate saved=rates.get(address);
  if(saved==null||AudioRoute.busyAddress!=null||device.getBondState()!=12)return;
  AudioRoute r=new AudioRoute(app,device);
  r.handler.postDelayed(new Runnable(){
   int n;
   public void run(){
    boolean keep=false;
    try{
     if(saved!=rates.get(address))return;
     if((r.stereo==null||r.le==null)&&++n<5){r.handler.postDelayed(this,200);keep=true;return;}
     String actual=r.current();
     if(!(r.stereo instanceof BluetoothA2dp)||!r.adaptiveKey(actual)||actual.equals(saved.key))return;
     boolean active=((BluetoothA2dp)r.stereo).isA2dpPlaying(device);
     if(!CodecPlan.mayResume(SystemClock.elapsedRealtime()-saved.at,device.getBondState()==12,
        device.equals(AudioRoute.read(r.stereo,"getActiveDevice"))&&!r.leActive(),active,
        app.getSystemService(android.media.AudioManager.class).getMode()==0,AudioRoute.busyAddress!=null,
        saved.key.equals(r.adaptiveRate())))return;
     if(!rates.remove(address,saved))return;
     Log.i(TAG,"v63 resume Adaptive negotiation "+saved.key);
     r.query(saved.key,true);
     if(r.target!=null){r.handler.postDelayed(r::close,75000);keep=true;}
    }catch(Exception e){Log.w(TAG,"v63 deferred rate",e);}
    finally{if(!keep)r.close();}
   }
  },200);
 }
 static void observe(Application app,List<String> lines){
  if(AudioRoute.busyAddress!=null)return;
  // A fresh wear event can recover a missed ACL notification only for a pending route.
  for(String line:lines)if(line.startsWith("worn ")){
   try{
    String[] e=line.split(" ");
    long age=System.currentTimeMillis()/1000-Long.parseLong(e[2]);
    if(age<0||age>10||!lines.stream().anyMatch(x->x.startsWith("path "+e[1]+" ")&&x.endsWith(" pending idle")))continue;
    String addr=java.nio.file.Files.readString(new File(app.getCacheDir(),"vivotws-ksu/case-auto").toPath()).trim();
    if(!addr.toLowerCase(Locale.ROOT).endsWith(e[1]))continue;
    BluetoothDevice d=app.getSystemService(BluetoothManager.class).getAdapter().getRemoteDevice(addr);
    if(d.getBondState()==12&&classic(AudioRoute.saved(app,d)))restoreClassic(app,d,AudioRoute.saved(app,d));
   }catch(Exception ignored){}
  }
  if(opened.isEmpty())return;
  try{
   BluetoothAdapter a=app.getSystemService(BluetoothManager.class).getAdapter();
   for(String address:new ArrayList<>(opened.keySet())){
    if(SystemClock.elapsedRealtime()-opened.get(address)>60000){opened.remove(address);continue;}
    String suffix=address.substring(12).toLowerCase(Locale.ROOT);
    for(String line:lines)if(line.startsWith("path "+suffix+" ")&&(line.endsWith(" LE LC3 busy")||line.endsWith(" LE pending idle"))){
     BluetoothDevice d=a.getRemoteDevice(address);
     if(d.getBondState()==12)restoreClassic(app,d,AudioRoute.saved(app,d));
    }
   }
  }catch(Exception e){Log.w(TAG,"route observation",e);}
 }
 static boolean classic(String key){return key.matches("[0-9]+-[0-9]+");}
 static void restoreClassic(Application app,BluetoothDevice device,String key){
  if(!classic(key))return;
  String address=device.getAddress();
  long now=SystemClock.elapsedRealtime();
  if(now-attempts.getOrDefault(address,-60000L)<7500||restores.getOrDefault(address,0)>=2)return;
  attempts.put(address,now);
  AudioRoute route=new AudioRoute(app,device);
  Handler h=new Handler(Looper.getMainLooper());
  h.postDelayed(new Runnable(){
   int tries;
   public void run(){
    try{
     if(AudioRoute.busyAddress!=null||device.getBondState()!=12||!key.equals(AudioRoute.saved(app,device))
       ||app.getSystemService(android.media.AudioManager.class).getMode()!=0){route.close();return;}
   for(int id:new int[]{2,22})for(Object x:(List<?>)route.adapter.getClass().getMethod("getActiveDevices",int.class).invoke(route.adapter,id))
      if(x!=null&&!device.equals(x)){route.close();return;}
     String active=route.current();
     if((route.stereo==null||active.isEmpty()||("le".equals(active)&&!route.guarded()))&&tries++<6){h.postDelayed(this,750);return;}
      if(route.stereo==null||route.stereo.getConnectionState(device)!=BluetoothProfile.STATE_CONNECTED
         ||(Integer)route.deviceCall(route.stereo,"getConnectionPolicy")!=100
         || !Boolean.TRUE.equals(AudioRoute.read(device,"isConnected"))){route.close();return;}
     boolean rateMismatch=route.adaptiveKey(key)&&route.adaptiveKey(active)&&!active.equals(route.adaptiveRate())&&route.desiredRate()!=0;
     if(rateMismatch||!active.startsWith(key.split("-")[0]+"-")){
      restores.put(address,restores.getOrDefault(address,0)+1);
      Bundle result=route.query(rateMismatch?active:key,true);
      Log.i(TAG,"restore classic "+key+" from "+active+" "+result.getString("result",""));
     }
    }catch(Exception e){Log.w(TAG,"restore",e);}
    h.postDelayed(route::close,75000);
   }
  },2500);
 }
 static void listen(final Application app){
  VolumeSync.watch(app); LeDiscovery.install(app);
  BroadcastReceiver r=new BroadcastReceiver(){
   public void onReceive(Context c,Intent i){
    try{
     boolean down=BluetoothDevice.ACTION_ACL_DISCONNECTED.equals(i.getAction());
     
     BluetoothDevice device=i.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE,BluetoothDevice.class);
     if(device==null||!HookRuntime.supported(device.getName()))return;
     if(BluetoothA2dp.ACTION_PLAYING_STATE_CHANGED.equals(i.getAction())){
      if(i.getIntExtra(BluetoothProfile.EXTRA_STATE,-1)==BluetoothA2dp.STATE_PLAYING)resumeRate(app,device);
      return;
     }
     if(BluetoothDevice.ACTION_BOND_STATE_CHANGED.equals(i.getAction())){
      if(device.getBondState()==BluetoothDevice.BOND_NONE){
       String addr=device.getAddress();
       AudioRoute.publish(app,device,"");AudioRoute.prefs(app).edit().remove(addr).apply();
       cancelRate(device);attempts.remove(addr);opened.remove(addr);restores.remove(addr);

      }
      return;
     }
     if(device.getBondState()!=12)return;
     if(down){
      new Handler(Looper.getMainLooper()).postDelayed(()->{
       try{
        if(AudioRoute.busyAddress!=null||device.getBondState()!=12||Boolean.TRUE.equals(AudioRoute.read(device,"isConnected")))return;
        String address=device.getAddress();
        cancelRate(device);opened.remove(address);attempts.remove(address);restores.remove(address);
        VolumeSync.invalidate();VolumeSync.lastCharge=0;
       }catch(Exception e){Log.w(TAG,"clear disconnected state",e);}
      },1500);
      return;
     }
     File flag=new File(app.getCacheDir(),"vivotws-ksu/case-auto");
     boolean auto=flag.isFile()&&device.getAddress().equals(new String(java.nio.file.Files.readAllBytes(flag.toPath()),"US-ASCII").trim());
     BluetoothAdapter a=app.getSystemService(BluetoothManager.class).getAdapter();
     if(AudioRoute.busyAddress!=null)return;
     String ids=Arrays.toString(device.getUuids());
     String key=AudioRoute.saved(app,device);
     if(key.isEmpty()||key.equals("le")){
      if(!ids.contains("0000184e-"))return;
      if(!auto){
       if(!key.equals("le"))return;
       if(!ids.contains("00001846-"))return;
      }
     }
     if(classic(key)){
      String id=device.getAddress();
      long now=SystemClock.elapsedRealtime();
      if(now-opened.getOrDefault(id,-60001L)>60000){
       opened.put(id,now);restores.remove(id);attempts.remove(id);
      }
      restoreClassic(app,device,key);return;
     }
    }catch(Throwable t){Log.w(TAG,"LC3 case receiver",t);}
   }
  };
  IntentFilter events=new IntentFilter(BluetoothDevice.ACTION_ACL_CONNECTED);
  events.addAction(BluetoothDevice.ACTION_ACL_DISCONNECTED);events.addAction(BluetoothDevice.ACTION_BOND_STATE_CHANGED);
  events.addAction(BluetoothA2dp.ACTION_PLAYING_STATE_CHANGED);
  app.registerReceiver(r,events,Context.RECEIVER_EXPORTED);
  try{
   BluetoothAdapter adapter=app.getSystemService(BluetoothManager.class).getAdapter();
   for(BluetoothDevice paired:adapter.getBondedDevices())AudioRoute.publish(app,paired,AudioRoute.saved(app,paired));
   for(int id:new int[]{2,22})for(Object x:(List<?>)adapter.getClass().getMethod("getActiveDevices",int.class).invoke(adapter,id)){
    if(x instanceof BluetoothDevice){
     BluetoothDevice d=(BluetoothDevice)x;
     if(HookRuntime.supported(d.getName())){
      opened.put(d.getAddress(),SystemClock.elapsedRealtime());
      restoreClassic(app,d,AudioRoute.saved(app,d));
     }
    }
   }
  }catch(Exception e){Log.w(TAG,"startup route",e);}
  Log.i(TAG,"LC3 case listener ready v55");
  try{
   File live=new File(app.getCacheDir(),"vivotws-ksu/timing");
   if(Math.abs(System.currentTimeMillis()-live.lastModified())<6000)observe(app,java.nio.file.Files.readAllLines(live.toPath()));
  }catch(Exception ignored){}
 }
}
