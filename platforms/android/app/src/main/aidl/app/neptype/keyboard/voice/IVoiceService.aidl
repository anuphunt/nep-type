package app.neptype.keyboard.voice;

import android.os.ParcelFileDescriptor;
import app.neptype.keyboard.voice.IVoiceClient;

/** What the keyboard asks of the voice process. Audio goes through the pipe, never through here. */
oneway interface IVoiceService {
    void prepare(in ParcelFileDescriptor model, long offset, long length, IVoiceClient client);
    void begin(int dictation, in ParcelFileDescriptor audio, boolean onePhrase);
    void cancel(int dictation);
}
