import Foundation
import DomainModels

/// 受験が参照する版を、パックの削除対象から除外する。
public protocol PackPinning: Sendable {
    func pin(_ version: String, for examID: ExamID, attemptID: UUID) async throws(ContentError)
    /// 提出済みの受験の固定を、結果・解説を開くための保持へ移す。保持件数を超えた古い受験の固定は外れる。
    func retain(attemptID: UUID, for examID: ExamID) async throws(ContentError)
    func unpin(attemptID: UUID, for examID: ExamID) async throws(ContentError)
    /// 学習データを削除した試験の固定と保持を、すべて外す。受験の記録を消した後に呼ぶ。
    /// 状態が壊れていれば(解析できなければ)、退避して回復する。
    func unpinAll(for examID: ExamID) async throws(ContentError)
    /// 固定か保持が残っている試験(保存先の状態から求める)。カタログから外れた試験も含む。全体の削除で使う。
    /// 状態を読めない試験も、固定が残っている可能性があるので含める。
    func pinnedExamIDs() async throws(ContentError) -> Set<ExamID>
}
