package cl.vicrdriguez.vozgemini;


//
import se.krka.kahlua.integration.annotations.LuaMethod;

import java.io.File;


public class VozGeminiLua {
    //Este metodo le dice a ZombieBuddy que publique  la funciuon para que lua pueda llamarlo con el nombre VozGemini_responder

    @LuaMethod(name = "VozGemini_responder", global = true)

    //Este metodo le dice a ZombieBuddy que publique  la funciuon para que lua pueda llamarlo con el nombre VozGemini_responder
    public static String responder(String nombre) {
        System.out.print("[Voz Gemini] lua me llamo con:" + nombre);
        return "hola" + nombre + ", te habla java";
    }

    @LuaMethod(name = "VozGemini_empezarGrabacion", global = true)
    public static boolean empezarGrabacion() {
        boolean ok = Grabadora.empezar();
        System.out.print("[VozGemini] Grabacion iniciada: " + ok);
        return ok;
    }


    @LuaMethod(name = "VozGemini_terminarGrabacion", global = true)
    public static String terminarGrabacion() {
        byte[] audio = Grabadora.detener();
        double segundos = audio.length / 32000.0; // 16000 muestras x 2 bytes por segundo
        try {
            File archivo = new File(System.getProperty("user.home"), "Zomboid/VozGemini/prueba.wav");
            Grabadora.guardarWav(audio, archivo);
            System.out.println("[VozGemini] Audio guardado en " + archivo);
        } catch (Exception e) {
            return "Error guardando audio: " + e.getMessage();
        }
        return String.format("Grabe %.1f segundos", segundos);
    }

    @LuaMethod(name = "VozGemini_enviarAGemini", global = true)
    public static boolean enviarAGemini(String instrucciones, String voz) {
        byte[] audio = Grabadora.detener();
        if (audio.length < 16000) return false; // menos de medio segundo
        return GeminiLive.conversar(audio, instrucciones, voz);
    }

    @LuaMethod(name = "VozGemini_obtenerRespuesta", global = true)
    public static String obtenerRespuesta() {
        return GeminiLive.tomarRespuesta();
    }

    @LuaMethod(name = "VozGemini_obtenerLoQueDijo", global = true)
    public static String obtenerLoQueDijo() {
        return GeminiLive.tomarLoQueDijo();
    }

    @LuaMethod(name = "VozGemini_posicion", global = true)
    public static void posicion(double volumen, double paneo) {
        Reproductor.posicion((float) volumen, (float) paneo);
    }

    @LuaMethod(name = "VozGemini_estaHablando", global = true)
    public static boolean estaHablando() {
        return Reproductor.estaSonando();
    }

    @LuaMethod(name = "VozGemini_siguienteAccion", global = true)
    public static String siguienteAccion() {
        return GeminiLive.siguienteAccion();
    }

    @LuaMethod(name = "VozGemini_responderAccion", global = true)
    public static void responderAccion(String resultado, String linea) {
        GeminiLive.responderAccion(resultado, linea);
    }
    @LuaMethod(name = "VozGemini_hablarPorSuCuenta", global = true)
    public static boolean hablarPorSuCuenta(String instrucciones, String voz, String mensaje) {
        return GeminiLive.conversarTexto(mensaje, instrucciones, voz);
    }
    @LuaMethod(name = "VozGemini_accionTono", global = true)
    public static String accionTono() {
        return GeminiLive.accionTono();
    }

    @LuaMethod(name = "VozGemini_accionOpcion", global = true)
    public static String accionOpcion() {
        return GeminiLive.accionOpcion();
    }
}
