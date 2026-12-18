package org.local.vivotws.ksu;

import android.app.Application;
import android.content.SharedPreferences;
import android.content.pm.ApplicationInfo;
import android.os.Handler;
import android.os.Looper;
import android.os.ParcelFileDescriptor;
import android.util.Log;
import io.github.libxposed.api.XposedInterface;
import io.github.libxposed.api.XposedModule;
import io.github.libxposed.api.XposedModuleInterface;
import java.io.File;
import java.io.FileNotFoundException;
import java.lang.reflect.Constructor;
import java.lang.reflect.Executable;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import java.lang.reflect.Modifier;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

/** Implements the small hook API used by the existing BtRemix adapters using our own native engine. */
public final class HookRuntime implements XposedInterface {
    private static final String TAG = "VivoTwsKsu";
    private static final Map<Executable, Slot> SLOTS = new HashMap<>();
    private final Application app;
    private final ApplicationInfo moduleInfo;
    private static native Method nativeHook(Executable target, Object slot, Method callback);
    private static native boolean nativeUnhook(Executable target);
    private static native boolean nativeDeoptimize(Executable target);
    private HookRuntime(Application app) {
        this.app = app;
        moduleInfo = new ApplicationInfo();
        moduleInfo.packageName = "com.Fusion.Btremix";
        moduleInfo.sourceDir = new File(app.getCacheDir(), "vivotws-ksu/bridge.apk").getAbsolutePath();
    }

    public static void start(Application app) {
        new Handler(Looper.getMainLooper()).post(() -> {
            try {
                HookRuntime runtime = new HookRuntime(app);
                String process = Application.getProcessName();
                if ("com.android.bluetooth".equals(process)) {
                    installCaseGuard(runtime,app);
                    return;
                }
                if ("com.oplus.wirelesssettings".equals(process)) { Log.i("TwsRoute","v68 system-managed case reconnect"); installOriginPage(runtime, app); installDuplicateConnectFilter(runtime,app); LeReconnect.listen(app); }
                XposedModule entry = (XposedModule) Class.forName(
                    "com.Fusion.Btremix.melody.hook.MelodyBridgeEntry", true,
                    HookRuntime.class.getClassLoader()).getDeclaredConstructor().newInstance();
                entry.attachFramework(runtime);
                entry.onModuleLoaded(new XposedModuleInterface.ModuleLoadedParam() {
                    public boolean isSystemServer() { return false; }
                    public String getProcessName() { return process; }
                });
                final ApplicationInfo info = new ApplicationInfo(app.getApplicationInfo());
                info.processName = process;
                entry.onPackageLoaded(new XposedModuleInterface.PackageLoadedParam() {
                    public String getPackageName() { return app.getPackageName(); }
                    public ApplicationInfo getApplicationInfo() { return info; }
                    public boolean isFirstPackage() { return true; }
                    public ClassLoader getDefaultClassLoader() { return app.getClassLoader(); }
                });
                // The late-load installer may run after Application.onCreate. Replay only the
                // adapter's registered bootstrap observers; never invoke Application.onCreate again.
                Method onCreate = Application.class.getMethod("onCreate");
                Slot slot;
                synchronized (SLOTS) { slot = SLOTS.get(onCreate); }
                if (slot != null) slot.replayApplicationBootstrap(app);
                if ("com.android.bluetooth".equals(process)) {
                    installCaseGuard(runtime,app);
                    return;
                }
                if ("com.oplus.wirelesssettings".equals(process)) installLocalHeadsetEntry(runtime, app);
                Log.i(TAG, "adapter_loaded process=" + process + " hooks=" + SLOTS.size());
            } catch (Throwable e) {
                Log.e(TAG, "adapter_load_failed", e);
            }
        });
    }

    // Limit eligibility to a matched,
    // paired headset eligible without changing any other Bluetooth devices or system policies.
    private static void installLocalHeadsetEntry(HookRuntime runtime, Application app) {
        try {
            Class<?> manager = Class.forName("O3.b", false, app.getClassLoader());
            Method eligible = manager.getDeclaredMethod("c", String.class);
            if (eligible.getReturnType() != boolean.class) return;
            runtime.hook(eligible).intercept(chain -> {
                Object answer = chain.proceed();
                if (Boolean.TRUE.equals(answer)) return answer;
                if (!supported(String.valueOf(chain.getArg(0)))) return answer;
                try {
                    android.bluetooth.BluetoothManager bluetooth =
                        app.getSystemService(android.bluetooth.BluetoothManager.class);
                    if (bluetooth == null || bluetooth.getAdapter() == null) return answer;
                    for (android.bluetooth.BluetoothDevice device : bluetooth.getAdapter().getBondedDevices()) {
                        if (String.valueOf(chain.getArg(0)).equalsIgnoreCase(device.getName())) return true;
                    }
                } catch (Throwable e) { Log.w(TAG, "Local headset eligibility check failed"); }
                return answer;
            });
            Log.i(TAG, "Local headset eligibility hook ready");
        } catch (Throwable e) { Log.w(TAG, "Local headset eligibility hook unavailable", e); }
    }
    static boolean supported(String name){
        return name!=null&&name.matches("(?i)^(vivo|iqoo)[ _-]*(tws|wireless|buds|headphones?|earphones?|蓝牙耳机).*");
    }
    private static void installCaseGuard(HookRuntime runtime, Application app) {
        try {
            File dir=new File(app.getCacheDir(),"vivotws-ksu");
            File key=new File(dir,"case-target");
            String address=new String(java.nio.file.Files.readAllBytes(key.toPath()),java.nio.charset.StandardCharsets.US_ASCII).trim();
            if(!android.bluetooth.BluetoothAdapter.checkBluetoothAddress(address))return;
            Class<?> ext=app.getClassLoader().loadClass("com.oplus.bluetooth.leaudio.OplusLeAudioRemoteDevice");
            Method clean=ext.getDeclaredMethod("oplusTriggerRemoveBondWithNotUuid",android.bluetooth.BluetoothDevice.class,int.class,int.class);
            if(clean.getReturnType()!=void.class)return;
            runtime.hook(clean).intercept(chain -> {
                try {
                    android.bluetooth.BluetoothDevice d=(android.bluetooth.BluetoothDevice)chain.getArg(0);
                    if (d!=null && address.equals(d.getAddress()) && Integer.valueOf(0).equals(chain.getArg(1))
                          && Integer.valueOf(2).equals(chain.getArg(2)) && key.isFile()
                          && address.equals(new String(java.nio.file.Files.readAllBytes(key.toPath()),java.nio.charset.StandardCharsets.US_ASCII).trim())) {
                        Log.i(TAG,"TWS case guard: keep existing pairing on LE disconnect");
                        return null;
                    }
                } catch(Throwable e){Log.w(TAG,"TWS case check",e);}
                return chain.proceed();
            });
            Log.i(TAG,"TWS case guard ready pid="+android.os.Process.myPid());
            try {
                Class<?> service=app.getClassLoader().loadClass("com.oplus.bluetooth.btservice.OplusAdapterServiceExtImpl");
                Method disable=service.getDeclaredMethod("disableBrEdrProfiles",android.bluetooth.BluetoothDevice.class);
                if(disable.getReturnType()==void.class){
                    runtime.hook(disable).intercept(chain -> {
                        try {
                            android.bluetooth.BluetoothDevice device=(android.bluetooth.BluetoothDevice)chain.getArg(0);
                            if(device!=null && address.equals(device.getAddress()) && key.isFile()
                                && address.equals(java.nio.file.Files.readString(key.toPath()).trim())){
                                for(StackTraceElement frame:Thread.currentThread().getStackTrace()){
                                    if(!frame.getClassName().equals("com.oplus.bluetooth.btservice.OplusActiveDeviceManagerExtImpl"))continue;
                                    String name=frame.getMethodName();
                                    if(name.equals("oplusHandleLeAudioActiveDeviceChanged")||name.equals("oplusSetLeAudioActiveDevice")){
                                        Log.i(TAG,"LE activation retained classic profiles via "+name);
                                        return null;
                                    }
                                }
                            }
                        }catch(Throwable t){Log.w(TAG,"LE activation check",t);}
                        return chain.proceed();
                    });
                    Log.i(TAG,"LE activation guard ready");
                }
            }catch(Throwable t){Log.w(TAG,"LE activation guard unavailable",t);}
            // PJZ110: the phone policy runs separately from active device selection.
            // This callback only forbids A2DP and HFP when all profiles were allowed.
            try {
                if("PJZ110".equals(android.os.Build.MODEL)){
                    Class<?> policy=app.getClassLoader().loadClass("com.oplus.bluetooth.leaudio.OplusLeAudioPhonePolicyExt");
                    Method connected=policy.getDeclaredMethod("oplusLeAudioProfileStateChanged",android.bluetooth.BluetoothDevice.class);
                    if(connected.getReturnType()==void.class){
                        runtime.hook(connected).intercept(chain -> {
                            try {
                                android.bluetooth.BluetoothDevice d=(android.bluetooth.BluetoothDevice)chain.getArg(0);
                                if(d!=null && address.equals(d.getAddress()) && key.isFile()
                                    && address.equals(java.nio.file.Files.readString(key.toPath()).trim())
                                    && d.getBondState()==android.bluetooth.BluetoothDevice.BOND_BONDED
                                    && app.getSystemService(android.media.AudioManager.class).getMode()==android.media.AudioManager.MODE_NORMAL){
                                    Log.i(TAG,"LE connected: preserve current classic policies");
                                    return null;
                                }
                            }catch(Throwable t){Log.w(TAG,"LE phone policy check",t);}
                            return chain.proceed();
                        });
                        Log.i(TAG,"LE phone policy guard ready v62");
                    }
                }
            }catch(Throwable t){Log.w(TAG,"LE phone policy guard unavailable",t);}
            if ("PJZ110".equals(android.os.Build.MODEL)) try {
                Class<?> manager=app.getClassLoader().loadClass("com.android.bluetooth.btservice.ActiveDeviceManager");
                Method select=manager.getDeclaredMethod("setLeAudioActiveDevice",android.bluetooth.BluetoothDevice.class,boolean.class);
                java.lang.reflect.Field current=manager.getDeclaredField("mA2dpActiveDevice");
                current.setAccessible(true);
                if(select.getReturnType()==boolean.class){
                    runtime.hook(select).intercept(chain -> {
                        try{
                            android.bluetooth.BluetoothDevice d=(android.bluetooth.BluetoothDevice)chain.getArg(0);
                            if(d!=null && address.equals(d.getAddress()) && d.equals(current.get(chain.getThisObject()))
                               && d.getBondState()==12 && address.equals(java.nio.file.Files.readString(key.toPath()).trim())
                               && app.getSystemService(android.media.AudioManager.class).getMode()==0
                               && AudioRoute.classicPreference(app,d)){
                                for(StackTraceElement frame:Thread.currentThread().getStackTrace()){
                                    if(manager.getName().equals(frame.getClassName()) && "handleLeAudioConnected".equals(frame.getMethodName())){
                                        Log.i(TAG,"v74 LE standby: retained active A2DP on automatic LE connection");
                                        return false;
                                    }
                                }
                            }
                        }catch(Throwable t){Log.w(TAG,"LE standby check",t);}
                        return chain.proceed();
                    });
                    Log.i(TAG,"v74 automatic LE check ready");
                }
            }catch(Throwable t){Log.w(TAG,"automatic LE check unavailable",t);}
            if ("PJZ110".equals(android.os.Build.MODEL)) try {
                Class<?> adapter=app.getClassLoader().loadClass("com.android.bluetooth.btservice.AdapterService");
                Method all=adapter.getDeclaredMethod("connectAllEnabledProfiles",android.bluetooth.BluetoothDevice.class);
                Method br=adapter.getMethod("getA2dpService"), le=adapter.getMethod("getLeAudioService");
                if(all.getReturnType()==int.class){
                    runtime.hook(all).intercept(chain -> {
                        try{
                            android.bluetooth.BluetoothDevice d=(android.bluetooth.BluetoothDevice)chain.getArg(0);
                            if(d!=null && address.equals(d.getAddress()) && d.getBondState()==12
                               && "vivo TWS 3 Pro".equalsIgnoreCase(d.getName())
                               && address.equals(java.nio.file.Files.readString(key.toPath()).trim())
                               && app.getSystemService(android.media.AudioManager.class).getMode()==0){
                                Object host=chain.getThisObject();
                                Object a=((java.util.Optional<?>)br.invoke(host)).orElse(null);
                                Object l=((java.util.Optional<?>)le.invoke(host)).orElse(null);
                                if(a!=null && l!=null &&
                                    Integer.valueOf(2).equals(a.getClass().getMethod("getConnectionState",android.bluetooth.BluetoothDevice.class).invoke(a,d)) &&
                                    Integer.valueOf(2).equals(l.getClass().getMethod("getConnectionState",android.bluetooth.BluetoothDevice.class).invoke(l,d))){
                                    Log.i(TAG,"v75 duplicate connect-all held, both connected pid="+android.os.Binder.getCallingPid());
                                    return Integer.valueOf(0);
                                }
                            }
                        }catch(Throwable t){Log.w(TAG,"v75 profile check",t);}
                        return chain.proceed();
                    });
                    Log.i(TAG,"v75 service duplicate check ready");
                }
            }catch(Throwable t){Log.w(TAG,"v75 check unavailable",t);}
            watchCharge(app,dir,address);
            LiveServices.install(app,key,address);
            File challenge=new File(dir,"case-session");
            if(challenge.isFile()){
                String session=java.nio.file.Files.readString(challenge.toPath()).trim();
                if(session.startsWith(android.os.Process.myPid()+":"))
                    java.nio.file.Files.writeString(new File(dir,"case-ready").toPath(),session+":"+address+"\n");
            }
        }catch(Throwable e){Log.e(TAG,"TWS case guard unavailable",e);}
    }
    private static android.os.FileObserver chargeObserver;
    private static void watchCharge(Application app,File dir,String address){
        try{
            Class<?> cls=app.getClassLoader().loadClass("com.android.bluetooth.btservice.AdapterService");
            java.lang.reflect.Field service=cls.getDeclaredField("sAdapterService");
            service.setAccessible(true);
            Method set=cls.getDeclaredMethod("setBatteryLevel",android.bluetooth.BluetoothDevice.class,int.class,boolean.class);
            set.setAccessible(true);
            Handler h=new Handler(Looper.getMainLooper());
            File file=new File(dir,"le-charge");
            chargeObserver=new android.os.FileObserver(dir,android.os.FileObserver.MOVED_TO){
                int published=-1;
                final Runnable expire=()->apply(-1);
                void apply(int value){
                    try{
                        Object instance=service.get(null);
                        if(instance==null)return;
                        android.bluetooth.BluetoothAdapter adapter=app.getSystemService(android.bluetooth.BluetoothManager.class).getAdapter();
                        android.bluetooth.BluetoothDevice d=adapter.getRemoteDevice(address);
                        if(d.getBondState()!=12)return;
                        Method get=d.getClass().getMethod("getBatteryLevel");
                        int before=(Integer)get.invoke(d);
                        if(value<0){
                            if(published<0||before!=published){published=-1;return;}
                        }else{
                            if(value>100||!new File(dir,"case-target").isFile())return;
                            if(!((List<?>)adapter.getClass().getMethod("getActiveDevices",int.class).invoke(adapter,22)).contains(d))return;
                            if(Arrays.toString(d.getUuids()).contains("0000180f-"))return;
                        }
                        if(value!=before){
                            set.invoke(instance,d,value,true);
                            published=value;
                        }
                        h.removeCallbacks(expire);
                        if(value>=0)h.postDelayed(expire,75000);
                        Log.i(TAG,"LE charge target="+value+" system="+get.invoke(d));
                    }catch(Throwable e){Log.w(TAG,"LE charge update",e);}
                }
                public void onEvent(int event,String name){
                    if(!"le-charge".equals(name))return;
                    h.post(()->{
                        try{
                            if(file.length()>48||Math.abs(System.currentTimeMillis()-file.lastModified())>10000)return;
                            String[] row=java.nio.file.Files.readString(file.toPath()).trim().split(" ");
                            if(row.length==2&&address.equals(row[0]))apply(Integer.parseInt(row[1]));
                        }catch(Exception e){Log.w(TAG,"LE charge input",e);}
                    });
                }
            };
            chargeObserver.startWatching();
            Log.i(TAG,"LE charge ready");
        }catch(Throwable e){Log.w(TAG,"LE charge unavailable",e);}
    }
    private static AudioRoute route;
    private static void installOriginPage(HookRuntime runtime, Application app) {
        try {
            ClassLoader loader = app.getClassLoader();
            Class<?> page = loader.loadClass("com.oplus.wirelesssettings.bluetooth.B");
            Class<?> pref = loader.loadClass("androidx.preference.Preference");
            Method click = page.getDeclaredMethod("onPreferenceTreeClick", pref);
            java.lang.reflect.Field cached = page.getDeclaredField("e");
            cached.setAccessible(true);
            Method getDevice = cached.getType().getMethod("getDevice");
            Method key = pref.getMethod("getKey");
            Method context = pref.getMethod("getContext");
            if (click.getReturnType() != boolean.class) return;
            runtime.hook(click).setPriority(Integer.MAX_VALUE).intercept(chain -> {
                try {
                    Object row = chain.getArg(0);
                    if (row != null && "enter_my_bluetooth_earphone_key".equals(key.invoke(row))) {
                        Object selected = cached.get(chain.getThisObject());
                        android.bluetooth.BluetoothDevice d = selected == null ? null :
                            (android.bluetooth.BluetoothDevice)getDevice.invoke(selected);
                        if (d != null && supported(d.getName())
                                && d.getBondState() == android.bluetooth.BluetoothDevice.BOND_BONDED) {
                            android.content.Intent open = new android.content.Intent("com.vivo.tws.advanced_settings_activity")
                                .setClassName("com.android.vivo.tws.vivotws","com.vivo.tws.settings.home.view.HomeActivity")
                                .putExtra("fromSkill",true).putExtra("device_address",d.getAddress());
                            if(route==null||!route.dev.equals(d)){if(route!=null)route.close();route=new AudioRoute(app,d);}
                            android.os.Bundle channel=new android.os.Bundle();
                            channel.putBinder("audio",route);
                            open.putExtra("local.route",channel);
                            ((android.content.Context)context.invoke(row)).startActivity(open);
                            Log.i(TAG,"OriginOS headset page launched");
                            return true;
                        }
                    }
                } catch (Throwable t) {Log.w(TAG,"OriginOS unavailable, using system entry",t);}
                return chain.proceed();
            });
            Log.i(TAG,"OriginOS headset route ready");
            installOutputSwitch(runtime,app,page,pref,cached,getDevice);
        } catch (Throwable t) {Log.w(TAG,"OriginOS route unavailable",t);}
    }

    // PJZ110: an ACTION_UUID callback can request connectAllEnabledProfiles again
    // even with BOTH media profiles connected. That tears down A2DP and HFP.
    private static void installDuplicateConnectFilter(HookRuntime runtime,Application app){
        if(!"PJZ110".equals(android.os.Build.MODEL))return;
        try{
            Method connect=android.bluetooth.BluetoothDevice.class.getDeclaredMethod("connect");
            if(connect.getReturnType()!=int.class)return;
            runtime.hook(connect).intercept(chain->{
                try{
                    android.bluetooth.BluetoothDevice d=(android.bluetooth.BluetoothDevice)chain.getThisObject();
                    if(d!=null&&d.getBondState()==12&&"vivo TWS 3 Pro".equalsIgnoreCase(d.getName())
                        &&d.isConnected(1)&&d.isConnected(2)&&app.getSystemService(android.media.AudioManager.class).getMode()==0){
                        File dir=new File(app.getCacheDir(),"vivotws-ksu");
                        File timing=new File(dir,"timing");
                        if(timing.isFile()&&Math.abs(System.currentTimeMillis()-timing.lastModified())<7000
                            &&d.getAddress().equals(java.nio.file.Files.readString(new File(dir,"case-auto").toPath()).trim())){
                            List<String> lines=java.nio.file.Files.readAllLines(timing.toPath());
                            String suffix=d.getAddress().substring(12).toLowerCase(java.util.Locale.ROOT);
                            if(lines.contains("guard "+suffix.toUpperCase(java.util.Locale.ROOT))&&lines.contains("le-profile "+suffix)
                                &&lines.contains("a2dp-connected "+suffix)&&lines.contains("acl-confirmed "+suffix+" BR LE")){
                                Log.i(TAG,"v73 both media profiles connected, skipped duplicate connect-all");
                                return Integer.valueOf(0);
                            }
                        }
                    }
                }catch(Throwable t){Log.w(TAG,"check existing profiles",t);}
                return chain.proceed();
            });
            Log.i(TAG,"v73 duplicate connection check ready");
        }catch(Throwable t){Log.w(TAG,"duplicate connection check unavailable",t);}
    }
    private static Boolean selectedLe(Application app,android.bluetooth.BluetoothDevice d)throws Exception{
        if(d==null||!supported(d.getName())||d.getBondState()!=12)return null;
        android.bluetooth.BluetoothAdapter a=app.getSystemService(android.bluetooth.BluetoothManager.class).getAdapter();
        Method active=a.getClass().getMethod("getActiveDevices",int.class);
        boolean le=((List<?>)active.invoke(a,22)).contains(d);
        boolean br=((List<?>)active.invoke(a,2)).contains(d);
        if(!d.isConnected(android.bluetooth.BluetoothDevice.TRANSPORT_LE)&&br)return false;
        if(le!=br)return le;
        // Both profiles can be active during handoff. Only use a fresh target-specific media path.
        File path=new File(app.getCacheDir(),"vivotws-ksu/timing");
        if(path.isFile()&&Math.abs(System.currentTimeMillis()-path.lastModified())<6000){
            String prefix="path "+d.getAddress().substring(12).toLowerCase(java.util.Locale.ROOT)+" ";
            for(String line:java.nio.file.Files.readAllLines(path.toPath()))if(line.startsWith(prefix)){
                if(line.endsWith(" A2DP busy"))return false;
                if(line.endsWith(" LC3 busy")&&le)return true;
            }
        }
        return le?null:Boolean.FALSE;
    }
    private static void installOutputSwitch(HookRuntime runtime,Application app,Class<?> page,Class<?> pref,java.lang.reflect.Field cached,Method getDevice){
        try{
            ClassLoader cl=app.getClassLoader();
            Class<?> rowType=cl.loadClass("com.oplus.wirelesssettings.bluetooth.LeAudioProfilePreference");
            Class<?> listener=cl.loadClass("com.oplus.wirelesssettings.bluetooth.z");
            Method click=listener.getDeclaredMethod("onStartLoading");
            Method enabled=page.getDeclaredMethod("v");
            Method stop=page.getDeclaredMethod("G",pref);
            Method refresh=page.getDeclaredMethod("onDeviceAttributesChanged");
            Method connected=cached.getType().getMethod("isConnectedLeAudioDevice");
            java.lang.reflect.Field owner=listener.getDeclaredField("a"),item=listener.getDeclaredField("b");
            if(enabled.getReturnType()!=boolean.class||click.getReturnType()!=void.class||
               !Modifier.isStatic(stop.getModifiers())||!java.lang.ref.Reference.class.isAssignableFrom(owner.getType())||
               !java.lang.ref.Reference.class.isAssignableFrom(item.getType()))return;
            owner.setAccessible(true);item.setAccessible(true);stop.setAccessible(true);refresh.setAccessible(true);
            runtime.hook(click).intercept(chain->{
                try{
                    Object host=((java.lang.ref.Reference<?>)owner.get(chain.getThisObject())).get();
                    Object row=((java.lang.ref.Reference<?>)item.get(chain.getThisObject())).get();
                    // During route changes a recycled classic switch can still receive a tap.
                    if(page.isInstance(host)&&row!=null&&!rowType.isInstance(row)){
                        Object record=cached.get(host);
                        if(record!=null&&Boolean.TRUE.equals(selectedLe(app,(android.bluetooth.BluetoothDevice)getDevice.invoke(record)))){
                            Object profile=page.getDeclaredMethod("s",pref).invoke(host,row);
                            if(profile!=null&&(profile.getClass().getSimpleName().equals("A2dpProfile")||profile.getClass().getSimpleName().equals("HeadsetProfile"))){
                                stop.invoke(null,row);
                                refresh.invoke(host);
                                return null;
                            }
                        }
                    }
                    if(page.isInstance(host)&&rowType.isInstance(row)){
                        Object record=cached.get(host);
                        android.bluetooth.BluetoothDevice d=(android.bluetooth.BluetoothDevice)getDevice.invoke(record);
                        Boolean le=selectedLe(app,d);
                        if(le!=null&&Boolean.TRUE.equals(connected.invoke(record))){
                            Handler h=new Handler(Looper.getMainLooper());
                            Runnable done=()->{
                                try{stop.invoke(null,row);if(Boolean.TRUE.equals(AudioRoute.read(host,"isAdded")))refresh.invoke(host);}
                                catch(Throwable t){Log.w(TAG,"switch refresh",t);}
                            };
                            if(AudioRoute.busyAddress!=null){done.run();return null;}
                            if(route==null||!route.dev.equals(d)){if(route!=null)route.close();route=new AudioRoute(app,d);}
                            AudioRoute r=route;
                            h.post(new Runnable(){
                                int count;
                                boolean started;
                                public void run(){
                                    try{
                                        if(++count<12&&(r.le==null||r.stereo==null)){h.postDelayed(this,120);return;}
                                        if(!started){
                                            if(r!=route||r.le==null||r.stereo==null||!le.equals(selectedLe(app,d))||
                                               AudioRoute.busyAddress!=null||app.getSystemService(android.media.AudioManager.class).getMode()!=0||
                                               !r.guarded()&&!Arrays.toString(d.getUuids()).contains("00001846-")){
                                                done.run();return;
                                            }
                                            started=true;r.previous=r.current();r.begin(le?"br":"le",false);
                                        }
                                        if(r.target!=null&&count<190){h.postDelayed(this,400);return;}
                                    }catch(Throwable e){if(started)r.fail(e);else Log.w(TAG,"switch request",e);}
                                    done.run();
                                }
                            });
                            return null;
                        }
                    }
                }catch(Throwable t){Log.w(TAG,"switch fallback",t);}
                return chain.proceed();
            });
            runtime.hook(enabled).intercept(chain->{
                Object original=chain.proceed();
                try{
                    Object record=cached.get(chain.getThisObject());
                    if(record!=null&&Boolean.TRUE.equals(connected.invoke(record))){
                        Boolean le=selectedLe(app,(android.bluetooth.BluetoothDevice)getDevice.invoke(record));
                        if(le!=null){
                            return le;
                        }
                    }
                }catch(Throwable t){Log.w(TAG,"switch state",t);}
                return original;
            });
            Log.i(TAG,"LE output switch ready");
            installMedia(runtime,app,page,cached,getDevice,refresh);
        }catch(Throwable t){Log.w(TAG,"LE switch unavailable",t);}
    }

    private static void installMedia(HookRuntime runtime,Application app,Class<?> page,java.lang.reflect.Field cached,Method getDevice,Method refresh){
        try{
            ClassLoader cl=app.getClassLoader();
            Class<?> media=cl.loadClass("com.oplus.wirelesssettings.bluetooth.A2dpProfilePreference");
            Method bind=media.getDeclaredMethod("onBindViewHolder",cl.loadClass("androidx.preference.J"));
            java.lang.reflect.Field rec=media.getDeclaredField("V"),main=media.getDeclaredField("c"),summary=media.getDeclaredField("d"),listener=media.getDeclaredField("U");
            java.lang.reflect.Field owner=listener.getType().getDeclaredField("a");
            for(java.lang.reflect.Field f:new java.lang.reflect.Field[]{rec,main,summary,listener,owner})f.setAccessible(true);
            runtime.hook(bind).intercept(chain->{
                Object result=chain.proceed();
                try{
                    Object row=chain.getThisObject(),record=rec.get(row);
                    if(record==null)return result;
                    android.bluetooth.BluetoothDevice d=(android.bluetooth.BluetoothDevice)getDevice.invoke(record);
                    Boolean le=selectedLe(app,d);
                    if(le==null)return result;
                    android.view.View label=(android.view.View)main.get(row);
                    android.widget.TextView sub=(android.widget.TextView)summary.get(row);
                    Object host=((java.lang.ref.Reference<?>)owner.get(listener.get(row))).get();
                    if(label==null||sub==null||!page.isInstance(host))return result;
                    if(le){sub.setText("LE Audio · LC3");sub.setVisibility(0);}
                    else if(sub.getText()!=null&&sub.getText().toString().matches("(?i).*(LE Audio|LC3|已开启.*LE).*")){
                        sub.setText("经典蓝牙");sub.setVisibility(0);
                    }
                    label.setEnabled(true);sub.setEnabled(true);
                    label.setOnClickListener(v->{
                        try{
                            if(!d.equals(getDevice.invoke(cached.get(host)))||!canOpenMedia(app,d))return;
                            if(route==null||!route.dev.equals(d)){if(route!=null)route.close();route=new AudioRoute(app,d);}
                            showMedia(v,route,host,refresh,0);
                        }catch(Throwable t){Log.w(TAG,"media click",t);}
                    });
                }catch(Throwable t){Log.w(TAG,"media bind",t);}
                return result;
            });
            // ColorOS can rebind the main layout listener after an A2DP codec change.
            try{
                Class<?> cb=cl.loadClass("B.h");
                java.lang.reflect.Field payload=cb.getDeclaredField("b"),allowed=media.getDeclaredField("Y");
                payload.setAccessible(true);allowed.setAccessible(true);
                runtime.hook(cb.getDeclaredMethod("onMainLayoutClick")).intercept(chain->{
                    try{
                        Object row=payload.get(chain.getThisObject());
                        if(media.isInstance(row)&&allowed.getBoolean(row)){
                            Object host=((java.lang.ref.Reference<?>)owner.get(listener.get(row))).get();
                            android.view.View v=(android.view.View)main.get(row);
                            android.bluetooth.BluetoothDevice d=(android.bluetooth.BluetoothDevice)getDevice.invoke(rec.get(row));
                            if(page.isInstance(host)&&v!=null&&v.isAttachedToWindow()&&d!=null&&d.equals(getDevice.invoke(cached.get(host)))){
                                if(canOpenMedia(app,d)){
                                    if(route==null||!route.dev.equals(d)){if(route!=null)route.close();route=new AudioRoute(app,d);}
                                    Log.i(TAG,"media native click");
                                    showMedia(v,route,host,refresh,0);
                                }
                                return null;
                            }
                        }
                    }catch(Throwable t){Log.w(TAG,"media native click fallback",t);}
                    return chain.proceed();
                });
            }catch(Throwable t){Log.w(TAG,"media callback unavailable",t);}
            Log.i(TAG,"media selector ready");
            java.lang.reflect.Field group=page.getDeclaredField("U");
            group.setAccessible(true);
            runtime.hook(page.getDeclaredMethod("onResume")).intercept(chain->{
                Object result=chain.proceed(),host=chain.getThisObject();
                try{
                    android.view.View root=(android.view.View)AudioRoute.read(host,"getView");
                    Object container=group.get(host);
                    Object first=container.getClass().getMethod("getPreference",int.class).invoke(container,0);
                    CharSequence title=(CharSequence)AudioRoute.read(first,"getTitle");
                    if(root==null||android.text.TextUtils.isEmpty(title))return result;
                    android.view.ViewTreeObserver.OnGlobalLayoutListener watch=new android.view.ViewTreeObserver.OnGlobalLayoutListener(){
                        android.view.View bound;
                        public void onGlobalLayout(){
                            try{
                                if(!Boolean.TRUE.equals(AudioRoute.read(container,"isVisible")))return;
                                ArrayList<android.view.View> found=new ArrayList<>();
                                root.findViewsWithText(found,title,android.view.View.FIND_VIEWS_WITH_TEXT);
                                for(android.view.View t:found){
                                    if(t.getId()!=android.R.id.title||!t.isShown()||!(t.getParent() instanceof android.widget.RelativeLayout))continue;
                                    android.view.View left=(android.view.View)t.getParent();
                                    if(left==bound&&left.isClickable()&&t.isEnabled())return;
                                    android.view.View widget=((android.view.View)left.getParent()).findViewById(android.R.id.widget_frame);
                                    if(t.isEnabled()||widget==null||widget.isEnabled())continue;
                                    android.bluetooth.BluetoothDevice d=(android.bluetooth.BluetoothDevice)getDevice.invoke(cached.get(host));
                                    if(!Boolean.TRUE.equals(selectedLe(app,d)))return;
                                    bound=left;
                                    android.widget.TextView text=(android.widget.TextView)t;
                                    text.setEnabled(true);
                                    left.setEnabled(true);
                                    android.widget.TextView sub=left.findViewById(android.R.id.summary);
                                    android.content.Context ctx=left.getContext();
                                    android.content.res.Resources res=ctx.getResources();
                                    String pkg=ctx.getPackageName();
                                    if(sub!=null){
                                        int style=res.getIdentifier("TextAppearance.COUI.Preference.Summary","style",pkg);
                                        if(style!=0)sub.setTextAppearance(style);
                                        sub.setText("低延迟 (LC3)");
                                        sub.setEnabled(true);sub.setVisibility(0);
                                    }
                                    int attr=res.getIdentifier("couiColorDivider","attr",pkg);
                                    android.util.TypedValue color=new android.util.TypedValue();
                                    if(attr!=0&&ctx.getTheme().resolveAttribute(attr,color,true)&&left.findViewWithTag("tws-divider")==null){
                                        float dp=res.getDisplayMetrics().density;
                                        android.view.View rule=new android.view.View(ctx);
                                        rule.setTag("tws-divider");
                                        rule.setImportantForAccessibility(android.view.View.IMPORTANT_FOR_ACCESSIBILITY_NO);
                                        rule.setBackgroundColor(color.resourceId!=0?ctx.getColor(color.resourceId):color.data);
                                        android.widget.RelativeLayout.LayoutParams lp=new android.widget.RelativeLayout.LayoutParams(Math.round(dp),Math.round(22*dp));
                                        lp.addRule(android.widget.RelativeLayout.ALIGN_PARENT_END);
                                        lp.addRule(android.widget.RelativeLayout.CENTER_VERTICAL);
                                        lp.setMarginEnd(Math.round(8*dp));
                                        ((android.widget.RelativeLayout)left).addView(rule,lp);
                                    }
                                    left.setOnClickListener(v->{
                                        try{
                                            if(!d.equals(getDevice.invoke(cached.get(host)))||!Boolean.TRUE.equals(selectedLe(app,d))||AudioRoute.busyAddress!=null)return;
                                            if(route==null||!route.dev.equals(d)){if(route!=null)route.close();route=new AudioRoute(app,d);}
                                            showMedia(v,route,host,refresh,0);
                                        }catch(Throwable e){Log.w(TAG,"LE media click",e);}
                                    });
                                    Log.i(TAG,"LE media label ready");
                                    return;
                                }
                            }catch(Throwable e){Log.w(TAG,"LE media layout",e);root.getViewTreeObserver().removeOnGlobalLayoutListener(this);}
                        }
                    };
                    clearMediaWatch();
                    mediaRoot=root;mediaWatch=watch;
                    root.getViewTreeObserver().addOnGlobalLayoutListener(watch);
                    root.requestLayout();
                }catch(Throwable t){Log.w(TAG,"LE media label",t);}
                return result;
            });
            runtime.hook(page.getDeclaredMethod("onPause")).intercept(chain->{clearMediaWatch();return chain.proceed();});
        }catch(Throwable t){Log.w(TAG,"media selector unavailable",t);}
    }
    private static android.view.View mediaRoot;
    private static android.view.ViewTreeObserver.OnGlobalLayoutListener mediaWatch;
    private static void clearMediaWatch(){
        if(mediaRoot!=null&&mediaWatch!=null&&mediaRoot.getViewTreeObserver().isAlive())mediaRoot.getViewTreeObserver().removeOnGlobalLayoutListener(mediaWatch);
        mediaRoot=null;mediaWatch=null;
    }
    private static boolean canOpenMedia(Application app,android.bluetooth.BluetoothDevice d)throws Exception{
        if(d==null)return false;
        if(AudioRoute.busyAddress!=null)
            return route!=null&&route.dev.equals(d)&&route.target!=null&&d.getAddress().equals(AudioRoute.busyAddress);
        return selectedLe(app,d)!=null;
    }
    private static void showMedia(android.view.View v,AudioRoute r,Object host,Method refresh,int tries){
        if(!v.isAttachedToWindow()||route!=r)return;
        if((r.stereo==null||r.le==null)&&tries<10){v.postDelayed(()->showMedia(v,r,host,refresh,tries+1),100);return;}
        android.content.Context ctx=v.getContext();
        try{
            android.os.Bundle data=r.query(null);
            String[] labels=data.getStringArray("labels"),raw=data.getStringArray("keys");
            if(raw==null||raw.length==0)throw new IllegalStateException("empty codecs");
            String current=data.getString("current","");
            java.util.LinkedHashMap<String,Integer> groups=new java.util.LinkedHashMap<>();
            boolean adaptive=false;
            for(int i=0;i<raw.length;i++){
                String code=raw[i].split("-",2)[0];
                String label=labels[i].split(" · ",2)[0];
                if(CodecPlan.adaptive(label))adaptive=true;
                if(!groups.containsKey(code)||raw[i].equals(current))groups.put(code,i);
            }
            if(adaptive)groups.entrySet().removeIf(e->e.getKey().equals("2")||labels[e.getValue()].split(" · ",2)[0].equalsIgnoreCase("aptX"));
            String[] keys=new String[groups.size()],names=new String[keys.length],details=new String[keys.length];
            boolean[] checked=new boolean[keys.length];
            int pos=0,selected=-1;
            for(int i:groups.values()){
                keys[pos]=raw[i];
                String label=labels[i].split(" · ",2)[0];
                details[pos]=raw[i].equals("le")?"LC3":raw[i].contains("-")?label:labels[i];
                names[pos]=raw[i].equals("le")?"低延迟":raw[i].startsWith("0-")?"标准":raw[i].startsWith("1-")?"兼容模式":
                    raw[i].contains("-")?"高品质":"经典蓝牙";
                if(keys[pos].equals(current)){checked[pos]=true;selected=pos;}
                pos++;
            }
            android.content.DialogInterface.OnClickListener action=(dialog,index)->{
                dialog.dismiss();
                try{
                    if(route!=r||!v.isAttachedToWindow()||!canOpenMedia(r.app,r.dev))return;
                    android.os.Bundle res=r.query(keys[index],true);
                    if(res.getBoolean("queued")){
                        android.widget.Toast.makeText(ctx,"已记下最新选择",0).show();return;
                    }
                    if(r.target==null){
                        android.widget.Toast.makeText(ctx,res.getString("result",""),0).show();return;
                    }
                    r.handler.postDelayed(new Runnable(){
                        int tries;
                        public void run(){
                            if(route!=r)return;
                            if(r.target!=null&&++tries<190){r.handler.postDelayed(this,400);return;}
                            try{if(Boolean.TRUE.equals(AudioRoute.read(host,"isAdded")))refresh.invoke(host);}
                            catch(Throwable t){Log.w(TAG,"media refresh",t);}
                            if(r.result.contains("失败")||r.result.contains("未能")||r.result.contains("停止"))android.widget.Toast.makeText(ctx,r.result,0).show();
                        }
                    },400);
                }catch(Throwable t){Log.w(TAG,"media selection",t);}
            };
            Log.i(TAG,"media codecs "+Arrays.toString(keys)+" active="+current);
            try{
                Class<?> builder=r.app.getClassLoader().loadClass("com.coui.appcompat.dialog.COUIAlertDialogBuilder");
                android.content.Context activity=(android.content.Context)AudioRoute.read(host,"getActivity");
                android.content.res.Resources res=activity.getResources();
                int layout=res.getIdentifier("coui_select_dialog_singlechoice","layout",activity.getPackageName());
                int style=res.getIdentifier("COUIAlertDialog.BottomAssignment","style",activity.getPackageName());
                if(layout==0||style==0)throw new IllegalStateException("COUI resources unavailable");
                Class<?> adapter=r.app.getClassLoader().loadClass("com.coui.appcompat.dialog.adapter.ChoiceListAdapter");
                Object list=adapter.getConstructor(android.content.Context.class,int.class,CharSequence[].class,CharSequence[].class,boolean[].class,boolean.class)
                    .newInstance(activity,layout,names,details,checked,false);
                Object b=r.app.getClassLoader().loadClass("com.oplus.wirelesssettings.utils.r").getConstructor(android.content.Context.class,int.class).newInstance(activity,style);
                Class<?> cb=android.content.DialogInterface.OnClickListener.class;
                builder.getMethod("setTitle",CharSequence.class).invoke(b,"媒体音频");
                builder.getMethod("setAdapter",android.widget.ListAdapter.class,cb).invoke(b,list,action);
                builder.getMethod("setNegativeButton",int.class,cb).invoke(b,android.R.string.cancel,null);
                builder.getMethod("show").invoke(b);
            }catch(Throwable t){
                Log.w(TAG,"media dialog fallback",t);
                new android.app.AlertDialog.Builder(ctx).setTitle("媒体音频").setSingleChoiceItems(details,selected,action).setNegativeButton(android.R.string.cancel,null).show();
            }
        }catch(Throwable t){Log.w(TAG,"media list",t);android.widget.Toast.makeText(ctx,"暂未读到可用编码，请稍后重试",0).show();}
    }

    public HookBuilder hook(Executable target) {
        if (!(target instanceof Method)) throw new UnsupportedOperationException("Only method hooks are used");
        return new HookBuilder() {
            private int priority = PRIORITY_DEFAULT;
            private ExceptionMode exceptionMode = ExceptionMode.DEFAULT;
            public HookBuilder setPriority(int value) { priority = value; return this; }
            public HookBuilder setExceptionMode(ExceptionMode value) { exceptionMode = value; return this; }
            public HookHandle intercept(Hooker hooker) {
                final Slot slot;
                final Entry entry = new Entry(hooker, priority, exceptionMode);
                synchronized (SLOTS) {
                    Slot found = SLOTS.get(target);
                    if (found == null) {
                        found = new Slot((Method) target);
                        found.add(entry);
                        try {
                            Method callback = Slot.class.getDeclaredMethod("callback", Object[].class);
                            Method backup = nativeHook(target, found, callback);
                            if (backup == null) throw new IllegalStateException("Hook failed: " + target);
                            found.publish(backup);
                            SLOTS.put(target, found);
                        } catch (ReflectiveOperationException e) {
                            throw new IllegalStateException(e);
                        }
                    } else {
                        found.add(entry);
                    }
                    slot = found;
                }
                return new HookHandle() {
                    public Executable getExecutable() { return target; }
                    public void unhook() {
                        synchronized (SLOTS) {
                            slot.remove(entry);
                            // Leave the dispatcher installed so in-flight chains can safely finish.
                        }
                    }
                };
            }
        };
    }

    private static final class Entry {
        final Hooker hooker;
        final int priority;
        final ExceptionMode mode;
        Entry(Hooker hooker, int priority, ExceptionMode mode) {
            this.hooker = hooker;
            this.priority = priority;
            this.mode = mode;
        }
    }

    public static final class Slot {
        final Method target;
        final boolean isStatic;
        final CountDownLatch ready = new CountDownLatch(1);
        volatile Method backup;
        volatile List<Entry> entries = Collections.emptyList();
        Slot(Method target) {
            this.target = target;
            this.isStatic = Modifier.isStatic(target.getModifiers());
        }
        synchronized void add(Entry entry) {
            List<Entry> copy = new ArrayList<>(entries);
            copy.add(entry);
            copy.sort((a, b) -> Integer.compare(b.priority, a.priority));
            entries = Collections.unmodifiableList(copy);
        }
        synchronized void remove(Entry entry) {
            List<Entry> copy = new ArrayList<>(entries);
            copy.remove(entry);
            entries = Collections.unmodifiableList(copy);
        }
        void publish(Method method) {
            method.setAccessible(true);
            backup = method;
            ready.countDown();
        }
        public Object callback(Object[] values) throws Throwable {
            if (!ready.await(2, TimeUnit.SECONDS)) throw new IllegalStateException("Hook backup unavailable");
            Object receiver = isStatic ? null : values[0];
            Object[] args = isStatic ? values : Arrays.copyOfRange(values, 1, values.length);
            return invoke(entries, 0, receiver, args, false);
        }
        void replayApplicationBootstrap(Application application) {
            try { invoke(entries, 0, application, new Object[0], true); }
            catch (Throwable e) { Log.w(TAG, "bootstrap observer failed", e); }
        }
        Object invoke(List<Entry> hooks, int index, Object receiver, Object[] args, boolean replay) throws Throwable {
            if (index == hooks.size()) {
                if (replay) return null;
                try { return backup.invoke(receiver, args); }
                catch (InvocationTargetException e) { throw e.getCause(); }
            }
            Entry entry = hooks.get(index);
            Chain chain = new Chain() {
                public Executable getExecutable() { return target; }
                public Object getThisObject() { return receiver; }
                public List<Object> getArgs() { return Collections.unmodifiableList(Arrays.asList(args)); }
                public Object getArg(int index) { return args[index]; }
                public Object proceed() throws Throwable { return invoke(hooks, index + 1, receiver, args, replay); }
                public Object proceed(Object[] replacement) throws Throwable { return invoke(hooks, index + 1, receiver, replacement, replay); }
                public Object proceedWith(Object replacement) throws Throwable { return invoke(hooks, index + 1, replacement, args, replay); }
                public Object proceedWith(Object replacement, Object[] arguments) throws Throwable { return invoke(hooks, index + 1, replacement, arguments, replay); }
            };
            return entry.hooker.intercept(chain);
        }
    }

    public String getFrameworkName() { return "VivoTws KernelSU"; }
    public String getFrameworkVersion() { return "0.1.0"; }
    public long getFrameworkVersionCode() { return 1; }
    public long getFrameworkProperties() { return 0; }
    public HookBuilder hookClassInitializer(Class<?> type) { throw new UnsupportedOperationException(); }
    public boolean deoptimize(Executable executable) { return nativeDeoptimize(executable); }
    public Invoker<?, Method> getInvoker(Method method) { throw new UnsupportedOperationException(); }
    public <T> CtorInvoker<T> getInvoker(Constructor<T> constructor) { throw new UnsupportedOperationException(); }
    public void log(int level, String tag, String message) { Log.println(level, tag, message); }
    public void log(int level, String tag, String message, Throwable error) { Log.println(level, tag, message + "\n" + Log.getStackTraceString(error)); }
    public ApplicationInfo getModuleApplicationInfo() { return moduleInfo; }
    public SharedPreferences getRemotePreferences(String name) {
        return app.getSharedPreferences("vivotws_ksu_" + name, 0);
    }
    public String[] listRemoteFiles() { return new String[0]; }
    public ParcelFileDescriptor openRemoteFile(String name) throws FileNotFoundException { throw new FileNotFoundException(name); }
}

