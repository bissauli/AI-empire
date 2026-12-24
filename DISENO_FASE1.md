# Diseño Fase 1 — Sandbox "Hacé tu propia IA"

Borrador. Sin encargos ni clientes: el jugador decide qué IA hacer y con qué. La interfaz va en inglés y español (`data/es.json`); lo que escribe el jugador puede estar en cualquier idioma.

## Objetivo

Crear un modelo con datos propios, verlo aprender, hablarle y querer una PC más grande para hacer uno mejor.

## Loop

1. **New model:** ponerle nombre y elegir tipo.
2. **Data:** crear los ejemplos.
3. **Train:** entrenar y parar cuando se quiera.
4. **Play:** usarlo.
5. **Upgrade:** el hardware agranda lo que se puede crear.

No hay examen obligatorio, plazos ni forma de perder.

## Tipos de modelo

| Tipo | El jugador crea | Lo prueba | Fase |
| --- | --- | --- | --- |
| Texto | Escribe o pega sus frases | Le escribe y el modelo continúa | 1a |
| Visión | Dibuja figuras 5×5 y les pone nombre | Dibuja una y el modelo adivina | 1b |
| Agente | Arma su laberinto: paredes, trampas, meta | Lo mira recorrerlo | 1c |

Parte del código actual sirve de base: hoy los tres usan datos fijos.

**Límite a tener claro:** el de texto predice la siguiente palabra mirando las dos anteriores. Repite y mezcla lo que le escribieron; no conversa como un chatbot.

## Modelo de texto (1a)

- Varios modelos guardados, cada uno con nombre, datos y pesos propios.
- Editor: una frase por línea. Incluye un set de ejemplo para no empezar en blanco.
- **Play:** el jugador escribe un comienzo y ve la continuación y las 3 palabras más probables con su porcentaje.
- Se puede entrenar más, editar los datos y ver cómo cambia.

## Para qué sirve el hardware

| Pieza | Efecto | Valor inicial |
| --- | --- | --- |
| RAM | Cuántas frases y palabras entran | 4 GB: 30 frases, 120 palabras |
| TF (CPU, GPU, servidores) | Velocidad de entrenamiento | PC inicial: 1.3 TF |
| SSD | Cuántos modelos se guardan | 250 GB: 3 modelos |
| Calor y térmica | Entrenar fuerte calienta y puede cortar | Como hoy |

## Dinero

**Decidido (23/12/2026): publicar modelos.** Usuarios simulados pagan por minuto según el puntaje.

**Puntaje**
1. Se descartan las frases parecidas a una anterior (60% o más de palabras en común).
2. Se divide el resto en 5 partes; cada vez se entrena sin una y se prueba con ella.
3. `puntaje = palabras distintas acertadas × porcentaje de acierto`.

**Prototipo** (réplica en Python del modelo, no el código de Godot; hasta 30 frases):

| Datos | Acierto | Palabras | Puntaje |
| --- | --- | --- | --- |
| Honestos, mismo tema y estructuras | 49% | 16 | 7.8 |
| Palabras al azar | 8% | 7 | 0.6 |
| 5 plantillas repetidas | 16% | 1 | 0.2 |
| Las 28 frases actuales del juego (sin relación entre sí) | 5% | 2 | 0.1 |
| Misma frase, una palabra, una plantilla, frase larga variada | 0% | 0 | 0 |

Sin filtro, las trampas sacaban de 74% a 100%.

**Pendiente**
- Frases armadas a propósito, distintas entre sí pero predecibles, no se probaron.
- Pegar texto generado por otra IA puntúa como honesto; se acepta.
- La interfaz tiene que explicar que sirven frases con palabras y estructuras en común, y marcar las descartadas.
- Calibrar cuánto paga cada punto.
- Repetir el prototipo en Godot y medir el tiempo (el puntaje entrena 5 veces).

## Cambios en el código

| Archivo | Cambio |
| --- | --- |
| `sim/ai/text_model.gd` | Datos y vocabulario del jugador; pesos que se redimensionan |
| `sim/game_sim.gd` | Lista de modelos creados, límites por hardware, publicar; `guide()` deja de pedir exámenes |
| `game/terminal.gd` | Lab con lista de modelos, editor de datos y Play |
| `game/save_store.gd` | Guardar varios modelos |
| `tests/test_sim.gd` | Crear, entrenar, límites y guardado |

Las partidas actuales conservan PC, plata e inventario; los modelos fijos viejos se descartan.

## Orden de trabajo

1. Prototipo sin interfaz: entrenar con 30 frases propias, en español, en menos de 90 s con la PC inicial.
2. Crear, editar y guardar modelos.
3. Interfaz: editor y Play.
4. Dinero.
5. Visión y agente.

## Progresión del juego completo (acordada el 23/12/2026)

Cada etapa trae algo nuevo para crear y un problema nuevo. La Fase 1 es solo el garage.

| Etapa | Qué se crea | Problema | Encargos (opcionales) |
| --- | --- | --- | --- |
| Garage, una PC | Texto | Térmica | — |
| Garage lleno | Visión | Calor y luz | — |
| Rack | Agentes | Ruido, red, cableado | Pequeños: universidades y similares |
| Oficina | Modelos combinados | Atender a muchos usuarios | Empresas (propuesta) |
| Data center | Gran modelo final | Energía y refrigeración | Países |

- **Recuerdo de modelos:** un estante con las IA anteriores, que se pueden volver a probar.
- **El garage se conserva** como rincón propio, con la primera PC.
- **Meta final:** un modelo grande que necesita el data center; después, modo libre.
- **Fuera:** ciudad y co-op. Los empleados entraron el 24/12/2026, como compañeras con un rol cada una.

## Fases (bosquejo)

La Fase 1 es el texto en el garage (arriba). Visión y agente pasan de 1b y 1c a las fases 2 y 3.

| Fase | Contenido | Para pasar a la siguiente (propuesta) | Lo técnico nuevo |
| --- | --- | --- | --- |
| 1. Garage | Texto, publicar, mejorar la PC | Un modelo publicado con cierto puntaje | Datos propios, puntaje |
| 2. Garage lleno | Visión, varias PCs, factura de luz | Juntar para el rack | Hoy solo existe una PC (`Rig`) |
| 3. Rack | Agentes, encargos de universidades | 3 encargos cumplidos | El rack ya existe; editor de laberintos |
| 4. Oficina | Combinar modelos, capacidad para usuarios, empresas | Atender cierta cantidad de usuarios | Escenario nuevo |
| 5. Data center | Gran modelo, países, energía y refrigeración | Meta final y modo libre | Escenario nuevo y rendimiento |

## Decisiones del 23/12/2026

| Tema | Decidido |
| --- | --- |
| Duración | Infinita |
| Modelos publicados | Pierden usuarios con el tiempo |
| Sin plata | No podés pagar la luz y hacés un trabajo temporal (a diseñar) |
| Ganancias | Solo mientras se juega |
| Datos | Escritos, comprados y juntados por tus usuarios |
| Entrenamiento | Dura en proporción a la inteligencia que se entrena |
| Más adelante | Modelos de audio o imagen |
| Tono | Realista con un toque de humor |
| Historia | Ninguna: sos alguien que quiere hacer su IA |
| IA con comportamientos raros | Interesante para etapas avanzadas |
| Rivales | Sí |
| Armado | Pieza por pieza siempre; quizá automatizable después |
| Roturas | Por mal uso, exceso de electricidad, imprevistos y desgaste |
| Cables | A mano |
| Encargo fallido | Se pierde reputación y hay multa |
| Países | Traen decisiones morales |
| Público | Para nosotros; después amigos y quizá competir |
| Plataforma | PC |
| Equipo | Dos personas, sin fecha límite |
| Pieza rota | Se vende por muy poco en una web tipo eBay, o se tira |
| PC con falla | Deja de trabajar mientras tanto; no se pierde el modelo |
| Rivales | Ranking, te quitan usuarios, y pueden copiarte o sabotearte |
| Aceptar algo turbio | Más plata y menos reputación, cierra otros encargos y cambia a tu IA |
| Origen de lo raro | Tus datos y eventos preparados |
| IA que habla sola | Sí, cuando tiene inteligencia suficiente |
| Comienzo | Piezas sobre la mesa para armar |
| Primera IA | Frases propias desde cero; la compu sugiere un tema y un ejemplo (`my dog likes to ...`), solo la primera vez |

## Inteligencia y rarezas (23/12/2026)

- Cada IA muestra **puntaje, nivel y cualidades**. Las cualidades dan bonus al puntaje.
- Ejemplo: `TextAI — Puntaje 18`. Solo predice texto: nivel bajo, sin cualidades, sin bonus.
- **Rarezas:** en medio de una respuesta aparece una frase ajena, marcada en rojo: "Los gatos son seres muy lindos — *no quiero hacer esto...* — y tienen 4 patas y 2 orejas".

### Más decisiones

| Tema | Decidido |
| --- | --- |
| Cualidades | Se consiguen entrenando con ciertos datos, comprando hardware y otras vías combinadas |
| Puntaje | Sin techo |
| Nivel | Qué tan buena es la IA en general: puntaje, bonus y características |
| Paquetes de datos | Los baratos traen basura; los caros no |
| Datos de usuarios | Entran solos |
| Ante una rareza | Corregirla o dejarla crecer |
| Consecuencia | Ambiente, puede desembocar en un gran evento; quizá perder usuarios |
| Rivales | 3 con nombre y personalidad, más muchos genéricos |
| Sabotaje | Defensa comprando seguridad y con minijuego; también podés sabotear |
| Aviso de rotura | Ruido, humo y luces, más un panel en la compu |
| Automatizable | Armado, cables y reparaciones |
| Estilo visual | Como el actual |
| Música | Tranquila |
| Nombre | AI Empire |
| Reparto de trabajo | Los dos hacen de todo, en ramas distintas |

- **Modelos:** mezcla. Reales en las primeras etapas y en parte simulados en las altas.
- **Primera cualidad:** memoria (recuerda lo que se le dijo antes).

## Compañeras (24/12/2026)

Lo que está hecho en el juego. Las reglas están en `sim/mascot.gd`, `sim/crew.gd` y `sim/upkeep.gd`.

**Loop:** armar la PC → enseñar y entrenar → publicar → cobrar → mejorar o contratar. Cada elección cuesta algo:

| Elección | A favor | En contra |
| --- | --- | --- |
| Eco / Normal / Turbo | 60% / 100% / 135% de velocidad | Turbo consume y calienta más, y desgasta el triple |
| Cuidadoso / Normal / Audaz | Audaz aprende el doble de rápido | Sus usuarios se van antes; con Cuidadoso se quedan más |
| Alquilar la PC | Plata segura | No entrena mientras tanto |
| Abrir el portón | Enfría | Entra polvo |
| Gabinete | 65% menos de polvo y 6 ventiladores más | Precio; una placa muy gruesa no entra en la segunda ranura |

**Blubi** sigue el mejor puntaje del jugador:

| Etapa | Puntaje | Qué hace |
| --- | --- | --- |
| Novata | 0 | Dice cosas simples, a veces piensa en voz alta, tira cosas al piso, aprieta botones |
| Aprendiz | 3 | Señala el problema correcto; todavía deja cosas en el piso |
| Ayudante | 8 | Da números, no molesta más, recoge el piso y los usuarios se van 10% más lento |
| Genia | 13 | Además reinicia el router y el disyuntor, y los usuarios se van 20% más lento |

Con E (o un clic en ella) se le pide consejo o se le da un trabajo. Ocupada no hace líos ni atiende usuarios:

| Trabajo | Efecto por etapa |
| --- | --- |
| Acompañar | Lo de la tabla de arriba |
| Tablet, en su camita | $2 / 3 / 5 / 8 por minuto; necesita internet, no la PC |
| Limpiar | 4 / 5 / 7 / 9% de polvo menos por minuto; una cosa del piso cada 40 / 30 / 22 / 15 s |
| Vigilar (desde Aprendiz) | Recupera internet o el disyuntor en 22 / 15 / 9 s |

Con B se va a dormir. Nada de lo que hace borra progreso.

**Sin dinero** no se pierde la partida: el equipo para y la PC va a la mitad hasta juntar plata. Alquilarla es la salida, y reemplaza al "trabajo temporal".

## Falta planificar

1. Economía: precios, pago por punto y ritmo de cada etapa.
2. Puntaje de visión y agentes.
3. ~~El trabajo temporal.~~ Resuelto con el alquiler de la PC.
4. Primeros 10 minutos y pantallas de la compu.
5. Rivales y ranking.
6. Si el jugador le pone nombre, personalidad o avatar a su IA.
7. Arte y sonido de oficina y data center; licencia de los sonidos actuales.

## Se considera lista si

- En 5 minutos el jugador tiene un modelo propio que completa frases suyas.
- Cambiar los datos cambia visiblemente lo que dice.
- Al llenar la memoria, se entiende qué pieza comprar.
