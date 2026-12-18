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
        // Algo que no puede ser una key (vacío, asteriscos, espacios...) cuenta como "sin key"
        if (!esFormatoValido(key)) return null;
        return key;
    }

    public static void crearPlantillaSiFalta() {
        if (ARCHIVO.exists()) return;
        escribir("");
    }

    // Las keys de Google son letras, números, guiones, guiones bajos y puntos.
    // Formatos: "AQ.Ab8R..." (las nuevas de AI Studio, desde mayo de 2026) o "AIza..." (las antiguas)
    public static boolean esFormatoValido(String key) {
        return key != null && key.length() >= 20 && key.matches("[A-Za-z0-9_.\\-]+");
    }

    // Guarda la key que pegó el jugador (quita espacios y saltos de línea que se cuelan al copiar)
    public static boolean guardarApiKey(String key) {
        String limpia = key == null ? "" : key.replaceAll("\\s+", "");
        if (!esFormatoValido(limpia)) return false;
        String anterior = apiKey();
        if (!escribir(limpia)) return false;
        // Queda registrado cada cambio de key (solo el final), por si algo la cambia sin que el jugador sepa
        Log.p("API key " + (anterior == null ? "configurada" : "cambiada") + " (termina en " + finalDe(limpia) + ")");
        return true;
    }

    private static String finalDe(String key) {
        return key.length() <= 4 ? "****" : key.substring(key.length() - 4);
    }

    // Para mostrarla en la ventana sin revelarla: "AIza...1a2B" (o "" si no hay)
    public static String keyEnmascarada() {
        String key = apiKey();
        if (key == null) return "";
        return key.substring(0, Math.min(4, key.length())) + "..." + finalDe(key);
    }

    private static boolean escribir(String key) {
        try {
            CARPETA.mkdirs();
            java.nio.file.Files.writeString(ARCHIVO.toPath(), PLANTILLA + "apiKey=" + key + "\n", StandardCharsets.UTF_8);
            Log.p("Configuracion guardada en " + ARCHIVO);
            return true;
        } catch (IOException e) {
            Log.p("No se pudo escribir " + ARCHIVO + ": " + e);
            return false;
        }
    }

    // Volumen de las voces de los NPC (en %, 100 = normal, hasta 300). Va en un archivo aparte,
    // porque config.properties se reescribe entero al guardar la key.
    public static final File OPCIONES = new File(CARPETA, "opciones.properties");
    public static final int VOLUMEN_MAX = 300;
    private static volatile int volumen = -1;

    public static int volumen() {
        if (volumen < 0) {
            int v = 100;
            Properties p = new Properties();
            try (Reader r = new InputStreamReader(new FileInputStream(OPCIONES), StandardCharsets.UTF_8)) {
                p.load(r);
                v = Integer.parseInt(p.getProperty("volumenVoces", "100").trim());
            } catch (IOException | NumberFormatException e) {
                // sin archivo o valor raro: volumen normal
            }
            volumen = Math.max(0, Math.min(VOLUMEN_MAX, v));
        }
        return volumen;
    }

    public static void guardarVolumen(int v) {
        volumen = Math.max(0, Math.min(VOLUMEN_MAX, v));
        try {
            CARPETA.mkdirs();
            java.nio.file.Files.writeString(OPCIONES.toPath(),
                    "# Volumen de las voces de los NPC, en % (100 = normal, maximo " + VOLUMEN_MAX + ")\n"
                            + "volumenVoces=" + volumen + "\n", StandardCharsets.UTF_8);
        } catch (IOException e) {
            Log.p("No se pudo guardar el volumen: " + e);
        }
        Log.p("Volumen de las voces: " + volumen + "%");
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
                // La key va en un encabezado, no en la dirección
                HttpRequest pedido = HttpRequest.newBuilder()
                        .uri(URI.create("https://generativelanguage.googleapis.com/v1beta/models?pageSize=1"))
                        .header("x-goog-api-key", key)
                        .timeout(Duration.ofSeconds(10))
                        .GET().build();
                int codigo = cliente.send(pedido, HttpResponse.BodyHandlers.discarding()).statusCode();
                if (codigo == 200) estadoPrueba = "ok";
                else if (codigo == 429) estadoPrueba = "cuota";
                else estadoPrueba = "invalida"; // 400 / 401 / 403: key mal copiada o sin permiso
                Log.p("Prueba de API key: " + estadoPrueba + " (" + codigo + ")");
            } catch (Exception e) {
                estadoPrueba = "sin_internet";
                Log.p("Prueba de API key sin conexion: " + e);
            }
        }, "VozGemini-ProbarKey");
        t.setDaemon(true);
        t.start();
    }
}
