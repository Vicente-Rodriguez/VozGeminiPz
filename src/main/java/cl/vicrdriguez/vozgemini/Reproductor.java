package cl.vicrdriguez.vozgemini;

import javax.sound.sampled.*;

public class Reproductor {
    // Gemini manda mono a 24 kHz; lo pasamos a estéreo para ubicarlo izquierda/derecha
    private static final AudioFormat FORMATO_SALIDA = new AudioFormat(24000f, 16, 2, true, false);
    private static final int MUESTRAS_POR_BLOQUE = 480; // 20 ms de audio

    // Posición del NPC que habla: la actualiza Lua en cada tick
    private static volatile float volumen = 1f;   // 0 = no se oye, 1 = al lado
    private static volatile float paneo = 0f;     // -1 = izquierda, 0 = centro, 1 = derecha
    private static volatile float tapado = 0f;    // 0 = directo, 1 = detrás de paredes (sin agudos)
    private static volatile boolean sonando = false;
    private static volatile boolean cortado = false; // interrumpido: dejar de sonar YA

    // Colchón: el parlante empieza a sonar recién cuando hay 250 ms de audio guardado. Así, si un pedazo
    // de audio llega un poco tarde por la red, no queda un hueco a mitad de frase (eso suena "robótico").
    private static final int BYTES_POR_SEGUNDO = 24000 * 4;
    private static final int COLCHON = BYTES_POR_SEGUNDO / 4;            // 250 ms
    private static final int BUFER_LINEA = BYTES_POR_SEGUNDO * 6 / 10;  // 600 ms

    private SourceDataLine linea;
    private boolean empezo = false;
    private long escritos = 0;
    private float izqAnterior = 1f, derAnterior = 1f;
    private float filtrado = 0f;        // memoria del filtro que apaga los agudos
    private float tapadoAnterior = 0f;

    public static void posicion(float vol, float pan, float tap) {
        volumen = Math.max(0f, Math.min(1f, vol));
        paneo = Math.max(-1f, Math.min(1f, pan));
        tapado = Math.max(0f, Math.min(1f, tap));
    }

    public static boolean estaSonando() {
        return sonando;
    }

    // El jugador interrumpió: lo que esté sonando se corta al tiro
    public static void cortar() {
        cortado = true;
    }

    public synchronized void abrir() throws LineUnavailableException {
        linea = AudioSystem.getSourceDataLine(FORMATO_SALIDA);
        linea.open(FORMATO_SALIDA, BUFER_LINEA);
        // No la arrancamos todavía: primero juntamos el colchón (ver reproducir)
        empezo = false;
        escritos = 0;
        cortado = false;
        float[] g = ganancias();
        izqAnterior = g[0];
        derAnterior = g[1];
        // "sonando" se activa recién cuando llega audio (no al conectar): así significa "está hablando de verdad"
    }

    // Volumen de cada parlante según la posición (paneo de "potencia constante")
    // y el volumen de las voces que eligió el jugador (100% = normal)
    private static float[] ganancias() {
        double angulo = (paneo + 1) * Math.PI / 4;       // de 0 a 90 grados
        float compensa = (float) Math.sqrt(2);           // para que al centro suene igual que antes
        float extra = Config.volumen() / 100f;
        return new float[] {
                (float) (volumen * Math.cos(angulo)) * compensa * extra,
                (float) (volumen * Math.sin(angulo)) * compensa * extra
        };
    }

    // Con el volumen alto, los picos se redondean suave (en vez de cortarse y sonar rotos)
    private static final float UMBRAL = 22000f;

    private static short limitar(float valor) {
        float a = Math.abs(valor);
        if (a > UMBRAL) {
            float rango = Short.MAX_VALUE - UMBRAL;
            a = UMBRAL + rango * (float) Math.tanh((a - UMBRAL) / rango);
            valor = Math.copySign(a, valor);
        }
        if (valor > Short.MAX_VALUE) return Short.MAX_VALUE;
        if (valor < Short.MIN_VALUE) return Short.MIN_VALUE;
        return (short) valor;
    }

    // Botón "Probar" de la configuración: un par de notas cortas al volumen elegido
    public static void probarVolumen() {
        Thread hilo = new Thread(() -> {
            try {
                SourceDataLine l = AudioSystem.getSourceDataLine(FORMATO_SALIDA);
                l.open(FORMATO_SALIDA, 19200);
                l.start();
                float extra = Config.volumen() / 100f;
                int porNota = 24000 * 22 / 100;                 // 0,22 s cada nota
                double[] notas = { 523.25, 659.25, 783.99 };    // do, mi, sol
                byte[] salida = new byte[porNota * notas.length * 4];
                for (int n = 0; n < notas.length; n++) {
                    for (int i = 0; i < porNota; i++) {
                        double env = Math.min(1, i / 240.0) * Math.min(1, (porNota - i) / 1200.0);
                        float s = (float) (Math.sin(2 * Math.PI * notas[n] * i / 24000.0) * 9000 * env) * extra;
                        short v = limitar(s);
                        int o = (n * porNota + i) * 4;
                        salida[o] = (byte) v;
                        salida[o + 1] = (byte) (v >> 8);
                        salida[o + 2] = (byte) v;
                        salida[o + 3] = (byte) (v >> 8);
                    }
                }
                l.write(salida, 0, salida.length);
                l.drain();
                l.close();
            } catch (Exception e) {
                Log.p("No se pudo probar el volumen: " + e);
            }
        }, "VozGemini-probar-volumen");
        hilo.setDaemon(true);
        hilo.start();
    }

    // pcm: audio mono de 16 bits, como lo manda Gemini
    public synchronized void reproducir(byte[] pcm) {
        if (linea == null || cortado) return;
        sonando = true;
        int muestras = pcm.length / 2;
        for (int inicio = 0; inicio < muestras; inicio += MUESTRAS_POR_BLOQUE) {
            if (cortado) return;
            int n = Math.min(MUESTRAS_POR_BLOQUE, muestras - inicio);
            float[] meta = ganancias();
            float tapadoMeta = tapado;
            byte[] salida = new byte[n * 4];
            for (int i = 0; i < n; i++) {
                // Rampa suave entre el volumen anterior y el nuevo (evita "clics")
                float t = (float) i / n;
                float gi = izqAnterior + (meta[0] - izqAnterior) * t;
                float gd = derAnterior + (meta[1] - derAnterior) * t;

                int p = (inicio + i) * 2;
                float s = (short) ((pcm[p] & 0xff) | (pcm[p + 1] << 8));
                // Filtro "detrás del muro": promedia con lo anterior y se pierden los agudos (~600 Hz)
                filtrado += 0.15f * (s - filtrado);
                float tp = tapadoAnterior + (tapadoMeta - tapadoAnterior) * t;
                s = s * (1 - tp) + filtrado * tp;
                short izq = limitar(s * gi);
                short der = limitar(s * gd);

                int o = i * 4;
                salida[o] = (byte) izq;
                salida[o + 1] = (byte) (izq >> 8);
                salida[o + 2] = (byte) der;
                salida[o + 3] = (byte) (der >> 8);
            }
            izqAnterior = meta[0];
            derAnterior = meta[1];
            tapadoAnterior = tapadoMeta;
            linea.write(salida, 0, salida.length);
            escritos += salida.length;
            if (!empezo && escritos >= COLCHON) {
                linea.start();
                empezo = true;
            }
        }
    }

    public synchronized void cerrar() {
        if (linea != null) {
            // Una frase muy corta que no alcanzó a llenar el colchón: que suene igual
            if (!empezo && !cortado && escritos > 0) {
                linea.start();
                empezo = true;
            }
            if (cortado) linea.flush(); else linea.drain(); // interrumpido: no esperar a que termine
            linea.close();
            linea = null;
        }
        sonando = false;
    }
}