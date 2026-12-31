package app.unfurl;

import android.content.ContentResolver;
import android.content.Context;
import android.database.Cursor;
import android.net.Uri;
import android.provider.DocumentsContract;
import android.provider.DocumentsContract.Document;
import android.provider.OpenableColumns;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * The files behind the library, in the app's private storage:
 *
 * <pre>
 *   books/&lt;id&gt;      the book exactly as imported; the id is its SHA-256
 *   covers/&lt;id&gt;     its cover, a small picture
 *   fonts/&lt;name&gt;    imported typefaces
 * </pre>
 *
 * Everything is written to a temporary file first and renamed once it is
 * complete, so a file under its final name is always whole.
 */
final class LibraryFiles {
    static final Pattern BOOK_ID = Pattern.compile("[A-Za-z0-9_-]{1,128}");
    private static final Pattern FILE_NAME = Pattern.compile("[^/\\\\\\u0000]{1,120}");
    private static final String TEMP = ".part-";

    final File root;
    final File books;
    final File covers;
    final File fonts;
    private int count;

    LibraryFiles(Context context) {
        root = context.getFilesDir();
        books = folder("books");
        covers = folder("covers");
        fonts = folder("fonts");
        for (File dir : new File[] {books, covers, fonts}) {
            File[] stale = dir.listFiles((parent, name) -> name.startsWith(TEMP));
            if (stale != null) {
                for (File file : stale) {
                    delete(file);
                }
            }
        }
    }

    private File folder(String name) {
        File dir = new File(root, name);
        //noinspection ResultOfMethodCallIgnored
        dir.mkdirs();
        return dir;
    }

    static boolean delete(File file) {
        return file.delete() || !file.exists();
    }

    /** The file a name stands for inside a folder, or null for unsafe names. */
    static File inside(File dir, String name) {
        if (name == null || !FILE_NAME.matcher(name).matches() || name.startsWith(".")) {
            return null;
        }
        return new File(dir, name);
    }

    synchronized File temporary(File dir) {
        return new File(dir, TEMP + System.currentTimeMillis() + "-" + (++count));
    }

    static MessageDigest sha256() {
        try {
            return MessageDigest.getInstance("SHA-256");
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    static String hex(byte[] bytes) {
        StringBuilder text = new StringBuilder(bytes.length * 2);
        for (byte b : bytes) {
            text.append(Character.forDigit((b >> 4) & 15, 16)).append(Character.forDigit(b & 15, 16));
        }
        return text.toString();
    }

    /** Copies a stream to a file, waits until it is on disk, and returns its SHA-256. */
    static String copy(InputStream in, File target) throws IOException {
        MessageDigest digest = sha256();
        try (FileOutputStream out = new FileOutputStream(target)) {
            byte[] buffer = new byte[1 << 16];
            int read;
            while ((read = in.read(buffer)) > 0) {
                digest.update(buffer, 0, read);
                out.write(buffer, 0, read);
            }
            out.getFD().sync();
        }
        return hex(digest.digest());
    }

    static String hash(File file) throws IOException {
        MessageDigest digest = sha256();
        try (InputStream in = new FileInputStream(file)) {
            byte[] buffer = new byte[1 << 16];
            int read;
            while ((read = in.read(buffer)) > 0) {
                digest.update(buffer, 0, read);
            }
        }
        return hex(digest.digest());
    }

    /** Name, size and date of a picked document. */
    static Map<String, Object> describe(ContentResolver resolver, Uri uri) {
        Map<String, Object> info = new HashMap<>();
        info.put("uri", uri.toString());
        try (Cursor cursor = resolver.query(uri, new String[] {OpenableColumns.DISPLAY_NAME,
                OpenableColumns.SIZE, Document.COLUMN_LAST_MODIFIED}, null, null, null)) {
            if (cursor != null && cursor.moveToFirst()) {
                if (!cursor.isNull(0)) {
                    info.put("name", cursor.getString(0));
                }
                if (!cursor.isNull(1)) {
                    info.put("size", cursor.getLong(1));
                }
                int modified = cursor.getColumnIndex(Document.COLUMN_LAST_MODIFIED);
                if (modified >= 0 && !cursor.isNull(modified)) {
                    info.put("modified", cursor.getLong(modified));
                }
            }
        } catch (RuntimeException e) {
            // Providers may refuse the query; the path still names the file.
        }
        if (info.get("name") == null) {
            String path = uri.getLastPathSegment();
            info.put("name", path == null ? "book" : path.substring(path.lastIndexOf('/') + 1));
        }
        return info;
    }

    /** The SHA-256 of a document, which is the id it would have as a book. */
    static String hash(ContentResolver resolver, Uri uri) throws IOException {
        MessageDigest digest = sha256();
        try (InputStream in = resolver.openInputStream(uri)) {
            if (in == null) {
                throw new IOException("Nothing to read");
            }
            byte[] buffer = new byte[1 << 16];
            int read;
            while ((read = in.read(buffer)) > 0) {
                digest.update(buffer, 0, read);
            }
        }
        return hex(digest.digest());
    }

    private static final int MAX_FOUND = 20000;

    /**
     * Every file below a folder the reader has shared whose name ends in one
     * of the given extensions (in lower case, without the dot).
     */
    static List<Map<String, Object>> scan(ContentResolver resolver, Uri tree,
                                          List<String> extensions) throws IOException {
        Set<String> wanted = new HashSet<>(extensions);
        List<Map<String, Object>> found = new ArrayList<>();
        Set<String> visited = new HashSet<>();
        Deque<String> folders = new ArrayDeque<>();
        folders.add(DocumentsContract.getTreeDocumentId(tree));
        boolean first = true;
        while (!folders.isEmpty() && found.size() < MAX_FOUND) {
            String folder = folders.poll();
            if (!visited.add(folder)) {
                continue;
            }
            Uri children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, folder);
            try (Cursor cursor = resolver.query(children, new String[] {
                    Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME,
                    Document.COLUMN_MIME_TYPE, Document.COLUMN_SIZE,
                    Document.COLUMN_LAST_MODIFIED}, null, null, null)) {
                if (cursor == null) {
                    throw new IOException("The folder cannot be read");
                }
                while (cursor.moveToNext()) {
                    String id = cursor.getString(0);
                    String name = cursor.getString(1);
                    if (id == null || name == null || name.startsWith(".")) {
                        continue;
                    }
                    if (Document.MIME_TYPE_DIR.equals(cursor.getString(2))) {
                        folders.add(id);
                        continue;
                    }
                    String extension = name.substring(name.lastIndexOf('.') + 1)
                            .toLowerCase(Locale.ROOT);
                    if (!wanted.contains(extension)) {
                        continue;
                    }
                    Map<String, Object> file = new HashMap<>();
                    file.put("uri", DocumentsContract.buildDocumentUriUsingTree(tree, id).toString());
                    file.put("name", name);
                    file.put("size", cursor.isNull(3) ? 0L : cursor.getLong(3));
                    file.put("modified", cursor.isNull(4) ? 0L : cursor.getLong(4));
                    found.add(file);
                }
            } catch (IllegalArgumentException | IOException e) {
                // A folder that vanished while scanning is skipped, but the
                // shared folder itself has to be there.
                if (first) {
                    throw new IOException(e);
                }
            }
            first = false;
        }
        return found;
    }

    /** Stores a picked document as a book. */
    Map<String, Object> importBook(ContentResolver resolver, Uri uri) throws IOException {
        File temp = temporary(books);
        try {
            String id;
            try (InputStream in = resolver.openInputStream(uri)) {
                if (in == null) {
                    throw new IOException("Nothing to read");
                }
                id = copy(in, temp);
            }
            File target = new File(books, id);
            long size = temp.length();
            if (target.length() != size && !temp.renameTo(target)) {
                throw new IOException("Could not store the book");
            }
            Map<String, Object> result = new HashMap<>();
            result.put("id", id);
            result.put("size", size);
            return result;
        } finally {
            delete(temp);
        }
    }

    /** Stores a picked document as a font under the given file name. */
    void importFont(ContentResolver resolver, Uri uri, String name) throws IOException {
        File target = inside(fonts, name);
        if (target == null) {
            throw new IOException("Bad name");
        }
        File temp = temporary(fonts);
        try (InputStream in = resolver.openInputStream(uri)) {
            if (in == null) {
                throw new IOException("Nothing to read");
            }
            copy(in, temp);
            if (!temp.renameTo(target)) {
                throw new IOException("Could not store the font");
            }
        } finally {
            delete(temp);
        }
    }
}
