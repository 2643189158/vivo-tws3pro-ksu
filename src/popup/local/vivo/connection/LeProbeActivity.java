package local.vivo.connection;

import android.Manifest;
import android.app.Activity;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.BluetoothGatt;
import android.bluetooth.BluetoothGattCallback;
import android.bluetooth.BluetoothGattService;
import android.bluetooth.BluetoothManager;
import android.content.pm.PackageManager;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.widget.TextView;

public final class LeProbeActivity extends Activity {
    private final String tag="VivoTwsLeProbe";
    private final Handler handler=new Handler(Looper.getMainLooper());
    private BluetoothGatt gatt;
    private TextView output;
    private boolean finished;
    @Override public void onCreate(Bundle state) {
      super.onCreate(state);
      output=new TextView(this);
      output.setPadding(24,64,24,24);
      output.setText("LE Audio compatibility probe\n");
      setContentView(output);
      try {
        String addr=getIntent().getStringExtra("address");
        if (addr==null || !addr.matches("[A-Fa-f0-9]{2}(:[A-Fa-f0-9]{2}){5}")) { end("Invalid device");return; }
        if (checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT)!=PackageManager.PERMISSION_GRANTED) {end("Bluetooth permission not granted");return;}
        BluetoothManager mgr=getSystemService(BluetoothManager.class);
        BluetoothDevice device=mgr.getAdapter().getRemoteDevice(addr);
        if(device.getBondState()!=BluetoothDevice.BOND_BONDED || !"vivo TWS 3 Pro".equals(device.getName())) {end("Not a paired TWS 3 Pro");return;}
        show("Paired TWS 3 Pro; discovering services over LE only.");
        // Ask the native Bluetooth stack to refresh the LE service UUID cache.
        try { show("LE UUID refresh requested="+device.fetchUuids(BluetoothDevice.TRANSPORT_LE)); }
        catch(Throwable e) { show("Native LE UUID refresh not available: "+e.getClass().getSimpleName()); }
        gatt=device.connectGatt(this,false,new BluetoothGattCallback(){
          @Override public void onConnectionStateChange(BluetoothGatt g,int status,int newState){
            show("Connection status="+status+" state="+newState);
            if(status==0 && newState==BluetoothGatt.STATE_CONNECTED) {
              if(!g.discoverServices()) end("discoverServices rejected");
            } else if(status!=0 || newState==BluetoothGatt.STATE_DISCONNECTED) end("LE connection did not remain active");
          }
          @Override public void onServicesDiscovered(BluetoothGatt g,int status){
            show("Discovery status="+status);
            boolean ascs=false,pacs=false;
            if(status==0) for(BluetoothGattService service:g.getServices()){
              String uuid=service.getUuid().toString();
              show("service="+uuid);
              ascs|=uuid.startsWith("0000184e-");
              pacs|=uuid.startsWith("00001850-");
            }
            end("ASCS="+ascs+" PACS="+pacs);
          }
        },BluetoothDevice.TRANSPORT_LE);
        handler.postDelayed(()->end("LE discovery timed out"),20000);
      } catch(Throwable e){end("Probe failed: "+e);}
    }
    private void show(String s){Log.i(tag,s);runOnUiThread(()->output.append(s+"\n"));}
    private void end(String s) {
      runOnUiThread(()->{
        if(finished)return;finished=true;
        show(s);
        handler.removeCallbacksAndMessages(null);
        if(gatt!=null){try{gatt.disconnect();gatt.close();}catch(Exception ignored){}gatt=null;}
        handler.postDelayed(this::finish,3000);
      });
    }
    @Override protected void onDestroy(){handler.removeCallbacksAndMessages(null);if(gatt!=null)try{gatt.disconnect();gatt.close();}catch(Exception ignored){}super.onDestroy();}
}