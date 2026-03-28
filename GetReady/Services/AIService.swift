import Foundation

// MARK: - HTTPClient protocol (enables test injection)

protocol HTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPClient {}

// MARK: - Errors

enum AIServiceError: Error, LocalizedError, Equatable {
    case badResponse(statusCode: Int)
    case emptyChoices
    case invalidJSON(String)

    var errorDescription: String? {
        switch self {
        case .badResponse(let code): "Server returned status \(code)"
        case .emptyChoices: "AI returned no response"
        case .invalidJSON(let detail): "Could not parse AI response: \(detail)"
        }
    }
}

// MARK: - Service

actor AIService {
    private let apiKey: String
    private let client: HTTPClient
    private let endpoint = URL(string: "https://api.deepseek.com/chat/completions")!

    init(apiKey: String, client: HTTPClient = URLSession.shared) {
        self.apiKey = apiKey
        self.client = client
    }

    func buildTaskList(
        templateName: String,
        defaultTasks: [TaskDefinition],
        answers: [QuestionAnswer]
    ) async throws -> [TaskDefinition] {
        let request = try buildRequest(
            systemPrompt: systemPrompt,
            userMessage: userMessage(templateName: templateName, defaultTasks: defaultTasks, answers: answers)
        )
        let (data, response) = try await client.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIServiceError.badResponse(statusCode: -1)
        }
        guard http.statusCode == 200 else {
            throw AIServiceError.badResponse(statusCode: http.statusCode)
        }
        return try parseTaskList(from: data)
    }

    // MARK: - Private

    private var systemPrompt: String {
        """
        You are a scheduling assistant for a time management app called GetReady.
        Given a preparation template and the user's answers, return a JSON object with a "tasks" array.
        Each task has a "name" (string) and "minutes" (integer, minimum 1).
        Order tasks from first to last in execution order, ending with travel or departure.
        Include only tasks appropriate for the user's answers. Adjust durations based on the selected options.
        Return ONLY valid JSON, no other text.
        """
    }

    private func userMessage(
        templateName: String,
        defaultTasks: [TaskDefinition],
        answers: [QuestionAnswer]
    ) -> String {
        let defaultsStr = defaultTasks
            .map { "\($0.name) (\($0.defaultDurationMinutes) min)" }
            .joined(separator: ", ")
        let answersStr = answers
            .map { "- \($0.questionText): \($0.selectedOptionLabel)" }
            .joined(separator: "\n")
        return """
        Template: \(templateName)
        Default tasks: \(defaultsStr)

        User's answers:
        \(answersStr)

        Return the task list as JSON: {"tasks": [{"name": "Task name", "minutes": 15}]}
        """
    }

    private func buildRequest(systemPrompt: String, userMessage: String) throws -> URLRequest {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body = DeepSeekRequest(
            model: "deepseek-chat",
            messages: [
                DeepSeekRequest.Message(role: "system", content: systemPrompt),
                DeepSeekRequest.Message(role: "user", content: userMessage),
            ],
            response_format: DeepSeekRequest.ResponseFormat(type: "json_object"),
            max_tokens: 500
        )
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    private func parseTaskList(from data: Data) throws -> [TaskDefinition] {
        let outer = try JSONDecoder().decode(DeepSeekResponse.self, from: data)
        guard let choice = outer.choices.first else {
            throw AIServiceError.emptyChoices
        }
        guard let innerData = choice.message.content.data(using: .utf8) else {
            throw AIServiceError.invalidJSON("content is not valid UTF-8")
        }
        do {
            let taskList = try JSONDecoder().decode(TaskListResponse.self, from: innerData)
            return taskList.tasks.map {
                TaskDefinition(name: $0.name, defaultDurationMinutes: max(1, $0.minutes))
            }
        } catch {
            throw AIServiceError.invalidJSON(error.localizedDescription)
        }
    }
}

// MARK: - Private Codable types

private struct DeepSeekRequest: Encodable {
    let model: String
    let messages: [Message]
    let response_format: ResponseFormat
    let max_tokens: Int

    struct Message: Encodable {
        let role: String
        let content: String
    }

    struct ResponseFormat: Encodable {
        let type: String
    }
}

private struct DeepSeekResponse: Decodable {
    let choices: [Choice]

    struct Choice: Decodable {
        let message: Message

        struct Message: Decodable {
            let content: String
        }
    }
}

private struct TaskListResponse: Decodable {
    let tasks: [TaskItem]

    struct TaskItem: Decodable {
        let name: String
        let minutes: Int
    }
}
