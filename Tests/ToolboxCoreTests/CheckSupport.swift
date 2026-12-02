import Foundation

@MainActor enum CheckState { static var failures = 0 }

@MainActor func expect(_ condition: @autoclosure () -> Bool, file: StaticString = #filePath, line: UInt = #line) {
    if !condition() {
        CheckState.failures += 1
        print("FAIL \(file):\(line): expected true")
    }
}

@MainActor func expectEqual<T: Equatable>(_ actual: T, _ expected: T, file: StaticString = #filePath, line: UInt = #line) {
    if actual != expected {
        CheckState.failures += 1
        print("FAIL \(file):\(line): \(actual) != \(expected)")
    }
}

@MainActor func expectThrowsError<T>(_ expression: @autoclosure () throws -> T, file: StaticString = #filePath, line: UInt = #line) {
    do {
        _ = try expression()
        CheckState.failures += 1
        print("FAIL \(file):\(line): expected an error")
    } catch { }
}
