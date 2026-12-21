package com.pbbakery.app;

import android.Manifest;
import android.content.ClipData;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.util.Base64;
import android.webkit.JavascriptInterface;
import android.webkit.WebView;
import androidx.core.content.FileProvider;
import com.getcapacitor.BridgeActivity;
import java.io.File;
import java.io.FileOutputStream;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        // أول ما التطبيق يفتح: اطلب إذن الكاميرا لو لسه مش متفعّل
        if (Build.VERSION.SDK_INT >= 23
                && checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{Manifest.permission.CAMERA}, 1);
        }
        try {
            WebView wv = getBridge().getWebView();
            // جسر لإرسال صورة الباركود على واتساب
            wv.addJavascriptInterface(new PBNative(), "PBNative");
            // التحديد والنسخ مقفولين من الصفحة نفسها ومسموحين جوه خانات الكتابة بس
        } catch (Exception ignored) {
        }
    }

    private Intent buildSend(Uri uri, String text) {
        Intent i = new Intent(Intent.ACTION_SEND);
        i.setType("image/png");
        i.putExtra(Intent.EXTRA_STREAM, uri);
        i.putExtra(Intent.EXTRA_TEXT, text);
        i.setClipData(ClipData.newRawUri("", uri));
        i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        return i;
    }

    private void launchShare(Uri uri, String text, String phone) {
        if (phone != null && phone.length() > 5) {
            String[] pkgs = new String[]{"com.whatsapp", "com.whatsapp.w4b"};
            for (String pkg : pkgs) {
                try {
                    Intent i = buildSend(uri, text);
                    i.setPackage(pkg);
                    i.putExtra("jid", phone + "@s.whatsapp.net");
                    startActivity(i);
                    return;
                } catch (Exception ignored) {
                }
            }
        }
        Intent chooser = Intent.createChooser(buildSend(uri, text), "ابعت الباركود");
        startActivity(chooser);
    }

    public class PBNative {
        @JavascriptInterface
        public String sharePng(String b64, String name, String text, String phone) {
            try {
                byte[] data = Base64.decode(b64, Base64.DEFAULT);
                File dir = new File(getCacheDir(), "share");
                dir.mkdirs();
                String safe = name.replaceAll("[^A-Za-z0-9._-]", "_");
                File f = new File(dir, safe);
                FileOutputStream o = new FileOutputStream(f);
                o.write(data);
                o.close();
                final Uri uri = FileProvider.getUriForFile(MainActivity.this, getPackageName() + ".fileprovider", f);
                final String t = text;
                final String ph = phone;
                runOnUiThread(new Runnable() {
                    @Override
                    public void run() {
                        try {
                            launchShare(uri, t, ph);
                        } catch (Exception ignored) {
                        }
                    }
                });
                return "ok";
            } catch (Exception e) {
                return "err:" + e.getMessage();
            }
        }
    }
}
