package cl.vicrdriguez.vozgemini;

import javax.sound.sampled.AudioFormat;
import javax.sound.sampled.AudioSystem;
import javax.sound.sampled.TargetDataLine;
import java.util.function.Consumer;

// Graba el micrófono en trozos de 100 ms y se los pasa a quien los quiera (para enviarlos en vivo).
// Seguridad: solo graba mientras la tecla de hablar está físicamente apretada, y como máximo 60 segundos.
public class Grabadora {

    public static final AudioFormat FORMATO = new AudioFormat(16000f, 16, 1, true, false);
    public static final int BYTES_POR_SEGUNDO = 32000; // 16000 muestras x 2 bytes
    private static final int MAXIMO_BYTES = BYTES_POR_SEGUNDO * 60;

    private static TargetDataLine linea;
    private static Thread hilo;
    private static volatile boolean grabando = false;
    private static volatile int total = 0;

    // alRecibir: se llama con cada trozo de audio (desde el hilo del micrófono)
    public static synchronized boolean empezar(Consumer<byte[]> alRecibir) {
        if (grabando) return false;
        if (!TeclaHablar.apretada()) {
            Log.p("Grabacion rechazada: la tecla de hablar no esta apretada");
            return false;
        }
        try {
            linea = AudioSystem.getTargetDataLine(FORMATO);
            linea.open(FORMATO);
            linea.start();
        } catch (Exception e) {
            Log.p("No se pudo abrir el microfono: " + e);
            return false;
        }
        total = 0;
        grabando = true;

        // Hilo aparte para leer el micrófono sin congelar el juego
        hilo = new Thread(() -> {
            byte[] trozo = new byte[3200]; // 100 ms de audio
            int sinTecla = 0;              // trozos seguidos sin la tecla apretada
            while (grabando) {
                int leidos = linea.read(trozo, 0, trozo.length);
                if (leidos > 0) {
                    byte[] copia = new byte[leidos];
                    System.arraycopy(trozo, 0, copia, 0, leidos);
                    total += leidos;
                    alRecibir.accept(copia);
                }
                // Soltaste la tecla (0,3 s seguidos: un parpadeo no cuenta) o pasó el máximo: se apaga solo
                sinTecla = TeclaHablar.apretada() ? 0 : sinTecla + 1;
                if (sinTecla >= 3 || total >= MAXIMO_BYTES) {
                    Log.p("Microfono apagado: " + (sinTecla >= 3 ? "tecla soltada" : "maximo de 60 s")
                            + String.format(" (%.1f s grabados)", total / (double) BYTES_POR_SEGUNDO));
                    grabando = false;
                    linea.stop();
                }
            }
        }, "VozGemini-Microfono");
        hilo.setDaemon(true);
        hilo.start();
        return true;
    }

    // Detiene la grabación (si sigue) y devuelve cuántos bytes se grabaron.
    // Cuando vuelve, ya se entregaron todos los trozos.
    public static synchronized int detener() {
        if (hilo == null) return 0;
        grabando = false;
        try { linea.stop(); } catch (Exception ignored) {}
        try { hilo.join(500); } catch (InterruptedException ignored) {}
        try { linea.close(); } catch (Exception ignored) {}
        hilo = null;
        return total;
    }
}
