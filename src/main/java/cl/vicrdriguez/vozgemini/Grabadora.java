package cl.vicrdriguez.vozgemini;

import javax.sound.sampled.AudioFormat;
import javax.sound.sampled.AudioSystem;
import javax.sound.sampled.TargetDataLine;
import java.util.function.Consumer;

// Graba el micrófono en trozos de 100 ms y se los pasa a quien los quiera (para enviarlos en vivo)
public class Grabadora {

    public static final AudioFormat FORMATO = new AudioFormat(16000f, 16, 1, true, false);
    public static final int BYTES_POR_SEGUNDO = 32000; // 16000 muestras x 2 bytes

    private static TargetDataLine linea;
    private static Thread hilo;
    private static volatile boolean grabando = false;
    private static volatile int total = 0;

    // alRecibir: se llama con cada trozo de audio (desde el hilo del micrófono)
    public static synchronized boolean empezar(Consumer<byte[]> alRecibir) {
        if (grabando) return false;
        try {
            linea = AudioSystem.getTargetDataLine(FORMATO);
            linea.open(FORMATO);
            linea.start();
        } catch (Exception e) {
            System.out.println("[VozGemini] No se pudo abrir el microfono: " + e);
            return false;
        }
        total = 0;
        grabando = true;

        // Hilo aparte para leer el micrófono sin congelar el juego
        hilo = new Thread(() -> {
            byte[] trozo = new byte[3200]; // 100 ms de audio
            while (grabando) {
                int leidos = linea.read(trozo, 0, trozo.length);
                if (leidos > 0) {
                    byte[] copia = new byte[leidos];
                    System.arraycopy(trozo, 0, copia, 0, leidos);
                    total += leidos;
                    alRecibir.accept(copia);
                }
            }
        }, "VozGemini-Microfono");
        hilo.setDaemon(true);
        hilo.start();
        return true;
    }

    // Detiene la grabación; devuelve cuántos bytes se grabaron. Cuando vuelve, ya se entregaron todos los trozos.
    public static synchronized int detener() {
        if (!grabando) return 0;
        grabando = false;
        linea.stop();
        try { hilo.join(500); } catch (InterruptedException ignored) {}
        linea.close();
        return total;
    }
}
