package app.neptype.keyboard.core;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
/** JNI transport only; the shared Rust engine owns all language logic. */
public final class SharedEngine implements AutoCloseable {
    public static final int NEPALI = 0, ENGLISH = 1, ALL_NEPALI = 2;
    static { System.loadLibrary("neptype_jni"); }
    public static native String dictionaryId();
    /** Android: map the dictionary pack (length bytes at offset in fd) before any other call. */
    public static native boolean loadPack(int fd, long offset, long length);
    /** Results of {@link #wordsSave}. */
    public static final int WORDS_SAVED = 0, WORDS_REFUSED = 1, WORDS_NOT_NEWER = 2, WORDS_NOT_WRITTEN = 3;
    /** The word rules this engine understands: 1 reads the word updates under v1. */
    public static native int wordsCompatibility();
    /** The word revision to fetch, given the published latest.json: 0 for none, -1 if it cannot be read. */
    public static long wordsWanted(String folder, byte[] latest) { return wordsWanted(folder.getBytes(StandardCharsets.UTF_8), latest); }
    /** Keeps a word update for the next time the process starts. The words in use stay. */
    public static int wordsSave(String folder, byte[] file) { return wordsSave(folder.getBytes(StandardCharsets.UTF_8), file); }
    /** Uses the saved word update from now on if it is newer than the built-in words. Call it once,
     *  right after the pack is loaded; later calls change nothing. Returns the revision in use. */
    public static long wordsLoad(String folder) { return wordsLoad(folder.getBytes(StandardCharsets.UTF_8)); }
    /** The revision of the words in use. */
    public static native long wordsRevision();
    private static native long wordsWanted(byte[] folder, byte[] latest);
    private static native int wordsSave(byte[] folder, byte[] file);
    private static native long wordsLoad(byte[] folder);
    private long handle;
    public SharedEngine(String directory) {
        if (directory.indexOf('\0') >= 0) throw new IllegalArgumentException("Invalid directory");
        handle = create(directory.getBytes(StandardCharsets.UTF_8));
        if (handle == 0) throw new IllegalStateException("Shared engine or dictionaries unavailable");
    }
    public synchronized List<String> candidates(String roman, int mode) {
        if (handle == 0) throw new IllegalStateException("Engine is closed");
        if (roman.indexOf('\0') >= 0) throw new IllegalArgumentException("Embedded NUL");
        byte[][] values = candidates(handle, roman.getBytes(StandardCharsets.UTF_8), mode);
        if (values == null) throw new IllegalStateException("Shared engine rejected lookup");
        List<String> result = new ArrayList<>();
        for (byte[] value : values) result.add(new String(value, StandardCharsets.UTF_8));
        return result;
    }
    public static final int VOICE_LOANWORDS = 1, VOICE_DIGITS = 2, VOICE_NEPALI_DIGITS = 4;
    /** What to insert for one dictated phrase, then its unchanged transcript when that differs.
     *  Null when the engine gives nothing: a transcript that is not blank is then inserted as it is. */
    public synchronized String[] voiceText(String transcript, String before, String after, int mode, int flags) {
        if (handle == 0) throw new IllegalStateException("Engine is closed");
        byte[][] values = voiceText(handle, voiceBytes(transcript), voiceBytes(before), voiceBytes(after), mode, flags);
        if (values == null) return null;
        String[] result = new String[values.length];
        for (int i = 0; i < values.length; i++) result[i] = new String(values[i], StandardCharsets.UTF_8);
        return result;
    }
    /** The text around the caret is another app's, so it can hold anything. */
    private static byte[] voiceBytes(String value) { return value.replace('\0', ' ').getBytes(StandardCharsets.UTF_8); }
    @Override public synchronized void close() { if (handle != 0) { destroy(handle); handle = 0; } }
    /** Stateless JSON request, as sent by the Swift adapters. Null when the engine rejects it. */
    public static String query(String request) {
        byte[] value = query(request.getBytes(StandardCharsets.UTF_8));
        return value == null ? null : new String(value, StandardCharsets.UTF_8);
    }
    /** A composer owns private undo history; destroy it with composerDestroy. */
    public static native long composerCreate();
    public static native long composerClone(long composer);
    public static native void composerDestroy(long composer);
    public static String composerQuery(long composer, String request) {
        byte[] value = composerQuery(composer, request.getBytes(StandardCharsets.UTF_8));
        return value == null ? null : new String(value, StandardCharsets.UTF_8);
    }
    private static native byte[] query(byte[] request);
    private static native byte[] composerQuery(long composer, byte[] request);
    private static native long create(byte[] directory);
    private static native byte[][] candidates(long engine, byte[] roman, int mode);
    private static native byte[][] voiceText(long engine, byte[] raw, byte[] before, byte[] after, int mode, int flags);
    private static native void destroy(long engine);
}
