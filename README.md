# Pauls Raketenwerft

Ein 3D-Raketenspiel für Kinder (Godot 4.7): Rakete bauen, in den Orbit fliegen, die ISS besuchen,
sie Stück für Stück selbst bauen, sie sicher zum Punkt Nemo bringen und einmal um den Mond und zurück.
Mira von der Bodenstation erklärt dabei Raketenwissenschaft – auf Deutsch oder Englisch.

## Missionen

1. 🚀 **Erster Flug** – Rakete bauen, ins Weltall und mit dem Fallschirm zurück
2. 🌍 **Rund um die Erde** – so schnell zur Seite fliegen, dass man nicht mehr runterfällt
3. 🔥 **Sicher nach Hause** – bremsen, glühen, Fallschirm, Platsch
4. 🛰️ **Besuch bei der ISS** – die Raumstation einholen und andocken
5. 🏗️ **Wir bauen die ISS** – fünf Teile wie beim echten Aufbau 1998–2000: Sarja (fliegt allein in den Orbit),
   Unity, Swesda, die großen Solarflügel und zum Schluss die erste Mannschaft. Jedes Teil ist schwerer als die
   Kapsel (dafür gibt es die ISS-Rakete), die Station wächst sichtbar mit, der Fortschritt wird pro Teil gespeichert
6. 🌊 **Die ISS kommt heim** – die alte ISS genau zum Punkt Nemo bremsen
7. 🎯 **SpaceX-Modus** – die erste Stufe wieder landen wie bei der Falcon 9: MECO rechtzeitig (Reserve-Treibstoff
   fürs Landen), Stufentrennung, Wende mit Kaltgasdüsen, Gitterflossen, Bremszündung gegen die Hitze, Landezündung
   und Landebeine. Teil 1 mit Rückflug-Zündung zur Landezone neben dem Startplatz, Teil 2 auf dem Drohnenschiff im Meer.
   Gestartet wird dafür vom Startplatz an der Küste (wie in Cape Canaveral)
8. 🌙 **Um den Mond herum** – zum Mond und mit der freien Rückkehr wieder heim. Beim Mond läuft die Zeit langsamer:
   Krater, die Rückseite, Funkstille hinter dem Mond, der Erdaufgang wie bei Apollo 8 – und Fotos per Tippen aufs Bild
9. 🌕 **Mondlandung** – wie Apollo 11, in drei Teilen: (1) mit der Mondlande-Rakete zum Mond fliegen und dort bremsen,
   bis der Mond einen einfängt, (2) mit der Mondfähre „Adler“ landen (Motor halten = bremsen, der Computer hält sie gerade),
   aussteigen, hüpfen, Fahne aufstellen, Fußspuren, die Erde am schwarzen Himmel, (3) vom Mond starten (die Unterstufe
   bleibt stehen), am Mutterschiff andocken, heimfliegen, Fallschirm, Platsch. Der Bordcomputer kann alles allein fliegen
10. ✨ **Freies Fliegen** – bauen und fliegen, was man will

## Selbst bauen

- Spiel am Mac starten: `Godot --path .`
- iPhone/iPad (angesteckt): `tools/build_ios.sh device`
- iOS-Simulator: `tools/build_ios.sh sim` (braucht eine selbst gebaute arm64-Simulator-Bibliothek, siehe `tools/godot-ios-simulator-metal.patch`)
- TestFlight: `BUILD=<nummer> UPLOAD=1 tools/build_ios.sh testflight`

Automatisch: Jeder Push auf `main` baut die App auf GitHub Actions und lädt sie zu TestFlight hoch
(`.github/workflows/testflight.yml`, Secrets `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`).

## Tests

- `Godot --path . -- --autotest=orbit --speed=6` – Testpilot fliegt eine Mission (`hop`, `orbit`, `moon`, …)
- `Godot --path . -- --autotest=moon --computer` – nur der Bordcomputer fliegt
- `Godot --path . -- --autotest=issbau --speed=6` – alle fünf Teile der ISS nacheinander (`--part=3` ab Teil 3, `--only` nur ein Teil)
- `Godot --path . -- --autotest=landung --speed=6` – alle drei Teile der Mondlandung (`--part=2` ab Teil 2, `--only` nur ein Teil, `--computer` nur der Bordcomputer)
- `Godot --path . -- --autotest=spacex --part=1 --speed=6` – SpaceX-Modus (`--part=2`: Drohnenschiff, `--computer`: nur der
  Bordcomputer, `--sxfail=late|noentry|noland`: absichtlich falsch fliegen)
- `Godot --path . -- --touchtest` – Wischen und Tippen im Baukasten

## Herkunft

Code, 3D-Modelle (Blender-Skripte `tools/make_models.py` und `tools/make_lander.py`) und Geräusche (`tools/make_sfx.py`) sind selbst erzeugt.
Miras Stimme ist eine KI-Stimme (Qwen3-TTS, per Beschreibung entworfen). Schriften: Baloo 2 und eine
Teilmenge von Noto Color Emoji, beide SIL Open Font License (`fonts/`).
