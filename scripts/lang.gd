extends RefCounted
## Sprache: Deutsch ("de") oder Englisch ("en").
## Alle Texte im Code bleiben deutsch; t("deutscher Text") liefert auf Englisch die Übersetzung aus EN.
## Fehlt eine Übersetzung, bleibt der deutsche Text stehen (und wird einmal im Log gemeldet).
## Gespeichert in user://settings.cfg, Abschnitt "ui", Schlüssel "lang".
## Für Tests: Godot --path . -- --lang=en   (überschreibt die Einstellung, ohne sie zu speichern)

const SETTINGS := "user://settings.cfg"
const MT := preload("res://scripts/mond_text.gd")

static var lang := ""
static var _missing := {}

static func _ensure() -> void:
	if lang != "":
		return
	lang = "de" if OS.get_locale_language() == "de" else "en"
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		lang = String(cfg.get_value("ui", "lang", lang))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			lang = a.substr(7)
	if lang != "de" and lang != "en":
		lang = "en"

static func current() -> String:
	_ensure()
	return lang

static func en() -> bool:
	_ensure()
	return lang == "en"

## Sprache setzen und speichern (andere Abschnitte der Datei, z. B. "audio", bleiben erhalten).
static func set_lang(l: String) -> void:
	lang = l
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("ui", "lang", l)
	cfg.save(SETTINGS)

static func toggle() -> void:
	set_lang("de" if en() else "en")

## Übersetzen: deutscher Text rein, Text in der eingestellten Sprache raus.
static func t(de: String) -> String:
	if not en() or de == "":
		return de
	if EN.has(de):
		return EN[de]
	if MT.EN.has(de):   # Texte der Mondlandung
		return MT.EN[de]
	if not _missing.has(de) and de.to_lower() != de.to_upper():   # nur Texte mit Buchstaben melden
		_missing[de] = true
		print("LANG fehlt: ", de)
	return de

## Zahl mit Tausenderpunkt (de: 5.700) bzw. Tausenderkomma (en: 5,700).
static func thousands_sep() -> String:
	return "," if en() else "."

## Kommazahl mit einer Stelle (de: 2,6 / en: 2.6).
static func dec1(x: float) -> String:
	var s := "%.1f" % x
	return s if en() else s.replace(".", ",")

## Englische Texte, Schlüssel = deutscher Text genau wie im Code.
const EN := {
	# --- Titel ---
	"Pauls Raketenwerft": "Paul's Rocket Workshop",
	"Bau deine Rakete, flieg in den Orbit, besuch die ISS – und bring sie sicher nach Hause!": "Build your rocket, fly into orbit, visit the ISS – and bring it safely home!",
	"🔊 Ton": "🔊 Sound",
	"🔊 Ton an": "🔊 Sound on",
	"🔇 Ton aus": "🔇 Sound off",
	"📒 Wissen": "📒 Facts",
	# --- Missionen ---
	"Erster Flug": "First Flight",
	"Bau eine Rakete und flieg ins Weltall – und mit dem Fallschirm zurück.": "Build a rocket and fly into space – and back down by parachute.",
	"Rund um die Erde": "Around the Earth",
	"Flieg so schnell zur Seite, dass du nicht mehr runterfällst!": "Fly sideways so fast that you don't fall down anymore!",
	"Sicher nach Hause": "Safely Home",
	"Bremsen, glühen, Fallschirm – und Platsch ins Meer.": "Brake, glow, parachute – and splash into the sea.",
	"Besuch bei der ISS": "Visiting the ISS",
	"Hol die Raumstation ein und dock an.": "Catch up with the space station and dock.",
	"Die ISS kommt heim": "The ISS Comes Home",
	"Bremse die alte ISS genau zum Punkt Nemo.": "Steer the old ISS down right to Point Nemo.",
	"Um den Mond herum": "Around the Moon",
	"Die große Reise: zum Mond und wieder zurück!": "The big journey: to the Moon and back again!",
	"Freies Fliegen": "Free Flight",
	"Bau, was du willst, und flieg, wohin du willst.": "Build what you want, and fly where you want.",
	# --- Wissen ---
	"Die Erde zieht alles zu sich hin. Das heißt Schwerkraft.": "The Earth pulls everything toward it. That's called gravity.",
	"Ab 100 km Höhe beginnt der Weltraum.": "Space begins 100 km up.",
	"Oben ist der Himmel schwarz, weil dort keine Luft das Sonnenlicht verteilt.": "Up there the sky is black, because there's no air to spread the sunlight around.",
	"Ein Fallschirm bremst, weil er ganz viel Luft fängt.": "A parachute slows you down because it catches lots of air.",
	"Orbit heißt: Man fällt die ganze Zeit – aber so schnell zur Seite, dass man immer an der Erde vorbeifällt.": "Orbit means: you're falling all the time – but so fast sideways that you keep falling past the Earth.",
	"Dafür braucht man 28.000 km/h – 100-mal so schnell wie ein Auto.": "For that you need 28,000 km/h – 100 times as fast as a car.",
	"Raketen fliegen erst hoch und kippen dann zur Seite.": "Rockets first fly up and then tip over to the side.",
	"Leere Stufen wirft man ab, dann ist die Rakete leichter.": "Empty stages get dropped, so the rocket is lighter.",
	"Am Hochpunkt Gas geben hebt die andere Seite der Bahn an.": "Giving gas at the high point lifts the other side of the path.",
	"Um runterzukommen, bremst man gegen die Flugrichtung.": "To come down, you brake against the direction you're flying.",
	"Beim Eintauchen in die Luft wird es über 1500 Grad heiß – die Luft glüht!": "Diving into the air gets hotter than 1,500 degrees – the air glows!",
	"Der Hitzeschild schützt die Astronauten.": "The heat shield protects the astronauts.",
	"Dann bremsen Fallschirme, und ein Schiff holt die Kapsel aus dem Meer.": "Then parachutes slow it down, and a ship picks the capsule up out of the sea.",
	"Die ISS ist so groß wie ein Fußballfeld und fliegt 400 km hoch.": "The ISS is as big as a football field and flies 400 km high.",
	"Seit dem Jahr 2000 wohnen dort immer Astronauten.": "Astronauts have lived there all the time since the year 2000.",
	"Komischer Trick: Wer tiefer fliegt, ist schneller und holt auf.": "Funny trick: whoever flies lower is faster and catches up.",
	"Beim Andocken fliegt man ganz langsam – nur ein paar Zentimeter pro Sekunde.": "When docking, you fly very slowly – just a few centimeters per second.",
	"Die ISS wird um 2030 von einem Bremsschiff nach unten geschoben.": "Around 2030, a braking ship will push the ISS down.",
	"Sie fällt in den Pazifik beim Punkt Nemo – dem Ort, der am weitesten von allen Menschen entfernt ist.": "It will fall into the Pacific at Point Nemo – the place farthest away from all people.",
	"Dort liegen schon viele alte Raumschiffe – ein Raumschiff-Friedhof.": "Lots of old spacecraft already lie there – a spaceship graveyard.",
	"Die meisten Teile verglühen in der Luft wie Sternschnuppen.": "Most of the pieces burn up in the air like shooting stars.",
	"Der echte Mond ist 384.000 km weit weg. Die Apollo-Astronauten brauchten 3 Tage dorthin.": "The real Moon is 384,000 km away. The Apollo astronauts needed 3 days to get there.",
	"Mit dem richtigen Schwung zieht der Mond die Rakete herum und schickt sie zurück: die freie Rückkehr.": "With just the right swing, the Moon pulls the rocket around and sends it back: the free return.",
	"Vom Mond aus sieht die Erde ganz klein und blau aus.": "From the Moon, the Earth looks very small and blue.",
	"Zurück kommt man sehr schnell an – darum glüht der Hitzeschild besonders stark.": "Coming back, you arrive very fast – that's why the heat shield glows extra hot.",
	"Du kannst alles ausprobieren: Orbit, ISS, Mond!": "You can try everything: orbit, ISS, Moon!",
	"Knopf Computer: Der Bordcomputer fliegt dich in den Orbit.": "Computer button: the flight computer flies you into orbit.",
	"Tipp auf die Karte für die große Ansicht.": "Tap the map for the big view.",
	"📒 Raumfahrt-Wissen": "📒 Space Facts",
	"%s %s: noch nicht geschafft": "%s %s: not done yet",
	# --- Werft ---
	"🔧 Baukasten": "🔧 Build Kit",
	"Hüpfer": "Hopper",
	"Orbit-Rakete": "Orbit Rocket",
	"Mond-Rakete": "Moon Rocket",
	"⟵ Zurück": "⟵ Back",
	"Zum Startplatz 🚀": "To the Launch Pad 🚀",
	"Trotzdem starten 🚀": "Launch Anyway 🚀",
	"Rakete": "Rocket",
	"Anzahl Stufen": "Stages",
	"Stufe %d": "Stage %d",
	" (unten)": " (bottom)",
	"⛽ Tanks": "⛽ Tanks",
	"🔥 Motor": "🔥 Engine",
	"🚀 Booster": "🚀 Boosters",
	"🔺 Flossen": "🔺 Fins",
	"Aussehen": "Looks",
	"🎨 Farbe": "🎨 Color",
	"%d Stück": "%d",
	"keine": "none",
	"ja": "yes",
	"nein": "no",
	"Klein": "Small",
	"Groß": "Big",
	"Weltraum": "Space",
	"Rot": "Red",
	"Blau": "Blue",
	"Grün": "Green",
	"Gelb": "Yellow",
	"Lila": "Purple",
	"Schwarz": "Black",
	"📊 Was kann sie?": "📊 What can it do?",
	"💪 Abheben: stark": "💪 Liftoff: strong",
	"💪 Abheben: knapp": "💪 Liftoff: just barely",
	"💪 Abheben: zu schwer": "💪 Liftoff: too heavy",
	"🛣️ Reichweite": "🛣️ Range",
	"Gewicht: %s t · Höhe: %d m": "Weight: %s t · Height: %d m",
	"❌ Zu schwer – sie hebt nicht ab! Nimm einen großen Motor oder Booster.": "❌ Too heavy – it won't lift off! Take a big engine or boosters.",
	"⚠️ Reicht noch nicht %s. Mehr Tanks oder eine zweite Stufe!": "⚠️ Can't make it %s yet. More tanks or a second stage!",
	"bis in den Weltraum": "to space",
	"für den Orbit": "to orbit",
	"bis zum Mond": "to the Moon",
	"✅ Super! Die schafft %s.": "✅ Super! It can make it %s.",
	"den Weltraum": "to space",
	"den Orbit": "to orbit",
	"den Mond": "to the Moon",
	"✅ Fertig zum Start!": "✅ Ready for launch!",
	# --- Cockpit ---
	"Höhe  %s km\nTempo  %s km/h": "Altitude  %s km\nSpeed  %s km/h",
	"▲ Hochpunkt  %s": "▲ High point  %s",
	"▼ Tiefpunkt  %s": "▼ Low point  %s",
	"im Boden": "underground",
	"Fliegt weg von der Erde!": "Flying away from Earth!",
	"G-Kraft  %s g  (max %s)": "G-force  %s g  (max %s)",
	"Bis zum Mond  %d %%": "To the Moon  %d %%",
	"— 🔬 Raketen-Daten —": "— 🔬 Rocket Data —",
	"Schub  %d kN": "Thrust  %d kN",
	"Gewicht  %s t": "Weight  %s t",
	"Schub ÷ Gewicht  %s": "Thrust ÷ Weight  %s",
	"Reichweite übrig  %d m/s": "Range left  %d m/s",
	"Luftdruck (Q)  %s kPa": "Air pressure (Q)  %s kPa",
	"🧑‍🚀 Kapsel": "🧑‍🚀 Capsule",
	"🛰 Bremsschiff": "🛰 Braking ship",
	"⏩ Zeitraffer ×%d": "⏩ Fast-forward ×%d",
	"🗺 Karte": "🗺 Map",
	"Mond": "Moon",
	"Mond dann": "Moon later",
	"KLACK!": "CLUNK!",
	"START!": "LIFTOFF!",
	"Seite": "Side",
	"Schräg": "Angled",
	"Weit": "Far",
	"Ganz weit": "Very far",
	# Touch-Knöpfe
	"Zurück": "Back",
	"Vor": "Forward",
	"MOTOR": "ENGINE",
	"Stufe ab": "Stage",
	"Kamera": "Camera",
	"Computer": "Computer",
	"🔬 Wissen": "🔬 Science",
	# --- Ziele und Tasten-Hinweise ---
	"Motor = Countdown ⏱": "Engine = countdown ⏱",
	"Drück den Motor-Knopf zum Starten": "Press the engine button to launch",
	"Countdown …": "Countdown …",
	"Motor halten 🔥": "Hold engine 🔥",
	"Flieg zum goldenen Stern, bis der Hochpunkt 400 km erreicht": "Fly toward the golden star until the high point reaches 400 km",
	"▶ kippen": "▶ tilt",
	"◀ kippen": "◀ tilt",
	"Motor 🔥": "Engine 🔥",
	"Computer fliegt": "Computer is flying",
	"Warte bis ganz oben (Zeitraffer ⏩)": "Wait until the very top (fast-forward ⏩)",
	"⏩ halten": "⏩ hold",
	"Karte": "Map",
	"Gas geben, bis der Tiefpunkt aus der Luft raus ist": "Give gas until the low point is out of the air",
	"Bumm! Nochmal probieren": "Boom! Try again",
	"Flieg in den Weltraum – über 100 km hoch!": "Fly into space – higher than 100 km!",
	"Jetzt sicher landen!": "Now land safely!",
	"Du bist im Orbit! 🎉": "You're in orbit! 🎉",
	"⏩ Zeitraffer": "⏩ Fast-forward",
	"Dreh die Rakete nach hinten": "Turn the rocket around backwards",
	"Zurück ⤺": "Back ⤺",
	"Bremsen, bis die Linie in die Luft taucht": "Brake until the line dips into the air",
	"Motor = bremsen 🔥": "Engine = brake 🔥",
	"Nach Hause fallen …": "Falling home …",
	"Hol die ISS ein!": "Catch up with the ISS!",
	"Ein kleines bisschen bremsen": "Brake just a tiny bit",
	"Warten und aufholen (⏩ Zeitraffer)": "Wait and catch up (⏩ fast-forward)",
	"Andocken am gelben Ring": "Dock at the yellow ring",
	"◀ ▶ ▲ ▼ zielen": "◀ ▶ ▲ ▼ aim",
	"Motor = langsam vor": "Engine = slowly forward",
	"Die alte ISS": "The old ISS",
	"⏩ halten: Die Station sinkt langsam": "⏩ hold: the station slowly sinks",
	"Das Bremsschiff kommt": "The braking ship is coming",
	"Bring das rote Kreuz ins gelbe Ziel": "Get the red cross into the yellow target",
	"Vor = bisschen Gas": "Forward = a little gas",
	"Die Station fällt …": "The station is falling …",
	"Warten, bis du beim grünen Pfeil bist": "Wait until you reach the green arrow",
	"Gas geben – der Bordcomputer sagt, wann es reicht": "Give gas – the flight computer says when it's enough",
	"Beim Mond! 🌙": "At the Moon! 🌙",
	"Auf dem Weg zum Mond (⏩ Zeitraffer)": "On the way to the Moon (⏩ fast-forward)",
	"Nachsteuern, bis die Linie die Erde trifft": "Steer until the line hits the Earth",
	"Heimflug zur Erde (⏩ Zeitraffer)": "Flying home to Earth (⏩ fast-forward)",
	"Abstand ISS  %d km": "Distance to ISS  %d km",
	"🎯 Punkt Nemo": "🎯 Point Nemo",
	"hier bremsen": "brake here",
	"Start zum Mond": "Moon launch",
	# --- Ergebnis ---
	"Du warst im Weltraum!": "You were in space!",
	"Fast! Noch höher fliegen": "Almost! Fly even higher",
	"Du bist im Orbit!": "You're in orbit!",
	"Zurück auf der Erde – noch mehr Tempo zur Seite!": "Back on Earth – more speed sideways!",
	"Sicher gelandet!": "Landed safely!",
	"Angedockt an der ISS!": "Docked with the ISS!",
	"Die ISS ist beim Punkt Nemo!": "The ISS is at Point Nemo!",
	"Im Meer – aber nicht ganz beim Punkt Nemo": "In the sea – but not quite at Point Nemo",
	"Teile sind auf Land gefallen": "Pieces fell on land",
	"Einmal Mond und zurück!": "To the Moon and back!",
	"Wieder auf der Erde – ab zum Mond beim nächsten Mal!": "Back on Earth – off to the Moon next time!",
	"Weiter": "Next",
	"Nochmal": "Again",
	"Menü": "Menu",
	"• Probier es gleich nochmal – du schaffst das!": "• Try again right away – you can do it!",
	"Nächste Mission ➜": "Next Mission ➜",
	"Zum Menü": "To the Menu",
	"Nochmal versuchen": "Try Again",
	# --- SpaceX-Modus ---
	"SpaceX-Modus": "SpaceX Mode",
	"Lande die erste Stufe wieder – wie bei SpaceX!": "Land the first stage again – just like SpaceX!",
	"Teil %d von 2": "Part %d of 2",
	"Brennschluss – gleich Stufentrennung": "Engine cut-off – stage separation coming",
	"Jetzt loslassen! Der Rest ist fürs Landen": "Let go now! The rest is for landing",
	"Motor loslassen": "Let go of the engine",
	"Gas geben bis zum gelben Strich am Tank": "Give gas until the yellow line on the tank",
	"MECO!": "MECO!",
	"Stufentrennung!": "Stage separation!",
	"Stufentrennung": "Stage separation",
	"JETZT!": "NOW!",
	"Die Stufe dreht sich um": "The stage is flipping around",
	"Rückflug: Motor halten, bis das Kreuz bei der Landezone ist": "Boostback: hold the engine until the cross is at the landing zone",
	"Die Stufe fällt zurück (⏩ Zeitraffer)": "The stage is falling back (⏩ fast-forward)",
	"Bremszündung: Motor halten!": "Entry burn: hold the engine!",
	"Lenk mit ◀ ▶ aufs Ziel": "Steer at the target with ◀ ▶",
	"▶ lenken": "▶ steer",
	"◀ lenken": "◀ steer",
	"Landen: Motor halten!": "Landing: hold the engine!",
	"Gelandet! 🎉": "Landed! 🎉",
	"🎯 Landezone  %s km": "🎯 Landing zone  %s km",
	"🎯 Schiff  %s km": "🎯 Ship  %s km",
	"Start": "Launch",
	"MECO": "MECO",
	"Trennung": "Separation",
	"Wende": "Flip",
	"Rückflug": "Boostback",
	"Bremsen": "Entry burn",
	"Landen": "Landing",
	"Landezone": "Landing zone",
	"Schiff": "Ship",
	"Die Stufe ist gelandet!": "The stage has landed!",
	"Gelandet auf dem Schiff!": "Landed on the ship!",
	"Knapp daneben – lande auf dem X!": "Just missed – land on the X!",
	"Zu heiß! Vorher bremsen": "Too hot! Slow down first",
	"Treibstoff alle – früher MECO!": "Out of fuel – MECO earlier!",
	"Platsch – neben dem Schiff": "Splash – next to the ship",
	"Umgekippt – ganz gerade landen!": "Tipped over – land perfectly straight!",
	"Zu schnell – erst bremsen!": "Too fast – do the entry burn first!",
	"Nochmal probieren!": "Try again!",
	"Früher fiel jede Raketenstufe ins Meer. SpaceX lässt die erste Stufe wieder landen – dann kann man sie nochmal benutzen, wie ein Flugzeug.": "Rocket stages used to fall into the sea. SpaceX lands the first stage again – so it can be used again, like an airplane.",
	"Die erste Landung gab es im Dezember 2015, die erste Landung auf einem Schiff im April 2016.": "The first landing was in December 2015, the first landing on a ship in April 2016.",
	"Fürs Landen braucht die Stufe Reserve-Treibstoff. Darum gehen die Triebwerke früher aus: MECO.": "For landing, the stage needs reserve fuel. That's why the engines shut off early: MECO.",
	"Gitterflossen lenken die Stufe durch die Luft, die Bremszündung schützt sie vor der Hitze.": "Grid fins steer the stage through the air, and the entry burn protects it from the heat.",
	"Manche Stufen sind schon über 20-mal geflogen.": "Some stages have already flown more than 20 times.",
	"Die erste Landung einer Falcon-9-Stufe war im Dezember 2015 – an der Landezone in Cape Canaveral.": "The first landing of a Falcon 9 stage was in December 2015 – at the landing zone at Cape Canaveral.",
	"Mit der Rückflug-Zündung kehrt die Stufe um und fliegt zurück zum Startplatz. Dafür braucht sie viel Reserve-Treibstoff.": "With the boostback burn, the stage turns around and flies back to the launch site. For that it needs lots of reserve fuel.",
	"Auf dem Meer muss die Stufe nicht umkehren – das Schiff wartet dort, wo sie herunterkommt. Das spart Treibstoff.": "At sea, the stage doesn't have to turn around – the ship waits where it comes down. That saves fuel.",
	"Die erste Landung auf einem Schiff gab es im April 2016. Das Schiff heißt „Of Course I Still Love You“.": "The first landing on a ship was in April 2016. The ship is called “Of Course I Still Love You”.",
	"Manche Stufen sind schon über 20-mal geflogen. Das spart ganz viel Geld.": "Some stages have already flown more than 20 times. That saves lots of money.",
	# --- Pause ---
	"⏸ Pause": "⏸ Pause",
	"Weiterfliegen": "Keep Flying",
	"Neu starten": "Restart",
	"Tastatur: Leertaste Motor · A/D drehen · W vor · S zurück · Enter Stufe · F Zeitraffer · M Karte · C Kamera · B Bordcomputer · T Ton": "Keyboard: Space engine · A/D turn · W forward · S back · Enter stage · F fast-forward · M map · C camera · B flight computer · T sound",
	# --- Wir bauen die ISS ---
	"Wir bauen die ISS": "Let's Build the ISS",
	"Bau die Raumstation Stück für Stück – wie LEGO im Weltall!": "Build the space station piece by piece – like LEGO in space!",
	"Teil %d von 5": "Part %d of 5",
	"ISS-Rakete": "ISS Rocket",
	"🛰️ Fracht: %s (%s t)": "🛰️ Cargo: %s (%s t)",
	"Sarja": "Zarya",
	"Unity": "Unity",
	"Swesda": "Zvezda",
	"Solarflügel": "Solar wings",
	"Sojus-Kapsel": "Soyuz capsule",
	"bis zur Raumstation": "to the space station",
	"die Raumstation": "to the space station",
	"Nächster Teil ➜": "Next Part ➜",
	"Gas geben, bis der Tiefpunkt hoch genug ist": "Give gas until the low point is high enough",
	"Hol die Station ein (⏩ Zeitraffer)": "Catch up with the station (⏩ fast-forward)",
	"Die Station ist ganz nah": "The station is really close",
	"Sarja trennt sich ab": "Zarya separates",
	"Der Anfang der Raumstation!": "The start of the space station!",
	"Die Solarflügel klappen auf": "The solar wings are opening",
	"Die Station hat Strom!": "The station has power!",
	"Die Station wächst!": "The station is growing!",
	"Paul schwebt in die Station": "Paul floats into the station",
	"Angedockt! 🎉": "Docked! 🎉",
	"Sarja ist im Orbit!": "Zarya is in orbit!",
	"Unity ist angedockt!": "Unity is docked!",
	"Swesda ist angedockt!": "Zvezda is docked!",
	"Die Solarflügel sind offen!": "The solar wings are open!",
	"Die ISS ist fertig! 🎉": "The ISS is ready! 🎉",
	"Die ISS ist zu groß und zu schwer für eine Rakete. Darum wurde sie Stück für Stück gebaut – wie LEGO im Weltall.": "The ISS is too big and too heavy for one rocket. So it was built piece by piece – like LEGO in space.",
	"Das erste Stück, Sarja, flog 1998 ganz allein ins All – gesteuert von der Erde aus.": "The first piece, Zarya, flew into space all alone in 1998 – steered from the ground.",
	"Für die ganze ISS brauchte man über 40 Flüge und ungefähr 13 Jahre.": "Building the whole ISS took more than 40 flights and about 13 years.",
	"Viele Länder bauen zusammen: USA, Russland, Europa, Japan und Kanada. Der Roboterarm kommt aus Kanada.": "Many countries build together: the USA, Russia, Europe, Japan and Canada. The robot arm comes from Canada.",
	"Die ISS ist so groß wie ein Fußballfeld und fliegt in 90 Minuten einmal um die Erde.": "The ISS is as big as a football field and circles the Earth once every 90 minutes.",
	"Seit November 2000 wohnen immer Menschen auf der ISS.": "People have lived on the ISS all the time since November 2000.",
	"Sarja flog im November 1998 mit einer starken russischen Proton-Rakete.": "Zarya launched in November 1998 on a strong Russian Proton rocket.",
	"Niemand war an Bord – Sarja wurde per Funk von der Erde gesteuert.": "Nobody was on board – Zarya was steered by radio from the ground.",
	"Unity kam im Dezember 1998 mit dem Space Shuttle Endeavour.": "Unity came in December 1998 on the Space Shuttle Endeavour.",
	"Unity ist ein Knoten: Dort kann man viele Teile anschließen.": "Unity is a node: lots of pieces can be connected to it.",
	"Die Astronauten setzten Unity mit dem Roboterarm aus Kanada an.": "The astronauts attached Unity with the robot arm from Canada.",
	"Swesda kam im Juli 2000. Darin wohnen die Astronauten: Betten, Küche, Klo.": "Zvezda arrived in July 2000. The astronauts live in it: beds, kitchen, toilet.",
	"Die großen Solarflügel kamen im Dezember 2000.": "The big solar wings arrived in December 2000.",
	"Sie machen aus Sonnenlicht Strom – für Licht, Computer und frische Luft.": "They turn sunlight into electricity – for lights, computers and fresh air.",
	"Die erste Mannschaft kam im November 2000 mit einer Sojus-Kapsel.": "The first crew arrived in November 2000 in a Soyuz capsule.",
}
