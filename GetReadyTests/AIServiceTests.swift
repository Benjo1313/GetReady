import Testing
import Foundation
@testable import GetReady

// MARK: - Mock HTTP Client

final class MockHTTPClient: HTTPClient, @unchecked Sendable {
    var stubbedData: Data = Data()
    var stubbedResponse: URLResponse = HTTPURLResponse(
        url: URL(string: "https://api.deepseek.com")!,
        statusCode: 200,
        httpVersion: nil,
        headerFields: nil
    )!
    var capturedRequest: URLRequest?

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        capturedRequest = request
        return (stubbedData, stubbedResponse)
    }
}

final class ErrorHTTPClient: HTTPClient, @unchecked Sendable {
    let error: Error
    init(error: Error) { self.error = error }
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        throw error
    }
}

// MARK: - Tests

@Suite("AIService")
struct AIServiceTests {

    private func validResponseData(tasks: [(name: String, minutes: Int)]) -> Data {
        let taskJSON = tasks.map { "{\"name\":\"\($0.name)\",\"minutes\":\($0.minutes)}" }.joined(separator: ",")
        let innerEscaped = "{\"tasks\":[\(taskJSON)]}"
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let json = "{\"choices\":[{\"message\":{\"content\":\"\(innerEscaped)\"}}]}"
        return json.data(using: .utf8)!
    }

    @Test("buildTaskList parses valid response into TaskDefinitions")
    func parsesValidResponse() async throws {
        let mock = MockHTTPClient()
        mock.stubbedData = validResponseData(tasks: [("Shower", 20), ("Travel", 15)])

        let service = AIService(apiKey: "test-key", client: mock)
        let tasks = try await service.buildTaskList(
            templateName: "Going Out",
            defaultTasks: [TaskDefinition(name: "Shower", defaultDurationMinutes: 20)],
            answers: [QuestionAnswer(questionID: UUID(), questionText: "Shower?", selectedOptionLabel: "Yes", questionKind: .grooming)]
        )

        #expect(tasks.count == 2)
        #expect(tasks[0].name == "Shower")
        #expect(tasks[0].defaultDurationMinutes == 20)
        #expect(tasks[1].name == "Travel")
        #expect(tasks[1].defaultDurationMinutes == 15)
    }

    @Test("buildTaskList throws AIServiceError.badResponse on non-200 status")
    func throwsOnBadStatus() async throws {
        let mock = MockHTTPClient()
        mock.stubbedResponse = HTTPURLResponse(
            url: URL(string: "https://api.deepseek.com")!,
            statusCode: 401,
            httpVersion: nil,
            headerFields: nil
        )!
        mock.stubbedData = Data()

        let service = AIService(apiKey: "bad-key", client: mock)
        await #expect(throws: AIServiceError.self) {
            try await service.buildTaskList(templateName: "Test", defaultTasks: [], answers: [])
        }
    }

    @Test("buildTaskList throws on malformed inner JSON content")
    func throwsOnMalformedInnerJSON() async throws {
        let mock = MockHTTPClient()
        let json = "{\"choices\":[{\"message\":{\"content\":\"not json at all\"}}]}"
        mock.stubbedData = json.data(using: .utf8)!

        let service = AIService(apiKey: "key", client: mock)
        await #expect(throws: (any Error).self) {
            try await service.buildTaskList(templateName: "Test", defaultTasks: [], answers: [])
        }
    }

    @Test("buildTaskList throws AIServiceError.emptyChoices when choices array is empty")
    func throwsOnEmptyChoices() async throws {
        let mock = MockHTTPClient()
        let json = "{\"choices\":[]}"
        mock.stubbedData = json.data(using: .utf8)!

        let service = AIService(apiKey: "key", client: mock)
        await #expect(throws: AIServiceError.self) {
            try await service.buildTaskList(templateName: "Test", defaultTasks: [], answers: [])
        }
    }

    @Test("buildTaskList sends correct Authorization header")
    func sendsAuthHeader() async throws {
        let mock = MockHTTPClient()
        mock.stubbedData = validResponseData(tasks: [])

        let service = AIService(apiKey: "sk-test-123", client: mock)
        _ = try await service.buildTaskList(templateName: "Test", defaultTasks: [], answers: [])

        #expect(mock.capturedRequest?.value(forHTTPHeaderField: "Authorization") == "Bearer sk-test-123")
    }

    @Test("buildTaskList sends Content-Type application/json")
    func sendsContentType() async throws {
        let mock = MockHTTPClient()
        mock.stubbedData = validResponseData(tasks: [])

        let service = AIService(apiKey: "key", client: mock)
        _ = try await service.buildTaskList(templateName: "Test", defaultTasks: [], answers: [])

        #expect(mock.capturedRequest?.value(forHTTPHeaderField: "Content-Type") == "application/json")
    }

    @Test("buildTaskList propagates URLSession errors")
    func propagatesNetworkError() async throws {
        let networkError = URLError(.notConnectedToInternet)
        let errorClient = ErrorHTTPClient(error: networkError)

        let service = AIService(apiKey: "key", client: errorClient)
        await #expect(throws: URLError.self) {
            try await service.buildTaskList(templateName: "Test", defaultTasks: [], answers: [])
        }
    }
}
