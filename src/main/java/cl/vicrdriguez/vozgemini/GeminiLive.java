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
import java.util.concurrent.TimeUnit;

public class GeminiLive {

    private static final String MODELO = "models/gemini-3.8-live";
    private static final String URL =
            "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent?key=";

    private static volatile String respuesta = null;   // lo que Lua va a leer
    private static volatile boolean ocupado = false;

    public static String tomarRespuesta() {
        String r = respuesta;
        respuesta = null;
        return r;
    }

    // Se llama desde el juego: arranca la conversación en otro hilo
    public static boolean conversar(byte[] audio, String instrucciones) {
        if (ocupado) return false;
        ocupado = true;
        Thread t = new Thread(() -> {
            try {
                respuesta = turno(audio, instrucciones);
            } catch (Exception e) {
                System.out.print("[VozGemini] Error con Gemini: " + e);
                respuesta = "(error: " + e.getMessage() + ")";
            } finally {
                ocupado = false;
            }
        }, "VozGemini-Gemini");
        t.setDaemon(true);
        t.start();
        return true;
    }

    private static String turno(byte[] audio, String instrucciones) throws Exception {
        String key = Config.apiKey();
        if (key == null) return "(Pega tu API key en Zomboid/VozGemini/config.properties)";

        Oyente oyente = new Oyente();
        WebSocket ws = HttpClient.newHttpClient()
                .newWebSocketBuilder()
                .buildAsync(URI.create(URL + key), oyente)
                .get(10, TimeUnit.SECONDS);

        // 1) Configuración: modelo, voz, personalidad, transcripción
        JSONObject setup = new JSONObject()
                .put("model", MODELO)
                .put("generationConfig", new JSONObject()
                        .put("responseModalities", new JSONArray().put("AUDIO"))
                        .put("speechConfig", new JSONObject()
                                .put("voiceConfig", new JSONObject()
                                        .put("prebuiltVoiceConfig", new JSONObject().put("voiceName", "Puck")))))
                .put("systemInstruction", new JSONObject()
                        .put("parts", new JSONArray().put(new JSONObject().put("text", instrucciones))))
                .put("outputAudioTranscription", new JSONObject())
                .put("realtimeInputConfig", new JSONObject()
                        .put("automaticActivityDetection", new JSONObject().put("disabled", true)));
        ws.sendText(new JSONObject().put("setup", setup).toString(), true).join();
        oyente.setupListo.get(10, TimeUnit.SECONDS);

        // 2) Mandar el audio: "empiezo a hablar", trozos de audio, "terminé"
        enviar(ws, new JSONObject().put("activityStart", new JSONObject()));
        int paso = 32000; // 1 segundo por mensaje
        for (int i = 0; i < audio.length; i += paso) {
            byte[] trozo = Arrays.copyOfRange(audio, i, Math.min(i + paso, audio.length));
            enviar(ws, new JSONObject().put("audio", new JSONObject()
                    .put("data", Base64.getEncoder().encodeToString(trozo))
                    .put("mimeType", "audio/pcm;rate=16000")));
        }
        enviar(ws, new JSONObject().put("activityEnd", new JSONObject()));

        // 3) Esperar la respuesta completa
        String texto = oyente.turnoCompleto.get(30, TimeUnit.SECONDS);
        ws.sendClose(WebSocket.NORMAL_CLOSURE, "fin").join();
        return texto;
    }

    private static void enviar(WebSocket ws, JSONObject realtimeInput) {
        ws.sendText(new JSONObject().put("realtimeInput", realtimeInput).toString(), true).join();
    }

    // Recibe y procesa lo que manda Gemini
    private static class Oyente implements WebSocket.Listener {
        final CompletableFuture<Void> setupListo = new CompletableFuture<>();
        final CompletableFuture<String> turnoCompleto = new CompletableFuture<>();
        private final StringBuilder transcripcion = new StringBuilder();
        private final StringBuilder textoParcial = new StringBuilder();
        private final ByteArrayOutputStream binarioParcial = new ByteArrayOutputStream();
        private final Reproductor reproductor = new Reproductor();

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
            System.out.print("[VozGemini] Gemini cerro la conexion (" + code + "): " + reason);
            RuntimeException e = new RuntimeException("Gemini cerro (" + code + "): " + reason);
            setupListo.completeExceptionally(e);
            turnoCompleto.completeExceptionally(e);
            return null;
        }

        @Override
        public void onError(WebSocket ws, Throwable error) {
            setupListo.completeExceptionally(error);
            turnoCompleto.completeExceptionally(error);
        }

        private void procesar(String json) {
            JSONObject msg = new JSONObject(json);

            if (msg.has("setupComplete")) {
                try { reproductor.abrir(); }
                catch (Exception e) { System.out.println("[VozGemini] No se pudo abrir el parlante: " + e); }
                setupListo.complete(null);
                return;
            }

            JSONObject sc = msg.optJSONObject("serverContent");
            if (sc == null) return;

            // Audio de la respuesta: se reproduce apenas llega
            JSONObject turno = sc.optJSONObject("modelTurn");
            if (turno != null) {
                JSONArray partes = turno.optJSONArray("parts");
                if (partes != null) {
                    for (int i = 0; i < partes.length(); i++) {
                        JSONObject inline = partes.getJSONObject(i).optJSONObject("inlineData");
                        if (inline != null) {
                            reproductor.reproducir(Base64.getDecoder().decode(inline.getString("data")));
                        }
                    }
                }
            }

            // Texto de lo que va diciendo Gemini
            JSONObject salida = sc.optJSONObject("outputTranscription");
            if (salida != null) transcripcion.append(salida.optString("text", ""));

            if (sc.optBoolean("turnComplete", false)) {
                turnoCompleto.complete(transcripcion.toString().trim());
                reproductor.cerrar();
            }
        }
    }
}