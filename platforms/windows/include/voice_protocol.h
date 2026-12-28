#pragma once
// What the text service (or the pad) and NepTypeVoice.exe say to each other on the pipe. Every
// field is written byte by byte, little-endian, so 32-bit and 64-bit programs agree. No message
// holds text of the document or characters the person typed.
#include <array>
#include <cstdint>
#include <optional>
#include <string>

namespace neptype::voice {
inline constexpr std::uint16_t kProtocol = 1;
inline constexpr std::size_t kMessageLimit = 64 * 1024, kPhraseLimit = 16384;

using Token = std::array<std::uint8_t, 16>;
struct Rect { // physical screen pixels
    std::int32_t left = 0, top = 0, right = 0, bottom = 0;
    bool empty() const { return right <= left && bottom <= top; }
    bool operator==(const Rect& o) const { return left == o.left && top == o.top && right == o.right && bottom == o.bottom; }
};
enum class Type : std::uint16_t { hello = 1, start, stop, cancel, answer, result, ready, state, level, phrase };
enum class Kind : std::uint8_t { dictation, practice };
enum class State : std::uint8_t { asking, declined, getting_ready, listening, finishing, ended };
// Why a dictation ended.
enum class Reason : std::uint8_t {
    none, stopped, silence, nothing_heard, length_limit, time_limit, not_inserted, device_lost, no_microphone,
    microphone_busy, no_sound, low_memory, access_off, session_locked, replaced, switched_off, cancelled, failed, load_failed
};
inline constexpr std::uint8_t kLastState = static_cast<std::uint8_t>(State::ended);
inline constexpr std::uint8_t kLastReason = static_cast<std::uint8_t>(Reason::load_failed);

struct Message {
    Type type = Type::hello;
    Token token{};
    Kind kind = Kind::dictation;      // start
    Rect avoid{}, choice{};           // start: what to stay clear of; result: the caret and the transcript choice
    std::uint32_t phrase = 0;         // result, phrase
    bool yes = false;                 // answer: turn on; result: inserted; phrase: the length limit was reached
    State state = State::ended;       // state
    Reason reason = Reason::none;     // state
    std::int32_t code = 0;            // ready: 0, or why there is no voice typing; state: the library's code
    std::uint8_t level = 0;           // level: 0 to 100
    std::string text;                 // phrase: the transcript, UTF-8
};

namespace wire {
inline void put(std::string& out, std::uint32_t value, int bytes) { for (int i = 0; i < bytes; ++i) out.push_back(static_cast<char>(value >> (8 * i))); }
inline void put(std::string& out, const Rect& r) { for (const auto v : {r.left, r.top, r.right, r.bottom}) put(out, static_cast<std::uint32_t>(v), 4); }
struct Reader {
    const std::string& in; std::size_t at; bool ok = true;
    std::uint32_t take(int bytes) {
        if (in.size() - at < static_cast<std::size_t>(bytes)) { ok = false; at = in.size(); return 0; }
        std::uint32_t value = 0;
        for (int i = 0; i < bytes; ++i) value |= static_cast<std::uint32_t>(static_cast<unsigned char>(in[at++])) << (8 * i);
        return value;
    }
    Rect rect() { Rect r; for (auto* v : {&r.left, &r.top, &r.right, &r.bottom}) *v = static_cast<std::int32_t>(take(4)); return r; }
};
}

// version (2), type (2), length of the whole message (4), then the fields of its type.
inline std::string encode(const Message& m, std::uint16_t version = kProtocol) {
    using wire::put;
    std::string body;
    if (m.type != Type::hello && m.type != Type::ready) body.append(reinterpret_cast<const char*>(m.token.data()), m.token.size());
    switch (m.type) {
    case Type::hello: case Type::stop: case Type::cancel: break;
    case Type::start: put(body, static_cast<std::uint32_t>(m.kind), 1); put(body, m.avoid); break;
    case Type::answer: put(body, m.yes, 1); break;
    case Type::result: put(body, m.phrase, 4); put(body, m.yes, 1); put(body, m.avoid); put(body, m.choice); break;
    case Type::ready: put(body, static_cast<std::uint32_t>(m.code), 4); break;
    case Type::state: put(body, static_cast<std::uint32_t>(m.state), 1); put(body, static_cast<std::uint32_t>(m.reason), 1); put(body, static_cast<std::uint32_t>(m.code), 4); break;
    case Type::level: put(body, m.level, 1); break;
    case Type::phrase: put(body, m.phrase, 4); put(body, m.yes, 1); body += m.text; break;
    }
    std::string out;
    put(out, version, 2); put(out, static_cast<std::uint32_t>(m.type), 2); put(out, static_cast<std::uint32_t>(body.size() + 8), 4);
    return out + body;
}
// The version a message states, for the one answer an older or newer program can still be given.
inline std::uint16_t version_of(const std::string& in) { wire::Reader r{in, 0}; const auto v = r.take(2); return r.ok ? static_cast<std::uint16_t>(v) : 0; }
// Nothing for a message that is not exactly one of these: the pipe is then closed.
inline std::optional<Message> decode(const std::string& in) {
    if (in.size() > kMessageLimit) return std::nullopt;
    wire::Reader r{in, 0};
    if (r.take(2) != kProtocol) return std::nullopt;
    const auto type = r.take(2), length = r.take(4);
    if (!r.ok || length != in.size() || type < 1 || type > static_cast<std::uint32_t>(Type::phrase)) return std::nullopt;
    Message m; m.type = static_cast<Type>(type);
    if (m.type != Type::hello && m.type != Type::ready) for (auto& byte : m.token) byte = static_cast<std::uint8_t>(r.take(1));
    const auto flag = [&](std::uint32_t last) { const auto v = r.take(1); if (v > last) r.ok = false; return v; };
    switch (m.type) {
    case Type::hello: case Type::stop: case Type::cancel: break;
    case Type::start: m.kind = static_cast<Kind>(flag(1)); m.avoid = r.rect(); break;
    case Type::answer: m.yes = flag(1) != 0; break;
    case Type::result: m.phrase = r.take(4); m.yes = flag(1) != 0; m.avoid = r.rect(); m.choice = r.rect(); break;
    case Type::ready: m.code = static_cast<std::int32_t>(r.take(4)); break;
    case Type::state: m.state = static_cast<State>(flag(kLastState)); m.reason = static_cast<Reason>(flag(kLastReason)); m.code = static_cast<std::int32_t>(r.take(4)); break;
    case Type::level: m.level = static_cast<std::uint8_t>(flag(100)); break;
    case Type::phrase: m.phrase = r.take(4); m.yes = flag(1) != 0; if (r.ok) { m.text = in.substr(r.at); r.at = in.size(); } break;
    }
    if (!r.ok || r.at != in.size()) return std::nullopt;
    return m;
}

// Text that may be shown or inserted: UTF-8 without control characters, not empty, not too long.
inline bool valid_phrase(const std::string& text) {
    if (text.empty() || text.size() > kPhraseLimit) return false;
    for (std::size_t i = 0; i < text.size();) {
        const auto byte = static_cast<unsigned char>(text[i++]);
        char32_t point = byte, least = 0; int more = 0;
        if (byte >= 0xc2 && byte <= 0xdf) { point = byte & 0x1f; more = 1; least = 0x80; }
        else if (byte >= 0xe0 && byte <= 0xef) { point = byte & 0x0f; more = 2; least = 0x800; }
        else if (byte >= 0xf0 && byte <= 0xf4) { point = byte & 7; more = 3; least = 0x10000; }
        else if (byte >= 0x80) return false;
        while (more--) {
            if (i == text.size() || (static_cast<unsigned char>(text[i]) & 0xc0) != 0x80) return false;
            point = (point << 6) | (static_cast<unsigned char>(text[i++]) & 0x3f);
        }
        if (point < least || point > 0x10ffff || (point >= 0xd800 && point <= 0xdfff)) return false;
        if (point < 0x20 || (point >= 0x7f && point <= 0x9f)) return false;
    }
    return true;
}
}
