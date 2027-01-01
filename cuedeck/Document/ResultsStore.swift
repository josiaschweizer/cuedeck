import Foundation
import Observation

/// The timer results of one open document. They are kept out of the document value on purpose: SwiftUI registers
/// an undo step for every document change and restores whole snapshots on undo, so results stored there could be
/// taken back with ⌘Z. Results are written to `ResultsJournal` instead and merged into results.json when the document is
/// saved (`CuedeckDocument.files`). Only an explicit reset clears them.
@Observable
final class ResultsStore {
    private(set) var results: [String: Double?] = [:]
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var projectId = ""

    /// Takes the results from the file, or from the journal if it is newer (e.g. after a crash). Returns true when
    /// the journal won.
    @discardableResult
    func load(project: ProjectModel, fileURL: URL?) -> Bool {
        projectId = project.projectId
        var merged = project
        let record = ResultsJournal.load(projectId: project.projectId, fileURL: fileURL)
        let recovered = merged.adoptResults(from: record) && record?.results != project.results
        results = merged.results
        revision = merged.resultsRevision
        // A record found by file path may belong to an older project id; save it under the current one, so the
        // next save merges it.
        if recovered, let record, record.projectId != projectId {
            ResultsJournal.save(
                ResultsJournal.Record(
                    projectId: projectId, revision: revision, results: results, filePath: fileURL?.path,
                    savedAt: .now))
        }
        return recovered
    }

    /// Writes the journal first (the copy that survives a crash), then marks the document as changed.
    func store(_ newResults: [String: Double?], fileURL: URL?) {
        guard newResults != results, !projectId.isEmpty else { return }
        revision += 1
        ResultsJournal.save(
            ResultsJournal.Record(
                projectId: projectId, revision: revision, results: newResults, filePath: fileURL?.path,
                savedAt: .now))
        results = newResults
        DocumentAutosave.markChanged(fileURL)
        DocumentSaving.resultsChanged(fileURL)
    }

    func clear(timers: some Sequence<String>, fileURL: URL?) {
        store(Dictionary(uniqueKeysWithValues: timers.map { ($0, Double?.none) }), fileURL: fileURL)
    }
}
