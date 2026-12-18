package cl.vicrdriguez.vozgemini;

import java.io.*;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Properties;

// La API key vive en Zomboid/VozGemini/config.properties: fuera del mod (no se borra al actualizar)
// y fuera del código. El jugador la pega desde una ventana dentro del juego.
public class Config {
    public static final File CARPETA = new File(System.getProperty("user.home"), "Zomboid/VozGemini");
    public static final File ARCHIVO = new File(CARPETA, "config.properties");

    private static final String PLANTILLA = """
            # Configuración de Voz Gemini
            # Lo más fácil es pegar la key desde la ventana que aparece dentro del juego.
            # Si prefieres hacerlo a mano:
            # 1. Crea tu API key gratis en https://aistudio.google.com/apikey
            # 2. Pégala después del signo =, sin espacios ni comillas
            # 3. Guarda el archivo. No hace falta reiniciar el juego.
            """;

    // Estado de la última prueba de key: "" (nada), probando, ok, invalida, cuota, sin_internet
    private static volatile String estadoPrueba = "";

    public static String apiKey() {
        Properties p = new Properties();
        try (Reader r = new InputStreamReader(new FileInputStream(ARCHIVO), StandardCharsets.UTF_8)) {
            p.load(r);
        } catch (IOException e) {
            return null;
        }
        String key = p.getProperty("apiKey", "").trim();
        return key.isEmpty() ? null : key;
    }

    public static void crearPlantillaSiFalta() {
        if (ARCHIVO.exists()) return;
        escribir("");
    }

    // Guarda la key que pegó el jugador (quita espacios y saltos de línea que se cuelan al copiar)
    public static boolean guardarApiKey(String key) {
        String limpia = key == null ? "" : key.replaceAll("\\s+", "");
        if (limpia.isEmpty()) return false;
        return escribir(limpia);
    }

    private static boolean escribir(String key) {
        try {
            CARPETA.mkdirs();
            java.nio.file.Files.writeString(ARCHIVO.toPath(), PLANTILLA + "apiKey=" + key + "\n", StandardCharsets.UTF_8);
            System.out.println("[VozGemini] Configuracion guardada en " + ARCHIVO);
            return true;
        } catch (IOException e) {
            System.out.println("[VozGemini] No se pudo escribir " + ARCHIVO + ": " + e);
            return false;
        }
    }

    public static String estadoPrueba() {
        return estadoPrueba;
    }

    // Prueba la key con una consulta mínima a Google (en otro hilo, para no congelar el juego)
    public static void probarApiKey() {
        String key = apiKey();
        if (key == null) { estadoPrueba = "invalida"; return; }
        estadoPrueba = "probando";
        Thread t = new Thread(() -> {
            try {
                HttpClient cliente = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(8)).build();
                HttpRequest pedido = HttpRequest.newBuilder()
                        .uri(URI.create("https://generativelanguage.googleapis.com/v1beta/models?pageSize=1&key=" + key))
                        .timeout(Duration.ofSeconds(10))
                        .GET().build();
                int codigo = cliente.send(pedido, HttpResponse.BodyHandlers.discarding()).statusCode();
                if (codigo == 200) estadoPrueba = "ok";
                else if (codigo == 429) estadoPrueba = "cuota";
                else estadoPrueba = "invalida"; // 400 / 401 / 403: key mal copiada o sin permiso
                System.out.println("[VozGemini] Prueba de API key: " + estadoPrueba + " (" + codigo + ")");
            } catch (Exception e) {
                estadoPrueba = "sin_internet";
                System.out.println("[VozGemini] Prueba de API key sin conexion: " + e);
            }
        }, "VozGemini-ProbarKey");
        t.setDaemon(true);
        t.start();
    }
}
