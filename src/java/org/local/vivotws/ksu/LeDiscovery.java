package org.local.vivotws.ksu;

import android.app.Application;
import android.bluetooth.*;
import android.content.*;
import android.os.*;
import android.util.Log;
import java.io.File;
import java.nio.file.*;
import java.util.*;

final class LeDiscovery extends BluetoothGattCallback {
 static final Handler h=new Handler(Looper.getMainLooper());
 static final Map<String,Long> visited=new HashMap<>();
 static final String TAG="TwsRoute";
 final Application app;
 final BluetoothDevice d;
 BluetoothGatt g;
 boolean done;
 String services="";
 LeDiscovery(Application a,BluetoothDevice device){app=a;d=device;}
 static File file(Application a,BluetoothDevice d){
  return new File(a.getCacheDir(),"vivotws-ksu/pac-"+d.getAddress().replace(":",""));
 }
 static void install(Application a){
  IntentFilter filter=new IntentFilter(BluetoothDevice.ACTION_BOND_STATE_CHANGED);
  filter.addAction(BluetoothDevice.ACTION_ACL_CONNECTED);
  a.registerReceiver(new BroadcastReceiver(){
   public void onReceive(Context c,Intent i){
    BluetoothDevice d=i.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE,BluetoothDevice.class);
    if(d==null)return;
    if(BluetoothDevice.ACTION_BOND_STATE_CHANGED.equals(i.getAction())){
     visited.remove(d.getAddress());file(a,d).delete();
     if(d.getBondState()==BluetoothDevice.BOND_NONE){
      AudioRoute.prefs(a).edit().remove(d.getAddress()).remove("caps"+d.getAddress()).apply();
     }
    }
    h.postDelayed(()->scan(a),4500);
   }
  },filter,Context.RECEIVER_EXPORTED);
  h.postDelayed(()->scan(a),1800);
 }
 static void scan(Application a){
  try{
   BluetoothAdapter b=a.getSystemService(BluetoothManager.class).getAdapter();
   if(!b.isEnabled()||AudioRoute.busyAddress!=null)return;
   for(BluetoothDevice d:b.getBondedDevices()){
    if(!HookRuntime.supported(d.getName())||!(Boolean)d.getClass().getMethod("isConnected").invoke(d))continue;
    long now=SystemClock.elapsedRealtime();
    if(now-visited.getOrDefault(d.getAddress(),-60000L)<45000)continue;
    File prior=file(a,d);
    if(prior.isFile()&&Math.abs(System.currentTimeMillis()-prior.lastModified())<1800000
       &&Files.readString(prior.toPath()).startsWith("LC3 ")&&Arrays.toString(d.getUuids()).contains("0000184e-"))continue;
    visited.put(d.getAddress(),now);
    LeDiscovery p=new LeDiscovery(a,d);
    file(a,d).delete();
    p.g=d.connectGatt(a,false,p,BluetoothDevice.TRANSPORT_LE);
    h.postDelayed(()->p.finish("timeout"),14000);
    Log.i(TAG,"LE probe start "+d.getAddress().substring(12));
   }
  }catch(Exception e){Log.w(TAG,"LE probe unavailable",e);}
 }
 static UUID id(String n){return UUID.fromString("0000"+n+"-0000-1000-8000-00805f9b34fb");}
 synchronized void finish(String state){
  if(done)return;
  done=true;
  try{
   if(g!=null)g.close();
   if(d.getBondState()!=12)return;
   File out=file(app,d),tmp=new File(out+".tmp");
   Files.write(tmp.toPath(),(state+"\n").getBytes("US-ASCII"));
   Files.move(tmp.toPath(),out.toPath(),StandardCopyOption.ATOMIC_MOVE,StandardCopyOption.REPLACE_EXISTING);
   Log.i(TAG,"LE probe "+d.getAddress().substring(12)+" "+state);
  }catch(Exception e){Log.w(TAG,"LE probe result",e);}
 }
 public void onConnectionStateChange(BluetoothGatt c,int s,int state){
  try{
   if(s!=0||state==0)finish("disconnect-"+s);
   else if(state==2&&!c.discoverServices())finish("discovery-failed");
  }catch(Exception e){finish("connect-error");}
 }
 public void onServicesDiscovered(BluetoothGatt c,int s){
  try{
   if(s!=0){finish("discovery-"+s);return;}
   BluetoothGattService pac=c.getService(id("1850")),asc=c.getService(id("184e"));
   if(pac==null||asc==null||asc.getCharacteristic(id("2bc4"))==null){finish("no-sink");return;}
   for(String n:new String[]{"1844","1846","184e","1850"})if(c.getService(id(n))!=null)services+=" "+n;
   BluetoothGattCharacteristic sink=pac.getCharacteristic(id("2bc9"));
   if(sink==null||!c.readCharacteristic(sink))finish("read-failed");
  }catch(Exception e){finish("services-error");}
 }
 static boolean lc3(byte[] b){
  if(b==null||b.length<1)return false;
  int i=1; boolean valid=false;
  for(int r=0;r<(b[0]&255);r++){
   if(i+6>b.length)return false;
   boolean standard=b[i]==6&&b[i+1]==0&&b[i+2]==0&&b[i+3]==0&&b[i+4]==0;
   i+=5;int size=b[i++]&255;i+=size;
   if(i>=b.length)return false;
   i+=1+(b[i]&255);
   if(i>b.length)return false;
   valid|=standard&&size>0;
  }
  return valid;
 }
 public void onCharacteristicRead(BluetoothGatt c,BluetoothGattCharacteristic k,byte[] b,int s){
  finish(s!=0?"read-"+s:lc3(b)?"LC3"+services:"no-lc3");
 }
}
