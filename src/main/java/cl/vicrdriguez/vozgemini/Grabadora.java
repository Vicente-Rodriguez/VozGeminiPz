package cl.vicrdriguez.vozgemini;

import javax.sound.sampled.*;
import java.io.*;

public class Grabadora {


    public static final AudioFormat FORMATO = new AudioFormat(16000f, 16, 1, true, false);


    private static TargetDataLine linea;
    private static Thread hilo;
    private static ByteArrayOutputStream buffer;
    private static volatile boolean grabando = false;


    public static synchronized boolean empezar() {
        if (grabando) return false;
        try {
            linea = AudioSystem.getTargetDataLine(FORMATO);
            linea.open(FORMATO);
            linea.start();
        } catch (Exception e) {
            System.out.print("[VozGemini] No se pudo abrir el microfono: " + e);
            return false;
        }
        buffer = new ByteArrayOutputStream();
        grabando = true;

        // Hilo aparte para leer el micrófono sin congelar el juego
        hilo = new Thread(() -> {
            byte[] trozo = new byte[3200]; // 100 ms de audio
            while (grabando) {
                int leidos = linea.read(trozo, 0, trozo.length);
                if (leidos > 0) buffer.write(trozo, 0, leidos);
            }
        }, "VozGemini-Microfono");
        hilo.setDaemon(true);
        hilo.start();
        return true;
    }


    public static synchronized byte[] detener() {
        if (!grabando) return new byte[0];
        grabando = false;
        linea.stop();
        try { hilo.join(500); } catch (InterruptedException ignored) {}
        linea.close();
        return buffer.toByteArray();
    }

    public static void guardarWav(byte[] audio, File archivo) throws IOException {
        archivo.getParentFile().mkdirs();
        try (AudioInputStream ais = new AudioInputStream(
                new ByteArrayInputStream(audio), FORMATO, audio.length / FORMATO.getFrameSize())) {
            AudioSystem.write(ais, AudioFileFormat.Type.WAVE, archivo);
        }
    }
}
