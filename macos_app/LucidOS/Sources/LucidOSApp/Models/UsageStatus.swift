// Session usage estimate for the dashboard. Token counts come from
// ProviderResponse.usage on the backend; cost estimation is a later sprint.

import Foundation

struct UsageStatus: Codable, Equatable {
    var requestsThisSession: Int
    var promptTokens: Int
    var completionTokens: Int
    var lastError: String?

    static let empty = UsageStatus(
        requestsThisSession: 0,
        promptTokens: 0,
        completionTokens: 0,
        lastError: nil
    )

    var summary: String {
        "\(requestsThisSession) requests · \(promptTokens + completionTokens) tokens"
    }
}
