package org.local.vivotws.ksu;
import android.app.Application;
import android.bluetooth.*;
import android.media.*;
import android.content.*;
import android.os.*;
import android.util.Log;
import java.io.File;
import java.nio.file.Files;
import java.util.UUID;

final class VolumeSync extends BluetoothGattCallback {
 static final String TAG="TwsRoute";
 static FileObserver observer;
 static final Handler h=new Handler(Looper.getMainLooper());
 static Application app;
 static AudioManager audio;
 static VolumeSync current;
 static boolean playing;
 static long lastCheck,lastPulse;
 static String attempted="";
 String recovery;
 int phase,counter;
 static long lastKey;


 static int generation;
 final BluetoothDevice device;
 final int target,previous,serial;
 final long expires;
 BluetoothGatt link;
 boolean sent;
 VolumeSync(BluetoothDevice d,int t,int prev,int seq){
  device=d;target=t;previous=prev;serial=seq;expires=SystemClock.elapsedRealtime()+900;
 }
 static int level(){return Math.round(audio.getStreamVolume(3)*255f/audio.getStreamMaxVolume(3));}
 static BluetoothDevice output()throws Exception{
  if(AudioRoute.busyAddress!=null||audio.getMode()!=AudioManager.MODE_NORMAL||audio.isStreamMute(3))return null;
  BluetoothAdapter a=app.getSystemService(BluetoothManager.class).getAdapter();
  BluetoothDevice match=null;
  for(Object item:(java.util.List<?>)a.getClass().getMethod("getActiveDevices",int.class).invoke(a,22)){
   if(item==null)continue;
   BluetoothDevice d=(BluetoothDevice)item;
   if(!HookRuntime.supported(d.getName())||d.getBondState()!=12||match!=null&&!match.equals(d))return null;
   match=d;
  }
  if(match!=null)for(AudioDeviceInfo d:audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS))
   if(d.getType()==AudioDeviceInfo.TYPE_BLE_HEADSET&&match.getAddress().equalsIgnoreCase(d.getAddress()))return match;
  return null;
 }
 static void schedule(int prev,int delay,String reason){
  try{
   if(prev<0&&(current!=null||SystemClock.elapsedRealtime()-lastCheck<1200||SystemClock.elapsedRealtime()-lastKey<800))return;
   if("volume".equals(reason))lastKey=SystemClock.elapsedRealtime();
   int seq=++generation,t=level();
   BluetoothDevice d=output();
   if(d==null||t<=0)return;
   h.postDelayed(()->{
    try{
     if(seq!=generation||level()!=t||!d.equals(output()))return;
     if(current!=null)current.close();
     VolumeSync v=new VolumeSync(d,t,prev,seq);
     if(reason.startsWith("stuck:"))v.recovery=reason.substring(6);
     current=v;lastCheck=SystemClock.elapsedRealtime();
     v.link=d.connectGatt(app,false,v,BluetoothDevice.TRANSPORT_LE,BluetoothDevice.PHY_LE_1M_MASK,h);
     Log.i(TAG,"VCS check "+reason+" target="+t+" prev="+prev);
     h.postDelayed(v::close,1600);
    }catch(Throwable e){if(current!=null)current.close();Log.w(TAG,"VCS open",e);}
   },delay);
  }catch(Throwable e){Log.w(TAG,"VCS schedule",e);}
 }
 void close(){
  if(current==this)current=null;
  if(link!=null){link.close();link=null;}
 }
 static volatile long lastCharge;
 static long lastTry;
 static void invalidate(){
  generation++;attempted="";
  if(current!=null)current.close();
 }
 static void resumeCheck(String why){
  int token=generation;
  h.postDelayed(()->{
   if(token==generation&&audio.getMode()==0&&audio.isMusicActive()&&AudioRoute.busyAddress==null)
    schedule(-1,80,why);
  },1350);
 }
 static final java.util.concurrent.atomic.AtomicBoolean reading=new java.util.concurrent.atomic.AtomicBoolean();
 static long lastEarbudQuery,lastNoHq;
 private static boolean eligible(BluetoothAdapter adapter,BluetoothDevice d,File dir)throws Exception{
  if(audio.getMode()!=AudioManager.MODE_NORMAL||AudioRoute.busyAddress!=null||current!=null
      ||!adapter.isEnabled()||d.getBondState()!=BluetoothDevice.BOND_BONDED
      ||!EarbudReadback.supported(d.getName())||!d.getAddress().equals(Files.readString(new File(dir,"case-auto").toPath()).trim()))return false;
  boolean active=false;
  for(int p:new int[]{2,22}){
   java.util.List<?> devs=(java.util.List<?>)adapter.getClass().getMethod("getActiveDevices",int.class).invoke(adapter,p);
   if(devs==null)continue;
   for(Object peer:devs){if(peer==null)continue;if(!d.equals(peer))return false;active=true;}
  }
  return active;
 }
 static final java.util.concurrent.ScheduledExecutorService watchdog=
   java.util.concurrent.Executors.newSingleThreadScheduledExecutor(r->{Thread t=new Thread(r,"TwsSocketDeadline");t.setDaemon(true);return t;});
 static String backoffPeer="";
 static int failures;
 static long retryAt;
 static void saveRow(File dir,String name,String text)throws Exception{
  File tmp=new File(dir,name+".new");
  Files.writeString(tmp.toPath(),text);
  Files.move(tmp.toPath(),new File(dir,name).toPath(),java.nio.file.StandardCopyOption.REPLACE_EXISTING,java.nio.file.StandardCopyOption.ATOMIC_MOVE);
 }
 static boolean controlBusy(File dir,String addr)throws Exception{
  File f=new File(dir,"timing");
  if(!f.isFile()||System.currentTimeMillis()-f.lastModified()>22000)return true;
  String key=addr.substring(12).toLowerCase(java.util.Locale.ROOT);
  java.util.List<String> rows=Files.readAllLines(f.toPath());
  int paths=0;boolean actual=false;
  for(String row:rows){
   if(row.equals("control "+key))return true;
   if(row.startsWith("path ")){paths++;actual=row.matches("path "+key+" BR (LE|-) (A2DP|LC3) busy");}
  }
  return paths!=1||!actual;
 }
 static void readEarbuds(File dir){
  long now=SystemClock.elapsedRealtime();
  if(audio.getMode()!=AudioManager.MODE_NORMAL||AudioRoute.busyAddress!=null||current!=null
     ||now-lastEarbudQuery<10000||!reading.compareAndSet(false,true))return;
  lastEarbudQuery=now;
  new Thread(()->{
   try{
    BluetoothAdapter adapter=app.getSystemService(BluetoothManager.class).getAdapter();
    String addr=Files.readString(new File(dir,"case-auto").toPath()).trim();
    BluetoothDevice dev=adapter.getRemoteDevice(addr);
    UUID uuid=UUID.fromString("00000837-d102-11e1-9b23-00025b00a5a5");
    if(!eligible(adapter,dev,dir)||!java.util.Arrays.toString(dev.getUuids()).contains(uuid.toString()))return;
    if(!addr.equals(backoffPeer)){backoffPeer=addr;failures=0;retryAt=0;lastNoHq=0;}
    long now0=SystemClock.elapsedRealtime();
    if(now0<retryAt)return;
    if(controlBusy(dir,addr)){
     saveRow(dir,"earbuds.err","peer "+addr+" "+System.currentTimeMillis()/1000+"\nbusy 1\n");
     retryAt=now0+12000;return;
    }
    StringBuilder report=new StringBuilder();
    String failure="";
    int valid=0;
    boolean model=false;
    try(BluetoothSocket socket=dev.createRfcommSocketToServiceRecord(uuid)){
     java.util.concurrent.Future<?> forceClose=watchdog.schedule(()->{try{socket.close();}catch(Exception ignored){}},4300,java.util.concurrent.TimeUnit.MILLISECONDS);
     boolean opened=false;
     try{
      if(controlBusy(dir,addr))return;
      socket.connect();opened=true;
      java.io.DataInputStream in=new java.io.DataInputStream(socket.getInputStream());
      java.io.OutputStream out=socket.getOutputStream();
      boolean gotHq=false,queryHq=lastNoHq==0||SystemClock.elapsedRealtime()-lastNoHq>180000;
      for(int cmd:EarbudReadback.queries()){
       if(cmd>=599&&!queryHq){report.append("deferred "+cmd+"\n");continue;}
       if(!eligible(adapter,dev,dir))return;
       out.write(EarbudReadback.request(cmd));out.flush();
       long until=SystemClock.elapsedRealtime()+320;
       String row=null;int frames=0;
       while(SystemClock.elapsedRealtime()<until&&frames<48){
        if(in.available()==0){SystemClock.sleep(12);continue;}
        frames++;row=EarbudReadback.response(cmd,in);if(row!=null)break;
       }
       if(row==null)row="timeout "+cmd;
       else if(!row.startsWith("invalid ")&&!row.startsWith("rejected "))valid++;
       report.append(row).append('\n');
       if(cmd==519&&row.startsWith("battery ")&&eligible(adapter,dev,dir)){
        String[] parts=row.split(" ");
        int left=Integer.parseInt(parts[1]),right=Integer.parseInt(parts[2]);
        if(left>=0&&right>=0){
         saveRow(dir,"charge.read",addr+" "+Math.min(left,right)+" "+left+" "+right+"\n");
         lastCharge=SystemClock.elapsedRealtime();
        }
       }
       if(cmd==521){
        model=row.startsWith("fw ");
        if(!model){failure="version 1";break;}
       }
       if(cmd>=599&&(row.startsWith("codec ")||row.startsWith("config ")||row.startsWith("index ")))gotHq=true;
       if(cmd==599&&!gotHq)lastNoHq=SystemClock.elapsedRealtime();
      }
     }catch(java.io.IOException e){
      failure=opened?"interrupted 1":"unavailable 1";
      Log.i(TAG,"v67 readback "+(opened?"read":"connect")+" "+e.getClass().getSimpleName());
     }finally{forceClose.cancel(false);}
    }catch(java.io.IOException e){
     failure="unavailable 1";Log.i(TAG,"v67 unreadable socket "+e.getClass().getSimpleName());
    }
    if(!eligible(adapter,dev,dir))return;
    String head="peer "+addr+" "+System.currentTimeMillis()/1000+"\n";
    if(model&&failure.isEmpty()){
     saveRow(dir,"earbuds.read",head+report);
     Files.deleteIfExists(new File(dir,"earbuds.err").toPath());
     failures=0;retryAt=0;
    }else if(!failure.isEmpty()){
     // A failed window never overwrites/re-dates the last validated result.
     saveRow(dir,"earbuds.err",head+failure+"\n");
     failures=Math.min(failures+1,3);retryAt=SystemClock.elapsedRealtime()+(15000L<<failures);
    }
    Log.i(TAG,"v67 paired status confirmed="+valid+"/"+EarbudReadback.queries().length+" failed="+!failure.isEmpty());
   }catch(Exception e){Log.w(TAG,"v67 paired status unavailable "+e.getClass().getSimpleName());}
   finally{reading.set(false);}
  },"TwsReadback").start();
 }
 static void readCharge(File dir){
  // The confirmed model uses the same worker for battery + earbud state.
  try{
   BluetoothAdapter adapter=app.getSystemService(BluetoothManager.class).getAdapter();
   String addr=Files.readString(new File(dir,"case-auto").toPath()).trim();
   if(EarbudReadback.supported(adapter.getRemoteDevice(addr).getName())){readEarbuds(dir);return;}
  }catch(Exception ignored){return;}

  long now=SystemClock.elapsedRealtime();
  if(audio.getMode()!=0||AudioRoute.busyAddress!=null||current!=null)return;
  if(now-lastTry<12000||lastCharge!=0&&now-lastCharge<45000)return;
  if(!reading.compareAndSet(false,true))return;
  lastTry=now;
  new Thread(()->{
   try{
    BluetoothAdapter a=app.getSystemService(BluetoothManager.class).getAdapter();
    if(audio.getMode()!=0||AudioRoute.busyAddress!=null)return;
    String addr=Files.readString(new File(dir,"case-auto").toPath()).trim();
    BluetoothDevice d=a.getRemoteDevice(addr);
    UUID uuid=UUID.fromString("00000837-d102-11e1-9b23-00025b00a5a5");
    if(d.getBondState()!=12||!HookRuntime.supported(d.getName())||!java.util.Arrays.toString(d.getUuids()).contains(uuid.toString()))return;
    if(!((java.util.List<?>)a.getClass().getMethod("getActiveDevices",int.class).invoke(a,22)).contains(d)&&!((java.util.List<?>)a.getClass().getMethod("getActiveDevices",int.class).invoke(a,2)).contains(d))return;
    try(BluetoothSocket sock=d.createRfcommSocketToServiceRecord(uuid)){
     h.postDelayed(()->{try{sock.close();}catch(Exception ignored){}},3000);
     sock.connect();
     java.io.DataInputStream in=new java.io.DataInputStream(sock.getInputStream());
     sock.getOutputStream().write(new byte[]{-1,4,0,0,0,27,2,7});
     for(int i=0;i<64;i++){
      if(in.readUnsignedByte()!=255)continue;
      in.readUnsignedByte();int flags=in.readUnsignedByte(),len=(flags&2)!=0?in.readUnsignedShort():in.readUnsignedByte();
      if(len>4096)return;
      int vendor=in.readUnsignedShort(),cmd=in.readUnsignedShort();
      byte[] buf=new byte[len];in.readFully(buf);if((flags&1)!=0)in.readUnsignedByte();
      if(vendor!=27||cmd!=0x8207||len<4||buf[0]!=0)continue;
      int l=buf[1]&255,r=buf[2]&255;
      if(l>100&&r>100)return;
      if(audio.getMode()!=0||AudioRoute.busyAddress!=null||d.getBondState()!=12)return;
      File tmp=new File(dir,"charge.tmp");
      Files.writeString(tmp.toPath(),addr+" "+Math.min(l,r)+" "+l+" "+r+"\n");
      Files.move(tmp.toPath(),new File(dir,"charge.read").toPath(),java.nio.file.StandardCopyOption.REPLACE_EXISTING,java.nio.file.StandardCopyOption.ATOMIC_MOVE);
      lastCharge=SystemClock.elapsedRealtime();Log.i(TAG,"SPP charge L="+l+" R="+r);return;
     }
    }
   }catch(Exception e){Log.w(TAG,"SPP charge unavailable "+e.getClass().getSimpleName());}
   finally{reading.set(false);}
  },"TwsCharge").start();
 }
 static void watch(Application a){
  app=a;audio=a.getSystemService(AudioManager.class);
  File dir=new File(app.getCacheDir(),"vivotws-ksu");
  observer=new FileObserver(dir,FileObserver.MOVED_TO){
   public void onEvent(int event,String path){
    if("earbuds-query".equals(path)){h.post(()->readEarbuds(dir));return;}
    if(!"timing".equals(path))return;
    try{
     File f=new File(dir,path);
     if(Math.abs(System.currentTimeMillis()-f.lastModified())>6000)return;
     java.util.List<String> lines=Files.readAllLines(f.toPath());
     h.post(()->LeReconnect.observe(app,lines));
     if(lines.contains("charge-query"))h.post(()->readCharge(dir));
     for(String line:lines)if(line.startsWith("vcp-timeout ")){
      h.post(()->{try{
       BluetoothDevice d=output();
       String[] parts=line.split(" ");
       if(parts.length!=5||d==null||!d.getAddress().toLowerCase(java.util.Locale.ROOT).endsWith(parts[1]))return;
       long age=System.currentTimeMillis()/1000-Long.parseLong(parts[4]);
       if(age<0||age>10||!"stuck".equals(parts[3])||attempted.equals(parts[2]))return;
       if(lastPulse!=0&&SystemClock.elapsedRealtime()-lastPulse<15000)return;
       schedule(-1,50,"stuck:"+parts[2]);
      }catch(Exception e){Log.w(TAG,"VCS timeout",e);}});
     }
    }catch(Exception e){Log.w(TAG,"VCS observer",e);}
   }
  };
  observer.startWatching();
  try{
   a.registerReceiver(new BroadcastReceiver(){
    public void onReceive(Context c,Intent i){
     if(i.getIntExtra("android.media.EXTRA_VOLUME_STREAM_TYPE",-1)!=3)return;
     int prev=i.getIntExtra("android.media.EXTRA_PREV_VOLUME_STREAM_VALUE",-1);
     int val=i.getIntExtra("android.media.EXTRA_VOLUME_STREAM_VALUE",-1);
     int max=audio.getStreamMaxVolume(3);
     if(prev==val||max<=0)return;
     if(val!=audio.getStreamVolume(3)||prev<0)return;
     schedule(Math.round(prev*255f/max),45,"volume");
    }
   },new IntentFilter("android.media.VOLUME_CHANGED_ACTION"),Context.RECEIVER_NOT_EXPORTED);
   audio.registerAudioPlaybackCallback(new AudioManager.AudioPlaybackCallback(){
    public void onPlaybackConfigChanged(java.util.List<AudioPlaybackConfiguration> configs){
     boolean active=audio.isMusicActive();
     if(active&&!playing){schedule(-1,250,"resume");resumeCheck("resume-late");}
     if(!active&&playing)invalidate();
     playing=active;
    }
   },h);
   Log.i(TAG,"VCS event monitor ready v59");
   audio.addOnModeChangedListener(a.getMainExecutor(),mode->{
    invalidate();playing=false;
    Log.i(TAG,"audio mode="+mode);
    if(mode==AudioManager.MODE_NORMAL)resumeCheck("after-call");
   });
  }catch(Throwable e){Log.w(TAG,"VCS events",e);}
 }
 boolean routed()throws Exception{return current==this&&serial==generation&&target==level()&&device.equals(output());}
 UUID id(String s){return UUID.fromString("0000"+s+"-0000-1000-8000-00805f9b34fb");}
 public void onConnectionStateChange(BluetoothGatt g,int s,int state){try{if(s==0&&state==2)g.discoverServices();}catch(Exception e){Log.w(TAG,"VCS connect",e);}}
 public void onServicesDiscovered(BluetoothGatt g,int s){
  try{BluetoothGattService v=g.getService(id("1844"));if(s==0&&v!=null)g.readCharacteristic(v.getCharacteristic(id("2b7d")));}catch(Exception e){Log.w(TAG,"VCS read",e);}
 }
 public void onCharacteristicRead(BluetoothGatt g,BluetoothGattCharacteristic c,byte[] b,int s){
  try{
   if(s!=0||b.length!=3||!routed()){close();return;}
   int now=b[0]&255,req=target;
   Log.i(TAG,"VCS actual="+now+" target="+req+" sent="+sent);
   if(phase==1){
    // Restore only our single-unit change, never a changed user setting.
    if(b[1]==0&&now==target-1&&(b[2]&255)==((counter+1)&255)&&SystemClock.elapsedRealtime()<expires){
     phase=2;write(g,c,b[2],target);
    }else close();
    return;
   }
   if(recovery!=null&&phase==0&&now==target&&target>1&&b[1]==0){
    if(SystemClock.elapsedRealtime()>=expires-400){close();return;}
    attempted=recovery;lastPulse=SystemClock.elapsedRealtime();
    counter=b[2]&255;phase=1;
    Log.i(TAG,"VCS recover operation="+recovery+" level="+target);
    write(g,c,b[2],target-1);return;
   }
   // Never replay an old increase on resume. Limit an upward correction to one fresh key step.
   boolean up=(previous>0||(previous==0&&now==0&&target<=16))&&target>previous&&target>now+1&&SystemClock.elapsedRealtime()<expires;
   if(up)req=Math.min(target,now+Math.min(16,target-previous));
   // Let the system VCP transaction settle, then confirm a persistent mismatch.
   if(!sent&&phase==0&&b[1]==0&&req>0&&(req+1<now||up)){
    phase=3;
    h.postDelayed(()->{try{
     if(!routed()||SystemClock.elapsedRealtime()>=expires||!g.readCharacteristic(c))close();
    }catch(Exception e){close();}},75);
    return;
   }
   if(!sent&&phase==3&&b[1]==0&&req>0&&SystemClock.elapsedRealtime()<expires&&(req+1<now||up)){
    write(g,c,b[2],req);
   }else close();
  }catch(Exception e){Log.w(TAG,"VCS sync",e);}
 }
 void write(BluetoothGatt g,BluetoothGattCharacteristic c,byte change,int req){
  sent=true;
  int rc=g.writeCharacteristic(c.getService().getCharacteristic(id("2b7e")),new byte[]{4,change,(byte)req},BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT);
  Log.i(TAG,"VCS set phase="+phase+" level="+req+" rc="+rc);
  if(rc!=0)close();
 }
 public void onCharacteristicWrite(BluetoothGatt g,BluetoothGattCharacteristic c,int s){
  Log.i(TAG,"VCS write status="+s);
  if(s!=0){close();return;}
  h.postDelayed(()->{try{
   if(!routed()||!g.readCharacteristic(c.getService().getCharacteristic(id("2b7d"))))close();
  }catch(Exception e){close();Log.w(TAG,"VCS verify",e);}},phase==1?35:150);
 }
}
