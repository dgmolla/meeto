import Foundation

/// The mail Send feedback opens: a `mailto:` to the support address, with a subject and the note as its body.
/// Percent-encoding comes from URLComponents, so line breaks and `&` in the note reach the mail intact.
public enum FeedbackMail {
    public static func url(to address: String, subject: String, body: String) -> URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = address
        parts.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        return parts.url
    }
}
