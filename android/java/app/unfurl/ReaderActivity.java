package app.unfurl;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ContentResolver;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.content.res.Configuration;
import android.content.res.Resources;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Insets;
import android.graphics.Rect;
import android.graphics.drawable.ColorDrawable;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.view.HapticFeedbackConstants;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.PixelCopy;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.MimeTypeMap;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.regex.Pattern;

public final class ReaderActivity extends Activity implements PageTurnView.Listener {
    private static final String HOST = "reader.invalid";
    private static final String ORIGIN = "https://" + HOST;
    private static final int PICK_BOOK = 1;
    private static final Pattern TURN_ID = Pattern.compile("[A-Za-z0-9_-]{1,40}");
    private static final Pattern HEX_COLOR = Pattern.compile("#[0-9a-fA-F]{6}");
    private static final Pattern BOOK_ID = Pattern.compile("[A-Za-z0-9_-]{1,128}");
    // Cached pictures of the page each book was left on, served back to the page.
    private static final String PAGE_PATH = "/page-cache/";

    private final Handler ui = new Handler(Looper.getMainLooper());
    private final ExecutorService pageWriter = Executors.newSingleThreadExecutor();
    private boolean pageCapturing;
    private boolean destroyed;
    private FrameLayout container;
    private WebView reader;
    private PageTurnView turnView;
    private ValueCallback<Uri[]> pendingFile;
    private Bitmap shot;
    private boolean capturing;
    private boolean webTouchCancelled;
    private volatile boolean volumeKeys;
    private volatile String insetsJson = "{\"top\":0,\"right\":0,\"bottom\":0,\"left\":0}";
    private boolean immersive;
    private boolean darkTheme;

    @Override
    public void onCreate(Bundle savedState) {
        super.onCreate(savedState);
        darkTheme = (getResources().getConfiguration().uiMode
                & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
        int background = darkTheme ? 0xff101114 : 0xffeceef1;

        Window window = getWindow();
        window.setBackgroundDrawable(new ColorDrawable(background));
        window.setStatusBarColor(Color.TRANSPARENT);
        window.setNavigationBarColor(Color.TRANSPARENT);
        window.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS);
        if (Build.VERSION.SDK_INT >= 29) {
            window.setStatusBarContrastEnforced(false);
            window.setNavigationBarContrastEnforced(false);
        }
        WindowManager.LayoutParams attributes = window.getAttributes();
        attributes.layoutInDisplayCutoutMode =
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
        window.setAttributes(attributes);

        container = new FrameLayout(this);
        container.setBackgroundColor(background);
        reader = new WebView(this);
        reader.setBackgroundColor(background);
        reader.setOverScrollMode(View.OVER_SCROLL_NEVER);
        reader.setVerticalScrollBarEnabled(false);
        reader.setHorizontalScrollBarEnabled(false);
        turnView = new PageTurnView(this);
        turnView.attach(reader, this);
        container.addView(reader, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        container.addView(turnView, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        setContentView(container);
        setupEdgeToEdge();

        WebView.setWebContentsDebuggingEnabled(
                (getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0);
        WebSettings settings = reader.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setSupportZoom(false);
        settings.setBuiltInZoomControls(false);
        settings.setDisplayZoomControls(false);
        settings.setTextZoom(100);
        settings.setAllowContentAccess(false);
        settings.setAllowFileAccess(false);
        settings.setAllowFileAccessFromFileURLs(false);
        settings.setAllowUniversalAccessFromFileURLs(false);
        settings.setBlockNetworkLoads(true);
        settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        settings.setSafeBrowsingEnabled(false);
        settings.setGeolocationEnabled(false);
        reader.addJavascriptInterface(new Bridge(), "UnfurlNative");
        reader.setWebViewClient(new WebViewClient() {
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                return readAsset(request);
            }

            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                Uri uri = request.getUrl();
                if (request.isForMainFrame()) {
                    return !isLocal(uri)
                            || !("/".equals(uri.getPath()) || "/index.html".equals(uri.getPath()));
                }
                String location = uri.toString();
                return !(isLocal(uri) || location.startsWith("blob:" + ORIGIN + "/")
                        || "data".equals(uri.getScheme()) || "about:blank".equals(location)
                        || "about:srcdoc".equals(location));
            }

            @Override
            public void onPageFinished(WebView view, String url) {
                pushInsets();
            }
        });

        reader.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> callback,
                                             FileChooserParams params) {
                if (pendingFile != null || !isLocal(Uri.parse(view.getUrl()))) {
                    callback.onReceiveValue(null);
                    return true;
                }
                Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
                intent.addCategory(Intent.CATEGORY_OPENABLE);
                intent.setType("*/*");
                intent.putExtra(Intent.EXTRA_LOCAL_ONLY, true);
                intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE,
                        params.getMode() == FileChooserParams.MODE_OPEN_MULTIPLE);
                pendingFile = callback;
                try {
                    startActivityForResult(intent, PICK_BOOK);
                } catch (ActivityNotFoundException e) {
                    completePicker(null);
                }
                return true;
            }
        });
        reader.loadUrl(ORIGIN + "/");
    }

    // ---------------------------------------------------------------- insets

    private void setupEdgeToEdge() {
        if (Build.VERSION.SDK_INT >= 30) {
            getWindow().setDecorFitsSystemWindows(false);
            container.setOnApplyWindowInsetsListener((view, windowInsets) -> {
                Insets bars = windowInsets.getInsetsIgnoringVisibility(
                        WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
                Insets ime = windowInsets.getInsets(WindowInsets.Type.ime());
                updateInsets(bars.left, bars.top, bars.right, bars.bottom, ime.bottom);
                return WindowInsets.CONSUMED;
            });
        } else {
            container.setOnApplyWindowInsetsListener((view, windowInsets) -> {
                int left = windowInsets.getStableInsetLeft();
                int top = windowInsets.getStableInsetTop();
                int right = windowInsets.getStableInsetRight();
                int bottom = windowInsets.getStableInsetBottom();
                if (windowInsets.getDisplayCutout() != null) {
                    left = Math.max(left, windowInsets.getDisplayCutout().getSafeInsetLeft());
                    top = Math.max(top, windowInsets.getDisplayCutout().getSafeInsetTop());
                    right = Math.max(right, windowInsets.getDisplayCutout().getSafeInsetRight());
                }
                int keyboard = windowInsets.getSystemWindowInsetBottom() > bottom
                        ? windowInsets.getSystemWindowInsetBottom() : 0;
                updateInsets(left, top, right, bottom, keyboard);
                return windowInsets.consumeSystemWindowInsets();
            });
        }
        applySystemUi();
        container.requestApplyInsets();
    }

    private void updateInsets(int left, int top, int right, int bottom, int keyboard) {
        // Only the keyboard shrinks the page; system bars are handled in CSS.
        container.setPadding(0, 0, 0, keyboard);
        float density = getResources().getDisplayMetrics().density;
        insetsJson = String.format(Locale.ROOT,
                "{\"top\":%.1f,\"right\":%.1f,\"bottom\":%.1f,\"left\":%.1f,\"keyboard\":%s}",
                top / density, right / density, keyboard > 0 ? 0 : bottom / density,
                left / density, keyboard > 0 ? "true" : "false");
        pushInsets();
    }

    private void pushInsets() {
        if (reader != null) {
            reader.evaluateJavascript(
                    "window.__nativeInsets&&window.__nativeInsets(" + insetsJson + ")", null);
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
            controller.setSystemBarsAppearance(darkTheme ? 0 : light, light);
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
            if (!darkTheme) {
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

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus && immersive) {
            applySystemUi();
        }
    }

    @Override
    public void onConfigurationChanged(Configuration configuration) {
        super.onConfigurationChanged(configuration);
        turnView.finishNow();
    }

    // ---------------------------------------------------------------- bridge

    /** Methods callable from the page as window.UnfurlNative.*. */
    private final class Bridge {
        @JavascriptInterface
        public String insets() {
            return insetsJson;
        }

        @JavascriptInterface
        public boolean curlSupported() {
            return PageTurnView.curlSupported();
        }

        /** A light detent tick, used as books snap into place on the shelf. */
        @JavascriptInterface
        public void haptic() {
            ui.post(() -> reader.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK));
        }

        @JavascriptInterface
        public void setTheme(final boolean dark, final String color) {
            if (color == null || !HEX_COLOR.matcher(color).matches()) {
                return;
            }
            final int value = Color.parseColor(color);
            ui.post(() -> {
                darkTheme = dark;
                getWindow().setBackgroundDrawable(new ColorDrawable(value));
                container.setBackgroundColor(value);
                reader.setBackgroundColor(value);
                applySystemUi();
            });
        }

        @JavascriptInterface
        public void setImmersive(final boolean enabled) {
            ui.post(() -> {
                if (immersive != enabled) {
                    immersive = enabled;
                    applySystemUi();
                }
            });
        }

        @JavascriptInterface
        public void setKeepAwake(final boolean enabled) {
            ui.post(() -> {
                if (enabled) {
                    getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                } else {
                    getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                }
            });
        }

        /** Linear light from 0 to 1, or a negative value for the system brightness. */
        @JavascriptInterface
        public void setBrightness(final float value) {
            if (Float.isNaN(value)) {
                return;
            }
            ui.post(() -> {
                WindowManager.LayoutParams params = getWindow().getAttributes();
                params.screenBrightness = value < 0
                        ? WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                        : Math.max(0.001f, Math.min(1f, value));
                getWindow().setAttributes(params);
            });
        }

        /** The system brightness setting as linear light from 0 to 1, or -1 if unknown. */
        @JavascriptInterface
        public float systemBrightness() {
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

        @JavascriptInterface
        public void setVolumeKeys(boolean enabled) {
            volumeKeys = enabled;
        }

        @JavascriptInterface
        public void turnBegin(final String id, final String style, final int direction,
                              final String paper, final boolean drag) {
            if (id == null || !TURN_ID.matcher(id).matches()) {
                return;
            }
            final int mode = "curl".equals(style) ? PageTurnView.CURL
                    : "cover".equals(style) ? PageTurnView.COVER : PageTurnView.SLIDE;
            final int color = paper != null && HEX_COLOR.matcher(paper).matches()
                    ? Color.parseColor(paper) : Color.WHITE;
            ui.post(() -> beginTurn(id, mode, direction < 0 ? -1 : 1, color, drag));
        }

        @JavascriptInterface
        public void turnRun(final String id) {
            if (id != null && TURN_ID.matcher(id).matches()) {
                ui.post(() -> turnView.pageTurned(id));
            }
        }

        @JavascriptInterface
        public void turnEnd(final String id) {
            if (id != null && TURN_ID.matcher(id).matches()) {
                ui.post(() -> turnView.end(id));
            }
        }

        /** Saves the screen between top and bottom (CSS pixels) as a book's cached page. */
        @JavascriptInterface
        public void capturePage(final String id, final String book, final float top,
                                final float bottom) {
            if (id == null || !TURN_ID.matcher(id).matches()) {
                return;
            }
            final boolean valid = book != null && BOOK_ID.matcher(book).matches()
                    && top >= 0 && bottom > top;
            ui.post(() -> {
                if (valid) {
                    snapshotPage(id, book, top, bottom);
                } else {
                    notifyPage(id, false);
                }
            });
        }

        @JavascriptInterface
        public void dropPage(final String book) {
            if (book != null && BOOK_ID.matcher(book).matches()) {
                pageWriter.execute(() -> deletePage(book));
            }
        }
    }

    // ------------------------------------------------------------ page turns

    private void beginTurn(String id, int style, int direction, int paper, boolean drag) {
        if (capturing) {
            notifyTurn(id, "failed");
            return;
        }
        if (drag) {
            turnView.claimDrag();
        }
        if (turnView.isActive()) {
            // Jump the previous turn to its end, then let a frame without the
            // overlay reach the screen before copying it.
            turnView.finishNow();
            capturing = true;
            reader.postOnAnimation(() -> reader.postOnAnimation(
                    () -> capture(id, style, direction, paper, drag)));
        } else {
            capturing = true;
            capture(id, style, direction, paper, drag);
        }
    }

    private void capture(String id, int style, int direction, int paper, boolean drag) {
        int width = reader.getWidth();
        int height = reader.getHeight();
        if (width <= 0 || height <= 0 || isFinishing()) {
            capturing = false;
            turnView.releaseClaim();
            notifyTurn(id, "failed");
            return;
        }
        if (shot == null || shot.getWidth() != width || shot.getHeight() != height) {
            shot = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888);
        }
        int[] origin = new int[2];
        reader.getLocationInWindow(origin);
        Rect source = new Rect(origin[0], origin[1], origin[0] + width, origin[1] + height);
        final Bitmap target = shot;
        try {
            PixelCopy.request(getWindow(), source, target, result -> {
                capturing = false;
                if (result != PixelCopy.SUCCESS || isFinishing()) {
                    turnView.releaseClaim();
                    notifyTurn(id, "failed");
                    return;
                }
                turnView.show(id, target, style, direction, paper, drag);
                // Report readiness once the snapshot has reached the screen.
                turnView.postOnAnimation(() -> turnView.postOnAnimation(
                        () -> notifyTurn(id, "ready")));
            }, ui);
        } catch (IllegalArgumentException e) {
            capturing = false;
            turnView.releaseClaim();
            notifyTurn(id, "failed");
        }
    }

    @Override
    public void onTurnEvent(String id, String event) {
        notifyTurn(id, event);
    }

    private void notifyTurn(String id, String event) {
        reader.evaluateJavascript("window.__nativeTurn&&window.__nativeTurn('" + id + "','"
                + event + "')", null);
    }

    // ------------------------------------------------------------ page cache

    private File pageDir() {
        return new File(getCacheDir(), "pages");
    }

    private void snapshotPage(String id, String book, float top, float bottom) {
        float density = getResources().getDisplayMetrics().density;
        int width = reader.getWidth();
        int from = Math.max(0, Math.round(top * density));
        int to = Math.min(reader.getHeight(), Math.round(bottom * density));
        // A page turn's overlay would end up in the picture.
        if (pageCapturing || capturing || turnView.isActive() || width <= 0 || to - from < 32
                || isFinishing()) {
            notifyPage(id, false);
            return;
        }
        pageCapturing = true;
        final Bitmap target = Bitmap.createBitmap(width, to - from, Bitmap.Config.ARGB_8888);
        int[] origin = new int[2];
        reader.getLocationInWindow(origin);
        Rect source = new Rect(origin[0], origin[1] + from, origin[0] + width, origin[1] + to);
        try {
            PixelCopy.request(getWindow(), source, target, result -> {
                if (result != PixelCopy.SUCCESS || destroyed) {
                    target.recycle();
                    pageCapturing = false;
                    notifyPage(id, false);
                    return;
                }
                pageWriter.execute(() -> {
                    boolean saved = writePage(book, target);
                    target.recycle();
                    ui.post(() -> {
                        pageCapturing = false;
                        notifyPage(id, saved);
                    });
                });
            }, ui);
        } catch (IllegalArgumentException e) {
            target.recycle();
            pageCapturing = false;
            notifyPage(id, false);
        }
    }

    private boolean writePage(String book, Bitmap bitmap) {
        File dir = pageDir();
        if (!dir.isDirectory() && !dir.mkdirs()) {
            return false;
        }
        File temp = new File(dir, book + ".tmp");
        boolean written;
        try (FileOutputStream out = new FileOutputStream(temp)) {
            written = bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out);
        } catch (IOException e) {
            written = false;
        }
        if (written && temp.renameTo(new File(dir, book + ".jpg"))) {
            return true;
        }
        //noinspection ResultOfMethodCallIgnored
        temp.delete();
        return false;
    }

    private void deletePage(String book) {
        //noinspection ResultOfMethodCallIgnored
        new File(pageDir(), book + ".jpg").delete();
    }

    private void notifyPage(String id, boolean saved) {
        if (!destroyed) {
            reader.evaluateJavascript("window.__nativePage&&window.__nativePage('" + id + "',"
                    + saved + ")", null);
        }
    }

    private WebResourceResponse readPage(String name) {
        if (!name.endsWith(".jpg")
                || !BOOK_ID.matcher(name.substring(0, name.length() - 4)).matches()) {
            return missingAsset();
        }
        try {
            return new WebResourceResponse("image/jpeg", null, 200, "OK",
                    Collections.singletonMap("X-Content-Type-Options", "nosniff"),
                    new FileInputStream(new File(pageDir(), name)));
        } catch (IOException e) {
            return missingAsset();
        }
    }

    @Override
    public boolean dispatchTouchEvent(MotionEvent event) {
        turnView.observe(event);
        if (event.getActionMasked() == MotionEvent.ACTION_DOWN) {
            webTouchCancelled = false;
        }
        if (turnView.tracksTouch()) {
            if (!webTouchCancelled) {
                webTouchCancelled = true;
                MotionEvent cancel = MotionEvent.obtain(event);
                cancel.setAction(MotionEvent.ACTION_CANCEL);
                super.dispatchTouchEvent(cancel);
                cancel.recycle();
            }
            turnView.onTouch(event);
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
                reader.evaluateJavascript("window.__nativeKey&&window.__nativeKey("
                        + (code == KeyEvent.KEYCODE_VOLUME_DOWN ? 1 : -1) + ")", null);
            }
            return true;
        }
        return super.dispatchKeyEvent(event);
    }

    // ---------------------------------------------------------------- assets

    private static boolean isLocal(Uri uri) {
        return "https".equals(uri.getScheme()) && HOST.equals(uri.getEncodedAuthority());
    }

    private WebResourceResponse readAsset(WebResourceRequest request) {
        Uri uri = request.getUrl();
        if (!"GET".equals(request.getMethod()) || !isLocal(uri)) {
            return missingAsset();
        }
        String path = uri.getPath();
        if (path == null || !path.startsWith("/") || path.contains("\\") || path.indexOf(0) >= 0) {
            return missingAsset();
        }
        for (String segment : path.split("/")) {
            if (".".equals(segment) || "..".equals(segment)) {
                return missingAsset();
            }
        }
        if (path.startsWith(PAGE_PATH)) {
            return readPage(path.substring(PAGE_PATH.length()));
        }
        String asset = "/".equals(path) ? "index.html" : path.substring(1);
        try {
            InputStream data = getAssets().open(asset);
            return new WebResourceResponse(mimeType(asset), null, 200, "OK",
                    Collections.singletonMap("X-Content-Type-Options", "nosniff"), data);
        } catch (IOException e) {
            return missingAsset();
        }
    }

    private static String mimeType(String path) {
        String extension = path.substring(path.lastIndexOf('.') + 1).toLowerCase(Locale.ROOT);
        switch (extension) {
            case "js":
            case "mjs": return "text/javascript";
            case "css": return "text/css";
            case "html": return "text/html";
            case "json": return "application/json";
            case "wasm": return "application/wasm";
            case "woff": return "font/woff";
            case "woff2": return "font/woff2";
            case "ttf": return "font/ttf";
            case "otf": return "font/otf";
            case "svg": return "image/svg+xml";
            default:
                String type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension);
                return type != null ? type : "application/octet-stream";
        }
    }

    private static WebResourceResponse missingAsset() {
        return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found",
                Collections.emptyMap(), null);
    }

    // ---------------------------------------------------------- file picker

    @Override
    protected void onActivityResult(int code, int result, Intent data) {
        super.onActivityResult(code, result, data);
        if (code != PICK_BOOK) {
            return;
        }
        List<Uri> files = new ArrayList<>();
        if (result == RESULT_OK && data != null) {
            ClipData clip = data.getClipData();
            if (clip != null) {
                for (int i = 0; i < clip.getItemCount(); i++) {
                    addContentUri(files, clip.getItemAt(i).getUri());
                }
            } else {
                addContentUri(files, data.getData());
            }
        }
        completePicker(files.isEmpty() ? null : files.toArray(new Uri[0]));
    }

    private static void addContentUri(List<Uri> files, Uri uri) {
        if (uri != null && ContentResolver.SCHEME_CONTENT.equals(uri.getScheme())) {
            files.add(uri);
        }
    }

    private void completePicker(Uri[] files) {
        ValueCallback<Uri[]> callback = pendingFile;
        pendingFile = null;
        if (callback != null) {
            callback.onReceiveValue(files);
        }
    }

    @Override
    public void onBackPressed() {
        reader.evaluateJavascript("typeof window.readerBack === 'function' && window.readerBack()",
                handled -> {
                    if (!"true".equals(handled)) {
                        finish();
                    }
                });
    }

    @Override
    protected void onDestroy() {
        destroyed = true;
        pageWriter.shutdown();
        completePicker(null);
        turnView.finishNow();
        ((ViewGroup) reader.getParent()).removeView(reader);
        reader.destroy();
        super.onDestroy();
    }
}
