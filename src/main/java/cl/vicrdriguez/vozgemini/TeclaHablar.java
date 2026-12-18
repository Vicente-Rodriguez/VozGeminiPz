package cl.vicrdriguez.vozgemini;

import java.lang.reflect.Method;

// ¿El jugador tiene apretada la tecla de hablar AHORA? Lo pregunta directo al teclado del juego.
// Así ningún script (de este u otro mod) puede encender el micrófono sin que el jugador la apriete.
public final class TeclaHablar {
    private static final String NOMBRE = "VozGemini_Hablar"; // el mismo nombre que en Opciones > Teclas
    private static final int TECLA_K = 37;                    // código de la K en el teclado del juego

    private static Method getInstance, getKey, isKeyDown;
    private static boolean listo = false, fallo = false;

    private TeclaHablar() {}

    private static synchronized boolean preparar() {
        if (listo) return true;
        if (fallo) return false;
        try {
            Class<?> core = Class.forName("zombie.core.Core");
            getInstance = core.getMethod("getInstance");
            getKey = core.getMethod("getKey", String.class);
            isKeyDown = Class.forName("zombie.input.GameKeyboard").getMethod("isKeyDown", int.class);
            listo = true;
            Log.p("Microfono protegido: solo graba mientras la tecla de hablar esta apretada");
        } catch (Throwable t) {
            fallo = true;
            Log.p("No se pudo leer el teclado del juego (" + t + "); el microfono queda bajo control de Lua");
        }
        return listo;
    }

    public static boolean apretada() {
        if (!preparar()) return true; // sin acceso al teclado no bloqueamos el mod (queda escrito en el log)
        try {
            Object instancia = getInstance.invoke(null);
            int k = (Integer) getKey.invoke(instancia, NOMBRE);
            if (k <= 0) k = TECLA_K;
            return (Boolean) isKeyDown.invoke(null, k);
        } catch (Throwable t) {
            return true;
        }
    }
}
