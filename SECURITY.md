# Seguridad y privacidad

Project A-Life - Gemini Voice (id `VozGemini`) es un mod Java: como todo mod Java para Project Zomboid, tiene el mismo acceso a tu PC que el juego. Por eso el código es abierto y este documento explica exactamente qué hace y qué no.

*English summary at the end.*

## Qué hace el mod en tu PC

| Recurso | Qué hace | Límite |
|---|---|---|
| **Micrófono** | Graba tu voz para mandarla a Gemini | **Solo mientras mantienes apretada la tecla de hablar.** Lo verifica Java directamente con el teclado del juego: ningún script, de este u otro mod, puede encenderlo sin que la aprietes. Se corta solo al soltarla, y como máximo a los 60 segundos. |
| **Internet** | Se conecta a Google Gemini | Solo a `generativelanguage.googleapis.com`, siempre cifrado (HTTPS / WSS). No se conecta a ningún otro servidor, ni del autor ni de terceros. |
| **Archivos** | Guarda tu API key | Solo lee y escribe `Zomboid/VozGemini/config.properties`. No toca ningún otro archivo de tu PC. Las conversaciones se guardan dentro de tu partida, como el resto de datos del juego. |
| **Navegador** | Abre la página para crear la key | Solo la dirección exacta `https://aistudio.google.com/api-keys`, y solo después de que confirmes en un aviso. No puede abrir ninguna otra página. |
| **Programas** | Ninguno | No ejecuta ni descarga programas. La única excepción es pedirle a Windows que abra la página de arriba en tu navegador. |

## Tu API key

- Se guarda **solo en tu PC**, fuera de la carpeta del mod, y nunca en el código ni en el repositorio.
- Viaja a Google en un **encabezado cifrado**, no dentro de la dirección web.
- Si por error aparece en un mensaje, el mod la **tapa** antes de escribir en `console.txt` (verás `AQ.***` o `AIza***`). Así puedes compartir tu log para pedir ayuda sin exponerla.
- La ventana de configuración muestra el principio y el final de la key guardada (`AQ.A...1a2B`), y el log registra cada vez que cambia. Si alguna vez cambia sin que tú la hayas cambiado, lo vas a notar.
- **Nunca compartas tu key.** Si crees que se filtró, bórrala en Google AI Studio y crea una nueva.

## Qué datos salen de tu PC

Mientras mantienes la tecla, o cuando un NPC te habla, se envía a Google Gemini:
- Tu voz (el audio).
- El contexto del NPC: su personalidad, lo que sabe de ti y lo que pasa a su alrededor en la partida.

Se envía **con tu propia key, bajo tu propia cuenta de Google**. El autor del mod no recibe nada.

**Importante:** con la cuota gratis de Gemini, los términos de Google permiten que usen lo que envías para mejorar sus productos, y que personas lo revisen. Google pide no enviar información sensible, confidencial o personal. **No digas datos personales al micrófono mientras hablas con los NPC.** En Europa, Suiza y Reino Unido aplican otras reglas. Para usar la API de Gemini, Google exige tener **18 años o más**. Detalles: [términos de la API de Gemini](https://ai.google.dev/gemini-api/terms).

## Lo que conviene saber

- **Otros mods.** Todos los mods Lua de Project Zomboid comparten el mismo espacio. El mod protege lo más delicado en Java (micrófono, navegador, key), pero un mod malicioso instalado junto a este podría, por ejemplo, gastar tu cuota o cambiar tu key. Instala solo mods en los que confíes.
- **ZombieBuddy pide tu aprobación.** Antes de cargar el `.jar` del mod (y cada vez que cambia), ZombieBuddy te muestra su huella SHA-256 y te pregunta. Puedes compararla con la que publica el autor.
- **`console.txt`.** Para depurar, el log registra frases como lo que entendió el NPC de lo que dijiste. Si lo compartes, revísalo antes. La key nunca aparece.

## Verificar el código

- Código fuente: https://github.com/Vicente-Rodriguez/VozGeminiPz
- Toda la parte Java está en `src/main/java/cl/vicrdriguez/vozgemini/` (unas 1.100 líneas). Los puntos sensibles son `Grabadora.java` + `TeclaHablar.java` (micrófono), `GeminiLive.java` (conexión), `Config.java` (key) y `VozGeminiLua.java` (lo que Lua puede llamar).
- Puedes compilarlo tú mismo con `./gradlew jar` y comparar la huella SHA-256 con la del jar del Workshop.

## Reportar un problema de seguridad

Si encuentras una vulnerabilidad, no la publiques en los comentarios del Workshop. Repórtala de forma privada en GitHub: pestaña **Security** del repositorio > **Report a vulnerability**.

---

## English summary

- **Microphone:** records **only while you physically hold the talk key**. This is checked in Java against the game keyboard, so no script (from this or any other mod) can turn it on by itself. It stops when you release the key, or after 60 seconds at most.
- **Network:** only `generativelanguage.googleapis.com` (Google Gemini), always encrypted. Nothing is sent to the author or anyone else.
- **Files:** only `Zomboid/VozGemini/config.properties` (your API key).
- **Browser:** only `https://aistudio.google.com/api-keys`, after you confirm.
- **API key:** stays on your PC, travels in an encrypted header, and is masked (`AQ.***` or `AIza***`) if it ever shows up in a log. The setup window shows which key is saved (`AQ.A...1a2B`) and every change is logged.
- **Your data:** your voice and the NPC context go to Google Gemini under **your own** key and Google account. On Gemini's free quota, Google may use that content to improve its products and humans may review it, so **don't say personal information** while talking to NPCs. You must be **18 or older** to use the Gemini API. See the [Gemini API terms](https://ai.google.dev/gemini-api/terms).
- **Other mods** share the same Lua environment: install only mods you trust.
- **Report vulnerabilities privately** via the repository's Security tab on GitHub.
