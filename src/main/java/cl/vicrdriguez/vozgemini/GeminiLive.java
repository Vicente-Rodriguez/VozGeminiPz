package cl.vicrdriguez.vozgemini;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.WebSocket;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionStage;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;

public class GeminiLive {

    private static final String MODELO = "models/gemini-3.8-live";
    private static final String URL =
            "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent";
    // Versión v1alpha: necesaria para el "diálogo afectivo" (la voz se adapta a tus emociones)
    private static final String URL_AFECTIVO =
            "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1alpha.GenerativeService.BidiGenerateContent";
    // Seguridad: la key va en un encabezado, no en la dirección (así nunca aparece en errores ni logs).
    // Si Google no lo aceptara en la conexión de voz, volvemos a ponerla en la dirección y lo recordamos.
    private static volatile boolean keyEnDireccion = false;
    // Si la API lo rechaza, lo desactivamos solo y seguimos sin él hasta reiniciar el juego
    private static volatile boolean afectivo = true;
    private static final HttpClient CLIENTE = HttpClient.newHttpClient(); // uno solo para todas las conversaciones

    private static volatile String respuesta = null;   // lo que respondió el NPC
    private static volatile String loQueDijo = null;   // lo que dijo el jugador
    private static volatile boolean ocupado = false;

    // Cuota: si Gemini dice que se acabó, pausamos lo automático un rato (las iniciativas no gastan intentos)
    // Los avisos van como códigos: Lua los traduce al idioma del jugador (VozGeminiTexto)
    public static final String AVISO_CUOTA = "(#cuota)";
    private static final long PAUSA_CUOTA_MS = 60000;
    private static volatile long cuotaAgotadaMs = 0;

    public static boolean cuotaAgotada() {
        return System.currentTimeMillis() - cuotaAgotadaMs < PAUSA_CUOTA_MS;
    }

    // Conexión actual y funciones que Gemini pidió ejecutar (las ejecuta Lua en el juego)
    private static volatile WebSocket conexion = null;
    private static final ConcurrentLinkedQueue<JSONObject> acciones = new ConcurrentLinkedQueue<>();
    private static JSONObject accionActual = null;          // solo la usa el hilo del juego
    private static volatile String ultimaLineaJuego = null; // lo último que decidió A-Life
    private static final ConcurrentLinkedQueue<String> hechos = new ConcurrentLinkedQueue<>(); // para la memoria

    // Audio en vivo: lo que manda el micrófono mientras la conexión se prepara o ya está lista
    private static final ConcurrentLinkedQueue<byte[]> audioPendiente = new ConcurrentLinkedQueue<>();
    private static volatile boolean soltoTecla = false;
    private static volatile boolean interrumpido = false;
    private static volatile Oyente oyenteActual = null;
    private static volatile boolean cancelado = false;

    // ===== Lo que lee Lua =====

    public static String tomarRespuesta() {
        String r = respuesta;
        respuesta = null;
        return r;
    }

    public static String tomarLoQueDijo() {
        String r = loQueDijo;
        loQueDijo = null;
        return r;
    }

    // Un hecho importante que el NPC decidió recordar (o null)
    public static String tomarHecho() {
        return hechos.poll();
    }

    // Lua pregunta: ¿Gemini pidió pasarle algo al juego? Devuelve la frase o null
    public static String siguienteAccion() {
        accionActual = acciones.poll();
        if (accionActual == null) return null;
        JSONObject args = accionActual.optJSONObject("args");
        return args == null ? "" : args.optString("frase", "");
    }

    // Qué función pidió Gemini: "decir_en_el_juego" o "contarle_al_grupo"
    public static String accionNombre() {
        return accionActual == null ? "" : accionActual.optString("name", "");
    }

    // Un parámetro cualquiera de la función pedida (o "" si no viene)
    public static String accionArg(String nombre) {
        if (accionActual == null) return "";
        JSONObject args = accionActual.optJSONObject("args");
        return args == null ? "" : args.optString(nombre, "");
    }

    // Cómo le habló el jugador al NPC según Gemini (amable, neutral, grosero, insulto, amenaza...)
    public static String accionTono() {
        if (accionActual == null) return "neutral";
        JSONObject args = accionActual.optJSONObject("args");
        return args == null ? "neutral" : args.optString("tono", "neutral");
    }

    // El código de la opción del menú que eligió Gemini (o "" si no eligió ninguna)
    public static String accionOpcion() {
        if (accionActual == null) return "";
        JSONObject args = accionActual.optJSONObject("args");
        return args == null ? "" : args.optString("opcion_menu", "");
    }

    // Lua responde lo que decidió A-Life, y se lo mandamos a Gemini
    public static void responderAccion(String resultado, String linea) {
        JSONObject accion = accionActual;
        accionActual = null;
        ultimaLineaJuego = linea;
        responderFuncion(accion, new JSONObject()
                .put("resultado", resultado == null ? "sin_efecto" : resultado)
                .put("lo_que_diria_el_juego", linea == null ? "" : linea));
    }

    private static void responderFuncion(JSONObject llamada, JSONObject resultado) {
        WebSocket ws = conexion;
        if (llamada == null || ws == null) return;
        JSONObject funcion = new JSONObject()
                .put("id", llamada.optString("id"))
                .put("name", llamada.optString("name"))
                .put("response", resultado);
        JSONObject msg = new JSONObject().put("toolResponse", new JSONObject()
                .put("functionResponses", new JSONArray().put(funcion)));
        try {
            enviarTexto(ws, msg);
        } catch (Exception e) {
            Log.p("No se pudo responder la funcion: " + e);
        }
    }

    // ===== El jugador habla: se conecta al apretar la tecla y manda el audio en vivo =====

    // Apretar K: empieza a grabar y, en paralelo, conecta con Gemini
    public static boolean empezarConversacion(String instrucciones, String voz) {
        if (ocupado) return false;
        audioPendiente.clear();
        soltoTecla = false;
        cancelado = false;
        if (!Grabadora.empezar(audioPendiente::add)) return false;
        ocupado = true;
        lanzar(() -> turnoDeVoz(instrucciones, voz == null ? "Puck" : voz));
        return true;
    }

    // Soltar K: deja de grabar. Devuelve false si fue muy corto (y se cancela)
    public static boolean terminarConversacion() {
        int bytes = Grabadora.detener();
        Log.p(String.format("Tecla soltada: %.1f s de audio", bytes / (double) Grabadora.BYTES_POR_SEGUNDO));
        if (respuesta != null) { soltoTecla = true; return true; } // ya hay un aviso que mostrar (error)
        if (bytes < Grabadora.BYTES_POR_SEGUNDO / 2) { // menos de medio segundo
            cancelado = true;
            soltoTecla = true;
            return false;
        }
        soltoTecla = true;
        return true;
    }

    // ¿Hay una conversación en curso (conectando, esperando o hablando)?
    public static boolean estaOcupado() {
        return ocupado;
    }

    // El jugador apretó la tecla mientras el NPC hablaba o pensaba: cortamos todo
    public static void interrumpir() {
        // Lo que esté sonando se corta y el parlante se cierra de verdad (si no, quedaba "hablando" para siempre)
        Reproductor.cortar();
        Oyente actual = oyenteActual;
        if (actual != null) actual.reproductor.cerrar();
        if (!ocupado) return;
        interrumpido = true;
        cancelado = true;
        soltoTecla = true;
        Reproductor.cortar();
        WebSocket ws = conexion;
        if (ws != null) ws.abort();
        Oyente o = oyenteActual;
        if (o != null) {
            RuntimeException fin = new RuntimeException("interrumpido");
            o.setupListo.completeExceptionally(fin);
            o.turnoCompleto.completeExceptionally(fin);
        }
        Log.p("Interrumpido por el jugador");
    }

    // ===== El NPC habla primero (con un texto que le dice la intención) =====

    public static boolean conversarTexto(String mensaje, String instrucciones, String voz) {
        return conversarTexto(mensaje, instrucciones, voz, false);
    }

    // conFunciones: el NPC puede usar las herramientas (anotar una misión, curar...) aunque hable por su cuenta.
    // Solo cuando hace falta: las herramientas ocupan tokens en cada conversación.
    public static boolean conversarTexto(String mensaje, String instrucciones, String voz, boolean conFunciones) {
        if (ocupado) return false;
        ocupado = true;
        lanzar(() -> turnoDeTexto(mensaje, instrucciones, voz == null ? "Puck" : voz, conFunciones));
        return true;
    }

    private interface Turno { String correr() throws Exception; }

    private static void lanzar(Turno turno) {
        interrumpido = false;
        Thread t = new Thread(() -> {
            try {
                String r = turno.correr();
                if (r != null && !interrumpido) respuesta = r;
            } catch (Exception e) {
                if (interrumpido) return; // lo cortó el jugador: no es un error
                String aviso = traducirError(e);
                Log.p("Error con Gemini: " + e);
                if (AVISO_CUOTA.equals(aviso)) {
                    cuotaAgotadaMs = System.currentTimeMillis();
                    Log.p("Cuota de Gemini al limite: pauso las iniciativas por "
                            + (PAUSA_CUOTA_MS / 1000) + " s");
                }
                respuesta = aviso;
            } finally {
                // Pase lo que pase, el parlante de este turno queda cerrado
                Oyente o = oyenteActual;
                if (o != null) o.reproductor.cerrar();
                conexion = null;
                ocupado = false;
            }
        }, "VozGemini-Gemini");
        t.setDaemon(true);
        t.start();
    }

    // Mensajes claros para los errores más comunes
    static String traducirError(Throwable e) {
        Throwable causa = e;
        while (causa.getCause() != null && causa.getCause() != causa) causa = causa.getCause();
        String t = (String.valueOf(e.getMessage()) + " " + causa.getMessage()).toLowerCase();
        if (t.contains("quota") || t.contains("exhausted") || t.contains("rate limit") || t.contains("rate_limit")
                || t.contains("too many requests") || t.contains("429"))
            return AVISO_CUOTA;
        if (t.contains("api key") || t.contains("api_key") || t.contains("permission") || t.contains("unauthenticated"))
            return "(#key_invalida)";
        if (causa instanceof TimeoutException)
            return "(#lento)";
        if (causa instanceof java.net.ConnectException || causa instanceof java.nio.channels.UnresolvedAddressException
                || t.contains("connect") || t.contains("timed out"))
            return "(#sin_internet)";
        return "(#error) " + Log.tapar(causa.getMessage());
    }

    // ===== Las funciones que Gemini puede llamar =====

    private static JSONArray herramientas() {
        JSONObject decir = new JSONObject()
                .put("name", "decir_en_el_juego")
                .put("description", "Pasa al juego lo que te dijo el jugador para aplicar sus efectos "
                        + "(presentarte, reputación, unirse, trabajos, órdenes). Siempre, una vez, antes de responder.")
                .put("parameters", new JSONObject()
                        .put("type", "OBJECT")
                        .put("properties", new JSONObject()
                                .put("frase", new JSONObject()
                                        .put("type", "STRING")
                                        .put("description", "Lo que dijo, como frase corta de chat en inglés: 'what is your name', "
                                                + "'walk with me', 'can i join your group', 'go away', 'thanks'. Si ruega o se rinde: "
                                                + "'please don't shoot, i'm leaving'."))
                                .put("opcion_menu", new JSONObject()
                                        .put("type", "STRING")
                                        .put("description", "Código de la OPCIÓN ESPECIAL de tus instrucciones que pidió "
                                                + "(ej. 'TK_WORK_MAN'), o vacío."))
                                .put("tono", new JSONObject()
                                        .put("type", "STRING")
                                        .put("enum", new JSONArray().put("amable").put("neutral").put("grosero")
                                                .put("insulto").put("amenaza").put("suplica").put("disculpa"))
                                        .put("description", "Cómo te habló A TI. 'suplica': ruega clemencia, se rinde o pide "
                                                + "que lo dejes en paz. 'disculpa': pide perdón o calma las cosas. Garabatos al aire, "
                                                + "no contra ti: 'neutral'.")))
                        .put("required", new JSONArray().put("frase").put("tono")));
        JSONObject recordar = new JSONObject()
                .put("name", "recordar")
                .put("description", "Guarda para siempre un hecho IMPORTANTE de esta persona (su nombre, te ayudó, "
                        + "te robó, te mintió, te prometió algo). No para charla normal.")
                .put("parameters", new JSONObject()
                        .put("type", "OBJECT")
                        .put("properties", new JSONObject()
                                .put("hecho", new JSONObject()
                                        .put("type", "STRING")
                                        .put("description", "Corto. Ej: 'Se llama Vicente'.")))
                        .put("required", new JSONArray().put("hecho")));
        JSONObject grupo = new JSONObject()
                .put("name", "contarle_al_grupo")
                .put("description", "Le cuentas algo de esta persona a tu grupo: porque te lo pide (que es inofensiva...) "
                        + "o porque tú quieres hablar bien de ella o advertirles. El juego decide si aceptas según tu "
                        + "confianza: sé coherente con el 'resultado'.")
                .put("parameters", new JSONObject()
                        .put("type", "OBJECT")
                        .put("properties", new JSONObject()
                                .put("mensaje", new JSONObject()
                                        .put("type", "STRING")
                                        .put("description", "Lo que les contarás, corto."))
                                .put("sobre_la_persona", new JSONObject()
                                        .put("type", "STRING")
                                        .put("enum", new JSONArray().put("a_favor").put("en_contra").put("informacion"))
                                        .put("description", "a_favor, en_contra o solo informacion.")))
                        .put("required", new JSONArray().put("mensaje").put("sobre_la_persona")));
        JSONObject regalo = new JSONObject()
                .put("name", "recibir_objeto")
                .put("description", "Aceptas algo que la persona te entrega de su mano (comida, vendas, un arma...). "
                        + "Si no lo quieres, no la llames.")
                .put("parameters", new JSONObject()
                        .put("type", "OBJECT")
                        .put("properties", new JSONObject()
                                .put("que_ofrece", new JSONObject()
                                        .put("type", "STRING")
                                        .put("description", "Lo que dice que te da.")))
                        .put("required", new JSONArray().put("que_ofrece")));
        JSONObject puerta = new JSONObject()
                .put("name", "abrir_la_puerta")
                .put("description", "Úsala si decides dejar entrar a la persona que está afuera, en la puerta de tu "
                        + "refugio. El juego decide si de verdad abres según tu confianza y el peligro: sé coherente "
                        + "con el 'resultado'.")
                .put("parameters", new JSONObject()
                        .put("type", "OBJECT")
                        .put("properties", new JSONObject()
                                .put("motivo", new JSONObject()
                                        .put("type", "STRING")
                                        .put("description", "Por qué la dejas entrar, corto.")))
                        .put("required", new JSONArray().put("motivo")));
        JSONObject curar = new JSONObject()
                .put("name", "curar_herida")
                .put("description", "Úsala si decides curar o vendar a alguien: a la persona que te habla, o a un "
                        + "compañero herido (te lo pide, o lo ves mal). Si está lejos, vas caminando. El juego decide si "
                        + "puedes (peligro, vendas): sé coherente con el 'resultado' y con lo que descubras al curar.")
                .put("parameters", new JSONObject()
                        .put("type", "OBJECT")
                        .put("properties", new JSONObject()
                                .put("motivo", new JSONObject()
                                        .put("type", "STRING")
                                        .put("description", "Por qué lo curas, corto."))
                                .put("a_quien", new JSONObject()
                                        .put("type", "STRING")
                                        .put("description", "'la_persona' para curar a quien te habla, o el nombre "
                                                + "del compañero herido.")))
                        .put("required", new JSONArray().put("motivo")));
        JSONObject orden = new JSONObject()
                .put("name", "obedecer_orden")
                .put("description", "Úsala cuando la persona te da una orden, un consejo o te pide ayuda para pelear "
                        + "(quédate aquí, no vayas por ahí, cuidado que hay peligro, yo me encargo de este zombie, "
                        + "retrocede, ven acá, sígueme, ayúdame con estos, cúbreme, ya puedes seguir). El juego decide "
                        + "si le haces caso según tu confianza en ella: sé coherente con el 'resultado'.")
                .put("parameters", new JSONObject()
                        .put("type", "OBJECT")
                        .put("properties", new JSONObject()
                                .put("orden", new JSONObject()
                                        .put("type", "STRING")
                                        .put("enum", new JSONArray().put("quedate_aqui").put("no_vayas")
                                                .put("yo_me_encargo").put("retrocede").put("ven_aca")
                                                .put("sigueme").put("ayudame").put("puedes_seguir"))
                                        .put("description", "Qué te pide. 'no_vayas' también vale para 'cuidado, hay "
                                                + "peligro por ahí'. 'ayudame': que pelees a su lado (ayúdame con "
                                                + "estos zombies, cúbreme, defiéndeme, no me dejes solo)."))
                                .put("a_todos", new JSONObject()
                                        .put("type", "BOOLEAN")
                                        .put("description", "true si se lo pide a todo tu grupo (quédense, síganme...).")))
                        .put("required", new JSONArray().put("orden")));
        JSONObject mision = new JSONObject()
                .put("name", "mision")
                .put("description", "Tareas para la persona, que quedan anotadas en su diario. 'dar': le encargas una "
                        + "(te pidió trabajo DE CUALQUIER FORMA: misión, tarea, pega, '¿necesitas ayuda?', '¿te consigo "
                        + "algo?'; o le pediste un favor y aceptó). 'entregar': te trae lo pedido o dice que ya cumplió. "
                        + "'abandonar': se rinde. 'estado': cómo va. El juego decide: sé coherente con el 'resultado'. "
                        + "Nunca digas que le diste una tarea sin llamar a esta función.")
                .put("parameters", new JSONObject()
                        .put("type", "OBJECT")
                        .put("properties", new JSONObject()
                                .put("accion", new JSONObject()
                                        .put("type", "STRING")
                                        .put("enum", new JSONArray().put("dar").put("entregar").put("abandonar").put("estado")))
                                .put("tipo", new JSONObject()
                                        .put("type", "STRING")
                                        .put("enum", new JSONArray().put("traer").put("despejar_casa").put("explorar")
                                                .put("revisar_vecino").put("mirador").put("recuperar_caja").put("alarma"))
                                        .put("description", "Para 'dar': 'traer' (que te traiga algo) o una tarea."))
                                .put("que_traer", new JSONObject()
                                        .put("type", "STRING")
                                        .put("enum", new JSONArray().put("cigarros").put("comida").put("agua").put("vendas")
                                                .put("medicinas").put("desinfectante").put("alcohol").put("municion")
                                                .put("pilas").put("tablas").put("clavos").put("herramientas").put("trapos")
                                                .put("dulces").put("fuego").put("cafe").put("leer"))
                                        .put("description", "Para 'traer': qué necesitas."))
                                .put("cantidad", new JSONObject()
                                        .put("type", "INTEGER")
                                        .put("description", "Para 'traer': cuántos (1 a 6)."))
                                .put("recompensa", new JSONObject()
                                        .put("type", "STRING")
                                        .put("enum", new JSONArray().put("comida").put("medicinas").put("municion")
                                                .put("herramientas").put("intercambio").put("construccion"))
                                        .put("description", "Qué le darías a cambio (opcional).")))
                        .put("required", new JSONArray().put("accion")));
        JSONObject dar = new JSONObject()
                .put("name", "dar_objeto")
                .put("description", "Úsala si la persona te pide algo tuyo (¿me das comida?, ¿tienes vendas?, "
                        + "¿me pasas unas balas?) y decides dárselo. El juego revisa si lo tienes y si confías en ella.")
                .put("parameters", new JSONObject()
                        .put("type", "OBJECT")
                        .put("properties", new JSONObject()
                                .put("que", new JSONObject()
                                        .put("type", "STRING")
                                        .put("enum", new JSONArray().put("comida").put("agua").put("vendas")
                                                .put("medicinas").put("desinfectante").put("cigarros").put("alcohol")
                                                .put("municion").put("pilas").put("dulces").put("fuego").put("cafe")
                                                .put("trapos").put("herramientas").put("tablas").put("clavos")
                                                .put("leer")))
                                .put("cantidad", new JSONObject()
                                        .put("type", "INTEGER")
                                        .put("description", "Cuántos (1 a 3).")))
                        .put("required", new JSONArray().put("que")));
        return new JSONArray().put(new JSONObject().put("functionDeclarations",
                new JSONArray().put(decir).put(recordar).put(grupo).put(regalo).put(puerta).put(curar).put(orden)
                        .put(mision).put(dar)));
    }

    // ===== Conexión =====

    private static class Conexion {
        WebSocket ws;
        Oyente oyente;
    }

    // Conecta y manda la configuración: modelo, voz, personalidad, transcripción y funciones
    private static Conexion abrir(String instrucciones, String voz, boolean conFunciones) throws Exception {
        String key = Config.apiKey();
        if (key == null) throw new IllegalStateException("sin_key");

        long t0 = System.currentTimeMillis();
        Conexion c = new Conexion();
        c.oyente = new Oyente();
        oyenteActual = c.oyente;
        String base = afectivo ? URL_AFECTIVO : URL;
        try {
            if (keyEnDireccion) {
                c.ws = CLIENTE.newWebSocketBuilder()
                        .buildAsync(URI.create(base + "?key=" + key), c.oyente)
                        .get(10, TimeUnit.SECONDS);
            } else {
                c.ws = CLIENTE.newWebSocketBuilder()
                        .header("x-goog-api-key", key)
                        .buildAsync(URI.create(base), c.oyente)
                        .get(10, TimeUnit.SECONDS);
            }
        } catch (ExecutionException e) {
            if (!keyEnDireccion && e.getCause() instanceof java.net.http.WebSocketHandshakeException) {
                keyEnDireccion = true;
                Log.p("La conexion de voz no acepto la key en el encabezado; uso el metodo anterior");
                return abrir(instrucciones, voz, conFunciones);
            }
            throw e;
        }
        // Lo interrumpieron mientras se conectaba: cerramos esta conexión en vez de dejarla abierta
        if (interrumpido) {
            c.ws.abort();
            throw new RuntimeException("interrumpido");
        }
        acciones.clear();
        conexion = c.ws;
        ultimaLineaJuego = null;

        JSONObject generacion = new JSONObject()
                .put("responseModalities", new JSONArray().put("AUDIO"))
                .put("speechConfig", new JSONObject()
                        .put("voiceConfig", new JSONObject()
                                .put("prebuiltVoiceConfig", new JSONObject().put("voiceName", voz))));
        if (afectivo) generacion.put("enableAffectiveDialog", true);
        JSONObject setup = new JSONObject()
                .put("model", MODELO)
                .put("generationConfig", generacion)
                .put("systemInstruction", new JSONObject()
                        .put("parts", new JSONArray().put(new JSONObject().put("text", instrucciones))))
                .put("inputAudioTranscription", new JSONObject())
                .put("outputAudioTranscription", new JSONObject())
                .put("realtimeInputConfig", new JSONObject()
                        .put("automaticActivityDetection", new JSONObject().put("disabled", true)));
        if (conFunciones) setup.put("tools", herramientas());
        enviarTexto(c.ws, new JSONObject().put("setup", setup));
        try {
            c.oyente.setupListo.get(10, TimeUnit.SECONDS);
        } catch (ExecutionException e) {
            // Si la API no acepta el diálogo afectivo, lo apagamos y reintentamos una vez sin él
            if (afectivo && !esErrorDeCuentaOKey(e)) {
                afectivo = false;
                Log.p("Dialogo afectivo no disponible (" + e.getCause() + "). Sigo sin el.");
                return abrir(instrucciones, voz, conFunciones);
            }
            throw e;
        }
        Log.p("Conectado en " + (System.currentTimeMillis() - t0) + " ms");
        return c;
    }

    private static boolean esErrorDeCuentaOKey(Throwable e) {
        String t = traducirError(e);
        return t.equals(AVISO_CUOTA) || t.equals("(#key_invalida)") || t.equals("(#sin_internet)");
    }

    private static void enviarTexto(WebSocket ws, JSONObject msg) {
        synchronized (GeminiLive.class) {
            ws.sendText(msg.toString(), true).join();
        }
    }

    private static void enviarAudio(WebSocket ws, byte[] trozo) {
        enviarTexto(ws, new JSONObject().put("realtimeInput", new JSONObject().put("audio", new JSONObject()
                .put("data", Base64.getEncoder().encodeToString(trozo))
                .put("mimeType", "audio/pcm;rate=16000"))));
    }

    // El jugador habla: mientras graba, conectamos; luego mandamos el audio a medida que llega
    private static String turnoDeVoz(String instrucciones, String voz) throws Exception {
        if (Config.apiKey() == null) return "(#sin_key)";
        Conexion c = abrir(instrucciones, voz, true);
        enviarTexto(c.ws, new JSONObject().put("realtimeInput",
                new JSONObject().put("activityStart", new JSONObject())));

        // Mandamos lo que ya se grabó y lo que siga llegando, hasta que sueltes la tecla
        while (true) {
            byte[] trozo = audioPendiente.poll();
            if (trozo != null) { enviarAudio(c.ws, trozo); continue; }
            if (soltoTecla) break;
            Thread.sleep(20);
        }
        byte[] resto;
        while ((resto = audioPendiente.poll()) != null) enviarAudio(c.ws, resto);

        if (cancelado) {
            c.ws.sendClose(WebSocket.NORMAL_CLOSURE, "cancelado");
            return null;
        }
        enviarTexto(c.ws, new JSONObject().put("realtimeInput",
                new JSONObject().put("activityEnd", new JSONObject())));
        c.oyente.finDelJugadorMs = System.currentTimeMillis();
        return esperarRespuesta(c);
    }

    private static String turnoDeTexto(String mensaje, String instrucciones, String voz, boolean conFunciones)
            throws Exception {
        if (Config.apiKey() == null) return "(#sin_key)";
        Conexion c = abrir(instrucciones, voz, conFunciones);
        JSONObject turnoTexto = new JSONObject()
                .put("role", "user")
                .put("parts", new JSONArray().put(new JSONObject().put("text", mensaje)));
        enviarTexto(c.ws, new JSONObject().put("clientContent", new JSONObject()
                .put("turns", new JSONArray().put(turnoTexto))
                .put("turnComplete", true)));
        c.oyente.finDelJugadorMs = System.currentTimeMillis();
        return esperarRespuesta(c);
    }

    private static String esperarRespuesta(Conexion c) throws Exception {
        String texto;
        try {
            texto = c.oyente.turnoCompleto.get(30, TimeUnit.SECONDS);
        } catch (TimeoutException e) {
            // Gemini no alcanzó a hablar: mostramos al menos lo que decidió A-Life
            if (ultimaLineaJuego == null || ultimaLineaJuego.isEmpty()) throw e;
            Log.p("Gemini no respondio a tiempo, uso la frase de A-Life");
            texto = ultimaLineaJuego;
        }
        c.ws.sendClose(WebSocket.NORMAL_CLOSURE, "fin");
        loQueDijo = c.oyente.transcripcionEntrada.toString().trim();
        return texto;
    }

    // ===== Recibe y procesa lo que manda Gemini =====

    private static class Oyente implements WebSocket.Listener {
        final CompletableFuture<Void> setupListo = new CompletableFuture<>();
        final CompletableFuture<String> turnoCompleto = new CompletableFuture<>();
        final StringBuilder transcripcionEntrada = new StringBuilder();  // lo que dijo el jugador
        private final StringBuilder transcripcion = new StringBuilder(); // lo que dijo el NPC
        private final StringBuilder textoParcial = new StringBuilder();
        private final ByteArrayOutputStream binarioParcial = new ByteArrayOutputStream();
        private final Reproductor reproductor = new Reproductor();
        volatile long finDelJugadorMs = 0; // para medir cuánto tarda en empezar a hablar

        // Para no cortar la conversación cuando Gemini termina su turno solo para llamar a la función
        private boolean usoFuncion = false;
        private boolean hablo = false;

        @Override
        public CompletionStage<?> onText(WebSocket ws, CharSequence data, boolean last) {
            textoParcial.append(data);
            if (last) {
                procesar(ws, textoParcial.toString());
                textoParcial.setLength(0);
            }
            ws.request(1);
            return null;
        }

        @Override
        public CompletionStage<?> onBinary(WebSocket ws, ByteBuffer data, boolean last) {
            byte[] b = new byte[data.remaining()];
            data.get(b);
            binarioParcial.write(b, 0, b.length);
            if (last) {
                procesar(ws, binarioParcial.toString(StandardCharsets.UTF_8));
                binarioParcial.reset();
            }
            ws.request(1);
            return null;
        }

        @Override
        public CompletionStage<?> onClose(WebSocket ws, int code, String reason) {
            Log.p("Gemini cerro la conexion (" + code + "): " + reason);
            boolean yaTermino = turnoCompleto.isDone();
            RuntimeException e = new RuntimeException("Gemini cerro (" + code + "): " + reason);
            setupListo.completeExceptionally(e);
            turnoCompleto.completeExceptionally(e);
            if (!yaTermino) reproductor.cerrar();
            return null;
        }

        @Override
        public void onError(WebSocket ws, Throwable error) {
            setupListo.completeExceptionally(error);
            turnoCompleto.completeExceptionally(error);
            reproductor.cerrar();
        }

        private void procesar(WebSocket ws, String json) {
            JSONObject msg = new JSONObject(json);

            if (msg.has("setupComplete")) {
                try { reproductor.abrir(); }
                catch (Exception e) { Log.p("No se pudo abrir el parlante: " + e); }
                setupListo.complete(null);
                return;
            }

            // Gemini pide ejecutar funciones
            JSONObject llamada = msg.optJSONObject("toolCall");
            if (llamada != null) {
                JSONArray funciones = llamada.optJSONArray("functionCalls");
                if (funciones != null) {
                    for (int i = 0; i < funciones.length(); i++) {
                        JSONObject f = funciones.getJSONObject(i);
                        if ("recordar".equals(f.optString("name"))) {
                            // La memoria la contestamos al tiro, sin esperar al juego
                            JSONObject args = f.optJSONObject("args");
                            String hecho = args == null ? "" : args.optString("hecho", "").trim();
                            if (!hecho.isEmpty()) hechos.add(hecho);
                            Log.p("Recordara: " + hecho);
                            responderFuncion(f, new JSONObject().put("resultado", "guardado"));
                        } else {
                            acciones.add(f); // decir_en_el_juego: la ejecuta Lua
                            usoFuncion = true;
                            hablo = false; // la respuesta de verdad viene DESPUÉS de la función
                        }
                    }
                }
                return;
            }

            JSONObject sc = msg.optJSONObject("serverContent");
            if (sc == null) return;

            // Lo que dijo el jugador (transcripción de tu voz)
            JSONObject entrada = sc.optJSONObject("inputTranscription");
            if (entrada != null) transcripcionEntrada.append(entrada.optString("text", ""));

            // Audio de la respuesta: se reproduce apenas llega
            JSONObject turno = sc.optJSONObject("modelTurn");
            if (turno != null) {
                JSONArray partes = turno.optJSONArray("parts");
                if (partes != null) {
                    for (int i = 0; i < partes.length(); i++) {
                        JSONObject inline = partes.getJSONObject(i).optJSONObject("inlineData");
                        if (inline != null) {
                            if (!hablo && finDelJugadorMs > 0) {
                                Log.p("Empezo a hablar " +
                                        (System.currentTimeMillis() - finDelJugadorMs) + " ms despues de soltar la tecla");
                            }
                            reproductor.reproducir(Base64.getDecoder().decode(inline.getString("data")));
                            hablo = true;
                        }
                    }
                }
            }

            // Lo que va diciendo el NPC
            JSONObject salida = sc.optJSONObject("outputTranscription");
            if (salida != null) {
                String t = salida.optString("text", "");
                transcripcion.append(t);
                if (!t.isEmpty()) hablo = true;
            }

            if (sc.optBoolean("turnComplete", false)) {
                // Si Gemini solo terminó el turno para llamar a la función, seguimos esperando
                if (usoFuncion && !hablo) {
                    Log.p("Turno de la funcion terminado, esperando la respuesta hablada...");
                    return;
                }
                turnoCompleto.complete(transcripcion.toString().trim());
                reproductor.cerrar();
            }
        }
    }
}
