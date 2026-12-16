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
}
