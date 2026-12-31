package app.unfurl;

import android.animation.Animator;
import android.animation.AnimatorListenerAdapter;
import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapShader;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.PorterDuff;
import android.graphics.PorterDuffXfermode;
import android.graphics.Shader;
import android.os.Build;
import android.view.MotionEvent;
import android.view.VelocityTracker;
import android.view.View;
import android.view.animation.PathInterpolator;

/**
 * Draws a snapshot of the current page above the WebView and animates it away
 * while the WebView already shows the new page underneath. Supports a sliding
 * pair of pages, a cover slide and a page curl, either as a timed animation or
 * following the finger, and a cross-fade for jumps and changes of layout.
 */
final class PageTurnView extends View {
    static final int SLIDE = 1;
    static final int COVER = 2;
    static final int CURL = 3;
    static final int FADE = 4;

    interface Listener {
        void onTurnEvent(String id, String event);
    }

    private static final float PI = (float) Math.PI;
    private static final int CURVE_STEPS = 12;
    private static final long WATCHDOG_MS = 5000;

    private final Paint bitmapPaint = new Paint(Paint.FILTER_BITMAP_FLAG);
    private final Paint texturePaint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
    private final Paint colorPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint shadowPaint = new Paint();
    private final float density;
    private final float[] verts = new float[4 * (CURVE_STEPS * 2 + 8)];
    private final float[] texs = new float[verts.length];
    private final int[] colors = new int[verts.length / 2];
    private final int[] paperColors = new int[verts.length / 2];
    private final Runnable watchdog = this::finishNow;

    private Listener listener;
    private View content;
    private Bitmap shot;
    private BitmapShader shader;
    private String id;
    private int style;
    private int dir = 1;
    private int paper = Color.WHITE;
    private ValueAnimator animator;

    // Slide and cover state: 0 keeps the old page in place, 1 removes it.
    private float progress;
    // Curl state, in "next page" orientation (mirrored for previous pages).
    private float anchorY;
    private float fingerX;
    private float fingerY;

    private boolean interactive;
    private boolean turned;
    private boolean released = true;
    private boolean committed;
    private boolean finishing;

    // The gesture currently on screen, observed for every touch event.
    private final VelocityTracker velocity = VelocityTracker.obtain();
    private boolean fingerDown;
    private boolean claimed;
    private float downX;
    private float downY;
    private float lastX;
    private float lastY;

    PageTurnView(Context context) {
        super(context);
        density = context.getResources().getDisplayMetrics().density;
        // INVISIBLE rather than GONE: the view stays laid out, so the first
        // turn after launch already knows the page size.
        setVisibility(INVISIBLE);
        setWillNotDraw(false);
    }

    void attach(View content, Listener listener) {
        this.content = content;
        this.listener = listener;
    }

    static boolean curlSupported() {
        // Hardware accelerated drawVertices is available from Android 10.
        return Build.VERSION.SDK_INT >= 29;
    }

    boolean isActive() {
        return id != null;
    }

    boolean isFingerDown() {
        return fingerDown;
    }

    /** Whether touch events of the current gesture belong to this view. */
    boolean tracksTouch() {
        return claimed || (id != null && interactive && !released);
    }

    /** Takes over the gesture in progress; the snapshot follows shortly. */
    void claimDrag() {
        claimed = fingerDown;
    }

    void releaseClaim() {
        claimed = false;
    }

    /** Records every touch event so a drag can be taken over mid-gesture. */
    void observe(MotionEvent event) {
        int action = event.getActionMasked();
        if (action == MotionEvent.ACTION_DOWN) {
            velocity.clear();
            fingerDown = true;
            downX = event.getX();
            downY = event.getY();
        }
        velocity.addMovement(event);
        lastX = event.getX();
        lastY = event.getY();
        if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
            fingerDown = false;
        }
    }

    /** Ends any running turn immediately, leaving the new page visible. */
    void finishNow() {
        if (id == null) {
            return;
        }
        String finished = id;
        if (animator != null) {
            animator.removeAllListeners();
            animator.cancel();
            animator = null;
        }
        reset();
        emit(finished, "done");
    }

    /** Shows a freshly captured snapshot of the current page. */
    void show(String turnId, Bitmap bitmap, int turnStyle, int direction, int paperColor,
              boolean wantsDrag) {
        removeCallbacks(watchdog);
        id = turnId;
        style = turnStyle == CURL && !curlSupported() ? COVER : turnStyle;
        dir = direction < 0 ? -1 : 1;
        paper = paperColor | 0xff000000;
        interactive = wantsDrag && claimed && fingerDown;
        claimed = false;
        released = !interactive;
        committed = !interactive;
        turned = false;
        finishing = false;
        progress = 0;
        if (shot != bitmap) {
            shot = bitmap;
            if (Build.VERSION.SDK_INT >= 31) {
                shader = new BitmapShader(bitmap, Shader.TileMode.DECAL, Shader.TileMode.DECAL);
            } else {
                shader = new BitmapShader(bitmap, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP);
            }
        }
        if (Build.VERSION.SDK_INT < 31) {
            clearBorder(bitmap);
        }
        texturePaint.setShader(shader);
        int height = Math.max(1, getHeight());
        anchorY = interactive ? clamp(downY, height * 0.12f, height - 1) : height * 0.94f;
        fingerX = getWidth() + 1;
        fingerY = anchorY;
        if (content != null) {
            content.setTranslationX(style == SLIDE ? dir * getWidth() : 0);
        }
        if (interactive) {
            // Catch up with the finger, which kept moving during the capture.
            track(lastX, lastY);
        }
        setVisibility(VISIBLE);
        invalidate();
        postDelayed(watchdog, WATCHDOG_MS);
    }

    /** Called once the WebView shows the new page underneath the snapshot. */
    void pageTurned(String turnId) {
        if (!turnId.equals(id)) {
            return;
        }
        turned = true;
        if (style != CURL) {
            applySlide();
            invalidate();
        }
        if (released) {
            settle(committed);
        }
    }

    /** Cancels a turn whose page could not change, or completes a cancelled drag. */
    void end(String turnId) {
        if (turnId.equals(id)) {
            finishNow();
        }
    }

    void onTouch(MotionEvent event) {
        if (!tracksTouch()) {
            return;
        }
        if (id == null) {
            // Still capturing: the finger state recorded by observe() decides
            // whether the snapshot will follow it or play a timed turn.
            if (event.getActionMasked() == MotionEvent.ACTION_UP
                    || event.getActionMasked() == MotionEvent.ACTION_CANCEL) {
                claimed = false;
            }
            return;
        }
        switch (event.getActionMasked()) {
            case MotionEvent.ACTION_MOVE:
                track(event.getX(), event.getY());
                break;
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_CANCEL:
                track(event.getX(), event.getY());
                velocity.computeCurrentVelocity(1000);
                float vx = velocity.getXVelocity() * -dir;
                float travelled = (downX - event.getX()) * dir;
                released = true;
                committed = event.getActionMasked() == MotionEvent.ACTION_UP
                        && (travelled > getWidth() * 0.18f || vx > 700 * density)
                        && vx > -250 * density;
                emit(id, committed ? "commit" : "cancel");
                if (!committed || turned) {
                    settle(committed);
                }
                break;
            default:
                break;
        }
    }

    private void track(float x, float y) {
        int width = getWidth();
        if (style == CURL) {
            // Canonical coordinates always turn towards the left edge.
            float cx = dir > 0 ? x : width - x;
            float startX = dir > 0 ? downX : width - downX;
            fingerX = Math.max(-width * 1.6f, Math.min(width + 1, width - (startX - cx)));
            fingerY = y + (anchorY - downY);
        } else {
            progress = clamp((downX - x) * dir / width, 0, 1);
            applySlide();
        }
        invalidate();
    }

    private void settle(final boolean commit) {
        if (finishing || id == null) {
            return;
        }
        finishing = true;
        final String turnId = id;
        final int width = getWidth();
        final int height = getHeight();
        final float fromP = progress;
        final float fromX = fingerX;
        final float fromY = fingerY;
        final float endX = -width - PI * curlRadius(width) - 8 * density;
        final float endY = anchorY - height * 0.12f;
        final boolean timedCurl = style == CURL && !interactive;
        float remaining;
        if (style == CURL) {
            float done = (width - fromX) / (width - endX);
            remaining = commit ? 1 - done : done;
        } else {
            remaining = commit ? 1 - fromP : fromP;
        }
        long base = style == CURL ? 480 : style == FADE ? 260 : 320;
        long duration = interactive
                ? (long) Math.max(150, base * clamp(remaining, 0, 1) * 0.9f)
                : base;
        animator = ValueAnimator.ofFloat(0f, 1f);
        animator.setDuration(duration);
        if (interactive) {
            animator.setInterpolator(new PathInterpolator(0.2f, 0.6f, 0.3f, 1f));
        } else if (style == CURL) {
            animator.setInterpolator(new PathInterpolator(0.42f, 0f, 0.22f, 1f));
        } else if (style == FADE) {
            animator.setInterpolator(new PathInterpolator(0.4f, 0f, 0.4f, 1f));
        } else {
            animator.setInterpolator(new PathInterpolator(0.3f, 0f, 0.12f, 1f));
        }
        animator.addUpdateListener(animation -> {
            float t = (float) animation.getAnimatedValue();
            if (style == CURL) {
                if (timedCurl) {
                    fingerX = width + 1 + (endX - width - 1) * t;
                    fingerY = anchorY - height * 0.12f
                            * (float) Math.sin(PI * Math.min(1f, t * 1.2f) / 2f);
                } else if (commit) {
                    fingerX = fromX + (endX - fromX) * t;
                    fingerY = fromY + (endY - fromY) * t;
                } else {
                    fingerX = fromX + (width + 1 - fromX) * t;
                    fingerY = fromY + (anchorY - fromY) * t;
                }
            } else {
                progress = commit ? fromP + (1 - fromP) * t : fromP * (1 - t);
                applySlide();
            }
            invalidate();
        });
        animator.addListener(new AnimatorListenerAdapter() {
            @Override
            public void onAnimationEnd(Animator animation) {
                animator = null;
                if (!turnId.equals(id)) {
                    return;
                }
                if (commit) {
                    reset();
                    emit(turnId, "done");
                } else {
                    // Keep covering the screen until the page underneath is restored.
                    if (content != null) {
                        content.setTranslationX(0);
                    }
                    emit(turnId, "cancelled");
                }
            }
        });
        animator.start();
    }

    private void applySlide() {
        if (content == null) {
            return;
        }
        int width = getWidth();
        if (style == SLIDE) {
            content.setTranslationX(turned ? dir * width * (1 - progress) : dir * width);
        } else if (style == FADE) {
            content.setTranslationX(0);
        } else {
            content.setTranslationX(dir < 0 && turned ? -width * (1 - progress) : 0);
        }
    }

    private void reset() {
        removeCallbacks(watchdog);
        id = null;
        interactive = false;
        released = true;
        finishing = false;
        progress = 0;
        if (content != null) {
            content.setTranslationX(0);
        }
        setVisibility(INVISIBLE);
        invalidate();
    }

    private void emit(String turnId, String event) {
        if (listener != null && turnId != null) {
            listener.onTurnEvent(turnId, event);
        }
    }

    @Override
    protected void onDraw(Canvas canvas) {
        if (id == null || shot == null || shot.isRecycled()) {
            return;
        }
        int width = getWidth();
        int height = getHeight();
        if (style == CURL) {
            drawCurl(canvas, width, height);
        } else if (style == FADE) {
            bitmapPaint.setAlpha(Math.round(255 * (1 - progress)));
            canvas.drawBitmap(shot, 0, 0, bitmapPaint);
            bitmapPaint.setAlpha(255);
        } else if (style == COVER && dir < 0) {
            // The previous page slides in over the current one from the left.
            float edge = turned ? width * progress : 0;
            canvas.save();
            canvas.clipRect(edge, 0, width, height);
            canvas.drawBitmap(shot, 0, 0, bitmapPaint);
            canvas.restore();
            if (edge > 0) {
                drawEdgeShadow(canvas, edge, 1 - progress * 0.6f);
            }
        } else {
            float offset = -dir * width * progress;
            canvas.drawBitmap(shot, offset, 0, bitmapPaint);
            if (style == COVER && progress > 0) {
                drawEdgeShadow(canvas, offset + width, 1 - progress * 0.6f);
            }
        }
    }

    /** A soft shadow cast to the right of a moving page edge. */
    private void drawEdgeShadow(Canvas canvas, float x, float strength) {
        float size = 20 * density;
        int dark = Color.argb((int) (80 * strength), 0, 0, 0);
        shadowPaint.setShader(new LinearGradient(x, 0, x + size, 0, dark, 0,
                Shader.TileMode.CLAMP));
        canvas.drawRect(x, 0, x + size, getHeight(), shadowPaint);
    }

    private float curlRadius(int width) {
        return Math.max(26 * density, width * 0.1f);
    }

    /**
     * Wraps the part of the page beyond a fold line around a cylinder. The page
     * is split into strips parallel to the fold so every strip maps linearly.
     */
    private void drawCurl(Canvas canvas, int width, int height) {
        final boolean mirror = dir < 0;
        final float ax = width;
        float vx = ax - fingerX;
        float vy = anchorY - fingerY;
        float length = (float) Math.hypot(vx, vy);
        // Until the finger is left of the corner nothing is folded yet; the
        // geometry below would flip and hide the whole page.
        if (length < 0.5f || vx < 0.5f) {
            canvas.drawBitmap(shot, 0, 0, bitmapPaint);
            return;
        }
        float nx = vx / length;
        float ny = vy / length;
        // Keep the fold from tilting unrealistically far.
        float maxTilt = 0.62f;
        if (Math.abs(ny) > maxTilt) {
            ny = Math.signum(ny) * maxTilt;
            nx = (float) Math.sqrt(1 - ny * ny);
        }
        float tx = -ny;
        float ty = nx;
        float fullRadius = curlRadius(width);
        float radius = fullRadius * Math.min(1f, length / (PI * fullRadius));
        float d0 = (length + PI * radius) / 2f;
        float s = ax * nx + anchorY * ny - d0;

        // Page extent in fold coordinates.
        float dMin = Float.MAX_VALUE;
        float dMax = -Float.MAX_VALUE;
        float wMin = Float.MAX_VALUE;
        float wMax = -Float.MAX_VALUE;
        for (int i = 0; i < 4; i++) {
            float cx = i == 1 || i == 2 ? width : 0;
            float cy = i >= 2 ? height : 0;
            float d = cx * nx + cy * ny - s;
            float w = cx * tx + cy * ty;
            dMin = Math.min(dMin, d);
            dMax = Math.max(dMax, d);
            wMin = Math.min(wMin, w);
            wMax = Math.max(wMax, w);
        }
        wMin -= 2;
        wMax += 2;

        // Shadow cast by the curl onto the new page.
        float shadow = clamp((width - fingerX) / (width * 0.25f), 0f, 1f);
        float fade = Math.max(0f, 1f - Math.max(0f, -fingerX) / width);
        if (radius > 1 && dMax > 0) {
            int alpha = (int) (95 * shadow * fade);
            float inner = s + radius;
            float outer = inner + radius * 1.4f;
            int n = 0;
            n = putPlain(n, inner, wMin, nx, ny, tx, ty, Color.argb(alpha, 0, 0, 0), mirror, width);
            n = putPlain(n, inner, wMax, nx, ny, tx, ty, Color.argb(alpha, 0, 0, 0), mirror, width);
            n = putPlain(n, outer, wMin, nx, ny, tx, ty, 0, mirror, width);
            n = putPlain(n, outer, wMax, nx, ny, tx, ty, 0, mirror, width);
            canvas.drawVertices(Canvas.VertexMode.TRIANGLE_STRIP, n * 2, verts, 0, null, 0,
                    colors, 0, null, 0, 0, colorPaint);
        }

        // Front: the flat part plus the rising half of the cylinder.
        int count = 0;
        float frontEnd = Math.min(dMax, PI * radius / 2f);
        if (dMin < 0) {
            count = putStrip(count, dMin, wMin, wMax, nx, ny, tx, ty, s, radius, mirror, width, false);
        }
        if (frontEnd > 0) {
            for (int i = 0; i <= CURVE_STEPS; i++) {
                float d = frontEnd * i / CURVE_STEPS;
                count = putStrip(count, d, wMin, wMax, nx, ny, tx, ty, s, radius, mirror, width, false);
            }
        } else {
            count = putStrip(count, 0, wMin, wMax, nx, ny, tx, ty, s, radius, mirror, width, false);
        }
        canvas.drawVertices(Canvas.VertexMode.TRIANGLE_STRIP, count * 2, verts, 0, texs, 0,
                colors, 0, null, 0, 0, texturePaint);

        // Back: the far half of the cylinder and the part folded over it.
        float backStart = PI * radius / 2f;
        if (dMax > backStart && radius > 1) {
            count = 0;
            float backCurveEnd = Math.min(dMax, PI * radius);
            for (int i = 0; i <= CURVE_STEPS; i++) {
                float d = backStart + (backCurveEnd - backStart) * i / CURVE_STEPS;
                count = putStrip(count, d, wMin, wMax, nx, ny, tx, ty, s, radius, mirror, width, true);
            }
            if (dMax > PI * radius) {
                count = putStrip(count, dMax, wMin, wMax, nx, ny, tx, ty, s, radius, mirror, width, true);
            }
            canvas.drawVertices(Canvas.VertexMode.TRIANGLE_STRIP, count * 2, verts, 0, texs, 0,
                    colors, 0, null, 0, 0, texturePaint);
            // Paper is mostly opaque: the mirrored print only shows through faintly.
            System.arraycopy(paperColors, 0, colors, 0, count);
            canvas.drawVertices(Canvas.VertexMode.TRIANGLE_STRIP, count * 2, verts, 0, texs, 0,
                    colors, 0, null, 0, 0, maskPaint());
        }
    }

    private Paint maskPaint;
    private int maskWidth;
    private int maskHeight;

    /**
     * Paints the vertex colours only inside the page rectangle: a white 2x2
     * core with a transparent border, stretched over the page and sampled
     * without filtering, masks out strips that extend past the page edges.
     */
    private Paint maskPaint() {
        int width = getWidth();
        int height = getHeight();
        if (maskPaint == null) {
            Bitmap mask = Bitmap.createBitmap(4, 4, Bitmap.Config.ARGB_8888);
            mask.eraseColor(Color.TRANSPARENT);
            for (int x = 1; x < 3; x++) {
                for (int y = 1; y < 3; y++) {
                    mask.setPixel(x, y, Color.WHITE);
                }
            }
            maskPaint = new Paint();
            maskPaint.setShader(new BitmapShader(mask, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP));
            maskPaint.setAlpha(226);
        }
        if (width != maskWidth || height != maskHeight) {
            maskWidth = width;
            maskHeight = height;
            android.graphics.Matrix matrix = new android.graphics.Matrix();
            matrix.setScale(width / 2f, height / 2f);
            matrix.postTranslate(-width / 2f, -height / 2f);
            maskPaint.getShader().setLocalMatrix(matrix);
        }
        return maskPaint;
    }

    /** Adds the two vertices of a strip boundary at distance d from the fold. */
    private int putStrip(int n, float d, float wMin, float wMax, float nx, float ny,
                         float tx, float ty, float s, float radius, boolean mirror,
                         int width, boolean back) {
        float shift;
        float shade;
        if (d <= 0) {
            shift = 0;
            shade = 1;
        } else if (d <= PI * radius) {
            float theta = d / radius;
            shift = radius * (float) Math.sin(theta) - d;
            shade = back ? 0.8f + 0.2f * (float) -Math.cos(theta)
                    : 0.62f + 0.38f * (float) Math.cos(theta);
        } else {
            shift = PI * radius - 2 * d;
            shade = 1;
        }
        int gray = (int) (255 * clamp(shade, 0, 1));
        int lit = Color.rgb(gray, gray, gray);
        int paperLit = Color.rgb(
                Color.red(paper) * gray / 255,
                Color.green(paper) * gray / 255,
                Color.blue(paper) * gray / 255);
        for (int k = 0; k < 2; k++) {
            float w = k == 0 ? wMin : wMax;
            float px = (s + d) * nx + w * tx;
            float py = (s + d) * ny + w * ty;
            float qx = px + shift * nx;
            float qy = py + shift * ny;
            verts[n * 2] = mirror ? width - qx : qx;
            verts[n * 2 + 1] = qy;
            texs[n * 2] = mirror ? width - px : px;
            texs[n * 2 + 1] = py;
            colors[n] = lit;
            paperColors[n] = paperLit;
            n++;
        }
        return n;
    }

    private int putPlain(int n, float d, float w, float nx, float ny, float tx, float ty,
                         int color, boolean mirror, int width) {
        float px = d * nx + w * tx;
        float py = d * ny + w * ty;
        verts[n * 2] = mirror ? width - px : px;
        verts[n * 2 + 1] = py;
        colors[n] = color;
        return n + 1;
    }

    /** Makes the outermost pixels transparent so clamped lookups vanish. */
    private static void clearBorder(Bitmap bitmap) {
        if (!bitmap.isMutable()) {
            return;
        }
        Canvas canvas = new Canvas(bitmap);
        Paint clear = new Paint();
        clear.setXfermode(new PorterDuffXfermode(PorterDuff.Mode.CLEAR));
        clear.setStyle(Paint.Style.STROKE);
        clear.setStrokeWidth(2);
        canvas.drawRect(0, 0, bitmap.getWidth(), bitmap.getHeight(), clear);
    }

    private static float clamp(float value, float min, float max) {
        return Math.max(min, Math.min(max, value));
    }
}
