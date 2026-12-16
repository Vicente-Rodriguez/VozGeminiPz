package cl.vicrdriguez.vozgemini;


//
import se.krka.kahlua.integration.annotations.LuaMethod;


public class VozGeminiLua {
    //Este metodo le dice a ZombieBuddy que publique  la funciuon para que lua pueda llamarlo con el nombre VozGemini_responder

    @LuaMethod(name = "VozGemini_responder", global = true)

    //Este metodo le dice a ZombieBuddy que publique  la funciuon para que lua pueda llamarlo con el nombre VozGemini_responder
    public static String responder(String nombre) {
        System.out.print("[Voz Gemini] lua me llamo con:" + nombre);
        return "hola" + nombre + ", te habla java";
    }
}
