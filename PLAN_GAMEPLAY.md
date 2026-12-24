# Plan de mecánicas — AI Empire (borrador)

**Estado al 24/12/2026.** Hechos: luz (Fase 1, punto 3), entrenamiento con opciones (punto 2, como ritmo y cuidado), y desgaste, polvo y pasta térmica (Fase 2, punto 4). El modo Turbo cubre parte del overclock (punto 6). Descartados: encargos en el garage, porque el juego es un sandbox.

## Por qué hoy no se siente como un juego

| Lo que pasa hoy | Dónde | Consecuencia |
| --- | --- | --- |
| El armado va guiado paso a paso | `GameSim.guide()` | Se sigue el marcador, no se piensa |
| Entrenar es apretar un botón y esperar | `GameSim.tick()` | Ninguna decisión |
| La barra avisa cuándo el examen sale perfecto | `practice_score()` | El examen no tiene riesgo |
| Cada nota paga para siempre | `income_per_minute()` | La mejor estrategia es esperar |
| Nada se rompe ni caduca | — | No hay presión ni mantenimiento |

## Comparación (consultado el 23/12/2026)

| Juego | De dónde sale el gameplay | Qué tomar | Qué no copiar |
| --- | --- | --- | --- |
| [PC Building Simulator 2](https://store.epicgames.com/p/pc-building-simulator-2) | Encargos de clientes en tu taller: reparar y mejorar PCs, subir de nivel | Trabajos con objetivo y presupuesto; diagnosticar fallas | Profundidad de catálogo (1200+ piezas): no se puede igualar |
| [Streamer Life Simulator 2](https://store.steampowered.com/app/2890830/Streamer_Life_Simulator_2/) | Empezar pobre, crecer en seguidores, necesidades del personaje, atajos ilegales | Número público que sube o baja; tentaciones con riesgo (bots, trampas) | Hambre y sueño: no aportan al tema IA |
| [AI Startup Simulator](https://store.steampowered.com/app/5178270/AI_Startup_Simulator/) (salió el 4/12/2026) | Atender clientes a mano, juntar datos, entrenar y delegar; armar servidores; co-op | Hacer el trabajo a mano primero para generar datos | Tienda, ciudad, auto, co-op: es su terreno |

**AI Startup Simulator es competencia directa**: primera persona, armado de hardware, entrenamiento y trabajos para clientes. Los encargos de la Fase 1, solos, no nos diferencian.

### Diferencial propuesto: la IA aprende de verdad

Los tres modelos del juego entrenan con pesos reales (`sim/ai/`). La ficha de AI Startup Simulator describe elegir datos, configurar y asignar GPUs, pero no dice que los modelos sean reales. El juego debería tratar de **criar el modelo**, no de administrar el negocio:

- **Curar datos a mano.** Etiquetar y descartar ejemplos; los datos malos hacen que el modelo falle de forma visible.
- **Sobreajuste.** Entrenar de más con pocos datos aprueba la práctica y falla con el cliente.
- **Probarlo vos.** Escribirle una frase, dibujarle una figura o diseñarle un laberinto antes de entregar.
- **Ranking público.** Modelos rivales que mejoran con el tiempo; publicar antes o seguir entrenando.

Con esto, "curar datos" y "sobreajuste" entran en la Fase 1 junto a las perillas de entrenamiento.

## AI Startup Simulator a fondo (consultado el 23/12/2026)

Fuentes: [reseñas](https://steamcommunity.com/app/5178270/reviews/) (unas 50 cargadas, ordenadas por utilidad), [foros](https://steamcommunity.com/app/5178270/discussions/) y [parches](https://store.steampowered.com/news/app/5178270). No se jugó.

**Lo que engancha, según las reseñas**
- Hambre de hardware: siempre falta una placa, VRAM o electricidad (hay quien dice haber instalado 364 GPUs).
- Mejorar tus propios modelos y juntar datos.
- Árbol de investigación y ver el siguiente local o data center antes de poder pagarlo.
- Un desarrollador que parchea casi a diario (2.2.5 en tres semanas).

**Quejas que se repiten**
- Tutorial casi inexistente; requisitos que no se ven (p. ej. qué tamaño de modelo pide cada plan).
- Demasiadas ventanas, sitios y sistemas; se agregan funciones antes de pulir.
- Entrenamiento opaco: un jugador hizo una herramienta externa para calcular los ajustes.
- Caídas de FPS al crecer, partidas que no cargan, coop y robot ayudante con fallas.

**Corrección a la sección anterior:** su entrenamiento ya incluye sobreajuste, convergencia y riesgo de fallo ([guía fijada en el foro](https://steamcommunity.com/sharedfiles/filedetails/?id=3856301152)). Eso no nos diferencia por sí solo. La diferencia posible es que allí se ajustan controles deslizantes y números, y acá se puede **ver y probar** lo que el modelo aprendió.

**Reglas para nuestro juego**
1. Todo requisito se muestra donde se toma la decisión.
2. Una sola pantalla de laboratorio y una de tienda; un objetivo visible a la vez.
3. Pocos sistemas y profundos, sin tienda, ciudad ni coop. **Cambio del 24/12/2026:** sí hay compañeras con roles y una mascota (ver `DISENO_FASE1.md`); todo lo que hacen se puede hacer a mano.
4. Cada fallo del modelo se ve con un ejemplo concreto, no con un porcentaje.
5. Partidas cortas y rendimiento estable en web.

## Loop propuesto

Elegir un encargo → armar o ajustar la PC para cumplirlo → entrenar tomando decisiones → entregar antes del plazo → cobrar y mejorar.

## Fase 1 — Que haya decisiones (mínimo jugable)

1. **Encargos.** Un tablón en la compu con 3 ofertas: modelo, nota mínima, plazo y pago. Reemplazan el ingreso pasivo de los modelos; el alquiler de servidores se mantiene.
2. **Entrenamiento con perillas.** Velocidad de aprendizaje (rápido e inestable o lento y seguro) y cantidad de datos (más calidad, más tiempo). La barra de práctica pasa a ser una estimación con margen de error.
3. **Luz y alquiler.** Se cobra cada cierto tiempo según `circuit_load()`. Sin plata, cortan la luz. Una PC grande encendida sin encargo pierde dinero.

Criterio de éxito: en 10 minutos el jugador eligió al menos 3 veces entre opciones con costo, y puede perder.

## Fase 2 — Que el hardware importe

4. **Calor con consecuencias.** La temperatura alta sostenida desgasta piezas. Polvo que se limpia a mano y pasta térmica que se cambia.
5. **Mercado de usados.** Piezas baratas con estado desconocido; se prueban en el banco y pueden fallar.
6. **Overclock.** Más TF a cambio de calor, consumo y desgaste.

## Fase 3 — Imperio

7. **Reputación.** Cumplir encargos desbloquea clientes mejores; fallarlos los cierra.
8. **Cableado y red del rack.** El punto pendiente del Roadmap: el orden de puertos y el switch limitan el rendimiento.
9. **Meta final.** Un contrato grande que exige rack completo, refrigeración y el modelo 3 en S.

## Orden y alcance

- Empezar por 1 y 3: son reglas en `sim/` más una pestaña en `game/terminal.gd`, sin modelos 3D nuevos.
- El 2 toca `sim/ai/` y conviene hacerlo después de probar los encargos.
- Cada regla nueva entra en `sim/` con su prueba en `tests/test_sim.gd`, y el guardado necesita subir `SAVE_VERSION` o dar valores por defecto.

## Decisiones tuyas

- ¿Tono: relajado (sin game over) o de presión (quiebra posible)?
- ¿Cuánto dura una partida: una sesión de jam (20-40 min) o varias horas?
