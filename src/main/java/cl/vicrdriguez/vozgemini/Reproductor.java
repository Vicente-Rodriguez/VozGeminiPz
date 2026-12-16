package cl.vicrdriguez.vozgemini;

import javax.sound.sampled.*;

public class Reproductor {
    // Gemini responde en 24 kHz, 16 bits, mono
    public static final AudioFormat FORMATO = new AudioFormat(24000f, 16, 1, true, false);
    private SourceDataLine linea;

    public void abrir() throws LineUnavailableException {
        linea = AudioSystem.getSourceDataLine(FORMATO);
        linea.open(FORMATO);
        linea.start();
    }

    public void reproducir(byte[] pcm) {
        if (linea != null) linea.write(pcm, 0, pcm.length);
    }

    public void cerrar() {
        if (linea != null) {
            linea.drain();
            linea.close();
            linea = null;
        }
    }
}