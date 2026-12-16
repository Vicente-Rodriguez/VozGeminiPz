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
    public static boolean enviarAGemini() {
        byte[] audio = Grabadora.detener();
        if (audio.length < 16000) return false; // menos de medio segundo
        return GeminiLive.conversar(audio,
                "Eres un sobreviviente del apocalipsis zombie en Kentucky, 1993. "
                        + "Responde siempre en español, con una o dos frases cortas.");
    }

    @LuaMethod(name = "VozGemini_obtenerRespuesta", global = true)
    public static String obtenerRespuesta() {
        return GeminiLive.tomarRespuesta();
    }
}
