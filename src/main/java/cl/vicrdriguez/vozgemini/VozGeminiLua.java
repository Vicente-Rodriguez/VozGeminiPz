package cl.vicrdriguez.vozgemini;

import se.krka.kahlua.integration.annotations.LuaMethod;

// Funciones que ZombieBuddy publica para que Lua las llame (con el nombre de @LuaMethod)
public class VozGeminiLua {

    // ===== API key (ventana de configuración dentro del juego) =====

    @LuaMethod(name = "VozGemini_tieneApiKey", global = true)
    public static boolean tieneApiKey() {
        return Config.apiKey() != null;
    }

    @LuaMethod(name = "VozGemini_guardarApiKey", global = true)
    public static boolean guardarApiKey(String key) {
        boolean ok = Config.guardarApiKey(key);
        if (ok) Config.probarApiKey();
        return ok;
    }

    private static final String URL_KEY = "https://aistudio.google.com/api-keys";

    // Abre la página para crear la key en el navegador normal del jugador (solo páginas de Google AI Studio)
    @LuaMethod(name = "VozGemini_abrirNavegador", global = true)
    public static boolean abrirNavegador(String url) {
        // Solo esta dirección exacta: ningún script puede usar esta función para abrir otra página
        if (!URL_KEY.equals(url)) return false;
        try {
            String so = System.getProperty("os.name", "").toLowerCase();
            if (so.contains("win")) new ProcessBuilder("rundll32", "url.dll,FileProtocolHandler", url).start();
            else if (so.contains("mac")) new ProcessBuilder("open", url).start();
            else new ProcessBuilder("xdg-open", url).start();
            return true;
        } catch (Exception e) {
            Log.p("No se pudo abrir el navegador: " + e);
            return false;
        }
    }

    // La key actual, tapada ("AIza...1a2B"), para que el jugador vea cuál está usando
    @LuaMethod(name = "VozGemini_keyEnmascarada", global = true)
    public static String keyEnmascarada() {
        return Config.keyEnmascarada();
    }

    // Volumen de las voces de los NPC, en % (100 = normal)
    @LuaMethod(name = "VozGemini_volumen", global = true)
    public static double volumen() {
        return Config.volumen();
    }

    @LuaMethod(name = "VozGemini_guardarVolumen", global = true)
    public static double guardarVolumen(double porcentaje) {
        Config.guardarVolumen((int) Math.round(porcentaje));
        return Config.volumen();
    }

    @LuaMethod(name = "VozGemini_probarVolumen", global = true)
    public static void probarVolumen() {
        Reproductor.probarVolumen();
    }

    // "", probando, ok, invalida, cuota, sin_internet
    @LuaMethod(name = "VozGemini_estadoApiKey", global = true)
    public static String estadoApiKey() {
        return Config.estadoPrueba();
    }

    // Apretar K: graba y conecta con Gemini al mismo tiempo
    @LuaMethod(name = "VozGemini_empezarConversacion", global = true)
    public static boolean empezarConversacion(String instrucciones, String voz) {
        boolean ok = GeminiLive.empezarConversacion(instrucciones, voz);
        Log.p("Grabacion iniciada: " + ok);
        return ok;
    }

    // ¿Gemini está ocupado con otra conversación?
    @LuaMethod(name = "VozGemini_ocupado", global = true)
    public static boolean ocupado() {
        return GeminiLive.estaOcupado();
    }

    // Cortar lo que el NPC está diciendo (el jugador quiere hablar)
    @LuaMethod(name = "VozGemini_interrumpir", global = true)
    public static void interrumpir() {
        GeminiLive.interrumpir();
    }

    // Soltar K: false si fue muy corto
    @LuaMethod(name = "VozGemini_terminarConversacion", global = true)
    public static boolean terminarConversacion() {
        return GeminiLive.terminarConversacion();
    }

    // El NPC habla primero (con un texto que le dice la intención)
    @LuaMethod(name = "VozGemini_hablarPorSuCuenta", global = true)
    public static boolean hablarPorSuCuenta(String instrucciones, String voz, String mensaje) {
        return GeminiLive.conversarTexto(mensaje, instrucciones, voz);
    }

    // Igual, pero el NPC puede usar las herramientas (anotar una misión, curar, abrir la puerta...)
    @LuaMethod(name = "VozGemini_hablarConFunciones", global = true)
    public static boolean hablarConFunciones(String instrucciones, String voz, String mensaje) {
        return GeminiLive.conversarTexto(mensaje, instrucciones, voz, true);
    }

    @LuaMethod(name = "VozGemini_obtenerRespuesta", global = true)
    public static String obtenerRespuesta() {
        return GeminiLive.tomarRespuesta();
    }

    @LuaMethod(name = "VozGemini_obtenerLoQueDijo", global = true)
    public static String obtenerLoQueDijo() {
        return GeminiLive.tomarLoQueDijo();
    }

    @LuaMethod(name = "VozGemini_tomarHecho", global = true)
    public static String tomarHecho() {
        return GeminiLive.tomarHecho();
    }

    // true durante un minuto después de que Gemini avisó que se acabó la cuota
    @LuaMethod(name = "VozGemini_cuotaAgotada", global = true)
    public static boolean cuotaAgotada() {
        return GeminiLive.cuotaAgotada();
    }

    @LuaMethod(name = "VozGemini_posicion", global = true)
    public static void posicion(double volumen, double paneo, double tapado) {
        Reproductor.posicion((float) volumen, (float) paneo, (float) tapado);
    }

    @LuaMethod(name = "VozGemini_estaHablando", global = true)
    public static boolean estaHablando() {
        return Reproductor.estaSonando();
    }

    @LuaMethod(name = "VozGemini_siguienteAccion", global = true)
    public static String siguienteAccion() {
        return GeminiLive.siguienteAccion();
    }

    @LuaMethod(name = "VozGemini_accionNombre", global = true)
    public static String accionNombre() {
        return GeminiLive.accionNombre();
    }

    @LuaMethod(name = "VozGemini_accionArg", global = true)
    public static String accionArg(String nombre) {
        return GeminiLive.accionArg(nombre);
    }

    @LuaMethod(name = "VozGemini_accionTono", global = true)
    public static String accionTono() {
        return GeminiLive.accionTono();
    }

    @LuaMethod(name = "VozGemini_accionOpcion", global = true)
    public static String accionOpcion() {
        return GeminiLive.accionOpcion();
    }

    @LuaMethod(name = "VozGemini_responderAccion", global = true)
    public static void responderAccion(String resultado, String linea) {
        GeminiLive.responderAccion(resultado, linea);
    }
}
