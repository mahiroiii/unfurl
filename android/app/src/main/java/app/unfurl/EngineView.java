package app.unfurl;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Rect;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.view.ActionMode;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.PixelCopy;
import android.view.View;
import android.view.WindowInsets;
import android.webkit.JavascriptInterface;
import android.webkit.MimeTypeMap;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;

import org.json.JSONObject;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.util.Collections;
import java.util.HashMap;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.regex.Pattern;

/**
 * The page being read: the reading engine in a WebView, and the snapshot that
 * plays page turns above it. It lies under Flutter's transparent surface, so
 * the app's bars and sheets are drawn over the page, and a copy of the window
 * shows the page without them.
 */
@SuppressLint("ViewConstructor")
final class EngineView extends FrameLayout implements PageTurnView.Listener {
    interface Listener extends Migration.Listener {
        /** A JSON message from the reading page. */
        void onEngineMessage(String message);

        /** The WebView's process died; its page is gone. */
        void onEngineLost();
    }

    interface Snapshot {
        void done(Map<String, Object> picture);
    }

    static final String HOST = "reader.invalid";
    static final String ORIGIN = "https://" + HOST;
    private static final Pattern TURN_ID = Pattern.compile("[A-Za-z0-9_-]{1,40}");
    private static final Pattern HEX_COLOR = Pattern.compile("#[0-9a-fA-F]{6}");

    private final Handler ui = new Handler(Looper.getMainLooper());
    private final Activity activity;
    private final LibraryFiles files;
    private final ExecutorService worker;
    private final Listener listener;
    private final PageTurnView turnView;
    private WebView web;
    private String page;
    private Bitmap shot;
    private boolean capturing;
    private boolean webTouchCancelled;

    EngineView(Activity activity, LibraryFiles files, ExecutorService worker, Listener listener) {
        super(activity);
        this.activity = activity;
        this.files = files;
        this.worker = worker;
        this.listener = listener;
        turnView = new PageTurnView(activity);
        addView(turnView, new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT));
        // The page gets the insets it needs in its settings; letting the
        // WebView see them would shift the layout as system bars hide.
        setOnApplyWindowInsetsListener((view, insets) ->
                Build.VERSION.SDK_INT >= 30 ? WindowInsets.CONSUMED
                        : insets.consumeSystemWindowInsets());
    }

    // ---------------------------------------------------------------- page

    /** Loads one of the app's own pages, keeping it if it is already there. */
    void load(String name) {
        if (web != null && name.equals(page)) {
            return;
        }
        if (web == null) {
            web = createWebView();
            addView(web, 0, new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT));
            turnView.attach(web, this);
        }
        page = name;
        // The bridge that can write files only exists while moving the old
        // library, on a page that shows no book.
        if ("migrate.html".equals(name)) {
            web.addJavascriptInterface(new Migration(files, message ->
                    ui.post(() -> listener.onMigration(message))), Migration.NAME);
        } else {
            web.removeJavascriptInterface(Migration.NAME);
        }
        web.loadUrl(ORIGIN + "/" + name);
    }

    /** Hands a JSON message to the page. */
    void send(String message) {
        if (web != null) {
            web.evaluateJavascript("window.receive&&window.receive(" + JSONObject.quote(message)
                    + ")", null);
        }
    }

    void setPaper(int color) {
        setBackgroundColor(color);
        if (web != null) {
            web.setBackgroundColor(color);
        }
    }

    @SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface"})
    private WebView createWebView() {
        WebView view = new BookWebView(activity);
        view.setBackgroundColor(Color.TRANSPARENT);
        view.setOverScrollMode(View.OVER_SCROLL_NEVER);
        view.setVerticalScrollBarEnabled(false);
        view.setHorizontalScrollBarEnabled(false);
        WebView.setWebContentsDebuggingEnabled(
                (activity.getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0
                        || activity.getPackageName().endsWith(".dev"));
        WebSettings settings = view.getSettings();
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
        view.addJavascriptInterface(new Bridge(), "UnfurlNative");
        view.setWebViewClient(new WebViewClient() {
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView view,
                                                              WebResourceRequest request) {
                return serve(request);
            }

            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                Uri uri = request.getUrl();
                if (request.isForMainFrame()) {
                    // Only load() changes the page.
                    return true;
                }
                String location = uri.toString();
                return !(isLocal(uri) || location.startsWith("blob:" + ORIGIN + "/")
                        || "data".equals(uri.getScheme()) || "about:blank".equals(location)
                        || "about:srcdoc".equals(location));
            }

            @Override
            public boolean onRenderProcessGone(WebView view, RenderProcessGoneDetail detail) {
                // Usually the system reclaimed memory. Start over with a new
                // WebView rather than letting the app die with it.
                discard();
                listener.onEngineLost();
                return true;
            }
        });
        return view;
    }

    private void discard() {
        turnView.finishNow();
        if (web != null) {
            WebView old = web;
            web = null;
            page = null;
            capturing = false;
            removeView(old);
            old.destroy();
        }
    }

    void destroy() {
        discard();
        shot = null;
    }

    void finishTurn() {
        turnView.finishNow();
    }

    /** Text selected in a book gets the app's toolbar, not the system's. */
    private static final class BookWebView extends WebView {
        BookWebView(Context context) {
            super(context);
        }

        @Override
        public ActionMode startActionMode(ActionMode.Callback callback) {
            return QuietActionMode.start(this, callback);
        }

        @Override
        public ActionMode startActionMode(ActionMode.Callback callback, int type) {
            return QuietActionMode.start(this, callback);
        }
    }

    // ---------------------------------------------------------------- touch

    /** Passes on one event of a gesture that started on the page. */
    void touch(MotionEvent event) {
        turnView.observe(event);
        if (event.getActionMasked() == MotionEvent.ACTION_DOWN) {
            webTouchCancelled = false;
        }
        if (turnView.tracksTouch()) {
            if (!webTouchCancelled) {
                webTouchCancelled = true;
                MotionEvent cancel = MotionEvent.obtain(event);
                cancel.setAction(MotionEvent.ACTION_CANCEL);
                dispatchTouchEvent(cancel);
                cancel.recycle();
            }
            turnView.onTouch(event);
            return;
        }
        if (!webTouchCancelled) {
            dispatchTouchEvent(event);
        }
    }

    // ---------------------------------------------------------------- bridge

    /** Methods callable from the page as window.UnfurlNative.*. */
    private final class Bridge {
        @JavascriptInterface
        public void post(final String message) {
            ui.post(() -> listener.onEngineMessage(message));
        }

        @JavascriptInterface
        public void tick() {
            ui.post(() -> performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK));
        }

        @JavascriptInterface
        public void turnBegin(final String id, final String style, final int direction,
                              final String paper, final boolean drag) {
            if (id == null || !TURN_ID.matcher(id).matches()) {
                return;
            }
            final int mode = "curl".equals(style) ? PageTurnView.CURL
                    : "cover".equals(style) ? PageTurnView.COVER
                    : "fade".equals(style) ? PageTurnView.FADE : PageTurnView.SLIDE;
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
    }

    // ------------------------------------------------------------ page turns

    private void beginTurn(String id, int style, int direction, int paper, boolean drag) {
        if (capturing || web == null) {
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
            postOnAnimation(() -> postOnAnimation(
                    () -> capture(id, style, direction, paper, drag)));
        } else {
            capturing = true;
            capture(id, style, direction, paper, drag);
        }
    }

    private void failTurn(String id) {
        capturing = false;
        turnView.releaseClaim();
        notifyTurn(id, "failed");
    }

    private void capture(String id, int style, int direction, int paper, boolean drag) {
        int width = getWidth();
        int height = getHeight();
        if (width <= 0 || height <= 0 || activity.isFinishing() || !isShown()) {
            failTurn(id);
            return;
        }
        if (shot == null || shot.getWidth() != width || shot.getHeight() != height) {
            shot = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888);
        }
        final Bitmap target = shot;
        try {
            PixelCopy.request(activity.getWindow(), windowRect(0, height), target, result -> {
                if (result != PixelCopy.SUCCESS || activity.isFinishing()) {
                    failTurn(id);
                    return;
                }
                capturing = false;
                turnView.show(id, target, style, direction, paper, drag);
                // Report readiness once the snapshot has reached the screen.
                turnView.postOnAnimation(() -> turnView.postOnAnimation(
                        () -> notifyTurn(id, "ready")));
            }, ui);
        } catch (IllegalArgumentException e) {
            failTurn(id);
        }
    }

    private Rect windowRect(int top, int bottom) {
        int[] origin = new int[2];
        getLocationInWindow(origin);
        return new Rect(origin[0], origin[1] + top, origin[0] + getWidth(), origin[1] + bottom);
    }

    @Override
    public void onTurnEvent(String id, String event) {
        notifyTurn(id, event);
    }

    private void notifyTurn(String id, String event) {
        if (web != null) {
            web.evaluateJavascript("window.__nativeTurn&&window.__nativeTurn('" + id + "','"
                    + event + "')", null);
        }
    }

    // -------------------------------------------------------------- snapshot

    /**
     * Copies the page as it is on screen. The pixels go back to the app, which
     * plays the book closing over them, and are kept as a JPEG at `path` for
     * the next time the book opens.
     */
    void snapshot(final String path, final Snapshot callback) {
        final int width = getWidth();
        final int height = getHeight();
        if (web == null || capturing || turnView.isActive() || width <= 0 || height <= 0
                || activity.isFinishing() || !isShown()) {
            callback.done(null);
            return;
        }
        final Bitmap target;
        try {
            target = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888);
            PixelCopy.request(activity.getWindow(), windowRect(0, height), target, result -> {
                if (result != PixelCopy.SUCCESS) {
                    target.recycle();
                    callback.done(null);
                    return;
                }
                worker.execute(() -> {
                    ByteBuffer pixels = ByteBuffer.allocate(target.getByteCount());
                    target.copyPixelsToBuffer(pixels);
                    Map<String, Object> picture = new HashMap<>();
                    picture.put("width", width);
                    picture.put("height", height);
                    picture.put("pixels", pixels.array());
                    ui.post(() -> callback.done(picture));
                    if (path != null) {
                        savePicture(target, new File(path));
                    }
                    target.recycle();
                });
            }, ui);
        } catch (IllegalArgumentException | OutOfMemoryError e) {
            callback.done(null);
        }
    }

    private static void savePicture(Bitmap bitmap, File target) {
        File dir = target.getParentFile();
        if (dir == null || (!dir.isDirectory() && !dir.mkdirs())) {
            return;
        }
        File temp = new File(dir, target.getName() + ".tmp");
        boolean written;
        try (FileOutputStream out = new FileOutputStream(temp)) {
            written = bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out);
        } catch (IOException e) {
            written = false;
        }
        if (!written || !temp.renameTo(target)) {
            LibraryFiles.delete(temp);
        }
    }

    // ---------------------------------------------------------------- assets

    private static boolean isLocal(Uri uri) {
        return "https".equals(uri.getScheme()) && HOST.equals(uri.getEncodedAuthority());
    }

    private WebResourceResponse serve(WebResourceRequest request) {
        Uri uri = request.getUrl();
        String path = uri.getPath();
        if (!"GET".equals(request.getMethod()) || !isLocal(uri) || path == null
                || !path.startsWith("/") || path.contains("\\") || path.indexOf(0) >= 0) {
            return missing();
        }
        for (String segment : path.split("/")) {
            if (".".equals(segment) || "..".equals(segment)) {
                return missing();
            }
        }
        try {
            if (path.startsWith("/book/")) {
                String id = path.substring(6);
                return LibraryFiles.BOOK_ID.matcher(id).matches()
                        ? file(new File(files.books, id), "application/octet-stream") : missing();
            }
            if (path.startsWith("/font/")) {
                File font = LibraryFiles.inside(files.fonts, path.substring(6));
                return font != null ? file(font, "font/ttf") : missing();
            }
            String asset = path.substring(1);
            return respond(mimeType(asset), activity.getAssets().open(asset));
        } catch (IOException e) {
            return missing();
        }
    }

    private static WebResourceResponse file(File file, String type) throws IOException {
        return respond(type, new FileInputStream(file));
    }

    private static WebResourceResponse respond(String type, InputStream data) {
        return new WebResourceResponse(type, null, 200, "OK",
                Collections.singletonMap("X-Content-Type-Options", "nosniff"), data);
    }

    private static WebResourceResponse missing() {
        return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found",
                Collections.emptyMap(), null);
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
            case "svg": return "image/svg+xml";
            default:
                String type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension);
                return type != null ? type : "application/octet-stream";
        }
    }
}
