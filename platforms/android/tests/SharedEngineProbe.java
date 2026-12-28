import app.neptype.keyboard.core.SharedEngine;
import java.nio.charset.StandardCharsets;
public final class SharedEngineProbe {
    static String hex(String value) {
        StringBuilder out = new StringBuilder();
        for (byte b : value.getBytes(StandardCharsets.UTF_8)) out.append(String.format(java.util.Locale.ROOT,"%02x",b & 255));
        return out.toString();
    }
    public static void main(String[] args) {
        try (SharedEngine engine = new SharedEngine(args[0])) {
            if (args[1].equals("--dictionary-id")) { System.out.println(SharedEngine.dictionaryId()); return; }
            if (args[1].equals("--voice")) { // mode, flags, before, after, then transcripts
                for (int i=6;i<args.length;i++) {
                    String[] values = engine.voiceText(args[i],args[4],args[5],Integer.parseInt(args[2]),Integer.parseInt(args[3]));
                    StringBuilder line = new StringBuilder(values == null ? "null" : "");
                    for (int j=0;values != null && j<values.length;j++) line.append(j==0 ? "" : "\t").append(hex(values[j]));
                    System.out.println(line);
                }
                return;
            }
            for (int i=2;i<args.length;i++) {
                StringBuilder line = new StringBuilder();
                for (String value : engine.candidates(args[i],Integer.parseInt(args[1]))) {
                    if (line.length()>0) line.append('\t');
                    line.append(hex(value));
                }
                System.out.println(line);
            }
        }
    }
}
