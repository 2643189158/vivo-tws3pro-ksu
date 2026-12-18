package local.vivo.connection;

import android.app.Activity;
import android.content.Intent;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.view.Gravity;
import android.view.View;
import android.view.Window;
import android.view.WindowManager;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.util.Log;

public final class PopupActivity extends Activity {
    private final Handler handler = new Handler(Looper.getMainLooper());

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        configure(getIntent());
    }

    @Override protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        configure(intent);
    }

    private int dp(float value) {
        return (int)(value * getResources().getDisplayMetrics().density + 0.5f);
    }

    private TextView label(String text, int size, int color) {
        TextView v = new TextView(this);
        v.setText(text);
        v.setTextColor(color);
        v.setTextSize(size);
        v.setGravity(Gravity.CENTER);
        return v;
    }

    private ImageView image(String file) {
        ImageView v = new ImageView(this);
        try (java.io.InputStream stream = getAssets().open(file)) {
            v.setImageBitmap(BitmapFactory.decodeStream(stream));
        } catch (Exception e) { Log.w("VivoTwsKsu", "Popup image load failed", e); }
        v.setScaleType(ImageView.ScaleType.FIT_CENTER);
        return v;
    }

    private void configure(Intent intent) {
        handler.removeCallbacksAndMessages(null);
        String address = intent.getStringExtra("address");
        if (address == null || !address.matches("[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}")) {
            finish();
            return;
        }

        Window window = getWindow();
        window.setBackgroundDrawable(new ColorDrawable(Color.TRANSPARENT));
        window.setDimAmount(0.25f);
        window.addFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND);
        window.setGravity(Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
        LinearLayout body = new LinearLayout(this);
        body.setOrientation(LinearLayout.VERTICAL);
        body.setGravity(Gravity.CENTER);
        body.setPadding(dp(24), dp(22), dp(24), dp(24));
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(0xff22272a);
        bg.setCornerRadius(dp(26));
        body.setBackground(bg);
        body.addView(label("vivo TWS 3 Pro", 21, Color.WHITE));
        TextView status = label("蓝牙已连接", 14, 0xffbbdccf);
        status.setPadding(0, dp(6), 0, dp(12));
        body.addView(status);
        FrameLayout art = new FrameLayout(this);
        body.addView(art, new LinearLayout.LayoutParams(-1, dp(196)));
        ImageView closed = image("close_1.webp");
        ImageView opened = image("open_1.webp");
        art.addView(closed, new FrameLayout.LayoutParams(-1, -1));
        art.addView(opened, new FrameLayout.LayoutParams(-1, -1));
        opened.setAlpha(0f);
        TextView detail = label("耳机设置   ›", 16, Color.WHITE);
        detail.setPadding(dp(12), dp(12), dp(12), dp(8));
        body.addView(detail);
        body.setOnClickListener(v -> {
            try {
                Intent panel = new Intent("oplus.intent.action.MELODY_DISPLAY_EARPHONE")
                    .setPackage("com.oplus.melody")
                    .putExtra("device_mac_info", address)
                    .putExtra("device_title", "vivo TWS 3 Pro");
                startActivity(panel);
            } catch (Exception e) {
                startActivity(new Intent(Settings.ACTION_BLUETOOTH_SETTINGS));
            }
            finish();
        });
        setContentView(body);
        window.setLayout(Math.min(getResources().getDisplayMetrics().widthPixels - dp(32), dp(420)), -2);
        WindowManager.LayoutParams params = window.getAttributes();
        params.y = dp(24);
        window.setAttributes(params);
        body.setAlpha(0f);
        body.setTranslationY(dp(35));
        body.animate().alpha(1f).translationY(0).setDuration(350).setInterpolator(new DecelerateInterpolator()).start();
        handler.postDelayed(() -> {
            closed.animate().alpha(0f).setDuration(300).start();
            opened.animate().alpha(1f).setDuration(400).start();
        }, 350);
        handler.postDelayed(this::finish, 5500);
        Log.i("VivoTwsKsu", "Connection popup displayed");
    }

    @Override protected void onDestroy() {
        handler.removeCallbacksAndMessages(null);
        super.onDestroy();
    }
}
