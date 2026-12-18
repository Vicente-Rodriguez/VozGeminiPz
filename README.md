# Project A-Life - Gemini Voice (Addon)

Addon no oficial para **Project A-Life**: conversa por voz con los NPC a través de un agente de IA (Google Gemini).


Mod para **Project Zomboid (Build 42)** que reemplaza el chat de texto de **Project A-Life** por **conversaciones de voz**, en **español o inglés**. Mantienes una tecla, le hablas al NPC por tu micrófono y te responde con una voz propia, en español, según su personalidad, su facción, lo que piensa de ti y lo que está pasando a su alrededor.

<!-- DEMO: graba un clip corto (OBS o la barra de juegos de Windows, Win+G), conviértelo a GIF o súbelo a YouTube y reemplaza esta línea, por ejemplo:
![Demo](docs/demo.gif)
-->

---

## Qué hace

**Conversación**
- **Push-to-talk:** mantén **K** (se cambia en Opciones > Teclas), habla y suelta. Un indicador arriba de la pantalla muestra cuándo estás grabando y cuándo el NPC está pensando. El NPC te mira, se queda contigo mientras conversan y sigue con lo suyo cuando te despides.
- **Respuesta rápida:** la conexión con Gemini se abre apenas aprietas la tecla y el audio se envía mientras hablas, así que la respuesta empieza poco después de soltar.
- **Integrado con A-Life:** lo que dices pasa por el mismo sistema que el chat de texto (presentarse, reputación, unirse al grupo, misiones, órdenes) y la respuesta de voz es coherente con lo que el juego decidió.

**Personajes**
- Cada NPC tiene **personalidad propia** (oficio antes del brote, de dónde viene, muletillas, miedos y deseos), siempre la misma para el mismo NPC.
- **Voz según el personaje:** un saqueador suena ronco, un policía firme, un civil recién llegado suave o nervioso (30 voces de Gemini).
- **Emoción en la voz:** susurra si hay zombies cerca, grita con rabia si es tu enemigo, jadea si está herido, suena cálido si le caes bien.
- **Memoria:** recuerda sus últimas conversaciones contigo y guarda para siempre los hechos importantes (tu nombre, si lo salvaste, si le robaste).

**Iniciativa**
- Los NPCs **te hablan solos:** te saludan o te advierten cuando te ven llegar, te gritan si un zombie viene por tu espalda, comentan si estás sangrando o sacan tema si llevan rato en silencio.
- **Charlas entre NPCs con voz:** cuando dos conversan cerca tuyo, también se oyen.

**Consecuencias**
- Insultos y amenazas **bajan tu reputación** con el NPC y su grupo.
- Si te dice "no des un paso más" y lo das, **saca el arma y te apunta**. Si das otro, **te ataca**.
- Puedes **suplicar o disculparte** para calmar las cosas; si te perdona, su grupo deja de atacarte.
- Hablarle con **amabilidad** sube un poco su opinión de ti (con tope: la confianza de verdad se gana con hechos).

**Puertas**
- Si hay sobrevivientes encerrados en un lugar (una iglesia, una casa), puedes **hablarles a través de la puerta** y pedirles que te abran. Si te quedas en la puerta, alguien de adentro pregunta quién eres.
- **Abren solo si te ganaste su confianza.** No abren si tienes un arma en la mano y no te conocen bien, ni si hay zombies detrás tuyo. Si abren, todo el grupo te tolera adentro por un rato.
- **Saben si están a salvo.** Los zombies que están afuera, del otro lado de paredes y puertas cerradas, no los asustan ni los hacen retroceder. Sí reaccionan si uno se mete adentro, si queda una puerta o ventana abierta, o si están golpeando para entrar.

**Volumen de las voces**
- **Ctrl + K** (o clic derecho > *Gemini Voice: configuracion*) abre la ventana del mod: ahí está tu API key y el **volumen de las voces de los NPC** (de 0% a 300%), con un botón *Probar*.
- Por encima de 100% los picos se redondean suave para que no suene roto. Se guarda en `Zomboid/VozGemini/opciones.properties`.
- A distancia de conversación (hasta 5 casillas) se oyen completos; más lejos o detrás de paredes, más bajo.

**Socializan**
- **Te saludan** cuando llegas a distancia de conversar (unas 7 casillas): a un conocido con confianza y preguntándole cómo le ha ido; a un desconocido preguntándole quién es. Suelen terminar con una pregunta para que les contestes.
- **Sacan conversación** si están un rato cerca sin hablar: te preguntan de dónde vienes, cuentan algo de su vida, un rumor, se quejan del frío o hacen humor negro. Con quien confían, temas más personales. No repiten los últimos temas.
- **Se despiden** cuando te vas después de haber conversado.
- La opción de sandbox *Ganas de hablar* sube o baja cuánto lo hacen (cada iniciativa usa un poco de tu cuota de Gemini).

**Misiones y pedidos de ayuda**
- Pídeles trabajo (*"¿tienes una tarea para mí?"*) y te dan una **misión que queda registrada en el tablero de tareas de A-Life**, igual que las del mod base: sale en tu diario de misiones con sus pasos, te avisa en pantalla, marca a quien te la dio y, si es de ir a algún lugar, lo marca en el mapa.
- Pueden pedirte que **traigas algo** (cigarros, comida, agua, vendas, medicinas, pilas, herramientas, alcohol...) o una **tarea** del mod base (despejar una casa, explorar un camino, ver cómo está un vecino, revisar un mirador, recuperar una caja, apagar una alarma).
- Cuando vuelves con lo pedido, se lo **entregas hablando** ("aquí tienes los cigarros"): te lo quitan del inventario, cobras la recompensa y sube su opinión. También puedes preguntar cómo va o abandonarla.
- **Te piden ayuda solos**: a gritos si están peleando o los superan los zombies, que los cures si están heridos, o un favor de vez en cuando (que, si aceptas, queda como misión).

**Te hacen caso (si confían en ti)**
- Puedes darles órdenes con la voz: *"quédate aquí"*, *"no vayas por ahí"*, *"cuidado, hay peligro"*, *"yo me encargo de este zombie"*, *"retrocede"*, *"ven acá"*, *"sígueme"*, *"ya puedes seguir"*. También a todo el grupo: *"quédense todos aquí"*.
- **El juego decide si obedecen**, según su opinión de ti: un consejo por su propia seguridad lo aceptan con poca confianza (o con ninguna, si de verdad hay zombies); que les mandes cosas, solo si te conocen bien. Tus compañeros siempre obedecen; tus enemigos nunca.
- Mientras dura la orden **no salen a pelear contra zombies** (salvo que tengan uno encima) y quedan quietos, retroceden o te siguen, con las órdenes de A-Life.

**Duelo**
- Si muere alguien de su grupo, **lo sienten**: el que está más cerca reacciona en el momento (grita su nombre, llora, se queda en shock); si lo mataste tú, con dolor y rabia. Otro compañero le habla a él, con la voz quebrada.
- **Si mueres tú**, el NPC que te vio reacciona según lo que pensaba de ti: un amigo llora y se desespera, un enemigo se burla o se alivia, un desconocido queda en shock (o dice que hay que irse antes de que te levantes, si estabas mordido). Otro testigo le responde.
- **Muerto no se habla**: al morir se corta lo que estuvieras grabando o lo que te estaban diciendo, la tecla de hablar deja de funcionar y ya no te hablan; vuelve a funcionar con tu próximo personaje.
- Todo el grupo lo recuerda, y quedan **de duelo**: la primera hora de juego con la voz rota, después más callados y tristes durante unas 12 horas. Si sale el tema, hablan de quien murió.

**Pídeles ayuda**
- *"¡Ayúdame con estos zombies!"*, *"cúbreme"*, *"no me dejes solo"*: si aceptan, vienen a tu lado y **pelean contigo** unos 2 minutos (aunque normalmente solo mirarían). Se arriesgan por ti con opinión 15 o más, o con 5 si de verdad te están atacando; tus compañeros siempre.
- *"¿Me das algo de comer?"*, *"¿tienes vendas?"*, *"¿me pasas unas balas?"*: si lo tienen y confían en ti, **te lo pasan a tu inventario**. Comida o cigarros piden poca confianza, balas y herramientas mucha; vendas te las dan aunque no te conozcan si estás sangrando. No regalan cosas a cada rato.
- *"¿Me puedes curar?"*: ver abajo.

**Te curan de verdad**
- Si estás herido y les pides ayuda (o te ven sangrando y les caes bien), **te vendan las heridas**: primero lo que sangra, después mordidas, heridas profundas, cortes y rasguños (hasta 3 por vez).
- Usan **sus vendas, o las tuyas** si ellos no tienen. Desinfectan si hay con qué; un médico, enfermero o doctor de A-Life además saca vidrios.
- **También curan a sus compañeros**: pídele "cura a Marta" y va caminando hasta ella. Si estaba en el suelo, la levanta.
- **Los médicos lo hacen solos**: un médico, enfermero o doctor de A-Life ve a un compañero herido cerca y va a curarlo.
- Mientras cura, sobre su cabeza sale **"Curando a ..."** y hace la **animación de vendar** (brazo, pierna, cuerpo o cabeza, según la herida).
- No curan si te odian, si están peleando o si hay zombies que pueden llegar. Si el herido se aleja o llegan zombies, se interrumpe.
- Si tienes una **mordida**, al curarte la descubren... y reaccionan según quiénes son.

**Lo que haces también cuenta**
- **Regalos:** toma algo en la mano y ofréceselo ("toma, te traje esto"). El objeto pasa a su inventario; si es una venda o medicina y está herido, la usa para curarse.
- **Salvarle la vida:** si matas al zombie que lo está mordiendo, lo recuerda para siempre y te lo agradece en el momento.
- Todo lo que A-Life registra (pelear a su lado, robarle, golpearlo, cumplir un trato) queda en su memoria, así sabe **por qué** te quiere o te odia.

**Grupos**
- Puedes pedirle a un NPC que **le hable de ti a su grupo** ("dile a tus amigos que soy inofensivo"). Si confía en ti, acepta y **todo su grupo te mira mejor**; si no, te dice que primero te lo ganes.
- También puede **advertirles** sobre ti si lo tratas mal.
- Cada miembro **lo recuerda**: si después hablas con otro del grupo, sabe lo que le contaron. Si hay un compañero cerca, se lo dice en voz alta.

**Mundo**
- **Sonido 3D:** la voz baja con la distancia, se ubica a la izquierda o la derecha y suena apagada detrás de paredes.
- **Valor ante las hordas:** un NPC solo contra muchos zombies retrocede; en grupo les hace frente.

**Idioma:** los NPC y los textos del mod siguen el idioma del juego (español si el juego está en español, inglés en cualquier otro caso), o el que elijas en las opciones de sandbox.

Todo se puede ajustar o apagar desde las **opciones de sandbox** al crear la partida.

## Cómo funciona

Lua (el lenguaje de mods de Zomboid) no puede usar el micrófono ni conectarse a internet. Java sí. Con **ZombieBuddy** se exponen funciones Java a Lua, y cada lenguaje hace lo que mejor sabe: Java maneja el audio y la conexión, Lua conoce el juego y a los NPCs.

```mermaid
sequenceDiagram
    actor Jugador
    participant Lua as Lua (juego + A-Life)
    participant Java as Java (ZombieBuddy)
    participant Gemini as Gemini Live API

    Jugador->>Lua: Mantiene K
    Lua->>Lua: Arma las instrucciones del NPC<br/>(personalidad, memoria, situación)
    Lua->>Java: VozGemini_empezarConversacion()
    par Mientras el jugador habla
        Java->>Gemini: Conexión + configuración
        Java->>Gemini: Audio del micrófono en vivo
    end
    Jugador->>Lua: Suelta K
    Lua->>Java: VozGemini_terminarConversacion()
    Java->>Gemini: activityEnd
    Gemini-->>Java: Llamada a decir_en_el_juego
    Java-->>Lua: Lo que dijo el jugador (en frase de chat)
    Lua->>Lua: A-Life decide (reputación, misión, orden...)
    Lua->>Java: Resultado de A-Life
    Java->>Gemini: toolResponse
    Gemini-->>Java: Voz de la respuesta (streaming)
    Note over Java: Reproduce con sonido 3D<br/>mientras llega
    Java-->>Lua: Transcripción
    Lua->>Jugador: Globo de diálogo sobre el NPC
```

## Tecnologías

| Área | Herramienta |
|---|---|
| Lógica principal | Java 25, Gradle |
| Scripting del juego | Lua (Kahlua) |
| Mods Java en Zomboid | [ZombieBuddy](https://github.com/zed-0xff/ZombieBuddy) |
| NPCs | [Project A-Life](https://steamcommunity.com/sharedfiles/filedetails/?id=3803984183) |
| IA de voz | Gemini Live API (WebSocket, audio nativo, function calling) |
| Audio | `javax.sound.sampled` (captura, mezcla estéreo, filtro paso bajo) |
| Red / JSON | `java.net.http.WebSocket`, `org.json` |

## Estructura del proyecto

```
VozGeminiPz/
├── src/main/java/cl/vicrdriguez/vozgemini/
│   ├── Main.java                 # Punto de entrada (lo ejecuta ZombieBuddy al cargar)
│   ├── VozGeminiLua.java         # Funciones globales expuestas a Lua
│   ├── Grabadora.java            # Micrófono en trozos de 100 ms (solo con la tecla apretada)
│   ├── TeclaHablar.java          # Verifica en Java que la tecla de hablar está apretada
│   ├── Log.java                  # Escribe en el log tapando cualquier API key
│   ├── GeminiLive.java           # WebSocket con Gemini: audio en vivo, funciones, errores
│   ├── Reproductor.java          # Voz en estéreo con volumen, paneo y efecto de pared
│   └── Config.java               # Guarda, lee y prueba la API key
├── mod/VozGemini/42/
│   ├── mod.info
│   └── media/
│       ├── sandbox-options.txt   # Opciones del mod en el menú del juego
│       └── lua/
│           ├── client/
│           │   ├── VozGeminiClient.lua         # Teclas, sesión, respuestas, iniciativa
│           │   ├── VozGeminiAcciones.lua       # Pasa lo que dijiste al sistema de A-Life
│           │   ├── VozGeminiConsecuencias.lua  # Reputación, tensión, advertencias, perdón
│           │   ├── VozGeminiReacciones.lua     # Cuándo un NPC te habla por su cuenta
│           │   ├── VozGeminiGrupo.lua          # El NPC le cuenta a su grupo lo que piensa de ti
│           │   ├── VozGeminiHechos.lua         # Regalos, salvarle la vida y lo que anota A-Life
│           │   ├── VozGeminiPuertas.lua        # Hablar a través de una puerta y que te abran
│           │   ├── VozGeminiCurar.lua          # Curarte a ti y a sus compañeros (médicos)
│           │   ├── VozGeminiOrdenes.lua        # Órdenes: quédate, no vayas, yo me encargo, sígueme...
│           │   ├── VozGeminiMisiones.lua       # Misiones en el tablero de tareas de A-Life
│           │   ├── VozGeminiDuelo.lua          # Reaccionan cuando muere alguien de su grupo
│           │   ├── VozGeminiIndicador.lua      # Indicador en pantalla (grabando / pensando)
│           │   ├── VozGeminiConfigUI.lua       # Ventana para pegar la API key
│           │   ├── VozGeminiSituacion.lua      # Qué está pasando alrededor del NPC
│           │   ├── VozGeminiEmocion.lua        # Cómo debe sonar su voz ahora
│           │   ├── VozGeminiPersonalidad.lua   # Rasgos fijos de cada NPC
│           │   ├── VozGeminiVida.lua           # Su grupo, compañeros y actividad
│           │   ├── VozGeminiMemoria.lua        # Conversaciones y hechos importantes
│           │   ├── VozGeminiVoces.lua          # Voz según el personaje
│           │   └── VozGeminiSonido3D.lua       # Distancia, dirección y paredes
│           ├── server/
│           │   └── VozGeminiValor.lua          # Retirarse o pelear según la horda
│           └── shared/
│               ├── VozGeminiOpciones.lua       # Lee las opciones de sandbox
│               ├── VozGeminiTexto.lua          # Textos de pantalla en español e inglés
│               └── Translate/                  # Textos del menú (ES y EN)
├── workshop/                     # Imagen y descripción para el Steam Workshop
└── build.gradle                  # Compila, instala (instalarMod) y prepara el Workshop (prepararWorkshop)
```

## Instalación (jugadores)

**Requisitos:** Project Zomboid **Build 42** (42.21 o superior), un micrófono y una cuenta de Google para la API key (gratis, con límites de uso).

1. Suscríbete a **Project A-Life - Gemini Voice** en el Steam Workshop. Steam te pide suscribirte también a [ZombieBuddy](https://steamcommunity.com/sharedfiles/filedetails/?id=3619862853) y [Project A-Life](https://steamcommunity.com/sharedfiles/filedetails/?id=3803984183).
2. Instala ZombieBuddy con su instalador, **una sola vez** (es lo que permite los mods Java). En Windows es un instalador de un clic; las instrucciones están en su página.
3. Activa **ZombieBuddy**, **Project A-Life** y **Gemini Voice** en el menú de Mods. Al iniciar, ZombieBuddy pregunta si apruebas el addon: acepta.
4. Entra a una partida. Aparece una ventana para pegar tu **API key de Gemini**, con un botón que abre Google AI Studio para crearla. Pégala, presiona **Guardar y probar**, y listo.
5. Acércate a un NPC, **mantén K**, habla y suelta.

La key se guarda en `%USERPROFILE%\Zomboid\VozGemini\config.properties`: fuera del mod (no se borra al actualizar) y fuera del código.

**Si no te escucha:** en Windows, Configuración > Privacidad > Micrófono > "Permitir que las aplicaciones de escritorio accedan al micrófono".

## Opciones

| Opción | Qué hace |
|---|---|
| Idioma de los NPC | Automático (idioma del juego), Español o English |
| Los NPC te hablan por su cuenta | Saludos, advertencias, avisos de zombies y charla sin apretar K |
| Ganas de hablar (%) | Qué tan seguido reaccionan solos (0 = solo urgencias) |
| Charlas entre NPC con voz | Voz para las conversaciones entre NPCs cerca tuyo (usa más cuota) |
| Permitir garabatos | Groserías cuando el personaje lo haría |
| Consecuencias de lo que dices | Reputación, advertencias, sacar el arma, atacar |
| Los NPC miden la horda | Retirarse si están en desventaja |
| Zombies que aguanta cada luchador | Cuántos zombies por NPC antes de retirarse |
| Modo depuración | Escribe en el log las instrucciones completas que recibe Gemini |

La tecla para hablar se cambia en **Opciones > Teclas > Gemini Voice**.

## Compilar (desarrollo)

Necesitas **JDK 25** y Project Zomboid instalado en la ruta por defecto de Steam (si está en otra, cambia las rutas `compileOnly` en `build.gradle`).

```bash
./gradlew instalarMod
```

Compila el `.jar` y copia el mod completo a `%USERPROFILE%\Zomboid\mods\VozGemini\`. Cada `.jar` nuevo hay que aprobarlo otra vez en ZombieBuddy.

**Ojo:** el juego también carga mods desde `Zomboid\Workshop\`. Después de correr `prepararWorkshop` existen dos copias del mod, y el juego puede cargar cualquiera de las dos. Por eso `instalarMod` actualiza ambas. En `console.txt`, la línea `[ZB] added to classpath:` dice de qué carpeta se cargó el jar.

El registro del juego (`%USERPROFILE%\Zomboid\console.txt`) muestra todo lo que hace el mod con el prefijo `[VozGemini]`: cuánto tardó en conectar y en responder, qué decidió A-Life, cambios de reputación, advertencias y reacciones.

## Publicar en el Steam Workshop

```bash
./gradlew prepararWorkshop
```

Arma `%USERPROFILE%\Zomboid\Workshop\VozGemini` con el mod, el `.jar`, la imagen (`workshop/preview.png`) y la descripción (`workshop/workshop.txt`). Después, en el juego: **Workshop > Crear y actualizar ítems > VozGemini > Subir**. La primera subida queda **privada** para probarla; luego, en la página de Steam:

1. **Agregar/quitar ítems requeridos:** ZombieBuddy y Project A-Life.
2. Revisar la descripción y cambiar la visibilidad a **Pública**.

Después de la primera subida, `workshop.txt` guarda el id del ítem; la tarea no lo sobrescribe, así que las actualizaciones siguientes van al mismo ítem.

## Roadmap

- [x] Puente Java y Lua con ZombieBuddy
- [x] Conversación por voz con Gemini Live
- [x] Integración con el chat, la reputación y las misiones de A-Life
- [x] Personalidad, memoria y voz distinta para cada NPC
- [x] Emoción en la voz según la situación
- [x] NPCs que hablan por su cuenta y entre ellos
- [x] Consecuencias: advertencias, armas, hostilidad y perdón
- [x] Lo que le dices a un NPC llega a su grupo
- [x] Regalos y salvarles la vida
- [x] Indicador en pantalla y tecla configurable
- [x] Instrucciones más cortas para gastar menos cuota
- [x] Sonido 3D con paredes
- [x] Audio en vivo para responder más rápido
- [x] Opciones del mod dentro del juego
- [ ] Multijugador
- [x] Configuración de la API key dentro del juego
- [x] Español e inglés
- [ ] Publicación en Steam Workshop

## Seguridad y privacidad

Resumen (detalles en [SECURITY.md](SECURITY.md)):

- **El micrófono solo graba mientras mantienes la tecla de hablar.** Lo verifica Java con el teclado del juego: ningún script puede encenderlo por su cuenta.
- **Solo se conecta a Google Gemini**, siempre cifrado. Nada va al autor ni a terceros.
- **Solo toca un archivo:** `Zomboid/VozGemini/config.properties`.
- **La API key no aparece en los logs** (se tapa sola) y viaja en un encabezado cifrado.
- Con la cuota gratis, Google puede usar lo que envías para mejorar sus productos: **no digas datos personales al micrófono**. Para usar la API de Gemini hay que tener 18 años o más.

## Notas

- Cada jugador usa **su propia API key** y su propia cuota de Gemini. Si se acaba, el juego te lo avisa.
- Pensado para partidas de un jugador.

## Créditos

- [ZombieBuddy](https://github.com/zed-0xff/ZombieBuddy), de Zed: framework que hace posibles los mods Java.
- [Project A-Life](https://steamcommunity.com/sharedfiles/filedetails/?id=3803984183): el mod de NPCs sobre el que funciona este proyecto.
- Google Gemini Live API.
- Project Zomboid, de The Indie Stone.

## Licencia

[MIT](LICENSE)

## Autor

**Vicente Rodríguez Espinoza** · [GitHub](https://github.com/Vicente-Rodriguez)
