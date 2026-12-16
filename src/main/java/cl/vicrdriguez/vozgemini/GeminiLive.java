package cl.vicrdriguez.vozgemini;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.WebSocket;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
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
            "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent?key=";
    // Versión v1alpha: necesaria para el "diálogo afectivo" (la voz se adapta a tus emociones)
    private static final String URL_AFECTIVO =
            "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1alpha.GenerativeService.BidiGenerateContent?key=";
    // Si la API lo rechaza, lo desactivamos solo y seguimos sin él hasta reiniciar el juego
    private static volatile boolean afectivo = true;
    private static final HttpClient CLIENTE = HttpClient.newHttpClient(); // uno solo para todas las conversaciones

    private static volatile String respuesta = null;   // lo que respondió el NPC
    private static volatile String loQueDijo = null;   // lo que dijo el jugador
    private static volatile boolean ocupado = false;

    // Conexión actual y funciones que Gemini pidió ejecutar (las ejecuta Lua en el juego)
    private static volatile WebSocket conexion = null;
    private static final ConcurrentLinkedQueue<JSONObject> acciones = new ConcurrentLinkedQueue<>();
    private static JSONObject accionActual = null;          // solo la usa el hilo del juego
    private static volatile String ultimaLineaJuego = null; // lo último que decidió A-Life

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

    // Lua pregunta: ¿Gemini pidió pasarle algo al juego? Devuelve la frase o null
    public static String siguienteAccion() {
        accionActual = acciones.poll();
        if (accionActual == null) return null;
        JSONObject args = accionActual.optJSONObject("args");
        return args == null ? "" : args.optString("frase", "");
    }
    // Cómo le habló el jugador al NPC según Gemini (amable, neutral, grosero, insulto, amenaza)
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
        WebSocket ws = conexion;
        if (accion == null || ws == null) return;
        JSONObject funcion = new JSONObject()
                .put("id", accion.optString("id"))
                .put("name", accion.optString("name"))
                .put("response", new JSONObject()
                        .put("resultado", resultado == null ? "sin_efecto" : resultado)
                        .put("lo_que_diria_el_juego", linea == null ? "" : linea));
        JSONObject msg = new JSONObject().put("toolResponse", new JSONObject()
                .put("functionResponses", new JSONArray().put(funcion)));
        ws.sendText(msg.toString(), true).exceptionally(e -> {
            System.out.println("[VozGemini] No se pudo responder la accion: " + e);
            return null;
        });
    }

    // El jugador le habla al NPC (con audio)
    public static boolean conversar(byte[] audio, String instrucciones, String voz) {
        return iniciar(audio, null, instrucciones, voz);
    }

    // El NPC le habla primero al jugador (con un texto que le indica qué decir)
    public static boolean conversarTexto(String mensaje, String instrucciones, String voz) {
        return iniciar(null, mensaje, instrucciones, voz);
    }

    private static boolean iniciar(byte[] audio, String mensaje, String instrucciones, String voz) {
        if (ocupado) return false;
        ocupado = true;
        Thread t = new Thread(() -> {
            try {
                respuesta = turno(audio, mensaje, instrucciones, voz == null ? "Puck" : voz);
            } catch (Exception e) {
                System.out.println("[VozGemini] Error con Gemini: " + e);
                respuesta = "(error: " + e.getMessage() + ")";
            } finally {
                conexion = null;
                ocupado = false;
            }
        }, "VozGemini-Gemini");
        t.setDaemon(true);
        t.start();
        return true;
    }


    // La función que Gemini puede llamar para pasarle al juego lo que dijo el jugador
    private static JSONArray herramientas() {
        JSONObject funcion = new JSONObject()
                .put("name", "decir_en_el_juego")
                .put("description", "Pasa al juego lo que el jugador te acaba de decir, para que se apliquen sus efectos "
                        + "(presentarte, reputación, caminar juntos, unirse al grupo, trabajos, órdenes). "
                        + "Llámala SIEMPRE una sola vez, antes de responder.")
                .put("parameters", new JSONObject()
                        .put("type", "OBJECT")
                        .put("properties", new JSONObject()
                                .put("frase", new JSONObject()
                                        .put("type", "STRING")
                                        .put("description", "Lo que dijo el jugador, reescrito como una frase corta y simple "
                                                + "en inglés, como la escribiría en un chat. Ejemplos: 'what is your name', "
                                                + "'walk with me', 'can i join your group', 'go away', 'you are an idiot', "
                                                + "'thanks', 'yes', 'no'. Si ruega o se rinde, usa frases como 'please don't shoot, i'm leaving' "
                                                + "u 'okay okay, it's down, i give up'."))
                                .put("opcion_menu", new JSONObject()
                                        .put("type", "STRING")
                                        .put("description", "Si lo que pidió el jugador coincide con una de las OPCIONES ESPECIALES "
                                                + "listadas en tus instrucciones (trabajos, misiones, encargos, órdenes, reportes), "
                                                + "el código de esa opción, por ejemplo 'TK_WORK_MAN'. Si no coincide con ninguna, "
                                                + "déjalo vacío."))
                                .put("tono", new JSONObject()
                                        .put("type", "STRING")
                                        .put("enum", new JSONArray().put("amable").put("neutral").put("grosero")
                                                .put("insulto").put("amenaza").put("suplica").put("disculpa"))
                                        .put("description", "Cómo te habló el jugador A TI: 'amable', 'neutral', "
                                                + "'grosero' (descortés o despectivo), 'insulto' (te ofendió con "
                                                + "insultos), 'amenaza' (amenazó con hacerte daño), 'suplica' (te ruega "
                                                + "que no le hagas daño, pide clemencia, se rinde o te ruega que lo dejes "
                                                + "en paz) o 'disculpa' (te pide perdón o intenta calmar las cosas). "
                                                + "Si solo dijo garabatos al aire, sin ser contra ti, es 'neutral'.")))
                        .put("required", new JSONArray().put("frase").put("tono")));
        return new JSONArray().put(new JSONObject().put("functionDeclarations", new JSONArray().put(funcion)));
    }

    private static String turno(byte[] audio, String mensaje, String instrucciones, String voz) throws Exception {
        String key = Config.apiKey();
        if (key == null) return "(Pega tu API key en Zomboid/VozGemini/config.properties)";

        Oyente oyente = new Oyente();
        WebSocket ws = CLIENTE
                .newWebSocketBuilder()
                .buildAsync(URI.create((afectivo ? URL_AFECTIVO : URL) + key), oyente)
                .get(10, TimeUnit.SECONDS);
        acciones.clear();
        conexion = ws;
        ultimaLineaJuego = null;

        // 1) Configuración: modelo, voz, personalidad y transcripción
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
        // La función del juego solo tiene sentido cuando el jugador habla
        if (audio != null) setup.put("tools", herramientas());
        ws.sendText(new JSONObject().put("setup", setup).toString(), true).join();
        try {
            oyente.setupListo.get(10, TimeUnit.SECONDS);
        } catch (ExecutionException e) {
            // Si la API no acepta el diálogo afectivo, lo apagamos y reintentamos una vez sin él
            if (afectivo) {
                afectivo = false;
                System.out.println("[VozGemini] Dialogo afectivo no disponible (" + e.getCause()
                        + "). Sigo sin el.");
                return turno(audio, mensaje, instrucciones, voz);
            }
            throw e;
        }

        if (audio != null) {
            // 2a) El jugador habla: "empiezo a hablar", trozos de audio, "terminé"
            enviar(ws, new JSONObject().put("activityStart", new JSONObject()));
            int paso = 32000; // 1 segundo por mensaje
            for (int i = 0; i < audio.length; i += paso) {
                byte[] trozo = Arrays.copyOfRange(audio, i, Math.min(i + paso, audio.length));
                enviar(ws, new JSONObject().put("audio", new JSONObject()
                        .put("data", Base64.getEncoder().encodeToString(trozo))
                        .put("mimeType", "audio/pcm;rate=16000")));
            }
            enviar(ws, new JSONObject().put("activityEnd", new JSONObject()));
        } else {
            // 2b) El NPC habla primero: le mandamos un texto con lo que debe decir
            JSONObject turnoTexto = new JSONObject()
                    .put("role", "user")
                    .put("parts", new JSONArray().put(new JSONObject().put("text", mensaje)));
            ws.sendText(new JSONObject().put("clientContent", new JSONObject()
                    .put("turns", new JSONArray().put(turnoTexto))
                    .put("turnComplete", true)).toString(), true).join();
        }

        // 3) Esperar la respuesta completa
        String texto;
        try {
            texto = oyente.turnoCompleto.get(30, TimeUnit.SECONDS);
        } catch (TimeoutException e) {
            // Gemini no alcanzó a hablar: mostramos al menos lo que decidió A-Life
            if (ultimaLineaJuego == null || ultimaLineaJuego.isEmpty()) throw e;
            System.out.println("[VozGemini] Gemini no respondio a tiempo, uso la frase de A-Life");
            texto = ultimaLineaJuego;
        }
        ws.sendClose(WebSocket.NORMAL_CLOSURE, "fin").join();
        loQueDijo = oyente.transcripcionEntrada.toString().trim();
        return texto;
    }

    private static void enviar(WebSocket ws, JSONObject realtimeInput) {
        ws.sendText(new JSONObject().put("realtimeInput", realtimeInput).toString(), true).join();
    }

    // Recibe y procesa lo que manda Gemini
    private static class Oyente implements WebSocket.Listener {
        final CompletableFuture<Void> setupListo = new CompletableFuture<>();
        final CompletableFuture<String> turnoCompleto = new CompletableFuture<>();
        final StringBuilder transcripcionEntrada = new StringBuilder();  // lo que dijo el jugador
        private final StringBuilder transcripcion = new StringBuilder(); // lo que dijo el NPC
        private final StringBuilder textoParcial = new StringBuilder();
        private final ByteArrayOutputStream binarioParcial = new ByteArrayOutputStream();
        private final Reproductor reproductor = new Reproductor();

        // Para no cortar la conversación cuando Gemini termina su turno solo para llamar a la función
        private boolean usoFuncion = false;
        private boolean hablo = false;

        @Override
        public CompletionStage<?> onText(WebSocket ws, CharSequence data, boolean last) {
            textoParcial.append(data);
            if (last) {
                procesar(textoParcial.toString());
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
                procesar(binarioParcial.toString(StandardCharsets.UTF_8));
                binarioParcial.reset();
            }
            ws.request(1);
            return null;
        }

        @Override
        public CompletionStage<?> onClose(WebSocket ws, int code, String reason) {
            System.out.println("[VozGemini] Gemini cerro la conexion (" + code + "): " + reason);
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

        private void procesar(String json) {
            JSONObject msg = new JSONObject(json);

            if (msg.has("setupComplete")) {
                try { reproductor.abrir(); }
                catch (Exception e) { System.out.println("[VozGemini] No se pudo abrir el parlante: " + e); }
                setupListo.complete(null);
                return;
            }

            // Gemini pide ejecutar la función del juego: la dejamos en la cola para Lua
            JSONObject llamada = msg.optJSONObject("toolCall");
            if (llamada != null) {
                JSONArray funciones = llamada.optJSONArray("functionCalls");
                if (funciones != null) {
                    for (int i = 0; i < funciones.length(); i++) acciones.add(funciones.getJSONObject(i));
                }
                usoFuncion = true;
                hablo = false; // la respuesta de verdad viene DESPUÉS de la función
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
                    System.out.println("[VozGemini] Turno de la funcion terminado, esperando la respuesta hablada...");
                    return;
                }
                turnoCompleto.complete(transcripcion.toString().trim());
                reproductor.cerrar();
            }
        }
    }
}