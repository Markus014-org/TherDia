import SwiftUI
import AVFoundation

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @Binding var selectedTab: MainTab

    private enum EditableField: Hashable {
        case dropboxCode, baseName(Int), baseAmount(Int), rescueName, rescueAmount
    }

    @FocusState private var focusedField: EditableField?
    @State private var showLeaveConfirmation = false
    @ObservedObject private var reminderManager = ReminderManager.shared
    @State private var reminderSettings = ReminderSettings()
    @State private var reminderWheel = Date()
    @State private var reminderSaving = false
    @State private var tonePreview: AVAudioPlayer?
    @State private var base = MedicationList()
    @State private var rescue = Medication()
    @State private var loadedBase = MedicationList()
    @State private var loadedRescue = Medication()
    @State private var savedDefaults = false
    @State private var showReset = false
    @State private var authCode = ""
    @State private var showReconnect = false
    @Environment(\.openURL) private var openURL

    static func hasUnsavedMedicationChanges(base: MedicationList, rescue: Medication,
                                            loadedBase: MedicationList, loadedRescue: Medication) -> Bool {
        base != loadedBase || rescue != loadedRescue
    }

    private func leaveSettings() {
        // The tab bar may be obscured by the keyboard. This navigation action
        // is always visible in the top navigation bar.
        focusedField = nil
        if Self.hasUnsavedMedicationChanges(base: base, rescue: rescue,
                                           loadedBase: loadedBase, loadedRescue: loadedRescue) {
            showLeaveConfirmation = true
        } else {
            selectedTab = .diary
        }
    }

    @ViewBuilder private func baseIntakeTimeEditor(index: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(base.items[index].times.indices, id: \.self) { timeIndex in
                HStack {
                    DatePicker("Einnahme \(timeIndex + 1)", selection: Binding(
                        get: { medicationTimeDate(base.items[index].times[timeIndex]) },
                        set: { base.items[index].times[timeIndex] = medicationTimeString($0) }
                    ), displayedComponents: .hourAndMinute)
                    .datePickerStyle(.compact)
                    Button(role: .destructive) {
                        base.items[index].times.remove(at: timeIndex)
                    } label: {
                        Image(systemName: "minus.circle.fill")
                    }
                    .accessibilityLabel("Einnahmezeit entfernen")
                }
            }
            Button {
                base.items[index].times.append(medicationTimeString(Date()))
            } label: {
                Label("Einnahmezeit hinzufügen", systemImage: "plus.circle")
            }
            .font(.subheadline)
            if base.items[index].times.isEmpty {
                Text("Keine Einnahmezeit festgelegt")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.leading, 5)
    }

    private func medicationTimeDate(_ text: String) -> Date {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "de_DE")
        fmt.dateFormat = "HH:mm"
        return fmt.date(from: text) ?? Date()
    }

    private func medicationTimeString(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "de_DE")
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }

    private func previewReminderTone() {
        let selected = reminderSettings.tone
        guard let sound = selected.soundName,
              let url = Bundle.main.url(forResource: sound, withExtension: nil) else {
            model.errorMessage = "Die Tondatei ist in diesem Build nicht verfügbar."
            return
        }
        do {
            tonePreview = try AVAudioPlayer(contentsOf: url)
            tonePreview?.prepareToPlay()
            tonePreview?.play()
        } catch {
            model.errorMessage = "Ton konnte nicht abgespielt werden: \(error.localizedDescription)"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SectionCard("Status") {
                        Label(model.connected ? "Dropbox verbunden" : "Nicht verbunden", systemImage: "externaldrive")
                        Label(model.syncStatus, systemImage: "arrow.triangle.2.circlepath")
                        Text("Datei: \(model.cloudPath)")
                            .font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
                        if let lastSync = model.lastSync {
                            Text("Zuletzt erfolgreich: \(lastSync.formatted(date: .abbreviated, time: .shortened))")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Button("Jetzt synchronisieren") { Task { await model.sync() } }
                            .disabled(model.isSyncing || !model.connected)
                        Button("Dropbox-Verbindung erneuern") { showReconnect.toggle() }
                        if showReconnect {
                            Button("Dropbox-Anmeldung im Browser öffnen") {
                                do { openURL(try model.openDropboxLogin()) }
                                catch { model.errorMessage = error.localizedDescription }
                            }
                            TextField("Einmalcode aus Dropbox", text: $authCode)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .textFieldStyle(.roundedBorder)
                                .focused($focusedField, equals: .dropboxCode)
                                .submitLabel(.done)
                                .onSubmit { focusedField = nil }
                            Button("Neuen Code bestätigen") {
                                Task {
                                    await model.completeDropboxLogin(code: authCode)
                                    showReconnect = false
                                }
                            }.disabled(authCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    SectionCard("Voreinstellung Basis-Medikation", subtitle: "Gemeinsam mit dem Tagebuch verschlüsselt in Dropbox synchronisiert") {
                        ForEach(base.items.indices, id: \.self) { index in
                            HStack(spacing: 7) {
                                TextField("Medikament", text: $base.items[index].name)
                                    .textFieldStyle(.roundedBorder)
                                    .focused($focusedField, equals: .baseName(index))
                                    .submitLabel(.done)
                                    .onSubmit { focusedField = nil }
                                TextField("Menge", text: $base.items[index].quantity)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 110)
                                    .focused($focusedField, equals: .baseAmount(index))
                                    .submitLabel(.done)
                                    .onSubmit { focusedField = nil }
                                Button(role: .destructive) {
                                    focusedField = nil
                                    base.items.remove(at: index)
                                } label: { Image(systemName: "minus.circle.fill") }
                                .accessibilityLabel("Medikament entfernen")
                            }
                            baseIntakeTimeEditor(index: index)
                        }
                        Button {
                            focusedField = nil
                            base.items.append(Medication())
                        } label: {
                            Label("Weiteres Medikament", systemImage: "plus.circle.fill")
                        }
                    }
                    SectionCard("Voreinstellung Notmedikation") {
                        HStack(spacing: 8) {
                            TextField("Medikament", text: $rescue.name)
                                .textFieldStyle(.roundedBorder)
                                .focused($focusedField, equals: .rescueName)
                                .submitLabel(.done)
                                .onSubmit { focusedField = nil }
                            TextField("Menge", text: $rescue.quantity)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                                .focused($focusedField, equals: .rescueAmount)
                                .submitLabel(.done)
                                .onSubmit { focusedField = nil }
                        }
                    }
                    PrimaryAction(title: "Voreinstellungen speichern") {
                        focusedField = nil
                        guard !base.items.isEmpty && base.items.allSatisfy({
                            !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                            !$0.quantity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        }) else {
                            model.errorMessage = "Bitte bei jedem Basis-Medikament eine Bezeichnung und Menge angeben."
                            return
                        }
                        guard base.items.allSatisfy({ item in
                            item.times.allSatisfy { DayDraft.validTime($0) }
                        }) else {
                            model.errorMessage = "Bitte gültige Uhrzeiten der Basismedikation eingeben."
                            return
                        }
                        guard model.updateDefaults(base: base, rescue: rescue,
                                                   expectedBase: loadedBase,
                                                   expectedRescue: loadedRescue) else { return }
                        loadedBase = model.defaultBase
                        loadedRescue = model.defaultRescue
                        savedDefaults = true
                    }
                    if savedDefaults {
                        Label("Voreinstellungen lokal verschlüsselt gespeichert. Synchronisation mit Dropbox: " + model.syncStatus,
                              systemImage: "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(TherDiaTheme.ink)
                    }
                    Text("Basis- und Notmedikations-Voreinstellungen gehören zur gemeinsam verschlüsselten Tagebuchdatei. Andere Geräte übernehmen sie beim nächsten Dropbox-Abgleich. Gerätebezogene Erinnerungen bleiben davon unabhängig.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    SectionCard("Tägliche Tagebuch-Erinnerung", subtitle: "Nur für heute, falls noch kein Eintrag gespeichert wurde") {
                        Toggle("Einmal täglich erinnern", isOn: $reminderSettings.enabled)
                        if reminderSettings.enabled {
                            Text("Erinnerungszeit").font(.subheadline.bold())
                            DatePicker("Uhrzeit", selection: $reminderWheel, displayedComponents: .hourAndMinute)
                                .datePickerStyle(.wheel)
                                .labelsHidden()
                                .frame(maxWidth: .infinity)
                                .accessibilityLabel("Uhrzeit der täglichen Erinnerung")
                            Picker("Art der Erinnerung", selection: $reminderSettings.mode) {
                                ForEach(ReminderMode.allCases) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
                            }
                            .pickerStyle(.menu)
                            if reminderSettings.mode.usesSound {
                                Picker("Erinnerungston", selection: $reminderSettings.tone) {
                                    ForEach(ReminderTone.allCases) { tone in
                                        Text(tone.rawValue).tag(tone)
                                    }
                                }
                                .pickerStyle(.menu)
                                if reminderSettings.tone == .system {
                                    Text("Der iOS-Standardton kann nicht direkt in TherDia vorgespielt werden.")
                                        .font(.caption).foregroundStyle(.secondary)
                                } else {
                                    Button {
                                        previewReminderTone()
                                    } label: {
                                        Label("Ton anhören", systemImage: "play.circle")
                                    }
                                    .font(.subheadline)
                                }
                            }
                            Text("Bei der Benachrichtigung kannst du „Für heute beenden“ oder „In 15 Min.“, „In 30 Min.“ und „In 1 Std.“ wählen.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Button {
                            guard !reminderSaving else { return }
                            reminderSaving = true
                            var newValue = reminderSettings
                            newValue.setWheelValue(reminderWheel)
                            Task {
                                await reminderManager.configure(newValue)
                                reminderSettings = reminderManager.settings
                                reminderWheel = reminderManager.settings.wheelValue
                                reminderSaving = false
                            }
                        } label: {
                            Label(reminderSaving ? "Wird gespeichert …" : "Erinnerungseinstellungen speichern",
                                  systemImage: "bell.badge")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(reminderSaving)
                        Label(reminderManager.authorizationMessage, systemImage: "bell")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("iOS-Mitteilungen müssen erlaubt sein. Reine Tonerinnerungen können je nach iOS-Mitteilungseinstellungen dennoch sichtbar sein. Lautlos-Modus und Fokus können Töne unterdrücken. Nach dem Speichern eines Tages werden geplante Erinnerungen für diesen Tag gelöscht.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Text("Erinnerungen gelten für dieses iPhone. Wenn ein anderes Gerät einen Tag speichert, erkennt dieses iPhone das erst nach dem nächsten Dropbox-Abgleich. iOS kann Erinnerungen nicht bei jedem Alarm im Hintergrund mit Dropbox abgleichen.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    SectionCard("Datenschutz & Geräte") {
                        Label("Dropbox und Offline-Cache: AES-256-GCM", systemImage: "lock.shield")
                        Label("Passphrase und Token: iOS-Schlüsselbund", systemImage: "key")
                        Text("Die gesamte Datenhistorie bleibt auch offline auf diesem Gerät lesbar. Die Passphrase kann bei Verlust nicht zurückgesetzt werden.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button("Dieses Gerät zurücksetzen", role: .destructive) { showReset = true }
                    }
                }
                .padding(16)
            }
            .background(TherDiaTheme.canvas)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: leaveSettings) {
                        Label("Tagebuch", systemImage: "chevron.left")
                    }
                    .accessibilityLabel("Einstellungen verlassen und zum Tagebuch wechseln")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fertig") { focusedField = nil }
                        .accessibilityLabel("Tastatur schließen")
                }
            }
            .onAppear {
                base = model.defaultBase
                rescue = model.defaultRescue
                loadedBase = base
                loadedRescue = rescue
                savedDefaults = false
                reminderSettings = reminderManager.settings
                reminderWheel = reminderManager.settings.wheelValue
                Task { await reminderManager.refresh() }
            }
            .onChange(of: model.defaultBase) { _, latest in
                // Do not discard an edit in progress when another device syncs.
                if base == loadedBase {
                    base = latest
                    loadedBase = latest
                    savedDefaults = false
                }
            }
            .onChange(of: model.defaultRescue) { _, latest in
                if rescue == loadedRescue {
                    rescue = latest
                    loadedRescue = latest
                    savedDefaults = false
                }
            }
            .onDisappear { focusedField = nil }
            .alert("Änderungen noch nicht gespeichert", isPresented: $showLeaveConfirmation) {
                Button("Ohne Speichern zum Tagebuch", role: .destructive) {
                    focusedField = nil
                    selectedTab = .diary
                }
                Button("Weiter bearbeiten", role: .cancel) {}
            } message: {
                Text("Du hast die Medikamenten-Voreinstellungen geändert, aber noch nicht gespeichert. Möchtest du die Änderungen verwerfen?")
            }
            .confirmationDialog("Gerät zurücksetzen?", isPresented: $showReset, titleVisibility: .visible) {
                Button("Lokale Daten und Zugang löschen", role: .destructive) { model.resetThisDevice() }
            } message: {
                Text("Ungesendete Einträge auf diesem Gerät gehen verloren. Die Dropbox-Datei bleibt bestehen. Nur fortfahren, wenn alle Änderungen synchronisiert sind.")
            }
        }
    }
}
