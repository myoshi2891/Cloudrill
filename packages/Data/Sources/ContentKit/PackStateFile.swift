import Foundation
import DomainInterfaces

struct PackStateFile {
    let url: URL
    let fileManager: FileManager
    /// ファイルが無ければ初期状態。読み取りか解析に失敗したら投げる(空とは見なさない)。
    func read() throws(ContentError) -> PackState {
        guard let data = try contents() else { return PackState() }
        return try decode(data)
    }
    /// `read` と同じだが、読み取れて解析できないファイルは `quarantine`(同じディレクトリの未使用の名前)へ移し、
    /// 初期状態を返す(`quarantined` が true)。移したファイルは調査用に残す。読み取り自体の失敗(権限・データ保護など)では移さずに投げる。
    func readQuarantiningCorrupt(to quarantine: URL) throws(ContentError) -> (state: PackState, quarantined: Bool) {
        guard let data = try contents() else { return (PackState(), false) }
        do throws(ContentError) {
            return (try decode(data), false)
        } catch {
            do { try fileManager.moveItem(at: url, to: quarantine) }
            catch { throw .storage("state quarantine failed: \(error)") }
            return (PackState(), true)
        }
    }
    func write(_ state: PackState) throws(ContentError) {
        do {
            try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try encoder.encode(state).write(to: url, options: .atomic)
        } catch { throw .storage("state write failed: \(error)") }
    }
    private func contents() throws(ContentError) -> Data? {
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        do { return try Data(contentsOf: url) }
        catch { throw .storage("state read failed: \(error)") }
    }
    private func decode(_ data: Data) throws(ContentError) -> PackState {
        do { return try JSONDecoder().decode(PackState.self, from: data) }
        catch { throw .storage("state decode failed: \(error)") }
    }
}
