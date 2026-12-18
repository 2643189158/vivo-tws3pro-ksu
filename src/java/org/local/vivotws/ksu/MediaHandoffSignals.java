package org.local.vivotws.ksu;

import android.bluetooth.BluetoothA2dp;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.BluetoothLeAudio;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.media.AudioAttributes;
import android.media.AudioDeviceInfo;
import android.media.AudioManager;
import android.media.AudioPlaybackConfiguration;
import android.util.Log;
import java.util.List;

/** Signals only wake the handoff. Never use a broadcast or a connected device as proof of media output. */
final class MediaHandoffSignals {
    private final AudioRoute owner;
    private final AudioManager audio;
    private boolean registered, watching;
    MediaHandoffSignals(AudioRoute r) {
        owner=r;
        audio=r.app.getSystemService(AudioManager.class);
    }
    private final BroadcastReceiver receiver=new BroadcastReceiver() {
        @Override public void onReceive(Context context,Intent intent) {
            try {
                BluetoothDevice d=intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE,BluetoothDevice.class);
                // Null is emitted when a route is released; resample both sides.
                if(d==null||owner.dev.equals(d))owner.onRouteSignal();
            }catch(RuntimeException ignored){ /* ignore malformed notifications */ }
        }
    };
    private final AudioManager.AudioPlaybackCallback callback=new AudioManager.AudioPlaybackCallback(){
        @Override public void onPlaybackConfigChanged(List<AudioPlaybackConfiguration> ignored) {
            owner.onRouteSignal();
        }
    };
    void start(){
        if(!registered)try{
            IntentFilter f=new IntentFilter();
            f.addAction("android.bluetooth.a2dp.profile.action.ACTIVE_DEVICE_CHANGED");
            f.addAction("android.bluetooth.action.LE_AUDIO_ACTIVE_DEVICE_CHANGED");
            f.addAction("android.bluetooth.a2dp.profile.action.CODEC_CONFIG_CHANGED");
            f.addAction(BluetoothA2dp.ACTION_PLAYING_STATE_CHANGED);
            f.addAction(BluetoothA2dp.ACTION_CONNECTION_STATE_CHANGED);
            f.addAction(BluetoothLeAudio.ACTION_LE_AUDIO_CONNECTION_STATE_CHANGED);
            owner.app.registerReceiver(receiver,f,android.Manifest.permission.BLUETOOTH_CONNECT,
                    owner.handler,Context.RECEIVER_EXPORTED);
            registered=true;
        }catch(RuntimeException e){Log.w("TwsRoute","v63 BT events unavailable: "+e.getClass().getSimpleName());}
        if(!watching)try{
            audio.registerAudioPlaybackCallback(callback,owner.handler);
            watching=true;
        }catch(RuntimeException e){Log.w("TwsRoute","v63 media events unavailable: "+e.getClass().getSimpleName());}
    }
    void stop(){
        if(registered)try{owner.app.unregisterReceiver(receiver);}catch(RuntimeException ignored){}
        if(watching)try{audio.unregisterAudioPlaybackCallback(callback);}catch(RuntimeException ignored){}
        registered=watching=false;
    }
    private static int transport(int type){
        switch(type){
            case AudioDeviceInfo.TYPE_BLUETOOTH_A2DP:return RouteHandoff.CLASSIC;
            case AudioDeviceInfo.TYPE_BLE_HEADSET:
            case AudioDeviceInfo.TYPE_BLE_SPEAKER:return RouteHandoff.LE;
            case AudioDeviceInfo.TYPE_USB_DEVICE:
            case AudioDeviceInfo.TYPE_USB_HEADSET:
            case AudioDeviceInfo.TYPE_WIRED_HEADPHONES:
            case AudioDeviceInfo.TYPE_WIRED_HEADSET:return RouteHandoff.OTHER;
            default:return RouteHandoff.UNKNOWN;
        }
    }
    int port(){
        try{
            int result=RouteHandoff.NONE;
            for(AudioPlaybackConfiguration c:audio.getActivePlaybackConfigurations()){
                int usage=c.getAudioAttributes().getUsage();
                if(usage!=AudioAttributes.USAGE_MEDIA&&usage!=AudioAttributes.USAGE_GAME)continue;
                // The system may redact player state or device addresses. Fail closed.
                if(!Boolean.TRUE.equals(AudioRoute.read(c,"isActive")))continue;
                AudioDeviceInfo port=c.getAudioDeviceInfo();
                int probe=port==null?RouteHandoff.UNKNOWN:
                        RouteHandoff.classify(true,true,transport(port.getType()),port.getAddress(),owner.dev.getAddress());
                result=RouteHandoff.merge(result,probe);
            }
            return result;
        }catch(Exception ignored){return RouteHandoff.UNKNOWN;}
    }
}
