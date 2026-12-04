# Architektur

## Pipeline

`shaders/` liegt im Repository-Root. GLSL 330 compatibility wird von Iris auf
Minecraft-/Sodium-Vertexformate transformiert. Dieser Transformationsschritt ist
in den generischen OpenGL-Tests nicht enthalten. Keine Vanilla-Core-Shader,
keine zusätzliche Beleuchtungsmod.

```text
shadow                         -> Tiefenkarte für Sonne/Mond
gbuffers_skybasic               -> prozeduraler Himmel im Szenenbuffer
gbuffers_*                     -> Forward-Licht, Material und Nebel
deferred (Oberwelt, optional)  -> Kopie der opaken Szene für Wasserreflexionen
gbuffers_water                 -> Alpha-Wasser / Glas-Fallback
final                          -> Bloom, Unterwasserabsorption, Tonemapping, sRGB
```

`colortex0` ist lineares RGBA16F. Bei aktiven Landschaftsreflexionen kopiert
`deferred` den opaken Farbstand in `colortex3` (RGBA16F), bevor Iris
transparente Geometrie rendert. Der Wasserpass verwendet dazu die passende
opake Tiefe aus `depthtex1`. Das Performance-Profil überspringt die Kopie.
Bei aktivierter Wasser-Biomglättung kommen zwei RGBA16F-Ziele hinzu:
`colortex1` speichert lineare Wasserfarbe und lineare View-Tiefe, `colortex2` den
diffusen Farbkoeffizienten einschließlich Alpha/Nebel und die Flächenausrichtung.
Alle Geometrieprogramme schreiben dort ungeblendete Metadaten; Nicht-Wasser
setzt sie zurück. Die Buffer werden pro Frame schwarz gelöscht.
Für den Wasser-Farbbuffer ist Straight-Alpha-Blending explizit gesetzt; nur die
Metadaten bleiben ungeblendet. Der generische MRT-Test verwendet dieselben
RGB-/Alpha-Blendfaktoren wie die Packkonfiguration.
Die lineare View-Tiefe kommt direkt von der Wasserfläche, nicht aus einem
eventuell anders beschriebenen Transparenz-Tiefenbuffer. Sie vermeidet zugleich
die unzureichende Half-Float-Präzision einer nichtlinearen Tiefe nahe 1.0.

`depthtex0` und `depthtex1` liefert Iris; letztere enthält die Tiefe ohne
transparente Geometrie. `shadowtex0` wird manuell mit 1/4/9 Samples verglichen.
Iris verwaltet zusätzliche Schattenziele; die einfache Schattenfarbe wird nicht
für farbige Schatten ausgewertet.

## Programme und Dimensionen

`basic`, `textured`, `textured_lit`, `terrain`, `entities`, `block`, `hand`,
`water`, `lightning`, `skybasic`, `skytextured` erhalten `gbuffers_`-Einstiegspunkte;
hinzu kommen `shadow`, `shadow_water` und `final`. Andere Programme folgen den
geprüften Iris-Fallbacks: Cutout zu Terrain, Partikel zu TexturedLit,
Glint/Beacon/SpiderEyes zu Textured. `entityColor` erhält Entity-Overlays.
Nicht-Wasser im Water-Pass bleibt normale Textur-/Alpha-Geometrie.
Transparente Oberflächen werfen keine opaken Schatten.

`scripts/generate_entrypoints.py` pflegt dünne Einstiegspunkte für Oberwelt
(Root), Nether (`world-1`) und End (`world1`). Strukturtests vergleichen alle
Dateien mit dem Generator. Dimensionsdefines entfernen Sonnen-/Mondbeleuchtung
und Schattenabfragen aus Nether/End. Iris aktiviert Schatten anhand benutzter
Sampler. Deaktivierte Schatten besitzen keinen aktiven Schatten-Sampler.

## Module unter shaders/lib

| Modul | Aufgabe |
| --- | --- |
| options, uniforms, math | Optionen, Iris-Daten, sichere Normalisierung, Lichtkurve |
| color | sRGB/Linear, Highlight-Schulter, finale Ausgabe |
| lighting, shadow | Sonne/Mond, Umgebungs-/Blocklicht, begrenztes PCF |
| material | Eigenemission explizit zugeordneter Oberflächen |
| water | Normalenwellen, Fresnel, Sonnenreflex, Kaustik und Tiefen-Alpha |
| water_reflection | Suche sichtbarer Reflexionstreffer in opaker Farbe und Tiefe |
| water_blend | acht weltmaßstäbliche, tiefen-/flächengeführte Farbsamples; nur diffuse Wasserfarbe wird korrigiert |
| glare | gerichteter warmer Lichtschleier bei sichtbarer Sonne |
| sky, clouds | Himmelsverlauf, runde Himmelskörper, acht Mondphasen, 2D-Wolken |
| fog | Wetterdunst und Übergang zur Sichtgrenze |
| vegetation | verankerte Bewegung zugeordneter kleiner Pflanzen |
| wet | Nässeglanz nach Himmelslicht und Flächenausrichtung |
| handlight | kameranahes Licht anhand beider Hände |

Includes beginnen an `shaders/` und verwenden eindeutige Guards. Optionen haben
zentrale Definitionen und diskrete Wertelisten. Numerische Compile-Time-Schalter
entfernen optionale Module. Schleifen sind begrenzt: maximal neun Schatten-
und acht Bloom-Samples. Wasser verwendet zusätzlich zur Oberflächentextur einen
Tiefensample für die Transparenz. Reflexionsstrahlen verwenden maximal 14
Tiefensamples in Balanced und 24 in Quality. Bei bis zu zwei möglichen
Treffern folgen je vier Verfeinerungsschritte und eine abschließende Tiefenprüfung.

## Licht- und Farbverträge

Texturen und Vertexfarben werden gemeinsam nach Linear umgerechnet. Vanilla-AO
bleibt in den Vertexfarben erhalten; `ambientOcclusionLevel` konsumiert Iris.
Lichtkoordinaten werden von den Texelzentren auf Level 0–15 normalisiert. Die
Blocklichtkurve ist bei Null exakt Null und für positive Werte streng steigend.
Die Höhlengrundhelligkeit addiert sich unabhängig davon. Keine Spiellichtlevel
oder Spawnregeln werden verändert.

Material-IDs erkennen gezeichnete Blöcke; die Texturfarbe bestimmt ihre
Eigenemission. Licht auf Nachbarflächen bleibt generisches warmes Vanilla-
Blocklicht. Keine farbige Weltlichtausbreitung, Lichtquellenliste oder
Spawn-Sicherheitsanzeige.

Die Schattenkarte wird nicht radial verzerrt. Normalenversatz, kleiner Tiefenbias,
Iris-Schattenraster und Reichweiten-Fade begrenzen Fehler. Kamerastabilität,
Acne/Peter-Panning und verschiedene Sonnenstände müssen im Spiel abgestimmt
werden; generische Kompilierung belegt diese Bildqualität nicht.

Wasser verwendet den Vertex-Biomtint. Auf Oberseiten kommt ein Türkiston hinzu.
Wellen verformen die Oberflächennormalen. Bei flachem Blickwinkel wächst der
Spiegelanteil. Seitenflächen beziehen ihre Muster aus der animierten
Vanilla-Fließtextur.

Tiefenabhängiges Alpha erhält die Sicht auf den flachen Grund. Animierte
Kaustikmuster folgen seiner Weltposition und verblassen in tiefem oder
verschattetem Wasser. Bei untergetauchter Kamera erfolgt kanalabhängige
Absorption anhand von Tiefe und Spiel-Fogtint. Reflexionstreffer stammen aus
sichtbarer opaker Geometrie oberhalb der Wasserfläche. Bei fehlender Information
und zum Bildrand hin geht die Landschaftsreflexion in eine Himmelsreflexion über.

Die Biomglättung projiziert acht benachbarte Punkte in der jeweiligen Wasser-
ebene in Bildschirmkoordinaten und prüft Wasser-Maske, Orientierung, Tiefe und
Weltdistanz. Der Final-Pass addiert nur die Differenz der geglätteten diffusen
Wasserfarbe, gewichtet mit ihrem zuvor gespeicherten Farbkoeffizienten.
Texturdetail, Schatten, Himmelsreflexe und durchscheinendes Terrain werden nicht
weichgezeichnet. Nicht sichtbare Nachbarn fehlen; am Bildrand verbleibt ein
definierter Fallback auf vorhandene Samples. Dies ist keine Abfrage unsichtbarer
Biomdaten. Die native Minecraft-Biomvermischung kann zusätzlich helfen.

Die Sonnen-Sichtprüfung benutzt fünf Tiefensamples pro Final-Vertex. Der
Fragmentshader zeichnet einen begrenzten warmen Lichtschleier abhängig vom
Blickwinkel. Sonne hinter Terrain, außerhalb des Bilds, bei Regen oder unter
Wasser erzeugt keine entsprechende Blendwirkung; die 2D-Wolken dämpfen sie.
Keine temporale Belichtungsanpassung, Strahlen oder Lens-Flares.

Balanced nutzt 2048er Schatten, 80 Blöcke und vier PCF-Samples. Bloom ist ein kleiner
Sparse-Filter, keine Blur-Pyramide. Ein GPU-Profiling im Spiel liegt nicht vor;
aus dem Kostenbudget werden keine FPS-Versprechen abgeleitet. Wasser-Biomglättung
erhöht Bufferbedarf und Texturzugriffe, jedoch nicht die Anzahl der Vollbildpässe.
Im Performance-Profil ist dieser Pfad entfernt.
