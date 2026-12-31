package app.unfurl;

import android.util.Base64;
import android.webkit.JavascriptInterface;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.security.MessageDigest;

/**
 * Moves the library of version 2 out of the WebView. Until version 3, books,
 * covers and fonts lived in the page's IndexedDB; the page migrate.html reads
 * them and hands them over in pieces through this bridge, which exists on
 * that page only. A book is accepted when its bytes hash to its id, so a
 * damaged copy can never pass for a whole one. Calls arrive one at a time on
 * the WebView's bridge thread.
 */
final class Migration {
    interface Listener {
        /** A JSON message for the app: progress, the result, or a failure. */
        void onMigration(String message);
    }

    static final String NAME = "UnfurlMigration";

    private final LibraryFiles files;
    private final Listener listener;
    private File target;
    private File temp;
    private FileOutputStream out;
    private MessageDigest digest;
    private String expected;

    Migration(LibraryFiles files, Listener listener) {
        this.files = files;
        this.listener = listener;
    }

    private File place(String kind, String name) {
        if ("book".equals(kind) || "cover".equals(kind)) {
            boolean valid = name != null && LibraryFiles.BOOK_ID.matcher(name).matches();
            return valid ? new File("book".equals(kind) ? files.books : files.covers, name) : null;
        }
        return "font".equals(kind) ? LibraryFiles.inside(files.fonts, name) : null;
    }

    /** Whether a file of this size has already been moved. */
    @JavascriptInterface
    public boolean has(String kind, String name, double size) {
        File file = place(kind, name);
        return file != null && file.isFile() && file.length() == (long) size;
    }

    @JavascriptInterface
    public double freeSpace() {
        return files.root.getUsableSpace();
    }

    @JavascriptInterface
    public boolean open(String kind, String name) {
        abandon();
        target = place(kind, name);
        if (target == null) {
            return false;
        }
        expected = "book".equals(kind) && name.matches("[0-9a-f]{64}") ? name : null;
        temp = files.temporary(target.getParentFile());
        try {
            digest = LibraryFiles.sha256();
            out = new FileOutputStream(temp);
            return true;
        } catch (IOException e) {
            abandon();
            return false;
        }
    }

    @JavascriptInterface
    public boolean write(String base64) {
        if (out == null) {
            return false;
        }
        try {
            byte[] bytes = Base64.decode(base64, Base64.DEFAULT);
            digest.update(bytes);
            out.write(bytes);
            return true;
        } catch (IOException | IllegalArgumentException e) {
            abandon();
            return false;
        }
    }

    /** Publishes the file written since open(), if it is what it should be. */
    @JavascriptInterface
    public boolean close(double size) {
        if (out == null) {
            return false;
        }
        try {
            out.getFD().sync();
            out.close();
            out = null;
            boolean whole = temp.length() == (long) size
                    && (expected == null || expected.equals(LibraryFiles.hex(digest.digest())));
            return whole && temp.renameTo(target);
        } catch (IOException e) {
            return false;
        } finally {
            abandon();
        }
    }

    private void abandon() {
        if (out != null) {
            try {
                out.close();
            } catch (IOException e) {
                // The file is dropped below.
            }
            out = null;
        }
        if (temp != null) {
            LibraryFiles.delete(temp);
            temp = null;
        }
    }

    @JavascriptInterface
    public void report(String message) {
        listener.onMigration(message);
    }
}
