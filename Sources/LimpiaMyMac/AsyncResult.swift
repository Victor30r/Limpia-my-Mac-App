enum AsyncResult<Success: Sendable>: Sendable {
    case success(Success)
    case failure(String)
}
