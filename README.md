# Voz Gemini: habla por voz con la IA en Project Zomboid

Mod para **Project Zomboid (Build 42)** que te permite **conversar por voz** con Google Gemini dentro del juego: mantienes una tecla, hablas por tu micrófono y te responden con **voz real** y un globo de texto sobre el personaje.

> **En desarrollo.** Próximo objetivo: conversar con los NPCs de **Project A-Life**, cada uno con su propia personalidad, facción y voz.

<!-- Aquí va un GIF o video de demo -->

---

## Qué hace

- **Push-to-talk:** mantén **K**, habla y suelta.
- Graba el micrófono desde Java (PCM 16 kHz, mono) **en un hilo aparte**, sin congelar el juego.
- Envía el audio a la **Gemini Live API** por WebSocket y **reproduce la respuesta en voz a medida que llega** (PCM 24 kHz).
- Muestra la **transcripción** de la respuesta en el globo de diálogo del personaje.
- La API key se guarda en un archivo **fuera del mod** que el propio mod crea la primera vez: nunca queda en el código ni en el repositorio.

## Cómo funciona

Lua (el lenguaje de mods de Zomboid) no puede usar el micrófono ni conectarse a internet. Java sí. Con **ZombieBuddy** se exponen funciones Java a Lua, y así cada lenguaje hace lo que mejor sabe:

```mermaid
sequenceDiagram
    actor Jugador
    participant Lua as Lua (juego)
    participant Java as Java (ZombieBuddy)
    participant Gemini as Gemini Live API

    Jugador->>Lua: Mantiene K
    Lua->>Java: VozGemini_empezarGrabacion()
    Note over Java: Graba el micrófono<br/>en un hilo aparte
    Jugador->>Lua: Suelta K
    Lua->>Java: VozGemini_enviarAGemini()
    Java->>Gemini: setup + activityStart + audio + activityEnd
    Gemini-->>Java: Audio de respuesta (streaming)
    Note over Java: Reproduce la voz<br/>mientras llega
    Gemini-->>Java: Transcripción + turnComplete
    loop Cada tick
        Lua->>Java: VozGemini_obtenerRespuesta()
    end
    Java-->>Lua: Texto de la respuesta
    Lua->>Jugador: Globo de diálogo
```

## Tecnologías

| Área | Herramienta |
|---|---|
| Lógica principal | Java 25, Gradle |
| Scripting del juego | Lua (Kahlua) |
| Mods Java en Zomboid | [ZombieBuddy](https://github.com/zed-0xff/ZombieBuddy) |
| IA de voz | Gemini Live API (WebSocket, audio nativo) |
| Audio | `javax.sound.sampled` |
| Red / JSON | `java.net.http.WebSocket`, `org.json` |

## Estructura del proyecto

```
VozGeminiPz/
├── src/main/java/cl/vicrdriguez/vozgemini/
│   ├── Main.java           # Punto de entrada (lo ejecuta ZombieBuddy al cargar)
│   ├── VozGeminiLua.java   # Funciones globales expuestas a Lua
│   ├── Grabadora.java      # Captura del micrófono (push-to-talk)
│   ├── GeminiLive.java     # Conexión WebSocket con Gemini Live
│   ├── Reproductor.java    # Reproduce la voz de la respuesta
│   └── Config.java         # Crea la plantilla de config.properties y lee la API key
├── mod/VozGemini/          # Carpeta del mod tal como va en Zomboid/mods
│   ├── common/
│   └── 42/
│       ├── mod.info
│       ├── poster.png
│       └── media/lua/client/VozGeminiClient.lua
└── build.gradle            # Compila e instala el mod (tarea instalarMod)
```

## Instalación (jugadores)

**Requisitos**
- Project Zomboid **Build 42**
- [ZombieBuddy](https://steamcommunity.com/sharedfiles/filedetails/?id=3619862853) instalado (una sola vez, con su instalador)
- Una **API key de Gemini** (se crea gratis en [Google AI Studio](https://aistudio.google.com/), con límites de uso)

**Pasos**
1. Copia la carpeta `mod/VozGemini` a `%USERPROFILE%\Zomboid\mods\`, con el `VozGemini.jar` compilado en `42/media/java/`.
2. En el juego, activa **ZombieBuddy** y **Voz Gemini** en el menú de Mods. ZombieBuddy te pedirá aprobar el mod Java.
3. La primera vez que carga, el mod crea el archivo `%USERPROFILE%\Zomboid\VozGemini\config.properties` con las instrucciones. Ábrelo y pega tu key después del `=`:
   ```properties
   apiKey=TU_API_KEY
   ```
   No hace falta reiniciar el juego: el mod lee el archivo cada vez que hablas.
4. Entra a una partida, **mantén K**, habla y suelta. Si falta la key, el mismo globo de diálogo te dice dónde ponerla.

El archivo de configuración queda fuera de la carpeta del mod a propósito: así no se borra cuando el mod se actualiza desde el Workshop.

## Compilar (desarrollo)

Necesitas **JDK 25** y Project Zomboid instalado en la ruta por defecto de Steam (si está en otra, cambia las rutas `compileOnly` en `build.gradle`).

```bash
./gradlew instalarMod
```

Compila el `.jar` y lo copia automáticamente a `%USERPROFILE%\Zomboid\mods\VozGemini\42\media\java\`.

## Roadmap

- [x] Puente Java ↔ Lua con ZombieBuddy
- [x] Grabación de micrófono push-to-talk
- [x] Conversación por voz con Gemini Live (voz + transcripción)
- [ ] Hablar con los NPCs de Project A-Life (nombre, facción, actitud hacia el jugador)
- [ ] Voz distinta para cada NPC
- [ ] Opciones del mod dentro del juego (tecla, voz, API key)
- [ ] Sesión persistente para responder más rápido
- [ ] Publicación en Steam Workshop

## Notas

- Cada jugador usa **su propia API key** y su propia cuota de Gemini.
- Los mods Java tienen acceso completo al computador; por eso el código es abierto, para que puedas revisarlo.
- Por ahora la voz sale directamente por tus parlantes (no tiene volumen por distancia dentro del juego).

## Créditos

- [ZombieBuddy](https://github.com/zed-0xff/ZombieBuddy), de Zed: framework que hace posibles los mods Java.
- Project A-Life: mod de NPCs con el que se integrará este proyecto.
- Google Gemini Live API.
- Project Zomboid, de The Indie Stone.

## Autor

**Vicente Rodríguez Espinoza** · [GitHub](https://github.com/Vicente-Rodriguez)
