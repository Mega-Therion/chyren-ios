import Foundation

/// Value-only guards for AVFoundation delegate callbacks delivered across actor isolation.
public enum AudioDelegateCompletionGuard {
    public static func shouldHandleRecorder(
        completedRecorderID: ObjectIdentifier,
        currentRecorderID: ObjectIdentifier?,
        isRecording: Bool
    ) -> Bool {
        isRecording && completedRecorderID == currentRecorderID
    }

    public static func shouldHandlePlayer(
        completedPlayerID: ObjectIdentifier,
        currentPlayerID: ObjectIdentifier?,
        completionOperationID: UInt64?,
        currentOperationID: UInt64
    ) -> Bool {
        completedPlayerID == currentPlayerID && completionOperationID == currentOperationID
    }
}
