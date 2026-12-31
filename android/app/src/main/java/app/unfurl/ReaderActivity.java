package app.unfurl;

import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ContentResolver;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.content.res.Resources;
import android.graphics.Color;
import android.graphics.Insets;
import android.graphics.RectF;
import android.graphics.drawable.ColorDrawable;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.DocumentsContract;
import android.provider.Settings;
import android.view.HapticFeedbackConstants;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;

import androidx.annotation.NonNull;

import java.io.File;
import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode;
import io.flutter.embedding.android.RenderMode;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * The app's only screen, in two layers. The interface is Flutter's, drawn on a
 * transparent surface above the window; the page being read is the EngineView
 * below it. A touch belongs to one of them from the first finger down to the
 * last one up: to the page while a book is open and nothing of the interface
 * covers that spot, to Flutter otherwise.
 */
public final class ReaderActivity extends FlutterActivity implements EngineView.Listener {
    private static final int PICK = 1;
    private static final int PICK_FOLDER = 2;
    private static final String LAUNCH = "launch";
    /** Where the reader last picked something, for the picker to open there. */
    private static final String LAST_PICKED = "lastPicked";

    private final Handler ui = new Handler(Looper.getMainLooper());
    private final ExecutorService worker = Executors.newSingleThreadExecutor();
    private LibraryFiles files;
    private MethodChannel channel;
    private EngineView engine;
    private MethodChannel.Result picking;
    private boolean destroyed;

    private boolean dark;
    private int color;
    private boolean immersive;
    private boolean volumeKeys;
    private Map<String, Object> insets = new HashMap<>();

    private boolean pageTouch;
    private List<RectF> covered = new ArrayList<>();
    private boolean touchingPage;

    // ----------------------------------------------------------------- setup

    /** Flutter draws above the window, and lets the page show through. */
    @NonNull
    @Override
    protected BackgroundMode getBackgroundMode() {
        return BackgroundMode.transparent;
    }

    @NonNull
    @Override
    public RenderMode getRenderMode() {
        return RenderMode.surface;
    }

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        files = new LibraryFiles(this);
        channel = new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), "unfurl");
        channel.setMethodCallHandler(this::onCall);
    }

    @Override
    protected void onCreate(Bundle savedState) {
        super.onCreate(savedState);
        boolean night = (getResources().getConfiguration().uiMode
                & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
        // The colours the app last used, so that launching does not flash.
        SharedPreferences launch = getSharedPreferences(LAUNCH, MODE_PRIVATE);
        dark = launch.getBoolean("dark", night);
        color = launch.getInt("color", night ? 0xff101114 : 0xffeceef1);

        Window window = getWindow();
        window.setBackgroundDrawable(new ColorDrawable(color));
        window.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS);
        window.setStatusBarColor(Color.TRANSPARENT);
        window.setNavigationBarColor(Color.TRANSPARENT);
        if (Build.VERSION.SDK_INT >= 29) {
            window.setStatusBarContrastEnforced(false);
            window.setNavigationBarContrastEnforced(false);
        }
        WindowManager.LayoutParams attributes = window.getAttributes();
        attributes.layoutInDisplayCutoutMode =
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
        window.setAttributes(attributes);

        engine = new EngineView(this, files, worker, this);
        engine.setVisibility(View.INVISIBLE);
        ViewGroup root = findViewById(android.R.id.content);
        root.addView(engine, 0, new ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false);
        }
        window.getDecorView().setOnApplyWindowInsetsListener((view, windowInsets) -> {
            readInsets(windowInsets);
            return view.onApplyWindowInsets(windowInsets);
        });
        applySystemUi();
        window.getDecorView().requestApplyInsets();
    }

    @Override
    public void onPostResume() {
        super.onPostResume();
        // Flutter restores its own idea of the system bars here.
        applySystemUi();
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus && immersive) {
            applySystemUi();
        }
    }

    @Override
    public void onConfigurationChanged(@NonNull Configuration configuration) {
        super.onConfigurationChanged(configuration);
        engine.finishTurn();
    }

    @Override
    protected void onDestroy() {
        destroyed = true;
        finishPicking(null);
        engine.destroy();
        worker.shutdown();
        super.onDestroy();
    }

    private void tell(String method, Object arguments) {
        if (!destroyed && channel != null) {
            channel.invokeMethod(method, arguments);
        }
    }

    // ----------------------------------------------------------------- calls

    private void onCall(MethodCall call, MethodChannel.Result result) {
        switch (call.method) {
            case "start":
                result.success(startInfo());
                break;
            case "window":
                applyWindow(call);
                result.success(null);
                break;
            case "systemBrightness":
                result.success((double) systemBrightness());
                break;
            case "haptic":
                haptic(call.arguments instanceof String ? (String) call.arguments : "");
                result.success(null);
                break;
            case "pick":
                pick(Boolean.TRUE.equals(call.argument("multiple")), result);
                break;
            case "pickFolder":
                pickFolder(result);
                break;
            case "forgetFolder":
                forgetFolder(call.argument("uri"));
                result.success(null);
                break;
            case "scanFolder":
                inBackground(result, () -> LibraryFiles.scan(getContentResolver(),
                        Uri.parse(call.argument("uri")), call.argument("extensions")));
                break;
            case "hashDocument":
                inBackground(result, () -> LibraryFiles.hash(getContentResolver(),
                        Uri.parse(call.argument("uri"))));
                break;
            case "importBook":
                inBackground(result, () -> files.importBook(getContentResolver(),
                        Uri.parse(call.argument("uri"))));
                break;
            case "importFont":
                inBackground(result, () -> {
                    files.importFont(getContentResolver(), Uri.parse(call.argument("uri")),
                            call.argument("name"));
                    return null;
                });
                break;
            case "damagedBooks":
                inBackground(result, () -> damaged(call.argument("ids")));
                break;
            case "engineLoad":
                engine.load(call.argument("page"));
                result.success(null);
                break;
            case "engineSend":
                engine.send((String) call.arguments);
                result.success(null);
                break;
            case "engineView":
                applyEngineView(call);
                result.success(null);
                break;
            case "engineSnapshot":
                engine.snapshot(call.argument("path"), picture -> {
                    if (!destroyed) {
                        result.success(picture);
                    }
                });
                break;
            default:
                result.notImplemented();
        }
    }

    private interface Task {
        Object run() throws IOException;
    }

    private void inBackground(MethodChannel.Result result, Task task) {
        worker.execute(() -> {
            try {
                Object value = task.run();
                ui.post(() -> {
                    if (!destroyed) {
                        result.success(value);
                    }
                });
            } catch (IOException | RuntimeException e) {
                ui.post(() -> {
                    if (!destroyed) {
                        result.error("failed", e.getMessage(), null);
                    }
                });
            }
        });
    }

    private Map<String, Object> startInfo() {
        Map<String, Object> info = new HashMap<>();
        info.put("files", getFilesDir().getPath());
        info.put("cache", getCacheDir().getPath());
        info.put("sdk", Build.VERSION.SDK_INT);
        info.put("curl", PageTurnView.curlSupported());
        info.put("insets", insets);
        // Where WebView keeps the page storage that held version 2's library.
        info.put("oldLibrary", new File(getDataDir(),
                "app_webview/Default/IndexedDB/https_" + EngineView.HOST
                        + "_0.indexeddb.leveldb").isDirectory());
        try {
            info.put("version", getPackageManager().getPackageInfo(getPackageName(), 0).versionName);
        } catch (PackageManager.NameNotFoundException e) {
            info.put("version", "");
        }
        return info;
    }

    /** Books whose stored bytes are missing or no longer match their id. */
    private List<String> damaged(List<String> ids) {
        List<String> bad = new ArrayList<>();
        for (String id : ids) {
            try {
                if (!id.equals(LibraryFiles.hash(new File(files.books, id)))) {
                    bad.add(id);
                }
            } catch (IOException e) {
                bad.add(id);
            }
        }
        return bad;
    }

    // ---------------------------------------------------------------- engine

    private void applyEngineView(MethodCall call) {
        Boolean visible = call.argument("visible");
        if (visible != null) {
            engine.setVisibility(visible ? View.VISIBLE : View.INVISIBLE);
        }
        Number paper = call.argument("paper");
        if (paper != null) {
            engine.setPaper(paper.intValue());
        }
        Boolean touch = call.argument("touch");
        if (touch != null) {
            pageTouch = touch;
        }
        List<Double> rects = call.argument("covered");
        if (rects != null) {
            List<RectF> next = new ArrayList<>();
            for (int i = 0; i + 3 < rects.size(); i += 4) {
                next.add(new RectF(rects.get(i).floatValue(), rects.get(i + 1).floatValue(),
                        rects.get(i + 2).floatValue(), rects.get(i + 3).floatValue()));
            }
            covered = next;
        }
        if (touch != null || rects != null) {
            // Screen readers should find the layer that is in use, or both
            // while a toolbar or a message lies over the page.
            View flutter = findViewById(FLUTTER_VIEW_ID);
            if (flutter != null) {
                flutter.setImportantForAccessibility(pageTouch && covered.isEmpty()
                        ? View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
                        : View.IMPORTANT_FOR_ACCESSIBILITY_AUTO);
            }
            engine.setImportantForAccessibility(pageTouch
                    ? View.IMPORTANT_FOR_ACCESSIBILITY_AUTO
                    : View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
        }
    }

    private boolean onPage(float x, float y) {
        if (!pageTouch || engine.getVisibility() != View.VISIBLE) {
            return false;
        }
        for (RectF rect : covered) {
            if (rect.contains(x, y)) {
                return false;
            }
        }
        return true;
    }

    @Override
    public boolean dispatchTouchEvent(MotionEvent event) {
        if (event.getActionMasked() == MotionEvent.ACTION_DOWN) {
            touchingPage = onPage(event.getX(), event.getY());
        }
        if (touchingPage) {
            engine.touch(event);
            return true;
        }
        return super.dispatchTouchEvent(event);
    }

    @Override
    public boolean dispatchKeyEvent(KeyEvent event) {
        int code = event.getKeyCode();
        if (volumeKeys && (code == KeyEvent.KEYCODE_VOLUME_DOWN
                || code == KeyEvent.KEYCODE_VOLUME_UP)) {
            if (event.getAction() == KeyEvent.ACTION_DOWN && event.getRepeatCount() == 0) {
                tell("volumeKey", code == KeyEvent.KEYCODE_VOLUME_DOWN ? 1 : -1);
            }
            return true;
        }
        return super.dispatchKeyEvent(event);
    }

    @Override
    public void onEngineMessage(String message) {
        tell("engineMessage", message);
    }

    @Override
    public void onEngineLost() {
        tell("engineLost", null);
    }

    @Override
    public void onMigration(String message) {
        tell("migration", message);
    }

    // ---------------------------------------------------------------- window

    private void readInsets(WindowInsets windowInsets) {
        float density = getResources().getDisplayMetrics().density;
        int left;
        int top;
        int right;
        int bottom;
        // The room system bars take when shown, so that hiding them while
        // reading does not move the page.
        if (Build.VERSION.SDK_INT >= 30) {
            Insets bars = windowInsets.getInsetsIgnoringVisibility(
                    WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
            left = bars.left;
            top = bars.top;
            right = bars.right;
            bottom = bars.bottom;
        } else {
            left = windowInsets.getStableInsetLeft();
            top = windowInsets.getStableInsetTop();
            right = windowInsets.getStableInsetRight();
            bottom = windowInsets.getStableInsetBottom();
            if (windowInsets.getDisplayCutout() != null) {
                left = Math.max(left, windowInsets.getDisplayCutout().getSafeInsetLeft());
                top = Math.max(top, windowInsets.getDisplayCutout().getSafeInsetTop());
                right = Math.max(right, windowInsets.getDisplayCutout().getSafeInsetRight());
            }
        }
        Map<String, Object> next = new HashMap<>();
        next.put("left", (double) (left / density));
        next.put("top", (double) (top / density));
        next.put("right", (double) (right / density));
        next.put("bottom", (double) (bottom / density));
        if (!next.equals(insets)) {
            insets = next;
            tell("insets", next);
        }
    }

    private void applyWindow(MethodCall call) {
        Boolean nextDark = call.argument("dark");
        Number nextColor = call.argument("color");
        if (nextDark != null && nextColor != null) {
            dark = nextDark;
            color = nextColor.intValue();
            getWindow().setBackgroundDrawable(new ColorDrawable(color));
            if (Boolean.TRUE.equals(call.argument("launch"))) {
                getSharedPreferences(LAUNCH, MODE_PRIVATE).edit()
                        .putBoolean("dark", dark).putInt("color", color).apply();
            }
        }
        Boolean nextImmersive = call.argument("immersive");
        if (nextImmersive != null) {
            immersive = nextImmersive;
        }
        applySystemUi();
        Boolean awake = call.argument("keepAwake");
        if (awake != null) {
            if (awake) {
                getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            } else {
                getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            }
        }
        Boolean keys = call.argument("volumeKeys");
        if (keys != null) {
            volumeKeys = keys;
        }
        // Linear light from 0 to 1; negative for the system brightness.
        Number light = call.argument("brightness");
        if (light != null && !Double.isNaN(light.doubleValue())) {
            WindowManager.LayoutParams params = getWindow().getAttributes();
            params.screenBrightness = light.floatValue() < 0
                    ? WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                    : Math.max(0.001f, Math.min(1f, light.floatValue()));
            getWindow().setAttributes(params);
        }
    }

    @SuppressWarnings("deprecation")
    private void applySystemUi() {
        if (Build.VERSION.SDK_INT >= 30) {
            WindowInsetsController controller = getWindow().getInsetsController();
            if (controller == null) {
                return;
            }
            int light = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                    | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
            controller.setSystemBarsAppearance(dark ? 0 : light, light);
            if (immersive) {
                controller.setSystemBarsBehavior(
                        WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
                controller.hide(WindowInsets.Type.systemBars());
            } else {
                controller.show(WindowInsets.Type.systemBars());
            }
        } else {
            int flags = View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                    | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION;
            if (!dark) {
                flags |= View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
                        | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;
            }
            if (immersive) {
                flags |= View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        | View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION;
            }
            getWindow().getDecorView().setSystemUiVisibility(flags);
        }
    }

    /** The system brightness as linear light from 0 to 1, or -1 if unknown. */
    private float systemBrightness() {
        try {
            int value = Settings.System.getInt(getContentResolver(),
                    Settings.System.SCREEN_BRIGHTNESS);
            Resources system = Resources.getSystem();
            int id = system.getIdentifier("config_screenBrightnessSettingMaximum",
                    "integer", "android");
            int max = id != 0 ? system.getInteger(id) : 255;
            if (max <= 1) {
                max = 255;
            }
            return Math.max(0f, Math.min(1f, (value - 1f) / (max - 1f)));
        } catch (Settings.SettingNotFoundException | Resources.NotFoundException e) {
            return -1f;
        }
    }

    private void haptic(String kind) {
        int constant;
        switch (kind) {
            case "stamp":
                constant = Build.VERSION.SDK_INT >= 30
                        ? HapticFeedbackConstants.CONFIRM : HapticFeedbackConstants.LONG_PRESS;
                break;
            case "press":
                constant = HapticFeedbackConstants.KEYBOARD_TAP;
                break;
            case "long":
                constant = HapticFeedbackConstants.LONG_PRESS;
                break;
            default:
                constant = HapticFeedbackConstants.CLOCK_TICK;
        }
        getWindow().getDecorView().performHapticFeedback(constant);
    }

    // ---------------------------------------------------------------- picker

    private void pick(boolean multiple, MethodChannel.Result result) {
        Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        intent.addCategory(Intent.CATEGORY_OPENABLE);
        intent.setType("*/*");
        intent.putExtra(Intent.EXTRA_LOCAL_ONLY, true);
        intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, multiple);
        startPicker(intent, PICK, result);
    }

    /** Asks for a folder, and keeps the right to read it. */
    private void pickFolder(MethodChannel.Result result) {
        Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE);
        intent.putExtra(Intent.EXTRA_LOCAL_ONLY, true);
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION
                | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
        startPicker(intent, PICK_FOLDER, result);
    }

    private void startPicker(Intent intent, int code, MethodChannel.Result result) {
        if (picking != null) {
            result.success(null);
            return;
        }
        String last = getSharedPreferences(LAUNCH, MODE_PRIVATE).getString(LAST_PICKED, null);
        if (last != null) {
            intent.putExtra(DocumentsContract.EXTRA_INITIAL_URI, Uri.parse(last));
        }
        picking = result;
        try {
            startActivityForResult(intent, code);
        } catch (ActivityNotFoundException e) {
            finishPicking(null);
        }
    }

    private void forgetFolder(String uri) {
        try {
            getContentResolver().releasePersistableUriPermission(Uri.parse(uri),
                    Intent.FLAG_GRANT_READ_URI_PERMISSION);
        } catch (SecurityException e) {
            // Already withdrawn in the system's settings.
        }
    }

    @Override
    protected void onActivityResult(int code, int status, Intent data) {
        if (code != PICK && code != PICK_FOLDER) {
            super.onActivityResult(code, status, data);
            return;
        }
        List<Uri> uris = new ArrayList<>();
        if (status == RESULT_OK && data != null) {
            ClipData clip = data.getClipData();
            if (clip != null) {
                for (int i = 0; i < clip.getItemCount(); i++) {
                    addDocument(uris, clip.getItemAt(i).getUri());
                }
            } else {
                addDocument(uris, data.getData());
            }
        }
        if (!uris.isEmpty()) {
            Uri last = uris.get(uris.size() - 1);
            if (code == PICK_FOLDER) {
                getContentResolver().takePersistableUriPermission(last,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION);
                last = DocumentsContract.buildDocumentUriUsingTree(last,
                        DocumentsContract.getTreeDocumentId(last));
            }
            getSharedPreferences(LAUNCH, MODE_PRIVATE).edit()
                    .putString(LAST_PICKED, last.toString()).apply();
        }
        if (code == PICK_FOLDER) {
            finishFolder(uris.isEmpty() ? null : uris.get(0));
        } else {
            finishPicking(uris);
        }
    }

    private static void addDocument(List<Uri> uris, Uri uri) {
        if (uri != null && ContentResolver.SCHEME_CONTENT.equals(uri.getScheme())) {
            uris.add(uri);
        }
    }

    private void finishFolder(Uri tree) {
        MethodChannel.Result result = picking;
        picking = null;
        if (result == null || destroyed) {
            return;
        }
        if (tree == null) {
            result.success(null);
            return;
        }
        // Folder ids of the system's storage read "primary:Books/Novels".
        String id = DocumentsContract.getTreeDocumentId(tree);
        String path = id.substring(id.indexOf(':') + 1);
        Map<String, Object> folder = new HashMap<>();
        folder.put("uri", tree.toString());
        folder.put("name", path.isEmpty() ? id : path);
        result.success(folder);
    }

    private void finishPicking(List<Uri> uris) {
        MethodChannel.Result result = picking;
        picking = null;
        if (result == null || destroyed) {
            return;
        }
        if (uris == null || uris.isEmpty()) {
            result.success(null);
            return;
        }
        inBackground(result, () -> {
            List<Map<String, Object>> documents = new ArrayList<>();
            for (Uri uri : uris) {
                documents.add(LibraryFiles.describe(getContentResolver(), uri));
            }
            return documents;
        });
    }
}
