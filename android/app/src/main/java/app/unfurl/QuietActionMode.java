package app.unfurl;

import android.content.Context;
import android.view.ActionMode;
import android.view.Menu;
import android.view.MenuInflater;
import android.view.View;
import android.widget.PopupMenu;

/**
 * An action mode without any interface. Text selected in a book shows the
 * app's own toolbar, drawn by Flutter, instead of Android's floating one; the
 * WebView still needs a live action mode, or it drops the selection.
 */
final class QuietActionMode extends ActionMode {
    private final Context context;
    private final Callback callback;
    private final Menu menu;
    private boolean finished;

    private QuietActionMode(View anchor, Callback callback) {
        this.context = anchor.getContext();
        this.callback = callback;
        this.menu = new PopupMenu(context, anchor).getMenu();
        setType(TYPE_FLOATING);
    }

    /** Starts the mode, or returns null if its owner refuses it. */
    static ActionMode start(View anchor, Callback callback) {
        QuietActionMode mode = new QuietActionMode(anchor, callback);
        if (!callback.onCreateActionMode(mode, mode.menu)) {
            return null;
        }
        mode.invalidate();
        return mode;
    }

    @Override
    public void invalidate() {
        if (!finished) {
            callback.onPrepareActionMode(this, menu);
        }
    }

    @Override
    public void finish() {
        if (!finished) {
            finished = true;
            callback.onDestroyActionMode(this);
        }
    }

    @Override
    public Menu getMenu() {
        return menu;
    }

    @Override
    public MenuInflater getMenuInflater() {
        return new MenuInflater(context);
    }

    @Override
    public void setTitle(CharSequence title) {
    }

    @Override
    public void setTitle(int resId) {
    }

    @Override
    public void setSubtitle(CharSequence subtitle) {
    }

    @Override
    public void setSubtitle(int resId) {
    }

    @Override
    public void setCustomView(View view) {
    }

    @Override
    public CharSequence getTitle() {
        return null;
    }

    @Override
    public CharSequence getSubtitle() {
        return null;
    }

    @Override
    public View getCustomView() {
        return null;
    }
}
