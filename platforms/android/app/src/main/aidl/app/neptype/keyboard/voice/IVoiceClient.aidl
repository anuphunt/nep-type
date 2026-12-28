package app.neptype.keyboard.voice;

/** What the voice process tells the keyboard. */
oneway interface IVoiceClient {
    /** error is 0 when the model is loaded. */
    void ready(boolean supported, String modelId, int error);
    void started(int dictation);
    void progress(int dictation, int state, long audioMs, String partial);
    void finishing(int dictation);
    void result(int dictation, String status, int code, String text, long speechMs, boolean last);
}
