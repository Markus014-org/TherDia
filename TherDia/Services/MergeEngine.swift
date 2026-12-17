import Foundation

struct SyncConflict: Identifiable, Equatable {
    let dayKey: String
    let field: DiaryField
    let local: FieldRevision
    let remote: FieldRevision

    var id: String { "\(dayKey)|\(field.rawValue)" }
    var newer: FieldRevision { isLocalNewer ? local : remote }
    var older: FieldRevision { isLocalNewer ? remote : local }
    var isLocalNewer: Bool { MergeEngine.isNewer(local, than: remote) }
}

struct MergePlan {
    var merged: DiaryDatabase
    var conflicts: [SyncConflict]
}

enum MergeEngine {
    static let sharedSettingsKey = "@shared-medication-settings"

    // Deterministic tie-breaker protects replicas against identical clocks.
    static func isNewer(_ a: FieldRevision, than b: FieldRevision) -> Bool {
        if a.timestamp != b.timestamp { return a.timestamp > b.timestamp }
        if a.deviceID != b.deviceID { return a.deviceID > b.deviceID }
        return a.changeID > b.changeID
    }

    static func plan(local: DiaryDatabase, remote: DiaryDatabase,
                     lastSyncedShared: [String: String] = [:]) -> MergePlan {
        var merged = remote
        var conflicts: [SyncConflict] = []
        for (day, localDay) in local.days {
            // The reserved settings record uses its own merge below, with a
            // common revision baseline and per-setting conflict approval.
            if day == sharedSettingsKey { continue }
            var result = merged.days[day] ?? DayRecord()
            for (key, localField) in localDay.fields {
                guard let remoteField = result.fields[key] else {
                    result.fields[key] = localField
                    continue
                }
                if remoteField.changeID == localField.changeID { continue }
                if remoteField.value == localField.value {
                    result.fields[key] = isNewer(localField, than: remoteField) ? localField : remoteField
                    continue
                }
                guard let field = DiaryField(rawValue: key) else { continue }
                conflicts.append(SyncConflict(dayKey: day, field: field, local: localField, remote: remoteField))
                // Pending explicit approval, leave remote untouched.
            }
            merged.days[day] = result
        }
        // Medication defaults live inside the same encrypted database but
        // are independent of any diary day. Concurrent conflicting edits
        // require the same explicit per-field approval as diary entries.
        for (key, localField) in local.sharedSettings {
            guard let remoteField = merged.sharedSettings[key] else {
                merged.sharedSettings[key] = localField
                continue
            }
            if remoteField.changeID == localField.changeID { continue }
            if remoteField.value == localField.value {
                merged.sharedSettings[key] = isNewer(localField, than: remoteField)
                    ? localField : remoteField
                continue
            }
            // Standard sync: only the remote setting changed since the last
            // successful shared snapshot, so adopt it silently. Likewise,
            // upload local edits if the remote side stayed unchanged.
            if let baselineID = lastSyncedShared[key] {
                if localField.changeID == baselineID {
                    merged.sharedSettings[key] = remoteField
                    continue
                }
                if remoteField.changeID == baselineID {
                    merged.sharedSettings[key] = localField
                    continue
                }
            }
            guard let field = DiaryField(rawValue: key),
                  field == .sharedBaseMedication || field == .sharedRescueMedication else { continue }
            conflicts.append(SyncConflict(dayKey: sharedSettingsKey,
                                          field: field, local: localField, remote: remoteField))
        }
        conflicts.sort { a, b in
            if a.dayKey != b.dayKey { return a.dayKey > b.dayKey }
            return a.field.rawValue < b.field.rawValue
        }
        return MergePlan(merged: merged, conflicts: conflicts)
    }

    // `acceptNewer` contains IDs of explicitly approved newer revisions.
    // Rejecting one makes the older value a NEW deliberate decision (new clock),
    // preventing stale replicas from silently restoring the rejected value.
    static func resolve(_ plan: MergePlan, acceptNewer: Set<String>, deviceID: String, now: Date = .now) -> DiaryDatabase {
        var result = plan.merged
        for conflict in plan.conflicts {
            if conflict.dayKey == sharedSettingsKey {
                if acceptNewer.contains(conflict.id) {
                    result.sharedSettings[conflict.field.rawValue] = conflict.newer
                } else {
                    var chosen = conflict.older
                    chosen.timestamp = max(now, conflict.newer.timestamp.addingTimeInterval(0.001))
                    chosen.deviceID = deviceID
                    chosen.changeID = UUID().uuidString
                    result.sharedSettings[conflict.field.rawValue] = chosen
                }
                continue
            }
            var day = result.days[conflict.dayKey] ?? DayRecord()
            if acceptNewer.contains(conflict.id) {
                day.fields[conflict.field.rawValue] = conflict.newer
            } else {
                var selected = conflict.older
                selected.timestamp = max(now, conflict.newer.timestamp.addingTimeInterval(0.001))
                selected.deviceID = deviceID
                selected.changeID = UUID().uuidString
                day.fields[conflict.field.rawValue] = selected
            }
            result.days[conflict.dayKey] = day
        }
        return result
    }
}
