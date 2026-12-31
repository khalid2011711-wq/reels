package com.home.reels;

import android.app.Activity;
import android.content.Intent;
import android.content.SharedPreferences;
import android.database.Cursor;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.DocumentsContract;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.TextView;
import android.widget.VideoView;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.Locale;

public class MainActivity extends Activity {
    static final int MINUTES = 20; // وقت المشاهدة اليومي

    VideoView video;
    TextView message;
    SharedPreferences prefs;
    final ArrayList<Uri> videos = new ArrayList<>();
    final Handler handler = new Handler(Looper.getMainLooper());
    int index = 0;
    float downY;

    final Runnable tick = new Runnable() {
        public void run() {
            if (video.isPlaying()) {
                prefs.edit().putString("day", today()).putInt("used", used() + 1).apply();
            }
            if (finished()) lock();
            handler.postDelayed(this, 1000);
        }
    };

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        prefs = getSharedPreferences("reels", MODE_PRIVATE);

        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);
        video = new VideoView(this);
        root.addView(video, new FrameLayout.LayoutParams(-1, -1, Gravity.CENTER));
        message = new TextView(this);
        message.setTextColor(Color.WHITE);
        message.setTextSize(24);
        message.setGravity(Gravity.CENTER);
        root.addView(message, new FrameLayout.LayoutParams(-1, -1));
        setContentView(root);

        video.setOnCompletionListener(player -> video.start());
        video.setOnErrorListener((player, what, extra) -> {
            message.setText("تعذر تشغيل الفيديو، اسحب للتالي");
            return true;
        });

        message.setOnTouchListener((view, event) -> {
            if (event.getAction() == MotionEvent.ACTION_DOWN) downY = event.getY();
            if (event.getAction() == MotionEvent.ACTION_UP) touch(event.getY() - downY);
            return true;
        });
    }

    void touch(float distance) {
        if (prefs.getString("folder", null) == null) {
            startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), 1);
            return;
        }
        if (finished() || videos.isEmpty()) return;
        if (distance < -100) { index = (index + 1) % videos.size(); play(); }
        else if (distance > 100) { index = (index - 1 + videos.size()) % videos.size(); play(); }
        else if (video.isPlaying()) video.pause();
        else video.start();
    }

    @Override
    protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        if (request == 1 && result == RESULT_OK && data != null) {
            Uri folder = data.getData();
            getContentResolver().takePersistableUriPermission(folder, Intent.FLAG_GRANT_READ_URI_PERMISSION);
            prefs.edit().putString("folder", folder.toString()).apply();
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        String folder = prefs.getString("folder", null);
        if (folder == null) {
            message.setText("المس الشاشة لاختيار مجلد الفيديوهات");
            return;
        }
        load(Uri.parse(folder));
        if (finished()) lock();
        else if (videos.isEmpty()) message.setText("لا توجد فيديوهات في المجلد");
        else play();
        handler.post(tick);
    }

    @Override
    protected void onPause() {
        super.onPause();
        handler.removeCallbacks(tick);
        video.stopPlayback();
    }

    void load(Uri tree) {
        videos.clear();
        Uri children = DocumentsContract.buildChildDocumentsUriUsingTree(
                tree, DocumentsContract.getTreeDocumentId(tree));
        String[] columns = {DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_MIME_TYPE};
        try (Cursor c = getContentResolver().query(children, columns, null, null, null)) {
            while (c != null && c.moveToNext()) {
                String type = c.getString(1);
                if (type != null && type.startsWith("video/")) {
                    videos.add(DocumentsContract.buildDocumentUriUsingTree(tree, c.getString(0)));
                }
            }
        } catch (Exception e) {
            videos.clear();
        }
        if (index >= videos.size()) index = 0;
    }

    void play() {
        message.setText("");
        message.setBackgroundColor(Color.TRANSPARENT);
        video.setVideoURI(videos.get(index));
        video.start();
    }

    String today() {
        return new SimpleDateFormat("yyyyMMdd", Locale.US).format(new Date());
    }

    int used() {
        return today().equals(prefs.getString("day", "")) ? prefs.getInt("used", 0) : 0;
    }

    boolean finished() {
        return used() >= MINUTES * 60;
    }

    void lock() {
        video.stopPlayback();
        message.setBackgroundColor(Color.rgb(27, 16, 53));
        message.setText("انتهى وقت المشاهدة اليوم 🌙");
    }

    @Override
    public void onBackPressed() { }
}
