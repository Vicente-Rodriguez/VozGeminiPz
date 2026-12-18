package cl.vicrdriguez.vozgemini;

import java.util.regex.Pattern;

// Todo lo que el mod escribe en console.txt pasa por aquí: si por error aparece una API key,
// se tapa antes de escribirla. Los jugadores comparten console.txt para pedir ayuda.
public final class Log {
    // Keys antiguas ("AIza...") y nuevas de AI Studio ("AQ.Ab8R...")
    private static final Pattern KEY_GOOGLE = Pattern.compile("(AIza|AQ\\.)[0-9A-Za-z_.\\-]{10,}");
    private static final Pattern KEY_EN_URL = Pattern.compile("(?i)([?&]key=)[^&\\s\"']+");

    private Log() {}

    public static String tapar(String texto) {
        if (texto == null) return "null";
        String t = KEY_GOOGLE.matcher(texto).replaceAll("$1***");
        return KEY_EN_URL.matcher(t).replaceAll("$1***");
    }

    public static void p(String texto) {
        System.out.println("[VozGemini] " + tapar(texto));
    }
}
