package cl.vicrdriguez.vozgemini;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.Properties;

public class Config {
    public static final File CARPETA = new File(System.getProperty("user.home"), "Zomboid/VozGemini");
    public static final File ARCHIVO = new File(CARPETA, "config.properties");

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
        try {
            CARPETA.mkdirs();
            String plantilla = """
                # Configuración de Voz Gemini
                # 1. Crea tu API key gratis en https://aistudio.google.com/
                # 2. Pégala después del signo =, sin espacios ni comillas
                # 3. Guarda el archivo. No hace falta reiniciar el juego.
                apiKey=
                """;
            java.nio.file.Files.writeString(ARCHIVO.toPath(), plantilla, StandardCharsets.UTF_8);
            System.out.println("[VozGemini] Plantilla de configuracion creada en " + ARCHIVO);
        } catch (IOException e) {
            System.out.println("[VozGemini] No se pudo crear " + ARCHIVO + ": " + e);
        }
    }
}
