import XCTest
import PDFKit
@testable import TherDia

final class TherDiaTests: XCTestCase {
    private func revision(_ value: String, at timestamp: TimeInterval, device: String = "A") -> FieldRevision {
        FieldRevision(value: value, timestamp: Date(timeIntervalSince1970: timestamp),
                      deviceID: device, changeID: UUID().uuidString)
    }

    func testSettingsExitDetectsUnsavedMedicationChanges() {
        let baseline = MedicationList(items: [
            Medication(name: "Basis", quantity: "5 mg", times: ["08:00", "18:00"])
        ])
        let rescue = Medication(name: "Notfall", quantity: "2 mg")
        XCTAssertFalse(SettingsView.hasUnsavedMedicationChanges(
            base: baseline, rescue: rescue,
            loadedBase: baseline, loadedRescue: rescue))

        var updatedBase = baseline
        updatedBase.items[0].times.append("12:00")
        XCTAssertTrue(SettingsView.hasUnsavedMedicationChanges(
            base: updatedBase, rescue: rescue,
            loadedBase: baseline, loadedRescue: rescue))

        XCTAssertTrue(SettingsView.hasUnsavedMedicationChanges(
            base: baseline,
            rescue: Medication(name: "Notfall", quantity: "3 mg"),
            loadedBase: baseline, loadedRescue: rescue))
    }

    func testDifferentFieldsMergeWithoutConflict() {
        var local = DiaryDatabase()
        var remote = DiaryDatabase()
        local.days["2026-11-07"] = DayRecord(fields: [DiaryField.wellbeing.rawValue: revision("0", at: 1)])
        remote.days["2026-11-07"] = DayRecord(fields: [DiaryField.school.rawValue: revision("{}", at: 2)])
        let plan = MergeEngine.plan(local: local, remote: remote)
        XCTAssertTrue(plan.conflicts.isEmpty)
        XCTAssertEqual(plan.merged.days["2026-11-07"]?.fields.count, 2)
    }

    func testSameFieldRequiresApproval() {
        let old = revision("0", at: 10)
        let new = revision("1", at: 20, device: "B")
        let local = DiaryDatabase(days: ["2026-11-07": DayRecord(fields: ["wellbeing": old])])
        let remote = DiaryDatabase(days: ["2026-11-07": DayRecord(fields: ["wellbeing": new])])
        let plan = MergeEngine.plan(local: local, remote: remote)
        XCTAssertEqual(plan.conflicts.count, 1)
        XCTAssertEqual(plan.conflicts.first?.newer.value, "1")
        let accepted = MergeEngine.resolve(plan, acceptNewer: [plan.conflicts[0].id], deviceID: "A")
        XCTAssertEqual(accepted.days["2026-11-07"]?.fields["wellbeing"]?.value, "1")
    }

    func testRejectingNewerCreatesLatestCorrection() {
        let old = revision("0", at: 10)
        let new = revision("1", at: 20)
        let local = DiaryDatabase(days: ["2026-11-07": DayRecord(fields: ["wellbeing": old])])
        let remote = DiaryDatabase(days: ["2026-11-07": DayRecord(fields: ["wellbeing": new])])
        let merged = MergeEngine.resolve(MergeEngine.plan(local: local, remote: remote),
                                         acceptNewer: [], deviceID: "A", now: Date(timeIntervalSince1970: 25))
        XCTAssertEqual(merged.days["2026-11-07"]?.fields["wellbeing"]?.value, "0")
        XCTAssertEqual(merged.days["2026-11-07"]?.fields["wellbeing"]?.timestamp,
                       Date(timeIntervalSince1970: 25))
    }

    func testOldDiaryDatabaseDecodesWithoutSharedMedicationSettings() throws {
        // Old encrypted archives have no "sharedSettings" key.
        let json = #"{"schemaVersion":1,"days":{}}"#
        let db = try XCTUnwrap(DiaryCodec.decode(DiaryDatabase.self, json))
        XCTAssertTrue(db.sharedSettings.isEmpty)
        XCTAssertTrue(db.isEmpty)
        let roundTrip = try DiaryCodec.encode(db)
        XCTAssertNotNil(DiaryCodec.decode(DiaryDatabase.self, roundTrip))
    }

    func testSharedMedicationDefaultsRoundTripInsideEncryptedDiary() throws {
        let base = MedicationList(items: [Medication(
            name: "Basis A", quantity: "5 mg", times: ["08:00", "12:00", "18:00"])])
        let rescue = Medication(name: "Notfall B", quantity: "1 mg")
        var db = DiaryDatabase()
        db.days["2026-12-16"] = DayRecord(fields: [
            DiaryField.wellbeing.rawValue: revision("0", at: 20)
        ])
        db.sharedSettings[DiaryField.sharedBaseMedication.rawValue] =
            revision(try DiaryCodec.encode(base), at: 21)
        db.sharedSettings[DiaryField.sharedRescueMedication.rawValue] =
            revision(try DiaryCodec.encode(rescue), at: 22)
        let encrypted = try CryptoBox.encrypt(db, password: "Testpassphrase für verschlüsseltes Tagebuch")
        XCTAssertFalse(String(decoding: encrypted, as: UTF8.self).contains("Basis A"))
        XCTAssertFalse(String(decoding: encrypted, as: UTF8.self).contains("Notfall B"))
        let restored = try CryptoBox.decrypt(encrypted,
            password: "Testpassphrase für verschlüsseltes Tagebuch")
        XCTAssertEqual(restored, db)
        let loadedBase = try XCTUnwrap(DiaryCodec.decode(
            MedicationList.self, restored.sharedSettings[DiaryField.sharedBaseMedication.rawValue]?.value))
        XCTAssertEqual(loadedBase.items[0].times, ["08:00", "12:00", "18:00"])
        XCTAssertNotNil(restored.days["2026-12-16"])
    }

    func testSharedPresetsSurviveLegacyDiaryDayRoundTrip() throws {
        // Simulates the older app's database shape: it only knows the
        // schemaVersion/days properties, and keeps unknown day keys.
        struct LegacyDiary: Codable {
            var schemaVersion: Int
            var days: [String: DayRecord]
        }
        let base = MedicationList(items: [Medication(
            name: "Basis", quantity: "5 mg", times: ["08:00", "18:00"])])
        var current = DiaryDatabase()
        current.sharedSettings[DiaryField.sharedBaseMedication.rawValue] =
            revision(try DiaryCodec.encode(base), at: 20)
        let json = try DiaryCodec.encode(current)
        let oldReader = try XCTUnwrap(DiaryCodec.decode(LegacyDiary.self, json))
        XCTAssertNotNil(oldReader.days[DiaryDatabase.sharedSettingsDayKey])
        let oldWriter = try DiaryCodec.encode(oldReader)
        let recovered = try XCTUnwrap(DiaryCodec.decode(DiaryDatabase.self, oldWriter))
        XCTAssertEqual(recovered.sharedSettings, current.sharedSettings)
        XCTAssertEqual(recovered.days.count, 1)
        XCTAssertTrue(PDFReportData.selectedDays(in: recovered,
            from: Date(timeIntervalSince1970: 0), through: .now).isEmpty)
    }

    func testOneSidedLocalSharedChangesUploadWithoutConflict() throws {
        let baseline = revision(try DiaryCodec.encode(
            Medication(name: "Notfall", quantity: "1 mg")), at: 10)
        let localNew = revision(try DiaryCodec.encode(
            Medication(name: "Notfall", quantity: "2 mg")), at: 20)
        let key = DiaryField.sharedRescueMedication.rawValue
        let plan = MergeEngine.plan(
            local: DiaryDatabase(sharedSettings: [key: localNew]),
            remote: DiaryDatabase(sharedSettings: [key: baseline]),
            lastSyncedShared: [key: baseline.changeID])
        XCTAssertTrue(plan.conflicts.isEmpty)
        XCTAssertEqual(plan.merged.sharedSettings[key], localNew)
    }

    func testSharedMedicationUpdatesFollowSameDiaryMergeWithoutOverwritingOtherDays() throws {
        let baseline = revision(try DiaryCodec.encode(
            MedicationList(items: [Medication(name: "Basis A", quantity: "5 mg")])), at: 10)
        let changed = revision(try DiaryCodec.encode(
            MedicationList(items: [Medication(name: "Basis A", quantity: "10 mg")])), at: 20, device: "B")
        let rescue = revision(try DiaryCodec.encode(
            Medication(name: "Notfall B", quantity: "1 mg")), at: 11)
        var local = DiaryDatabase()
        local.sharedSettings[DiaryField.sharedBaseMedication.rawValue] = baseline
        local.sharedSettings[DiaryField.sharedRescueMedication.rawValue] = rescue
        local.days["2026-12-15"] = DayRecord(fields: [
            DiaryField.school.rawValue: revision("{}", at: 15)
        ])
        var remote = DiaryDatabase()
        remote.sharedSettings[DiaryField.sharedBaseMedication.rawValue] = changed
        remote.sharedSettings[DiaryField.sharedRescueMedication.rawValue] = rescue
        remote.days["2026-12-16"] = DayRecord(fields: [
            DiaryField.wellbeing.rawValue: revision("0", at: 16)
        ])
        let plan = MergeEngine.plan(
            local: local, remote: remote,
            lastSyncedShared: [DiaryField.sharedBaseMedication.rawValue: baseline.changeID])
        XCTAssertTrue(plan.conflicts.isEmpty)
        XCTAssertEqual(plan.merged.sharedSettings[DiaryField.sharedBaseMedication.rawValue], changed)
        XCTAssertNotNil(plan.merged.days["2026-12-15"])
        XCTAssertNotNil(plan.merged.days["2026-12-16"])
    }

    func testConcurrentSharedMedicationChangesRequirePerFieldApproval() throws {
        let original = revision(try DiaryCodec.encode(
            Medication(name: "Notfall", quantity: "1 mg")), at: 5)
        let localEdit = revision(try DiaryCodec.encode(
            Medication(name: "Notfall", quantity: "2 mg")), at: 10, device: "A")
        let remoteEdit = revision(try DiaryCodec.encode(
            Medication(name: "Notfall", quantity: "3 mg")), at: 12, device: "B")
        let key = DiaryField.sharedRescueMedication.rawValue
        let plan = MergeEngine.plan(
            local: DiaryDatabase(sharedSettings: [key: localEdit]),
            remote: DiaryDatabase(sharedSettings: [key: remoteEdit]),
            lastSyncedShared: [key: original.changeID])
        XCTAssertEqual(plan.conflicts.count, 1)
        let conflict = try XCTUnwrap(plan.conflicts.first)
        XCTAssertEqual(conflict.dayKey, MergeEngine.sharedSettingsKey)
        XCTAssertEqual(conflict.field, .sharedRescueMedication)
        let accepted = MergeEngine.resolve(
            plan, acceptNewer: [conflict.id], deviceID: "A")
        XCTAssertEqual(accepted.sharedSettings[key]?.value, remoteEdit.value)
        let rejected = MergeEngine.resolve(
            plan, acceptNewer: [], deviceID: "A", now: Date(timeIntervalSince1970: 20))
        XCTAssertEqual(rejected.sharedSettings[key]?.value, localEdit.value)
        XCTAssertNotEqual(rejected.sharedSettings[key]?.changeID, localEdit.changeID)
    }

    func testEncryptionAndWrongPassword() throws {
        let sample = DiaryDatabase(days: ["2026-11-07": DayRecord(fields: [
            "people": revision(try DiaryCodec.encode(["Anna", "Ben"]), at: 20)
        ])])
        let encoded = try CryptoBox.encrypt(sample, password: "Lange sichere Passphrase für Test")
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains("Anna"))
        XCTAssertEqual(try CryptoBox.decrypt(encoded, password: "Lange sichere Passphrase für Test"), sample)
        XCTAssertThrowsError(try CryptoBox.decrypt(encoded, password: "Falsches Passwort"))
    }

    func testOldSingleMedicationDecodesAsList() throws {
        let old = try DiaryCodec.encode(Medication(name: "Testmedikament", quantity: "10 mg"))
        let list = try XCTUnwrap(DiaryCodec.decode(MedicationList.self, old))
        XCTAssertEqual(list.items.count, 1)
        XCTAssertEqual(list.items[0].quantity, "10 mg")
        let new = try DiaryCodec.encode(MedicationList(items: [
            Medication(name: "A", quantity: "5 mg"),
            Medication(name: "B", quantity: "2 mg")
        ]))
        XCTAssertEqual(DiaryCodec.decode(MedicationList.self, new)?.items.count, 2)
    }

    func testLegacyWellbeingLoadsAsSingleOptionalEntry() throws {
        let oldRecord = DayRecord(fields: [
            DiaryField.wellbeing.rawValue: revision(try DiaryCodec.encode(Wellbeing.bad), at: 20)
        ])
        var oldDraft = oldRecord.draft()
        // The default empty medication input is not a recorded dose.
        oldDraft.normalize()
        XCTAssertEqual(oldDraft.wellbeingEntries.count, 1)
        XCTAssertEqual(oldDraft.wellbeingEntries[0].value, .bad)
        XCTAssertNil(oldDraft.wellbeingEntries[0].time)
        XCTAssertEqual(oldDraft.wellbeingEntries[0].notes, "")
        XCTAssertNil(oldDraft.validationError)

        let saved = try oldDraft.serializedFields()
        let newer = DayRecord(fields: [
            DiaryField.wellbeing.rawValue: revision(try XCTUnwrap(saved[.wellbeing]), at: 21),
            DiaryField.wellbeingDetails.rawValue: revision(try XCTUnwrap(saved[.wellbeingDetails]), at: 21)
        ])
        XCTAssertEqual(newer.draft().wellbeingEntries, oldDraft.wellbeingEntries)
    }

    func testExtraWellbeingEntriesRequireTimesButNotDescriptions() throws {
        var draft = DayDraft()
        draft.baseMedication.items.removeAll()
        draft.wellbeingEntries = [WellbeingEntry(value: .bad, notes: "Morgens"),
                                 WellbeingEntry(value: .good)]
        XCTAssertTrue(draft.validationError?.contains("Eintrag 1") == true)
        draft.wellbeingEntries[0].time = "08:00"
        XCTAssertTrue(draft.validationError?.contains("Eintrag 2") == true)
        draft.wellbeingEntries[1].time = "18:15"
        XCTAssertNil(draft.validationError)
        let saved = try draft.serializedFields()
        XCTAssertEqual(DiaryCodec.decode(Wellbeing.self, saved[.wellbeing]), .bad)
        let restored = try XCTUnwrap(DiaryCodec.decode([WellbeingEntry].self,
                                                        saved[.wellbeingDetails]))
        XCTAssertEqual(restored.count, 2)
        XCTAssertEqual(restored[0].notes, "Morgens")
        XCTAssertEqual(restored[1].notes, "")
        draft.wellbeingEntries[1].time = "24:00"
        XCTAssertNotNil(draft.validationError)
        draft.wellbeingEntries.removeLast()
        draft.wellbeingEntries[0].time = nil
        XCTAssertNil(draft.validationError)
    }

    func testBaseMedicationIntakeTimesAreBackwardCompatible() throws {
        let legacy = #"{"name":"Basis","quantity":"5 mg"}"#
        let old = try XCTUnwrap(DiaryCodec.decode(Medication.self, legacy))
        XCTAssertEqual(old.name, "Basis")
        XCTAssertTrue(old.times.isEmpty)
        let recorded = Medication(name: "Basis", quantity: "5 mg",
                                  times: ["08:00", "12:00", "18:00"])
        let preset = MedicationList(items: [recorded])
        let encoded = try DiaryCodec.encode(preset)
        let decoded = try XCTUnwrap(DiaryCodec.decode(MedicationList.self, encoded))
        XCTAssertEqual(decoded.items[0].times, ["08:00", "12:00", "18:00"])
        XCTAssertTrue(decoded.summary.contains("18:00"))
        let loaded = DayRecord().draft(fallbackBase: decoded)
        XCTAssertEqual(loaded.baseMedication.items[0].times, recorded.times)
        var wrong = loaded
        wrong.baseMedication.items[0].times = ["25:90"]
        XCTAssertNotNil(wrong.validationError)
    }

    func testOutingDescriptionIsOptionalAndDoesNotTriggerFalseValidation() {
        var draft = DayDraft()
        draft.baseMedication.items.removeAll()
        draft.outing.happened = true
        draft.outing.activity = "  Spaziergang  "
        draft.normalize()
        XCTAssertEqual(draft.outing.activity, "Spaziergang")
        XCTAssertNil(draft.validationError)
        draft.outing.activity = ""
        draft.normalize()
        XCTAssertNil(draft.validationError)
        draft.outing.time = "99:00"
        XCTAssertTrue(draft.validationError?.contains("Uhrzeit der Unternehmung") == true)
    }

    func testMultipleWellbeingEntriesAreUsedInTrend() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-12-10"))
        var draft = DayDraft()
        draft.wellbeingEntries = [
            WellbeingEntry(value: .bad, time: "08:00", notes: "Früh"),
            WellbeingEntry(value: .fairlyGood, time: "13:00", notes: ""),
            WellbeingEntry(value: .good, time: "18:00", notes: "Abend")
        ]
        let fields = try draft.serializedFields()
        var record = DayRecord(fields: [:])
        for (field, value) in fields where field == .wellbeing || field == .wellbeingDetails {
            record.fields[field.rawValue] = revision(value, at: 20)
        }
        let next = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: date))
        let points = ImpactAnalysisData.wellbeingPoints(
            days: [PDFReportDay(date: date, record: record, draft: record.draft())],
            from: date, before: next)
        XCTAssertEqual(points.first(where: { $0.date == ImpactAnalysisData.intakeDate("08:00", on: date) })?.value, 2)
        XCTAssertEqual(points.first(where: { $0.date == ImpactAnalysisData.intakeDate("13:00", on: date) })?.value, 4)
        XCTAssertEqual(points.first(where: { $0.date == ImpactAnalysisData.intakeDate("18:00", on: date) })?.value, 5)
    }

    func testWellbeingNotesFollowPDFPrivacyChoice() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-12-10"))
        var draft = DayDraft()
        draft.baseMedication.items.removeAll()
        draft.wellbeingEntries = [
            WellbeingEntry(value: .bad, time: "08:30", notes: "Privates Stichwort")
        ]
        let serialized = try draft.serializedFields()
        let record = DayRecord(fields: [
            DiaryField.wellbeing.rawValue: revision(try XCTUnwrap(serialized[.wellbeing]), at: 20),
            DiaryField.wellbeingDetails.rawValue: revision(try XCTUnwrap(serialized[.wellbeingDetails]), at: 20)
        ])
        let day = PDFReportDay(date: date, record: record, draft: record.draft())
        for showNotes in [true, false] {
            let options = PDFReportOptions(patientName: "Test", startDate: date, endDate: date,
                                           parts: [.dailyEntries], showNames: false, showNotes: showNotes)
            let url = try PDFReportBuilder.create(days: [day], options: options)
            defer { try? FileManager.default.removeItem(at: url) }
            let pdf = try XCTUnwrap(PDFDocument(url: url))
            XCTAssertEqual((pdf.string ?? "").contains("Privates Stichwort"), showNotes)
        }
    }

    func testOldSchoolEntryPreservesAttendanceMeaning() throws {
        let oldSchool = #"{"attended":false,"online":false,"inPerson":false,"subjects":"Hauptfach"}"#
        let decoded = try XCTUnwrap(DiaryCodec.decode(School.self, oldSchool))
        XCTAssertTrue(decoded.hasSchool)
        XCTAssertFalse(decoded.attended)
        var empty = School()
        empty.hasSchool = false
        let encoded = try DiaryCodec.encode(empty)
        XCTAssertEqual(DiaryCodec.decode(School.self, encoded)?.hasSchool, false)
    }

    func testNewEncounterImpactEncodedSeparately() throws {
        var draft = DayDraft()
        draft.people = ["Anna"]
        draft.peopleImpact = PeopleImpact(affectedWellbeing: true, effect: .good, notes: "Gutes Gespräch")
        let fields = try draft.serializedFields()
        XCTAssertNotNil(fields[.peopleImpact])
        XCTAssertEqual(DiaryCodec.decode(PeopleImpact.self, fields[.peopleImpact])?.effect, .good)
    }
    func testTimedEmergencyMedicationAndLegacyWithoutTime() throws {
        let old = #"{"used":true,"medication":{"name":"Test","quantity":"5 mg"}}"#
        let legacy = try XCTUnwrap(DiaryCodec.decode(RescueMedication.self, old))
        XCTAssertNil(legacy.time)
        let timed = RescueMedication(used: true, medication: Medication(name: "Test", quantity: "5 mg"), time: "08:30")
        let json = try DiaryCodec.encode(timed)
        XCTAssertEqual(DiaryCodec.decode(RescueMedication.self, json)?.time, "08:30")
    }

    func testBothAggressionCategoriesWithSeparateNotes() throws {
        var behavior = AggressiveBehavior()
        behavior.happened = true
        behavior.selfInjurious = true
        behavior.otherAggressive = true
        behavior.selfDescription = "Selbstverletzendes Verhalten"
        behavior.otherDescription = "Fremdaggressives Verhalten"
        let json = try DiaryCodec.encode(behavior)
        let decoded = try XCTUnwrap(DiaryCodec.decode(AggressiveBehavior.self, json))
        XCTAssertTrue(decoded.selfInjurious)
        XCTAssertTrue(decoded.otherAggressive)
        XCTAssertNotEqual(decoded.selfDescription, decoded.otherDescription)
    }

    func testScreenTimeHalfHourAndOptionalValue() throws {
        var draft = DayDraft()
        XCTAssertNil(draft.screenTime.halfHours)
        draft.screenTime.halfHours = 5
        XCTAssertEqual(draft.screenTime.hoursText, "2,5 Stunden")
        let fields = try draft.serializedFields()
        XCTAssertEqual(DiaryCodec.decode(ScreenTime.self, fields[.screenTime])?.halfHours, 5)
        draft.screenTime.halfHours = 0
        XCTAssertEqual(draft.screenTime.hoursText, "0 Stunden")
    }

    func testOlderInjuryFieldIsNotReclassified() throws {
        var old = DiaryDatabase()
        let original = FieldRevision(value: try DiaryCodec.encode(Injuries(happened: true, details: "Alter Eintrag")),
                                     timestamp: .now, deviceID: "device", changeID: UUID().uuidString)
        old.days["2026-11-08"] = DayRecord(fields: [DiaryField.injuries.rawValue: original])
        let record = try XCTUnwrap(old.days["2026-11-08"])
        let draft = record.draft()
        XCTAssertFalse(draft.aggression.happened)
        XCTAssertNil(record.field(.aggression))
        XCTAssertNil(try draft.serializedFields()[.injuries])
        XCTAssertNotNil(record.field(.injuries))
    }

    func testPDFDateRangeDoesNotLeakOtherDays() throws {
        let a = DayRecord(fields: [DiaryField.wellbeing.rawValue: FieldRevision(value: "0", timestamp: .now, deviceID: "a", changeID: "a")])
        let database = DiaryDatabase(days: ["2026-11-01": a, "2026-11-02": a])
        let start = try XCTUnwrap(DiaryCodec.date(from: "2026-11-02"))
        let selected = PDFReportData.selectedDays(in: database, from: start, through: start)
        XCTAssertEqual(selected.count, 1)
    }

    func testGeneratedPDFHasHeaderSelectedPartsAndNoUnselectedDetails() throws {
        let day = DayRecord(fields: [
            DiaryField.wellbeing.rawValue: revision(try DiaryCodec.encode(Wellbeing.good), at: 20),
            DiaryField.screenTime.rawValue: revision(try DiaryCodec.encode(ScreenTime(halfHours: 5)), at: 20)
        ])
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-08"))
        let options = PDFReportOptions(
            patientName: "Testperson",
            startDate: date,
            endDate: date,
            parts: [.overview, .screenTime],
            showNames: false,
            showNotes: false
        )
        let url = try PDFReportBuilder.create(days: [
            PDFReportDay(date: date, record: day, draft: day.draft())
        ], options: options)
        defer { try? FileManager.default.removeItem(at: url) }
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        XCTAssertGreaterThanOrEqual(pdf.pageCount, 1)
        let text = pdf.string ?? ""
        XCTAssertTrue(text.contains("TherDia"))
        XCTAssertTrue(text.contains("Testperson"))
        XCTAssertTrue(text.contains("Bildschirmzeit"))
        XCTAssertFalse(text.contains("Tagebucheinträge nach Datum"))
    }

    func testOptionalRescueTimeValidation() {
        var draft = DayDraft()
        draft.baseMedication = MedicationList(items: [Medication(name: "Basis", quantity: "5 mg")])
        draft.rescueMedication = RescueMedicationList(items: [RescueMedication(used: true,
            medication: Medication(name: "Notmedikament", quantity: "10 mg"), time: nil)])
        draft.normalize()
        XCTAssertNil(draft.validationError)

        draft.rescueMedication.items[0].time = "08:30"
        XCTAssertNil(draft.validationError)
        draft.rescueMedication.items[0].time = "25:70"
        XCTAssertNotNil(draft.validationError)

        draft.rescueMedication.items[0].time = " "
        draft.normalize()
        XCTAssertNil(draft.rescueMedication.items[0].time)
        XCTAssertNil(draft.validationError)
    }

    func testReminderSettingsPersistAndKeepWheelTime() throws {
        var settings = ReminderSettings()
        XCTAssertFalse(settings.enabled)
        settings.enabled = true
        settings.hour = 17
        settings.minute = 45
        settings.mode = .visual
        settings.tone = .bell
        let encoded = try JSONEncoder().encode(settings)
        let restored = try JSONDecoder().decode(ReminderSettings.self, from: encoded)
        XCTAssertEqual(restored.timeLabel, "17:45")
        XCTAssertEqual(restored.mode, .visual)
        XCTAssertFalse(restored.mode.usesSound)
        XCTAssertEqual(restored.tone, .bell)
        let fromWheel = restored.wheelValue
        var updated = restored
        updated.setWheelValue(fromWheel)
        XCTAssertEqual(updated.hour, 17)
        XCTAssertEqual(updated.minute, 45)
    }

    func testNotificationSoundFilesAreBundled() {
        // The XcodeGen-generated app must copy these WAV resources into the app.
        XCTAssertNotNil(Bundle.main.url(forResource: "TherDiaGentle", withExtension: "wav"))
        XCTAssertNotNil(Bundle.main.url(forResource: "TherDiaBell", withExtension: "wav"))
    }

    func testTirednessAfterRescueMedicationIsOptionalAndBackwardCompatible() throws {
        let legacy = #"{"used":true,"medication":{"name":"Notfall","quantity":"5 mg"},"time":"10:30"}"#
        XCTAssertNil(DiaryCodec.decode(RescueMedication.self, legacy)?.tirednessAfter)

        for tired in [false, true] {
            var draft = DayDraft()
            draft.rescueMedication = RescueMedicationList(items: [RescueMedication(
                used: true,
                medication: Medication(name: "Notfall", quantity: "5 mg"),
                time: "10:30",
                tirednessAfter: tired
            )])
            let fields = try draft.serializedFields()
            let restored = try XCTUnwrap(DiaryCodec.decode(
                RescueMedicationList.self, fields[.rescueMedication]))
            XCTAssertEqual(restored.items.first?.tirednessAfter, tired)
            XCTAssertTrue(restored.summary.contains("Müdigkeit als Folge: " + (tired ? "Ja" : "Nein")))

            draft.rescueMedication.items.removeAll()
            draft.normalize()
            XCTAssertFalse(draft.rescueMedication.used)
        }
    }

    func testRescueWellbeingAndNotesAreBackwardCompatible() throws {
        let old = #"{"used":true,"medication":{"name":"Notfall","quantity":"5 mg"},"time":"10:30"}"#
        let legacy = try XCTUnwrap(DiaryCodec.decode(RescueMedication.self, old))
        XCTAssertNil(legacy.wellbeingAfter)
        XCTAssertEqual(legacy.wellbeingNotes, "")

        var draft = DayDraft()
        draft.rescueMedication = RescueMedicationList(items: [RescueMedication(
            used: true, medication: Medication(name: "Notfall", quantity: "5 mg"),
            time: "10:30", wellbeingAfter: .good, wellbeingNotes: "Danach ruhiger"
        )])
        let serialized = try draft.serializedFields()
        let restored = try XCTUnwrap(DiaryCodec.decode(RescueMedicationList.self, serialized[.rescueMedication]))
        XCTAssertEqual(restored.items.first?.wellbeingAfter, .good)
        XCTAssertEqual(restored.items.first?.wellbeingNotes, "Danach ruhiger")
        XCTAssertTrue(restored.summary.contains("Danach ruhiger"))
        draft.rescueMedication.items.removeAll()
        draft.normalize()
        XCTAssertFalse(draft.rescueMedication.used)
        XCTAssertTrue(draft.rescueMedication.items.isEmpty)
    }

    func testRescueMedicationListReadsOldAndNewFormats() throws {
        let legacy = #"{"used":true,"medication":{"name":"Notfall","quantity":"5 mg"},"time":"10:30"}"#
        let old = try XCTUnwrap(DiaryCodec.decode(RescueMedicationList.self, legacy))
        XCTAssertEqual(old.items.count, 1)
        XCTAssertEqual(old.items[0].medication.name, "Notfall")
        XCTAssertEqual(old.items[0].time, "10:30")

        let first = RescueMedication(used: true, medication: Medication(name: "A", quantity: "5 mg"),
                                     time: "08:30", wellbeingAfter: .fairlyGood,
                                     wellbeingNotes: "Erste Einnahme", tirednessAfter: true)
        let second = RescueMedication(used: true, medication: Medication(name: "B", quantity: "10 mg"),
                                      time: "17:45", wellbeingAfter: .bad,
                                      wellbeingNotes: "Zweite Einnahme", tirednessAfter: false)
        let list = RescueMedicationList(items: [first, second])
        let json = try DiaryCodec.encode(list)
        let decoded = try XCTUnwrap(DiaryCodec.decode(RescueMedicationList.self, json))
        XCTAssertEqual(decoded, list)
        XCTAssertTrue(decoded.summary.contains("Erste Einnahme"))
        XCTAssertTrue(decoded.summary.contains("Zweite Einnahme"))
        XCTAssertEqual(try DiaryCodec.encode(RescueMedicationList(items: [first])),
                       try DiaryCodec.encode(first))
        XCTAssertEqual(DiaryCodec.decode(RescueMedicationList.self, #"{"used":false}"#)?.items.count, 0)
    }

    func testAllRescueMedicationEntriesAreValidated() {
        var draft = DayDraft()
        draft.baseMedication = MedicationList(items: [Medication(name: "Basis", quantity: "5 mg")])
        draft.rescueMedication = RescueMedicationList(items: [
            RescueMedication(used: true, medication: Medication(name: "A", quantity: "5 mg"), time: "08:30"),
            RescueMedication(used: true, medication: Medication(name: "B", quantity: "10 mg"), time: "25:70")
        ])
        draft.normalize()
        XCTAssertNotNil(draft.validationError)
        draft.rescueMedication.items[1].time = "17:30"
        XCTAssertNil(draft.validationError)
        draft.rescueMedication.items[1].medication.name = " "
        draft.normalize()
        XCTAssertTrue(draft.validationError?.contains("Notmedikation 2") == true)
    }

    func testImpactCategoriesHaveDistinctFixedColors() {
        let categories = ImpactSeries.selectable
        XCTAssertEqual(categories.count, 8)
        let rgb: [[Int]] = categories.map { category in
            let color = UIColor(ImpactTrendPalette.color(for: category))
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            XCTAssertTrue(color.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
            return [red, green, blue].map { Int(($0 * 255).rounded()) }
        }
        XCTAssertEqual(Set(rgb.map { $0.map(String.init).joined(separator: ",") }).count,
                       categories.count, "Each event needs a unique color in both chart and legend")
    }

    func testRescueDoseMarkersCountIsPerEntry() {
        let list = RescueMedicationList(items: [
            RescueMedication(used: true, medication: Medication(name: "Alpha", quantity: "1 mg")),
            RescueMedication(used: true, medication: Medication(name: "Beta", quantity: "2 mg")),
            RescueMedication(used: true, medication: Medication(name: "Gamma", quantity: "3 mg"))
        ])
        XCTAssertEqual(list.items.indices.count, 3)
        XCTAssertTrue(list.used)
    }

    func testMultipleRescueMedicationsAppearInPDF() throws {
        let entries = RescueMedicationList(items: [
            RescueMedication(used: true, medication: Medication(name: "Alpha", quantity: "1 mg"),
                             time: "08:00", wellbeingNotes: "Notiz A"),
            RescueMedication(used: true, medication: Medication(name: "Beta", quantity: "2 mg"),
                             time: "19:00", wellbeingNotes: "Notiz B")
        ])
        let record = DayRecord(fields: [
            DiaryField.rescueMedication.rawValue: revision(try DiaryCodec.encode(entries), at: 20)
        ])
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-08"))
        let options = PDFReportOptions(
            patientName: "Testperson", startDate: date, endDate: date,
            parts: [.emergency], showNames: false, showNotes: true
        )
        let url = try PDFReportBuilder.create(
            days: [PDFReportDay(date: date, record: record, draft: record.draft())], options: options)
        defer { try? FileManager.default.removeItem(at: url) }
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        let text = pdf.string ?? ""
        XCTAssertTrue(text.contains("Alpha"))
        XCTAssertTrue(text.contains("Beta"))
        XCTAssertTrue(text.contains("Notiz A"))
        XCTAssertTrue(text.contains("Notiz B"))
    }

    func testReminderSchedulesHalfHourlyAfterInitialAlertWithoutAppRunning() throws {
        let calendar = Calendar(identifier: .gregorian)
        let day = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 0, minute: 0)))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 20, minute: 5)))
        let times = ReminderSchedule.dates(on: day, hour: 20, minute: 0, now: now, calendar: calendar)
        XCTAssertGreaterThanOrEqual(times.count, 6)
        XCTAssertEqual(calendar.component(.hour, from: times[0]), 20)
        XCTAssertEqual(calendar.component(.minute, from: times[0]), 30)
        XCTAssertEqual(times[1].timeIntervalSince(times[0]), 30 * 60)
    }

    func testReminderSnoozeIsReplannedFromChosenTime() throws {
        let calendar = Calendar(identifier: .gregorian)
        let day = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10)))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 20, minute: 5)))
        let snooze = now.addingTimeInterval(15 * 60)
        let times = ReminderSchedule.dates(on: day, hour: 20, minute: 0, now: now,
                                          snoozeUntil: snooze, calendar: calendar)
        XCTAssertEqual(times.first, snooze)
        XCTAssertEqual(times[1].timeIntervalSince(times[0]), 30 * 60)
        let nextDay = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: day))
        XCTAssertTrue(times.allSatisfy { $0 < nextDay })
    }

    func testImpactTrendPeriodsAndMissingValues() throws {
        let calendar = Calendar.current
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 28)))
        XCTAssertEqual(
            calendar.dateComponents([.day], from: ImpactTrendPeriod.last14.start(reference: date),
                                    to: date).day, 13)
        XCTAssertEqual(
            calendar.dateComponents([.day], from: ImpactTrendPeriod.last90.start(reference: date),
                                    to: date).day, 89)

        let wellbeing = try DiaryCodec.encode(Wellbeing.good)
        let record = DayRecord(fields: [
            DiaryField.wellbeing.rawValue: revision(wellbeing, at: 20)
        ])
        let day = PDFReportDay(date: date, record: record, draft: record.draft())
        XCTAssertNil(ImpactAnalysisData.metric(for: .school, day: day))
        XCTAssertNil(ImpactAnalysisData.metric(for: .screenTime, day: day))
        XCTAssertNil(ImpactAnalysisData.metric(for: .aggression, day: day))
        XCTAssertEqual(ImpactAnalysisData.metric(for: .wellbeing, day: day), 5)
    }

    func testImpactEncodedSchoolAndTherapyValues() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-28"))
        var draft = DayDraft()
        draft.school.hasSchool = true
        draft.school.attended = true
        draft.school.online = true
        draft.therapy = Therapy(scheduled: true, kind: .kjp, participated: true)
        let record = DayRecord(fields: [
            DiaryField.school.rawValue: revision(try DiaryCodec.encode(draft.school), at: 20),
            DiaryField.therapy.rawValue: revision(try DiaryCodec.encode(draft.therapy), at: 20)
        ])
        var day = PDFReportDay(date: date, record: record, draft: draft)
        XCTAssertEqual(ImpactAnalysisData.metric(for: .school, day: day), 1.5)
        XCTAssertEqual(ImpactAnalysisData.metric(for: .therapy, day: day), 1)
        draft.school.inPerson = true
        draft.therapy.kind = .ass
        day = PDFReportDay(date: date, record: record, draft: draft)
        XCTAssertEqual(ImpactAnalysisData.metric(for: .school, day: day), 2.5)
        XCTAssertEqual(ImpactAnalysisData.metric(for: .therapy, day: day), 2)
    }

    func testImpactCountsEachEmergencyMedication() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-28"))
        var draft = DayDraft()
        draft.rescueMedication = RescueMedicationList(items: [
            RescueMedication(used: true, medication: Medication(name: "A", quantity: "1")),
            RescueMedication(used: true, medication: Medication(name: "B", quantity: "1"))
        ])
        let record = DayRecord(fields: [
            DiaryField.rescueMedication.rawValue: revision(try DiaryCodec.encode(draft.rescueMedication), at: 20)
        ])
        let day = PDFReportDay(date: date, record: record, draft: draft)
        XCTAssertEqual(ImpactAnalysisData.metric(for: .rescueMedication, day: day), 2)
    }

    func testImpactSchoolAndTherapyEncodingsAllVariants() throws {
        var draft = DayDraft()
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-29"))
        let fields = DayRecord(fields: [
            DiaryField.school.rawValue: revision("{}", at: 20),
            DiaryField.therapy.rawValue: revision("{}", at: 20)
        ])
        func day() -> PDFReportDay { PDFReportDay(date: date, record: fields, draft: draft) }
        XCTAssertEqual(ImpactAnalysisData.metric(for: .school, day: day()), 0)
        draft.school.hasSchool = true
        XCTAssertEqual(ImpactAnalysisData.metric(for: .school, day: day()), 0.5)
        draft.school.attended = true
        draft.school.online = true
        draft.school.subjects = .others
        XCTAssertEqual(ImpactAnalysisData.metric(for: .school, day: day()), 1)
        draft.school.subjects = .main
        XCTAssertEqual(ImpactAnalysisData.metric(for: .school, day: day()), 1.5)
        draft.school.inPerson = true
        draft.school.subjects = .others
        XCTAssertEqual(ImpactAnalysisData.metric(for: .school, day: day()), 2)
        draft.school.subjects = .mainAndOthers
        XCTAssertEqual(ImpactAnalysisData.metric(for: .school, day: day()), 2.5)

        XCTAssertNil(ImpactAnalysisData.metric(for: .therapy, day: day()))
        draft.therapy.scheduled = true
        draft.therapy.kind = .kjp
        XCTAssertEqual(ImpactAnalysisData.metric(for: .therapy, day: day()), 0.5)
        draft.therapy.participated = true
        XCTAssertEqual(ImpactAnalysisData.metric(for: .therapy, day: day()), 1)
        draft.therapy.kind = .ass
        XCTAssertEqual(ImpactAnalysisData.metric(for: .therapy, day: day()), 2)
        draft.therapy.participated = false
        XCTAssertEqual(ImpactAnalysisData.metric(for: .therapy, day: day()), 1.5)
    }

    func testImpactPeopleAndHours() throws {
        var draft = DayDraft()
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-29"))
        let record = DayRecord(fields: [
            DiaryField.people.rawValue: revision("[]", at: 20),
            DiaryField.screenTime.rawValue: revision("{}", at: 20)
        ])
        func day() -> PDFReportDay { PDFReportDay(date: date, record: record, draft: draft) }
        XCTAssertEqual(ImpactAnalysisData.metric(for: .encounters, day: day()), 0)
        draft.people = ["A", "B", "C"]
        XCTAssertEqual(ImpactAnalysisData.metric(for: .encounters, day: day()), 1.5)
        draft.screenTime.halfHours = 5
        XCTAssertEqual(ImpactAnalysisData.metric(for: .screenTime, day: day()), 2.5)
    }

    func testEncounterClockTimePersistsAndLegacyEntriesStillDecode() throws {
        let oldJSON = #"{"affectedWellbeing":true,"effect":0,"notes":"Gut"}"#
        let legacy = try XCTUnwrap(DiaryCodec.decode(PeopleImpact.self, oldJSON))
        XCTAssertNil(legacy.time)

        var draft = DayDraft()
        draft.baseMedication.items.removeAll()
        draft.people = ["Anna", "Ben"]
        draft.peopleImpact.time = "15:30"
        XCTAssertNil(draft.validationError)
        let fields = try draft.serializedFields()
        XCTAssertEqual(
            DiaryCodec.decode(PeopleImpact.self, fields[.peopleImpact])?.time, "15:30")
        draft.peopleImpact.time = "32:99"
        XCTAssertNotNil(draft.validationError)
        draft.peopleImpact.time = "   "
        draft.normalize()
        XCTAssertNil(draft.peopleImpact.time)
        draft.people.removeAll()
        draft.peopleImpact.time = "11:00"
        draft.normalize()
        XCTAssertNil(draft.peopleImpact.time)
    }

    func testSchoolTherapyEncounterAndScreenTimeIntervalBars() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-29"))
        var draft = DayDraft()
        draft.school.hasSchool = true
        draft.school.attended = true
        draft.school.inPerson = true
        draft.therapy.scheduled = true
        draft.therapy.kind = .kjp
        draft.therapy.participated = true
        draft.people = ["Anna", "Ben"]
        draft.peopleImpact.time = "16:30"
        draft.screenTime.halfHours = 5
        let record = DayRecord(fields: [
            DiaryField.school.rawValue: revision(try DiaryCodec.encode(draft.school), at: 20),
            DiaryField.therapy.rawValue: revision(try DiaryCodec.encode(draft.therapy), at: 20),
            DiaryField.people.rawValue: revision(try DiaryCodec.encode(draft.people), at: 20),
            DiaryField.peopleImpact.rawValue: revision(try DiaryCodec.encode(draft.peopleImpact), at: 20),
            DiaryField.screenTime.rawValue: revision(try DiaryCodec.encode(draft.screenTime), at: 20)
        ])
        var db = DiaryDatabase()
        db.days[DiaryCodec.dateKey(date)] = record
        let selected: Set<ImpactSeries> = [.school, .therapy, .encounters, .screenTime]
        let points = ImpactAnalysisData.points(database: db, from: date, through: date, selected: selected)
        func bar(_ series: ImpactSeries) throws -> ImpactPoint {
            try XCTUnwrap(points.first(where: { $0.series == series }))
        }
        let school = try bar(.school)
        XCTAssertEqual(Calendar.current.component(.hour, from: school.date), 8)
        XCTAssertEqual(Calendar.current.component(.hour, from: try XCTUnwrap(school.endDate)), 14)
        XCTAssertEqual(school.value, 2.5)
        let kjp = try bar(.therapy)
        XCTAssertEqual(Calendar.current.component(.hour, from: kjp.date), 12)
        XCTAssertEqual(Calendar.current.component(.hour, from: try XCTUnwrap(kjp.endDate)), 15)
        XCTAssertEqual(kjp.value, 1)
        let encounter = try bar(.encounters)
        XCTAssertEqual(Calendar.current.component(.hour, from: encounter.date), 16)
        XCTAssertEqual(Calendar.current.component(.minute, from: encounter.date), 30)
        XCTAssertEqual(try XCTUnwrap(encounter.endDate).timeIntervalSince(encounter.date), 10800)
        XCTAssertEqual(encounter.value, 1.25)
        let screen = try bar(.screenTime)
        XCTAssertEqual(screen.value, 2.5)
        XCTAssertEqual(Calendar.current.component(.hour, from: screen.date), 0)
        XCTAssertEqual(try XCTUnwrap(screen.endDate).timeIntervalSince(screen.date), 86400)

        draft.therapy.kind = .ass
        let assDay = PDFReportDay(date: date, record: record, draft: draft)
        let ass = try XCTUnwrap(ImpactAnalysisData.eventWindow(for: .therapy, day: assDay))
        XCTAssertEqual(Calendar.current.component(.hour, from: ass.start), 8)
        XCTAssertEqual(Calendar.current.component(.hour, from: ass.end), 11)
    }

    func testWellbeingRemainsConstantUntilChangeAndFillsWholeDay() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-29"))
        var draft = DayDraft()
        draft.wellbeing = .bad
        draft.outing = Outing(happened: true, activity: "Ausflug", time: "14:30",
                              affectedWellbeing: true, effect: .good)
        let record = DayRecord(fields: [
            DiaryField.wellbeing.rawValue: revision(try DiaryCodec.encode(draft.wellbeing), at: 20),
            DiaryField.outing.rawValue: revision(try DiaryCodec.encode(draft.outing), at: 20)
        ])
        let day = PDFReportDay(date: date, record: record, draft: draft)
        let end = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: date))
        let points = ImpactAnalysisData.wellbeingPoints(days: [day], from: date, before: end)
        XCTAssertGreaterThan(points.count, 20)
        XCTAssertEqual(points.first?.date, date)
        XCTAssertEqual(points.first?.value, 2)
        let peak = try XCTUnwrap(ImpactAnalysisData.intakeDate("11:15", on: date))
        XCTAssertEqual(points.first(where: { $0.date == peak })?.value, 2)
        let change = try XCTUnwrap(ImpactAnalysisData.intakeDate("14:30", on: date))
        XCTAssertEqual(points.first(where: { $0.date == change })?.value, 5)
        let midway = try XCTUnwrap(ImpactAnalysisData.intakeDate("12:40", on: date))
        let halfway = try XCTUnwrap(points.first(where: { $0.date == midway })?.value)
        XCTAssertGreaterThan(halfway, 2)
        XCTAssertLessThan(halfway, 5)
        XCTAssertEqual(points.last?.date, end.addingTimeInterval(-1))
        XCTAssertEqual(points.last?.value, 5)
    }

    func testWellbeingWithoutChangesPeaksAtNoonAndStaysFlat() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-29"))
        var draft = DayDraft()
        draft.wellbeing = .fairlyGood
        let record = DayRecord(fields: [
            DiaryField.wellbeing.rawValue: revision(try DiaryCodec.encode(draft.wellbeing), at: 20)
        ])
        let end = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: date))
        let points = ImpactAnalysisData.wellbeingPoints(
            days: [PDFReportDay(date: date, record: record, draft: draft)],
            from: date, before: end)
        let noon = try XCTUnwrap(ImpactAnalysisData.intakeDate("12:00", on: date))
        XCTAssertTrue(points.contains { $0.date == noon && $0.value == 4 })
        XCTAssertTrue(points.allSatisfy { abs($0.value - 4) < 0.00001 })
    }

    func testWellbeingPeakMidwayBetweenEightAndFirstChange() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-29"))
        var draft = DayDraft()
        draft.wellbeing = .bad
        draft.outing = Outing(happened: true, activity: "Ausflug", time: "16:00",
                              affectedWellbeing: true, effect: .good)
        let record = DayRecord(fields: [
            DiaryField.wellbeing.rawValue: revision(try DiaryCodec.encode(draft.wellbeing), at: 20),
            DiaryField.outing.rawValue: revision(try DiaryCodec.encode(draft.outing), at: 20)
        ])
        let end = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: date))
        let points = ImpactAnalysisData.wellbeingPoints(
            days: [PDFReportDay(date: date, record: record, draft: draft)],
            from: date, before: end)
        let midday = try XCTUnwrap(ImpactAnalysisData.intakeDate("12:00", on: date))
        let change = try XCTUnwrap(ImpactAnalysisData.intakeDate("16:00", on: date))
        XCTAssertEqual(points.first(where: { $0.date == midday })?.value, 2)
        XCTAssertEqual(points.first(where: { $0.date == change })?.value, 5)
        let between = try XCTUnwrap(ImpactAnalysisData.intakeDate("14:00", on: date))
        let value = try XCTUnwrap(points.first(where: { $0.date == between })?.value)
        XCTAssertGreaterThan(value, 2)
        XCTAssertLessThan(value, 5)
    }

    func testUntimedOutingIsPlacedAtFourteenOClock() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-29"))
        var draft = DayDraft()
        draft.wellbeing = .bad
        draft.outing = Outing(happened: true, activity: "Spaziergang",
                              affectedWellbeing: true, effect: .good)
        let record = DayRecord(fields: [
            DiaryField.wellbeing.rawValue: revision(try DiaryCodec.encode(draft.wellbeing), at: 20),
            DiaryField.outing.rawValue: revision(try DiaryCodec.encode(draft.outing), at: 20)
        ])
        var db = DiaryDatabase()
        db.days[DiaryCodec.dateKey(date)] = record
        let expected = try XCTUnwrap(ImpactAnalysisData.intakeDate("14:00", on: date))
        let points = ImpactAnalysisData.points(database: db, from: date,
                                               through: date, selected: [.outing])
        XCTAssertEqual(points.first(where: { $0.series == .outing })?.date, expected)
        XCTAssertEqual(points.first(where: {
            $0.series == .wellbeing && $0.date == expected })?.value, 5)
    }

    func testBaseMedicationReferenceDisplaysWithNonNumericButIdenticalAmount() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-29"))
        let medication = MedicationList(items: [Medication(name: "Basis", quantity: "1/2 Tablette")])
        let record = DayRecord(fields: [
            DiaryField.baseMedication.rawValue: revision(try DiaryCodec.encode(medication), at: 20)
        ])
        let day = PDFReportDay(date: date, record: record, draft: record.draft())
        let end = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 3, to: date))
        let points = ImpactAnalysisData.basePoints(days: [day], reference: MedicationList(),
                                                   from: date, before: end)
        XCTAssertFalse(points.isEmpty)
        XCTAssertEqual(points.first?.value, 2)
        XCTAssertEqual(points.last?.value, 2)
        XCTAssertEqual(ImpactAnalysisData.relativeAmount(
            medication.items, reference: medication.items), 2)
    }

    func testImpactRescueTimeProfileAndOverlappingEffects() throws {
        XCTAssertEqual(ImpactAnalysisData.rescueEffect(elapsedHours: -1), 0)
        XCTAssertEqual(ImpactAnalysisData.rescueEffect(elapsedHours: 0), 0)
        XCTAssertEqual(ImpactAnalysisData.rescueEffect(elapsedHours: 0.75), 0.5, accuracy: 0.001)
        XCTAssertEqual(ImpactAnalysisData.rescueEffect(elapsedHours: 1.5), 1)
        XCTAssertEqual(ImpactAnalysisData.rescueEffect(elapsedHours: 20), 1)
        XCTAssertEqual(ImpactAnalysisData.rescueEffect(elapsedHours: 20.75), 0.5, accuracy: 0.001)
        XCTAssertEqual(ImpactAnalysisData.rescueEffect(elapsedHours: 21.5), 0)
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-29"))
        let standard = Medication(name: "Notfall", quantity: "10 mg")
        let list = RescueMedicationList(items: [
            RescueMedication(used: true, medication: standard, time: "08:00"),
            RescueMedication(used: true, medication: standard, time: "09:00")
        ])
        let record = DayRecord(fields: [
            DiaryField.rescueMedication.rawValue: revision(try DiaryCodec.encode(list), at: 20)
        ])
        let day = PDFReportDay(date: date, record: record, draft: record.draft())
        let lower = date
        let upper = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 2, to: date))
        let points = ImpactAnalysisData.rescuePoints(days: [day], reference: standard,
                                                     from: lower, before: upper)
        let time = try XCTUnwrap(ImpactAnalysisData.intakeDate("09:30", on: date))
        XCTAssertEqual(points.first(where: { $0.date == time })?.value ?? -1, 1 + (0.5 / 1.5), accuracy: 0.001)
    }

    func testSavedDayCanExplicitlyHaveNoBaseMedication() throws {
        var draft = DayDraft()
        draft.baseMedication.items.removeAll()
        XCTAssertNil(draft.validationError)
        let fields = try draft.serializedFields()
        let decoded = try XCTUnwrap(DiaryCodec.decode(MedicationList.self, fields[.baseMedication]))
        XCTAssertTrue(decoded.items.isEmpty)
        draft.baseMedication.items.append(Medication(name: "Nur Name", quantity: ""))
        XCTAssertNotNil(draft.validationError)
    }

    func testImpactBaseDoseReferenceAndUnknownUnits() {
        let baseline = [Medication(name: "A", quantity: "10 mg")]
        XCTAssertEqual(ImpactAnalysisData.relativeAmount(
            [Medication(name: "A", quantity: "5 mg")], reference: baseline), 1)
        XCTAssertEqual(ImpactAnalysisData.relativeAmount(
            [Medication(name: "A", quantity: "20 mg")], reference: baseline), 4)
        XCTAssertEqual(ImpactAnalysisData.relativeAmount([], reference: baseline), 0)
        XCTAssertNil(ImpactAnalysisData.relativeAmount(
            [Medication(name: "B", quantity: "10 mg")], reference: baseline))
        XCTAssertNil(ImpactAnalysisData.relativeAmount(
            [Medication(name: "A", quantity: "5 ml")], reference: baseline))
    }

    func testBaseMedicationHalfDoseThenMissingDayDecaysOverFollowingDay() throws {
        let start = try XCTUnwrap(DiaryCodec.date(from: "2026-11-25"))
        let second = try XCTUnwrap(DiaryCodec.date(from: "2026-11-26"))
        let third = try XCTUnwrap(DiaryCodec.date(from: "2026-11-27"))
        let fourth = try XCTUnwrap(DiaryCodec.date(from: "2026-11-28"))
        let fifth = try XCTUnwrap(DiaryCodec.date(from: "2026-11-29"))
        let ref = MedicationList(items: [Medication(name: "Basis", quantity: "10 mg")])
        func day(_ date: Date, amount: String?) throws -> PDFReportDay {
            let record: DayRecord
            if let amount {
                let med = MedicationList(items: [Medication(name: "Basis", quantity: amount)])
                record = DayRecord(fields: [
                    DiaryField.baseMedication.rawValue: revision(try DiaryCodec.encode(med), at: 20)
                ])
            } else {
                // A diary day exists, but base medication was not recorded.
                record = DayRecord(fields: [
                    DiaryField.wellbeing.rawValue: revision("0", at: 20)
                ])
            }
            return PDFReportDay(date: date, record: record, draft: record.draft())
        }
        let days = [try day(start, amount: "10 mg"), try day(second, amount: "5 mg"),
                    try day(third, amount: nil)]
        let upper = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: fifth))
        let points = ImpactAnalysisData.basePoints(days: days, reference: ref,
                                                   from: start, before: upper)
        XCTAssertEqual(points.first(where: { $0.date == third })?.value, 2)
        XCTAssertEqual(points.first(where: { $0.date == fourth })?.value, 1)
        XCTAssertEqual(points.first(where: { $0.date == fifth })?.value, 0)
    }

    func testOptionalOutingTimeBackwardsCompatibleAndValidated() throws {
        let oldJSON = #"{"happened":true,"activity":"Spaziergang","affectedWellbeing":true,"effect":0,"notes":"Danach besser"}"#
        let legacy = try XCTUnwrap(DiaryCodec.decode(Outing.self, oldJSON))
        XCTAssertNil(legacy.time)
        XCTAssertEqual(legacy.activity, "Spaziergang")

        var draft = DayDraft()
        draft.baseMedication.items.removeAll()
        draft.outing = legacy
        draft.outing.time = "15:45"
        XCTAssertNil(draft.validationError)
        let fields = try draft.serializedFields()
        let restored = try XCTUnwrap(DiaryCodec.decode(Outing.self, fields[.outing]))
        XCTAssertEqual(restored.time, "15:45")
        draft.outing.time = "25:90"
        XCTAssertNotNil(draft.validationError)
        draft.outing.time = " "
        draft.normalize()
        XCTAssertNil(draft.outing.time)
        XCTAssertNil(draft.validationError)
        draft.outing.happened = false
        draft.outing.time = "09:30"
        draft.normalize()
        XCTAssertNil(draft.outing.time)
    }

    func testTimedOutingMarkerAndWellbeingUpdateAppearAtSelectedHour() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-29"))
        var draft = DayDraft()
        draft.wellbeing = .bad
        draft.outing = Outing(happened: true, activity: "Ausflug", time: "14:30",
                              affectedWellbeing: true, effect: .good)
        let record = DayRecord(fields: [
            DiaryField.wellbeing.rawValue: revision(try DiaryCodec.encode(draft.wellbeing), at: 20),
            DiaryField.outing.rawValue: revision(try DiaryCodec.encode(draft.outing), at: 20)
        ])
        var db = DiaryDatabase()
        db.days[DiaryCodec.dateKey(date)] = record
        let expected = try XCTUnwrap(ImpactAnalysisData.intakeDate("14:30", on: date))
        let points = ImpactAnalysisData.points(database: db, from: date, through: date,
                                               selected: [.outing])
        XCTAssertEqual(points.first(where: { $0.series == .outing })?.date, expected)
        XCTAssertEqual(points.first(where: { $0.series == .wellbeing && $0.date == expected })?.value, 5)
    }

    func testImpactWellbeingReplacementAtTwoHoursAndOutingMarker() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-11-29"))
        var draft = DayDraft()
        draft.wellbeing = .bad
        draft.rescueMedication = RescueMedicationList(items: [
            RescueMedication(used: true, medication: Medication(name: "A", quantity: "5 mg"),
                             time: "08:00", wellbeingAfter: .good)
        ])
        draft.outing = Outing(happened: true, activity: "Spaziergang",
                             affectedWellbeing: true, effect: .fairlyGood)
        let record = DayRecord(fields: [
            DiaryField.wellbeing.rawValue: revision(try DiaryCodec.encode(draft.wellbeing), at: 20),
            DiaryField.rescueMedication.rawValue: revision(try DiaryCodec.encode(draft.rescueMedication), at: 20),
            DiaryField.outing.rawValue: revision(try DiaryCodec.encode(draft.outing), at: 20)
        ])
        let day = PDFReportDay(date: date, record: record, draft: draft)
        let points = ImpactAnalysisData.wellbeingPoints(days: [day], from: date,
            before: Calendar.current.date(byAdding: .day, value: 1, to: date)!)
        let after = ImpactAnalysisData.intakeDate("10:00", on: date)!
        XCTAssertEqual(points.first(where: { $0.date == date })?.value, 2)
        XCTAssertEqual(points.first(where: { $0.date == after })?.value, 5)
        XCTAssertEqual(points.last?.value, 4)
    }

    func testTestFlightVersionComparisonForSameMarketingVersion() {
        XCTAssertTrue(TestFlightVersionLogic.isNewer(
            availableVersion: "1.0.0", availableBuild: "12",
            installedVersion: "1.0.0", installedBuild: "9"))
        XCTAssertFalse(TestFlightVersionLogic.isNewer(
            availableVersion: "1.0.0", availableBuild: "9",
            installedVersion: "1.0.0", installedBuild: "9"))
        XCTAssertFalse(TestFlightVersionLogic.isNewer(
            availableVersion: "1.0.0", availableBuild: "8",
            installedVersion: "1.0.0", installedBuild: "9"))
    }

    func testTestFlightVersionComparisonAcrossMarketingVersions() {
        XCTAssertTrue(TestFlightVersionLogic.isNewer(
            availableVersion: "1.1.0", availableBuild: "1",
            installedVersion: "1.0.0", installedBuild: "99"))
        XCTAssertFalse(TestFlightVersionLogic.isNewer(
            availableVersion: "1.0.0", availableBuild: "99",
            installedVersion: "1.1.0", installedBuild: "1"))
        XCTAssertFalse(TestFlightVersionLogic.isNewer(
            availableVersion: "invalid", availableBuild: "20",
            installedVersion: "1.0.0", installedBuild: "1"))
    }

}
