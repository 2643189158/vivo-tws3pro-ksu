package org.local.vivotws.ksu;

import android.app.Application;
import android.bluetooth.*;
import android.content.*;
import android.os.*;
import android.util.Log;
import java.io.File;
import java.lang.reflect.*;
import java.nio.file.Files;
import java.util.*;
import static android.bluetooth.BluetoothDevice.*;
import static org.local.vivotws.ksu.LeDiscovery.id;

// PJZ110 Android 17: query the live, bonded sink when SDP omitted the LE services.
// No bonding, profile policy change, UUID broadcast or persistent config edit.
final class LiveServices extends BluetoothGattCallback {
    private static final String TAG="TwsServices";
    private final Application app;
    private final BluetoothDevice device;
    private final File key, marker;
    private final Handler h=new Handler(Looper.getMainLooper());
    private BluetoothGatt session;
    private boolean validated;
    private boolean supplied;
    private long last=-60000;
    private final Runnable timeout=()->{if(!validated)close("probe timeout");};
    private final Runnable check=this::check;
    static void install(Application a,File key,String addr){
        try{
            if(!"PJZ110".equals(Build.MODEL)||Build.VERSION.SDK_INT!=37)return;
            new LiveServices(a,key,addr);
        }catch(Throwable t){Log.w(TAG,"install",t);}
    }
    private boolean armed;
    private long epoch;
    private File edge;
    private static final String EDGE="VivoTwsKsu";
    private void signalOpen(){
        if(!armed)return;
        try{
            if(!target()||(!device.isConnected(1)&&!device.isConnected(2)))return;
            armed=false;
            String value=android.os.Process.myPid()+" "+System.currentTimeMillis()+" "+device.getAddress();
            Files.writeString(edge.toPath(),value+"\n");
            Log.i(EDGE,"v76 open edge");
        }catch(Exception e){Log.w(EDGE,"open event",e);}
    }
    private void mediaEarly(long generation){
        try{
            if(generation!=epoch||!target()||!device.isConnected(1)||!AudioRoute.classicPreference(app,device)
              ||app.getSystemService(android.media.AudioManager.class).getMode()!=0)return;
            BluetoothAdapter adapter=app.getSystemService(BluetoothManager.class).getAdapter();
            adapter.getProfileProxy(app,new BluetoothProfile.ServiceListener(){
                public void onServiceDisconnected(int id){}
                public void onServiceConnected(int id,BluetoothProfile p){
                    try{
                        if(generation!=epoch||!target()||!device.isConnected(1)||!AudioRoute.classicPreference(app,device)
                            ||app.getSystemService(android.media.AudioManager.class).getMode()!=0
                            ||p.getConnectionState(device)!=0||!p.getConnectedDevices().isEmpty())return;
                        for(int profile:new int[]{2,22})
                            for(Object active:(List<?>)adapter.getClass().getMethod("getActiveDevices",int.class).invoke(adapter,profile))
                                if(active!=null)return;
                        if(!Integer.valueOf(100).equals(p.getClass().getMethod("getConnectionPolicy",BluetoothDevice.class).invoke(p,device)))return;
                        Object result=p.getClass().getMethod("connect",BluetoothDevice.class).invoke(p,device);
                        Log.i(EDGE,"v76 early A2DP requested="+result);
                    }catch(Throwable t){Log.w(EDGE,"v76 media",t);}
                    finally{adapter.closeProfileProxy(id,p);}
                }
            },BluetoothProfile.A2DP);
        }catch(Throwable t){Log.w(EDGE,"v76 media proxy",t);}
    }
    private boolean newSession;
    private void acl(Intent i){
        try{
            if(ACTION_ACL_DISCONNECTED.equals(i.getAction())){
                if(!device.isConnected(1)&&!device.isConnected(2)){
                    epoch++;armed=true;newSession=true;
                    Log.i(EDGE,"v76 both transports down");
                }
            }else if(ACTION_ACL_CONNECTED.equals(i.getAction())&&target()){
                long token=epoch;
                if(i.getIntExtra(EXTRA_TRANSPORT,0)==TRANSPORT_BREDR){
                    signalOpen();
                    if(newSession){newSession=false;h.postDelayed(()->mediaEarly(token),300);}
                }else h.postDelayed(()->{if(token==epoch)signalOpen();},450);
            }
        }catch(Throwable t){Log.w(EDGE,"v76 ACL event",t);}
    }
    private LiveServices(Application a,File key,String addr)throws Exception{
        this.app=a;this.key=key;
        marker=new File(key.getParentFile(),"live-uuids");
        marker.delete();
        device=a.getSystemService(BluetoothManager.class).getAdapter().getRemoteDevice(addr);
        edge=new File(key.getParentFile(),"open-edge");
        Files.writeString(edge.toPath(),"");
        armed=newSession=!device.isConnected(1)&&!device.isConnected(2);
        IntentFilter f=new IntentFilter(ACTION_BOND_STATE_CHANGED);
        f.addAction(ACTION_ACL_CONNECTED);f.addAction(ACTION_ACL_DISCONNECTED);
        f.addAction(BluetoothAdapter.ACTION_STATE_CHANGED);
        a.registerReceiver(new BroadcastReceiver(){
            public void onReceive(Context c,Intent i){
                if(BluetoothAdapter.ACTION_STATE_CHANGED.equals(i.getAction())){
                    if(i.getIntExtra(BluetoothAdapter.EXTRA_STATE,-1)!=BluetoothAdapter.STATE_ON)close("adapter off");
                    else schedule(1800);
                    return;
                }
                if(!device.equals(i.getParcelableExtra(EXTRA_DEVICE,BluetoothDevice.class)))return;
                acl(i);
                if(ACTION_BOND_STATE_CHANGED.equals(i.getAction())&&i.getIntExtra(EXTRA_BOND_STATE,0)!=BOND_BONDED){
                    close("bond changed");last=-60000;return;
                }
                if(ACTION_ACL_DISCONNECTED.equals(i.getAction())){
                    if(i.getIntExtra(EXTRA_TRANSPORT,0)==TRANSPORT_LE)close("LE down");
                    if(!device.isConnected(TRANSPORT_BREDR))last=-60000;
                    return;
                }
                schedule(2200);
            }
        },f,Context.RECEIVER_EXPORTED);
        schedule(700);
    }
    private void schedule(long delay){h.removeCallbacks(check);h.postDelayed(check,delay);}
    private boolean target()throws Exception{
        return key.isFile()&&device.getAddress().equals(Files.readString(key.toPath()).trim())
            &&device.getBondState()==BOND_BONDED&&"vivo TWS 3 Pro".equalsIgnoreCase(device.getName());
    }
    private boolean secure()throws Exception{
        if(!target()||!device.isConnected(TRANSPORT_LE))return false;
        EncryptionStatus e=device.getEncryptionStatus(TRANSPORT_LE);
        return e!=null&&e.getAlgorithm()==ENCRYPTION_ALGORITHM_AES&&e.getKeySize()>=7&&e.getKeySize()<=16;
    }
    private boolean visible(){
        ParcelUuid[] uu=device.getUuids();
        return uu!=null&&Arrays.asList(uu).containsAll(Arrays.asList(new ParcelUuid(id("184e")),new ParcelUuid(id("1850"))));
    }
    private void check(){
        try{
            if(!target()){close("inactive");return;}
            if(session!=null){
                if(validated){
                    if(!secure()){close("link lost");return;}
                    publish(session);
                    schedule(15000);
                }
                return;
            }
            if(!device.isConnected(TRANSPORT_BREDR)&&!device.isConnected(TRANSPORT_LE))return;
            if(visible()&&!supplied)return;
            if(SystemClock.elapsedRealtime()-last<45000)return;
            if(app.getSystemService(android.media.AudioManager.class).getMode()!=0){schedule(10000);return;}
            last=SystemClock.elapsedRealtime();
            Log.i(TAG,"secure discovery start");
            session=device.connectGatt(app,false,this,TRANSPORT_LE,BluetoothDevice.PHY_LE_1M_MASK,h);
            h.postDelayed(timeout,16000);
        }catch(Throwable t){Log.w(TAG,"probe",t);close("unavailable");}
    }
    private void close(String why){
        h.removeCallbacks(check);h.removeCallbacks(timeout);
        BluetoothGatt old=session;session=null;validated=false;marker.delete();
        if(old!=null)try{old.close();Log.i(TAG,why);}catch(Throwable t){Log.w(TAG,"close",t);}
    }
    public void onConnectionStateChange(BluetoothGatt g,int s,int state){
        if(g!=session)return;
        if(s!=0||state==0){close("GATT ended "+s);return;}
        if(state==2)discover(g);
    }
    private void discover(BluetoothGatt g){
        if(g!=session)return;
        try{
            if(!secure()){h.postDelayed(()->discover(g),400);return;}
            if(!g.discoverServices())close("discover rejected");
        }catch(Throwable t){Log.w(TAG,"discover",t);close("discover error");}
    }
    private static BluetoothGattService primary(BluetoothGatt g,String uuid){
        BluetoothGattService s=g.getService(id(uuid));
        return s!=null&&s.getType()==BluetoothGattService.SERVICE_TYPE_PRIMARY?s:null;
    }
    public void onServicesDiscovered(BluetoothGatt g,int status){
        if(g!=session)return;
        try{
            BluetoothGattService ascs=primary(g,"184e"),pacs=primary(g,"1850");
            if(status!=0||!secure()||ascs==null||ascs.getCharacteristic(id("2bc4"))==null||pacs==null){
                close("no verified sink "+status);return;
            }
            BluetoothGattCharacteristic sink=pacs.getCharacteristic(id("2bc9"));
            if(sink==null||!g.readCharacteristic(sink))close("PAC unavailable");
        }catch(Throwable t){Log.w(TAG,"services",t);close("read error");}
    }
    public void onCharacteristicRead(BluetoothGatt g,BluetoothGattCharacteristic ch,byte[] value,int status){
        if(g!=session)return;
        try{
            if(status!=0||!id("2bc9").equals(ch.getUuid())||!LeDiscovery.lc3(value)||!secure()){
                close("unverified PAC "+status);return;
            }
            Log.i(TAG,"encrypted LC3 sink verified");
            publish(g);
            validated=true;h.removeCallbacks(timeout);schedule(15000);
        }catch(Throwable t){Log.w(TAG,"publish",t);close("unavailable");}
    }
    private static Object field(Class<?> cls,Object o,String name)throws Exception{
        Field f=cls.getDeclaredField(name);f.setAccessible(true);return f.get(o);
    }
    private static Object call(Object o,String name,Class<?> arg,Object value)throws Exception{
        Method m=arg==null?o.getClass().getDeclaredMethod(name):o.getClass().getDeclaredMethod(name,arg);
        m.setAccessible(true);return arg==null?m.invoke(o):m.invoke(o,value);
    }
    private void publish(BluetoothGatt g)throws Exception{
        Class<?> cls=app.getClassLoader().loadClass("com.android.bluetooth.btservice.AdapterService");
        Object service=field(cls,null,"sAdapterService");
        Object remotes=call(service,"getRemoteDevices",null,null);
        Object props=call(remotes,"getDeviceProperties",BluetoothDevice.class,device);
        Set<ParcelUuid> found=new LinkedHashSet<>();
        for(String n:new String[]{"1844","1846","184e","1850"}){
            BluetoothGattService s=primary(g,n);
            if(s!=null)found.add(new ParcelUuid(s.getUuid()));
        }
        if(!secure()||props==null||primary(g,"184e")==null||primary(g,"1850")==null)throw new IllegalStateException("stale discovery");
        synchronized(field(remotes.getClass(),remotes,"mObject")){
            ParcelUuid[] old=(ParcelUuid[])call(props,"getUuidsLe",null,null);
            Set<ParcelUuid> ids=new LinkedHashSet<>();
            if(old!=null)Collections.addAll(ids,old);
            if(ids.addAll(found)){call(props,"setUuidsLe",ParcelUuid[].class,ids.toArray(new ParcelUuid[0]));supplied=true;}
        }
        boolean ok=visible();
        if(!marker.exists()||!ok)Log.i(TAG,"LE services="+found.size()+" framework readback="+ok);
        if(ok){if(!marker.exists())Files.writeString(marker.toPath(),android.os.Process.myPid()+" "+device.getAddress()+"\n");else marker.setLastModified(System.currentTimeMillis());}
        else marker.delete();
    }
}
