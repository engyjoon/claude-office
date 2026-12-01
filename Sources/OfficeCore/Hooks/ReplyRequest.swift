import Foundation

/// 응답이 사용자의 답을 바라며 끝났는지 어림합니다 (M6(4), 설계서 §6.2 "답변 필요").
///
/// `Stop` 훅의 `last_assistant_message`에서 마지막 문단만 봅니다. 본문은 판정에만 쓰고 저장하지 않습니다.
/// - 마지막 문장이 물음표(`?`, `？`)로 끝나면 질문 ("A안과 B안 중 어느 쪽으로 할까요?")
/// - 마지막 문단에 결정·답을 바라는 말이 있으면 ("골라 주세요", "정해 주세요", "할까요", "Should I …")
/// 답을 기다리지 않는 맺음말은 빼고 봅니다 (2026-12-01, 응답 끝에 흔히 붙어 "?"가 잘못 뜸):
/// - "화면에서 확인해 주세요"처럼 확인만 부탁하는 말
/// - 조건이 붙은 "알려 주세요"·"말씀해 주세요"·"let me know" ("문제가 있으면 알려 주세요", "Let me know if you'd like …")
/// - 인사처럼 묻는 말 ("더 궁금한 점 있으신가요?", "Anything else?")
/// 데스크톱 세션은 데스크톱 앱의 응답 요약(`ResidentSession.replyRequest`)이 오면 그 판정을 따릅니다.
public enum ReplyRequest {
    /// 마지막 문단에서 보는 최대 글자 수 (끝에서부터)
    static let tailLength = 240

    /// 결정·답을 바라는 말 (소문자로 비교)
    static let phrases = [
        "골라 주세요", "골라주세요", "정해 주세요", "정해주세요", "답해 주세요", "답해주세요",
        "선택해 주세요", "선택해주세요", "결정해 주세요", "결정해주세요", "주시겠어요",
        "할까요", "될까요", "드릴까요", "볼까요", "갈까요",
        "should i ", "would you like", "do you want me to", "which option", "let me know which",
    ]

    /// 답을 바라지만 조건이 붙으면 맺음말이 되는 말 ("필요하면 알려 주세요")
    static let softPhrases = ["알려 주세요", "알려주세요", "말씀해 주세요", "말씀해주세요", "let me know"]

    /// 조건을 다는 말: 이것이 있는 문장의 `softPhrases`는 맺음말로 봄
    static let conditions = [
        "있으면", "있다면", "있으시면", "필요하면", "필요하시면", "원하면", "원하시면", "궁금하면", "궁금하시면", "생기면",
        "if you", "if there", "if anything", "if you'd", "if you’d",
    ]

    /// 인사처럼 묻는 말: 마지막 문장이 이것을 담고 물음표로 끝나도 답변 필요로 보지 않음
    static let courtesyQuestions = [
        "궁금한 점", "궁금하신 점", "더 필요한", "더 필요하신", "다른 질문", "더 도와", "anything else", "any questions", "any other questions",
    ]

    public static func asksUser(_ message: String?) -> Bool {
        guard let message, let paragraph = lastParagraph(message) else { return false }
        let sentences = sentences(of: paragraph)
        if let last = sentences.last, last.hasSuffix("?") || last.hasSuffix("？") {
            let lower = last.lowercased()
            if !courtesyQuestions.contains(where: lower.contains) { return true }
        }
        return sentences.contains { sentence in
            let lower = sentence.lowercased()
            if phrases.contains(where: lower.contains) { return true }
            return softPhrases.contains(where: lower.contains) && !conditions.contains(where: lower.contains)
        }
    }

    /// 문장 끝에 붙는 꾸밈 (마크다운 강조·괄호·따옴표·공백)
    static let trailingNoise = CharacterSet(charactersIn: "*_`~)]」』\"'”’ ").union(.whitespacesAndNewlines)

    /// 문단을 문장으로 나눔 (줄바꿈, `.`·`!`·`?`·`。` 뒤 공백). 문장 끝 꾸밈은 걷어 냄.
    static func sentences(of paragraph: String) -> [String] {
        var result: [String] = []
        var current = ""
        for character in paragraph {
            let ended = current.trimmingCharacters(in: trailingNoise).last.map { ".!?？。".contains($0) } ?? false
            if character.isNewline || (character == " " && ended) {
                result.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        result.append(current)
        return result
            .map { $0.trimmingCharacters(in: trailingNoise) }
            .filter { !$0.isEmpty }
    }

    /// 마지막 문단 (빈 줄로 나눔, 코드 블록 울타리는 건너뜀). 끝에서 `tailLength`자까지.
    static func lastParagraph(_ message: String) -> String? {
        let paragraphs = message
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("```") }
        guard let last = paragraphs.last else { return nil }
        return String(last.suffix(tailLength))
    }
}
