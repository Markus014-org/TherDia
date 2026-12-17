import SwiftUI

/// In-app manual. All descriptions reflect the implemented data model and
/// synchronization behavior; the guide is available without internet.
struct InformationView: View {
    @ObservedObject var testFlightVersion: TestFlightVersionChecker

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                releaseInformation
                introduction
                quickStart
                diaryGuide
                updateGuide
                dailyCategories
                savingGuide
                reminderGuide
                reportsGuide
                impactGuide
                patternGuide
                pdfGuide
                syncGuide
                encryptionGuide
                devicesGuide
                troubleshootingGuide
            }
            .padding(16)
        }
        .background(TherDiaTheme.canvas)
        .navigationTitle("Information")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var releaseInformation: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Version \(TherDiaBuildInfo.version) · Build \(TherDiaBuildInfo.build)")
                .font(.subheadline.bold())
            if testFlightVersion.updateAvailable {
                Text("Neuer TestFlight-Build \(testFlightVersion.newBuild ?? "?") · Neuerungen")
                    .font(.headline)
                if testFlightVersion.newHighlights.isEmpty {
                    Text("Für diesen neuen Build liegen noch keine Kurzbeschreibungen vor.")
                        .font(.subheadline)
                } else {
                    ForEach(testFlightVersion.newHighlights, id: \.self) { item in
                        Label(item, systemImage: "sparkles")
                            .font(.subheadline)
                    }
                }
            } else {
                Text("Neuerungen dieses Builds").font(.headline)
                if TherDiaBuildInfo.currentHighlights.isEmpty {
                    Text("Für diesen Build sind keine separaten Neuerungen hinterlegt.")
                        .font(.subheadline)
                } else {
                    ForEach(TherDiaBuildInfo.currentHighlights, id: \.self) { item in
                        Label(item, systemImage: "sparkles")
                            .font(.subheadline)
                    }
                }
            }
        }
        .foregroundStyle(Color(red: 0.0, green: 0.52, blue: 0.56))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
    }

    private var introduction: some View {
        SectionCard("Willkommen bei TherDia", subtitle: "Dein persönliches, geschütztes Therapie-Tagebuch") {
            Label("Tagebuch · Berichte · Dropbox · Offline", systemImage: "heart.text.square.fill")
                .font(.headline)
                .foregroundStyle(TherDiaTheme.accent)
            Text("TherDia hilft dir, den Alltag, Medikamente, Therapien und das Wohlbefinden festzuhalten und über längere Zeiträume auszuwerten. Du kannst mehrere iPhones mit derselben verschlüsselten Dropbox-Datenbank verwenden.")
            Text("Diese Anleitung ist direkt in der App gespeichert und auch ohne Internet verfügbar.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var quickStart: some View {
        SectionCard("1 · Die App einmalig einrichten") {
            HelpLine("Dropbox verbinden",
                     "Tippe auf „Dropbox-Anmeldung öffnen“, melde dich im Browser an und übertrage den angezeigten Einmalcode in TherDia.",
                     icon: "externaldrive")
            Divider()
            HelpLine("Datenbank wählen",
                     "Beim ersten Gerät „Neu erstellen“ wählen. Weitere Geräte öffnen die „Bestehende“ Datenbank. Alle Geräte müssen auf denselben Dropbox-Dateipfad zugreifen.",
                     icon: "doc")
            Divider()
            HelpLine("Passphrase festlegen",
                     "Lege eine gemeinsame Passphrase mit mindestens 12 Zeichen fest. Auf weiteren Geräten ist exakt dieselbe Passphrase nötig. Bewahre sie sicher auf: Ohne sie können die Daten nicht wiederhergestellt werden.",
                     icon: "key.fill")
            Divider()
            HelpLine("Medikamente voreinstellen",
                     "Für eine neue Datenbank kannst du Basis- und Notmedikation voreinstellen. Die Angaben werden zusammen mit dem Tagebuch verschlüsselt in Dropbox gespeichert. Weitere Geräte übernehmen sie beim Öffnen der bestehenden Datenbank; bereits gespeicherte gemeinsame Werte werden dabei nicht überschrieben.",
                     icon: "pills.fill")
        }
    }

    private var diaryGuide: some View {
        SectionCard("2 · Einen Tag eintragen") {
            HelpLine("Datum auswählen",
                     "Im Tagebuch ist zunächst der heutige Tag ausgewählt. Über das Datum oder „Menü → Zu einem bestimmten Tag springen“ kannst du vergangene Tage öffnen.",
                     icon: "calendar")
            Divider()
            HelpLine("Tagesbefinden",
                     "Wähle die Tagesbewertung über den farbigen Regler und ergänze optional „Mögliche Ursache/Beschreibung“. Mit „Weiteres Tagesbefinden hinzufügen“ können mehrere Bewertungen mit je eigenem optionalem Text gespeichert werden. Bei zwei oder mehr Bewertungen benötigt jede eine Uhrzeit (Wheel-Picker), auch der erste Eintrag. Bestehende Einzelbewertungen ohne Uhrzeit bleiben erhalten. Die Auswertung nutzt die zeitbezogenen Werte.",
                     icon: "slider.horizontal.3")
            Divider()
            HelpLine("Änderungen an älteren Tagen",
                     "Bereits gespeicherte Tage können lokal über „Tag speichern“ geändert werden. Erst bei widersprüchlichen Dropbox-Änderungen auf verschiedenen Geräten zeigt TherDia eine Konfliktprüfung mit einzelnen Entscheidungen.",
                     icon: "square.and.pencil")
        }
    }

    private var updateGuide: some View {
        SectionCard("TestFlight · Neue Version erkennen") {
            HelpLine("Türkiser Hinweis im Tagebuch",
                     "Ist bei Apple ein neuer interner TestFlight-Build verfügbar, erscheint oben im Tagebuch eine türkise Meldung mit Buildnummer und dem Button „Informationen“. Er führt zur Informationsseite mit den Neuerungen genau dieses Builds.",
                     icon: "arrow.down.circle")
            Divider()
            HelpLine("App aktualisieren",
                     "Öffne Apples TestFlight-App auf dem iPhone, wähle TherDia und tippe auf „Aktualisieren“. Lass die bisherige App installiert, damit nicht synchronisierte lokale Einträge erhalten bleiben.",
                     icon: "arrow.down.app")
            Divider()
            HelpLine("Wann wird geprüft?",
                     "TherDia prüft beim Öffnen und erneuten Aktivieren die über GitHub bereitgestellte TestFlight-Verfügbarkeit. Die Informationsseite zeigt links oben die installierte Versions- und Buildnummer sowie nur die zugehörigen Neuerungen. Ohne Internet oder bei Fehlern kann ein Update-Hinweis fehlen.",
                     icon: "wifi")
            HelpLine("Aktuelles Apple-SDK",
                     "TherDia wird nun mit Xcode 27 und dem iOS-27-SDK erstellt und geprüft. Dies entspricht der ab April 2027 geltenden Mindestvorgabe für neue TestFlight-Uploads. Die App bleibt weiterhin für unterstützte ältere iOS-Versionen verfügbar.",
                     icon: "hammer")
            Divider()
            Text("Ein grüner GitHub-Build-Check oder ein erfolgreicher Upload allein bedeutet noch nicht, dass die Version bereits in TestFlight installiert werden kann.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var dailyCategories: some View {
        SectionCard("3 · Alle Tagebuch-Kategorien") {
            HelpLine("Basis-Medikation",
                     "In „Einstellungen“ können zu jedem Basis-Medikament neben Art und Menge auch beliebig viele Einnahmezeiten (z. B. 08:00, 12:00, 18:00 Uhr) hinterlegt werden. Die voreingestellten Zeiten erscheinen im Tagebuch unter der jeweiligen Medikation. Weitere Medikamente kannst du hinzufügen oder alle entfernen, um einen Tag ohne Basismedikation zu dokumentieren.",
                     icon: "pills")
            Divider()
            HelpLine("Notmedikation",
                     "Über „Notmedikation hinzufügen“ kannst du beliebig viele Einnahmen pro Tag mit Art, Menge, Uhrzeit (Wheel-Picker), Müdigkeit als Folge, Wohlbefinden danach und Freitext erfassen. Bereits gespeicherte Einträge erscheinen zunächst nur lesbar; jede Einnahme kann einzeln über „Bearbeiten“ verändert oder entfernt werden. Mit „Tag speichern“ werden Änderungen übernommen. In der chronologischen Tagesliste und in PDF-Berichten erhält jede einzelne Einnahme einen eigenen blauen Punkt (bei drei Einnahmen drei Punkte).",
                     icon: "cross.vial.fill")
            Divider()
            HelpLine("Aggressives Verhalten",
                     "Wenn Ja, kannst du „Selbstverletzend“, „Fremdaggressiv“ oder beides auswählen. Für jede ausgewählte Art erscheint ein eigenes Beschreibungsfeld. Ältere Verletzungseinträge bleiben als historische Daten erhalten und werden nicht automatisch umgedeutet.",
                     icon: "exclamationmark.bubble")
            Divider()
            HelpLine("Schule",
                     "Zuerst wird gefragt, ob überhaupt Schule war. Falls ja: Hast du teilgenommen? Bei Teilnahme wählst du Online, Präsenz oder beides und anschließend die Fächer.",
                     icon: "graduationcap")
            Divider()
            HelpLine("Therapie",
                     "Erfasse, ob eine Therapie geplant war, welche Art (KJP oder ASS) und ob du teilgenommen hast.",
                     icon: "person.crop.rectangle")
            Divider()
            HelpLine("Unternehmungen",
                     "Notiere optional, was du unternommen hast, und wähle bei Bedarf die Uhrzeit über den iOS-Wheel-Picker. Die Beschreibung der Aktivität ist nicht verpflichtend und blockiert die Speicherung nicht mehr. Die Uhrzeit kann auch wieder gelöscht werden. Falls sich das Befinden verändert hat, kannst du eine Bewertung und zusätzliche Anmerkung erfassen.",
                     icon: "figure.walk")
            Divider()
            HelpLine("Begegnungen",
                     "Erfasse Personen außerhalb der Familie mit je einem eigenen Namensfeld. Die optionale Uhrzeit der Begegnung wählst du über den iOS-Wheel-Picker. Im Verlaufsvergleich erscheint ab dieser Uhrzeit ein dreistündiger Balken. Ältere Einträge ohne Uhrzeit werden ersatzweise von 12 bis 15 Uhr gezeigt. Der Einfluss auf das Wohlbefinden lässt sich weiterhin per Schieberegler und optionalem Text dokumentieren.",
                     icon: "person.2")
            Divider()
            HelpLine("Bildschirmzeit",
                     "Aktiviere die Erfassung und stelle die tägliche Dauer zwischen 0 und 24 Stunden in Schritten von 30 Minuten ein. „Nicht erfasst“ ist etwas anderes als 0 Stunden.",
                     icon: "iphone")
        }
    }

    private var savingGuide: some View {
        SectionCard("4 · Speichern und offline arbeiten") {
            HelpLine("Tag speichern",
                     "Tippe unten auf „Tag speichern“. Nach erfolgreichem lokalen Speichern zeigt TherDia eine Bestätigung. Der zusätzliche Synchronisationsstatus verrät dir, ob Dropbox schon abgeglichen wurde.",
                     icon: "checkmark.circle.fill")
            Divider()
            HelpLine("Gemeinsame Medikamenten-Voreinstellungen",
                     "Basis-Medikation mit ihren Einnahmezeiten sowie die Standard-Notmedikation werden im selben AES-256-GCM-verschlüsselten Datenbestand wie das Tagebuch gespeichert und bei jedem Dropbox-Abgleich übertragen, auch wenn ein anderes Gerät nur einen Tagebucheintrag speichert. Auf allen verbundenen Geräten mit dem gleichen Dateipfad und der gleichen Passphrase gelten nach dem Abgleich dieselben Voreinstellungen. Bei widersprüchlichen parallelen Änderungen musst du wie beim Tagebuch eine Auswahl ausdrücklich bestätigen. Ältere lokale Voreinstellungen werden nur übernommen, wenn noch keine gemeinsamen Werte existieren. Gerätebezogene Erinnerungen bleiben lokal.",
                     icon: "lock.shield")
            Divider()
            HelpLine("Tastatur und Einstellungen schließen",
                     "In den Einstellungen kannst du die Tastatur mit der Schaltfläche „Fertig“ über der Tastatur, der Fertig-Taste der Tastatur oder durch Wischen in der Liste schließen. Oben links bringt dich „Tagebuch“ jederzeit aus den Einstellungen zurück. Gibt es nicht gespeicherte Änderungen an Medikamenten-Voreinstellungen, fragt TherDia vor dem Verlassen, ob du sie verwerfen oder weiter bearbeiten möchtest.",
                     icon: "keyboard")
            Divider()
            HelpLine("Ohne Internet",
                     "Nach der Ersteinrichtung kannst du die bereits lokal geladenen Einträge ansehen und neue Tage bearbeiten. Änderungen werden zunächst verschlüsselt auf dem iPhone gespeichert.",
                     icon: "wifi.slash")
            Divider()
            HelpLine("Lokale Daten",
                     "Die App hält derzeit den gesamten synchronisierten Datenbestand verschlüsselt lokal vor, nicht nur den letzten Monat. Zum erstmaligen Verbinden mit Dropbox ist eine Internetverbindung nötig.",
                     icon: "internaldrive")
        }
    }

    private var reminderGuide: some View {
        SectionCard("5 · Tägliche Erinnerung") {
            HelpLine("Einmal täglich erinnern",
                     "Aktiviere in „Einstellungen → Tägliche Tagebuch-Erinnerung“ den Schalter und wähle die gewünschte Uhrzeit mit dem iOS-Wheel-Picker. Tippe auf „Erinnerungseinstellungen speichern“ und erlaube iOS-Mitteilungen.",
                     icon: "bell")
            Divider()
            HelpLine("Anzeige und Ton",
                     "Du kannst „Nur optisch“, „Nur akustisch“ oder „Optisch und akustisch“ auswählen. Für akustische Hinweise stehen ein Standardton und zwei kurze TherDia-Töne zur Verfügung; die TherDia-Töne kannst du in den Einstellungen probehören. iOS-Mitteilungseinstellungen, Lautlos-Modus und Fokus können die tatsächliche Anzeige und Lautstärke beeinflussen; eine reine Ton-Benachrichtigung lässt sich im Hintergrund nicht in allen iOS-Modi garantieren.",
                     icon: "speaker.wave.2")
            Divider()
            HelpLine("Nur für den aktuellen Tag",
                     "TherDia plant für den Tag eine Erinnerung nur, wenn noch kein entsprechender Eintrag auf dem iPhone bekannt ist. Bei erfolgreichem Speichern werden geplante weitere Erinnerungen für diesen Tag gelöscht. Frühere Tage lösen keine Nachhol-Erinnerung aus.",
                     icon: "calendar.badge.checkmark")
            Divider()
            HelpLine("Schlummern oder für heute beenden",
                     "Ohne ausdrückliche Bestätigung sind für denselben Tag weitere Mitteilungen im 30-Minuten-Abstand geplant. Das Öffnen der App oder Wegwischen beendet die Erinnerungsserie nicht. Beim Antippen der Sperrbildschirm-Benachrichtigung öffnet sich TherDia mit einem eigenen Auswahlfenster: „Jetzt Tagebuch eintragen“, „In 15 Minuten“, „In 30 Minuten“, „In 1 Stunde“ oder „Für heute beenden“. Dieselben Schlummer- und Ende-Aktionen findest du auch beim Aufklappen der iOS-Benachrichtigung. Schließt du das Fenster ohne Auswahl, laufen die automatischen Erinnerungen weiter. Auch nach einem Schlummern wird nur am selben Kalendertag erinnert. Die tatsächliche Auslieferung hängt von iOS und den Mitteilungseinstellungen ab.",
                     icon: "clock")
            Divider()
            HelpLine("Mehrere Geräte und Hintergrundverhalten",
                     "Die Erinnerung wird auf jedem iPhone separat eingerichtet. Hat ein anderes Gerät den Tag gespeichert, erkennt dieses iPhone das erst nach dem Dropbox-Abgleich. iOS prüft die Dropbox-Datei nicht bei jeder Benachrichtigung; dadurch sind unter Umständen noch Hinweise möglich. Die App aktualisiert geplante Erinnerungen beim Start und beim erneuten Verwenden.",
                     icon: "iphone")
        }
    }

    private var reportsGuide: some View {
        SectionCard("6 · Berichte und Auswertungen") {
            HelpLine("Berichtswesen öffnen",
                     "Unten auf „Berichte“ tippen oder im Menü „Berichtswesen und Statistiken“ auswählen.",
                     icon: "chart.pie")
            Divider()
            HelpLine("Zeitraum",
                     "Wähle die letzten 7 oder 30 Tage, 3, 6 oder 12 Monate oder einen eigenen Zeitraum mit Von- und Bis-Datum.",
                     icon: "calendar.badge.clock")
            Divider()
            HelpLine("Filter",
                     "Grenze die Daten nach Tagesbefinden, Notmedikation, Schultag, Unterrichtsteilnahme, Therapie, aggressivem Verhalten und dessen Art, Bildschirmzeit, Unternehmungen, Basis-Medikament oder Begegnungen ein. Jeder Filter zeigt eine kurze Erklärung. Mehrere ausgewählte Filter gelten gleichzeitig; oben werden die Kategorien aller aktiven Filter eingeblendet.",
                     icon: "line.3.horizontal.decrease")
            Divider()
            HelpLine("Statistiken oder Tagesliste",
                     "Wechsle zwischen Diagrammen, Prozentwerten und zeitlichem Verlauf oder der chronologischen Liste. Ausgewertet werden unter anderem Wohlbefinden nach Notmedikation, deren Zeitpunkt und eventuelle Müdigkeit sowie Schule, Begegnungen und Bildschirmzeit. Ein ausdrücklich nicht beantwortetes Feld wird nicht als „Nein“ gedeutet. Die Statistiken beziehen sich auf dokumentierte Tage beziehungsweise auf die jeweils erfassten Angaben – nicht automatisch auf alle Kalendertage.",
                     icon: "chart.bar")
        }
    }

    private var patternGuide: some View {
        SectionCard("Zusammenhänge und Muster") {
            HelpLine("Musteranalyse öffnen",
                     "Wähle unter Berichte den neuen Bereich Zusammenhänge und Muster und einen eigenen Zeitraum. Vergleiche Tagesbefinden, Ereignisse, Folgetage, Wochentage, Befindensphasen und dokumentierte Angaben nach Notmedikation. Die Analyse läuft lokal und nutzt nur gespeicherte Angaben, keine Diagrammkurven.",
                     icon: "chart.bar.xaxis")
            Divider()
            HelpLine("Grenzen der Auswertung",
                     "Fehlende Angaben werden nicht als Nein gezählt. Vergleichsgruppen zeigen ihre Fallzahl. Die Ergebnisse sind beschreibend, keine Ursachen- oder Wirkungsnachweise. Ohne tatsächliche Bewertungsuhrzeiten sind stundenweise Vorher-nachher-Analysen nicht möglich.",
                     icon: "info.circle")
        }
    }

    private var impactGuide: some View {
        SectionCard("Neue Auswertung · Ereignisse und Wohlbefinden") {
            HelpLine("Separater Verlaufsvergleich",
                     "Öffne unter Berichte den Verlaufsvergleich. Der Zeitraum kann unabhängig von anderen Filtern als 7, 14, 30, 90 Tage oder als eigenes Datum gewählt werden. Mehrere Ereignisse können gleichzeitig sichtbar sein. Jede Ereigniskategorie hat eine eigene, gut unterscheidbare und auch in der PDF-Legende identische Farbe. Nur die Befindenskurve bleibt mehrfarbig.",
                     icon: "chart.xyaxis.line")
            Divider()
            HelpLine("Farbiger Befindensverlauf",
                     "Die Befindenskurve verläuft sinusähnlich mit kurzen waagerechten Abschnitten und weichen Übergängen. Weitere Befindensbewertungen werden zu ihren ausdrücklich eingetragenen Uhrzeiten berücksichtigt. Ohne neue Uhrzeit bleibt die bisherige Tageswert-Logik erhalten (Tages-Scheitelpunkt 12 Uhr beziehungsweise vor der ersten Änderung). Bewertungen nach Notmedikation folgen zwei Stunden nach der Einnahme; Unternehmungen ohne Uhrzeit liegen um 14 Uhr. Die Kurve bleibt mehrfarbig.",
                     icon: "heart.fill")
            Divider()
            HelpLine("Schematischer Verlauf der Basismedikation",
                     "Die Referenzmenge steht für Wert 2; bei fehlender oder nicht vergleichbarer Voreinstellung wird die erste eindeutig erfasste Einnahme als Referenz genommen. Identische, nicht numerisch auswertbare Mengen können ebenfalls als Referenz angezeigt werden. Vergleichbare Dosisänderungen und bewusst fehlende Einnahmen werden nach dem betreffenden Tag über 24 Stunden linear angenähert. Unbekannte Mengen werden nicht als vergleichbare Dosis gewertet; fehlende Kalendertage nicht automatisch als ausgelassene Einnahme.",
                     icon: "pills")
            Divider()
            HelpLine("Schematische Kurve der Notmedikation",
                     "Einnahmen mit Uhrzeit steigen nach einem vereinfachten Rechenmodell innerhalb von 90 Minuten von 0 bis zur normierten Höhe an, bleiben bis 20 Stunden nach Einnahme konstant und fallen anschließend innerhalb 90 Minuten auf 0. Die Kurven mehrerer Einnahmen addieren sich. Die Standardmenge des in Einstellungen hinterlegten Medikaments erhält den Normwert 1. Andere Medikamente haben keine vergleichbare medizinische Wirkungseinheit; ihre Kurven sind nur schematisch. Ohne Einnahmeuhrzeit wird keine zeitliche Wirkungskurve erzeugt.",
                     icon: "cross.vial")
            Divider()
            HelpLine("Schule und Therapie",
                     "Schule wird als Balken von 08:00 bis 14:00 Uhr dargestellt: keine Schule 0, Schultag ohne Teilnahme 0,5, online Nebenfach 1, online Hauptfach 1,5, Präsenz Nebenfach 2, Präsenz Hauptfach/kombiniert 2,5. Therapie als Balken: KJP 12:00–15:00 Uhr (geplant 0,5, besucht 1); ASS 08:00–11:00 Uhr (geplant 1,5, besucht 2). Die Zeiten sind fest vorgegebene Darstellungsfenster, keine erfassten tatsächlichen Therapiezeiten.",
                     icon: "graduationcap")
            Divider()
            HelpLine("Unternehmungen, Begegnungen, Bildschirmzeit",
                     "Unternehmungen erscheinen als Einzelpunkte zur erfassten Uhrzeit (ohne Uhrzeit um 14 Uhr). Begegnungen werden als dreistündige Balken ab erfasster Uhrzeit dargestellt; eine Person = 1, jede weitere +0,25 (ohne Uhrzeit ersatzweise 12–15 Uhr). Bildschirmzeit wird als Tagesbalken von 00 bis 24 Uhr gezeigt; dessen Höhe entspricht der gesamten Bildschirmzeit in Stunden, nicht der tatsächlichen Nutzungszeit. Aggressives Verhalten bleibt 0 = Nein, 1 = Ja.",
                     icon: "person.2")
            Divider()
            HelpLine("Diagramm-PDF und Einordnung",
                     "Der Graph kann mit Zeitraum, optionalem Patientennamen und einer Legende als PDF erstellt, gespeichert, geteilt oder gedruckt werden. Der Export ist nicht verschlüsselt. Medikamentenkurven sind illustrative Modelle, keine individuellen Wirkstoffspiegel und keine Grundlage für Behandlungsentscheidungen. Die zeitliche Überlagerung mit dem Befinden beweist keine ursächliche Wirkung.",
                     icon: "square.and.arrow.up")
        }
    }

    private var pdfGuide: some View {
        SectionCard("7 · PDF-Berichte erstellen und weitergeben") {
            HelpLine("PDF zusammenstellen",
                     "Öffne „Berichte → PDF zusammenstellen“. Wähle dort separat den Berichtszeitraum und die gewünschten Teile, zum Beispiel Kennzahlen, Kuchen- oder Verlaufsdiagramme, Notmedikation mit Müdigkeit und Wohlbefinden danach, Schule, aggressives Verhalten, Bildschirmzeit oder Tagebucheinträge. Auch das Ereignis-Verlaufsdiagramm mit einzeln wählbaren Ereignissen und jede Musteranalyse können im selben PDF kombiniert werden. Über „Alle auswählen“ oder die einzelnen Schalter bestimmst du den Umfang. Die letzte Inhaltsauswahl wird auf diesem Gerät wieder vorgeschlagen. Patientennamen, Datumsbereiche und Datenschutzschalter werden nicht als Voreinstellung gespeichert.",
                     icon: "doc.richtext")
            Divider()
            HelpLine("Patientenname (optional)",
                     "Du kannst einen Namen in die PDF-Kopfzeile aufnehmen. Er wird nicht als Tagebucheintrag in Dropbox gespeichert. Auch das Erstellungsdatum und der Berichtszeitraum stehen im PDF.",
                     icon: "person.text.rectangle")
            Divider()
            HelpLine("Persönliche Angaben steuern",
                     "Entscheide gesondert, ob Namen von Begegnungen sowie Freitexte und Beschreibungen im PDF erscheinen sollen. Die PDF-Zeitraumauswahl ist unabhängig von den Filtern der normalen Berichtsansicht.",
                     icon: "hand.raised")
            Divider()
            HelpLine("Ansehen, speichern, versenden",
                     "Tippe auf „PDF jetzt erstellen“ und danach auf „PDF ansehen“ oder „PDF teilen oder sichern“. Über das iOS-Teilen-Menü kannst du die Datei zum Beispiel in „Dateien“ sichern, per Mail verschicken oder in einer anderen App öffnen.",
                     icon: "square.and.arrow.up")
            Text("Wichtig: Ein erzeugtes PDF ist nicht mit der Tagebuch-Passphrase verschlüsselt. Wer die Datei erhält, kann ihre Inhalte lesen. Teile solche Berichte nur über geeignete, vertrauenswürdige Wege.")
                .font(.footnote)
                .foregroundStyle(TherDiaTheme.ink)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(TherDiaTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var syncGuide: some View {
        SectionCard("8 · So funktioniert die Dropbox-Synchronisierung") {
            HelpLine("Wann wird synchronisiert?",
                     "Beim Öffnen nach dem Laden des lokalen Bestands, beim erneuten Aktivieren der App, bei wiederhergestellter Internetverbindung und nach dem Speichern. Unter „Einstellungen“ oder im Menü ist auch „Jetzt synchronisieren“ möglich.",
                     icon: "arrow.triangle.2.circlepath")
            Divider()
            HelpLine("Reihenfolge und Zeitstempel",
                     "Jede gespeicherte Änderung erhält einen Zeitstempel. TherDia gleicht einzelne Felder je Tag ab; unterschiedliche Felder können zusammengeführt werden, ohne einen ganzen Tag zu ersetzen.",
                     icon: "clock")
            Divider()
            HelpLine("Wenn zwei Geräte dasselbe Feld ändern",
                     "Bei unterschiedlichen Werten auf zwei Geräten zeigt TherDia den älteren und den jüngeren Eintrag mit Zeitstempel. Der jüngere ist vorausgewählt, aber du musst die Auswahl bestätigen. Ohne Zustimmung erfolgt keine automatische inhaltliche Überschreibung.",
                     icon: "exclamationmark.shield")
            Divider()
            HelpLine("Gleichzeitiges Speichern",
                     "Dropbox-Dateiversionen werden beim Hochladen berücksichtigt. Hat ein anderes Gerät die Datei zwischenzeitlich geändert, wird der Abgleich erneut versucht, statt dessen Änderungen blind zu überschreiben.",
                     icon: "arrow.left.arrow.right")
            Text("Tipp: Lass die Synchronisation auf einem Gerät abschließen, bevor du denselben Tag auf dem nächsten Gerät bearbeitest.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var encryptionGuide: some View {
        SectionCard("9 · Verschlüsselung einfach erklärt") {
            HelpLine("Verschlüsselte Datenbank",
                     "Bevor TherDia Tagebucheinträge in Dropbox speichert, verschlüsselt die App sie mit AES-256-GCM über Apples CryptoKit. Die lokale Datenbank wird nach demselben Verfahren verschlüsselt. Die Dateien lassen sich ohne die richtige Passphrase nicht sinnvoll lesen.",
                     icon: "lock.shield.fill")
            Divider()
            HelpLine("Passphrase und Schlüssel",
                     "Aus deiner Passphrase wird mit PBKDF2-HMAC-SHA256 und einem zufälligen Salt ein 256-Bit-Schlüssel abgeleitet (450.000 Durchläufe). Das bedeutet: Die eigentliche Verschlüsselung wird nicht allein durch die eingegebene Zeichenfolge durchgeführt.",
                     icon: "key.horizontal")
            Divider()
            HelpLine("Sicher auf dem iPhone",
                     "Passphrase und Dropbox-Zugangstoken liegen im iOS-Schlüsselbund und sind an dieses Gerät gebunden. Der verschlüsselte lokale Cache ist zusätzlich mit dem iOS-Dateischutz gespeichert.",
                     icon: "iphone.gen3.radiowaves.left.and.right")
            Divider()
            HelpLine("Übertragung und Dropbox",
                     "Die Verbindung zu Dropbox erfolgt über HTTPS. In Dropbox liegt die verschlüsselte .enc-Datei, keine direkt lesbare Tagebuchliste. Für die Anmeldung nutzt TherDia einen einmaligen Bestätigungscode, ohne dein Dropbox-Passwort in der App abzufragen.",
                     icon: "externaldrive.badge.person.crop")
            Text("Die Verschlüsselung schützt den Inhalt der Datenbank, nicht automatisch jedes daraus exportierte PDF. Eine verlorene Passphrase kann nicht von TherDia oder Dropbox wiederhergestellt werden.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var devicesGuide: some View {
        SectionCard("10 · Mehrere Geräte einrichten") {
            HelpLine("Gemeinsame Datei verwenden",
                     "Auf dem zweiten Gerät TherDia installieren, mit dem berechtigten Dropbox-Konto verbinden, „Bestehende öffnen“ wählen und denselben Dateipfad und dieselbe Passphrase eingeben. Bei verschiedenen Dropbox-Konten muss der betreffende Ordner freigegeben und erreichbar sein.",
                     icon: "iphone.and.arrow.forward")
            Divider()
            HelpLine("Gleiche App-Version",
                     "Aktualisiere möglichst alle Geräte auf denselben neuen TestFlight-Build, bevor neue Kategorien gemeinsam bearbeitet werden.",
                     icon: "arrow.down.app")
            Divider()
            HelpLine("Voreinstellungen",
                     "Die Voreinstellungen für Medikamente werden pro Gerät im iOS-Schlüsselbund gespeichert. Auch die Erinnerungszeit, Töne und Schlummer-Einstellungen gelten jeweils nur für dieses iPhone. Gespeicherte Tagesangaben selbst gehören zur gemeinsamen Datenbank.",
                     icon: "gearshape")
        }
    }

    private var troubleshootingGuide: some View {
        SectionCard("11 · Häufige Fragen und wichtige Hinweise") {
            HelpLine("Was heißt „Synchronisation ausstehend“?",
                     "Der Eintrag ist lokal gespeichert, aber noch nicht erfolgreich mit Dropbox abgeglichen. Prüfe die Internetverbindung und tippe bei Bedarf auf „Jetzt synchronisieren“.",
                     icon: "questionmark.circle")
            Divider()
            HelpLine("Falscher Dropbox-Pfad oder falsche Passphrase?",
                     "Prüfe auf allen Geräten denselben Dateipfad und exakt dieselbe Passphrase. Eine vorhandene fremde oder falsch entschlüsselte Datei wird aus Sicherheitsgründen nicht stillschweigend überschrieben.",
                     icon: "doc.badge.gearshape")
            Divider()
            HelpLine("Dieses Gerät zurücksetzen",
                     "Unter Einstellungen kannst du die lokale Datenbank und den Zugang dieses Geräts löschen. Nicht synchronisierte lokale Änderungen gehen dabei verloren; die Dropbox-Datei bleibt bestehen. Vorher unbedingt den Synchronisationsstatus prüfen.",
                     icon: "exclamationmark.triangle")
            Divider()
            HelpLine("Medizinischer Hinweis",
                     "TherDia ist ein Dokumentations- und Auswertungstool und ersetzt keine medizinische Beratung, Diagnose oder Behandlung. Bei akuten Notfällen professionelle Hilfe in Anspruch nehmen.",
                     icon: "cross.case")
        }
    }
}

private struct HelpLine: View {
    let title: String
    let detail: String
    let icon: String

    init(_ title: String, _ detail: String, icon: String) {
        self.title = title
        self.detail = detail
        self.icon = icon
    }

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 17))
                .foregroundStyle(TherDiaTheme.accent)
                .frame(width: 26, height: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.subheadline.bold())
                    .foregroundStyle(TherDiaTheme.ink)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(TherDiaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 3)
    }
}
