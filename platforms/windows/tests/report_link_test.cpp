// The "Wrong word?" link: the word, as the pad shows it, and nothing before #.
#include "report_link.hpp"
#include <cassert>
#include <iostream>

using namespace neptype::report;

int main() {
    const auto full = link({"jharna", "झर्न", "म झर्न", {"झर्न", "झरना", "jharna", "a", "b", "c", "d", "e"}}, 0, "0.1.6-preview.1");
    assert(full == "https://neptype.com/report/#platform=windows&mode=mixed&version=0.1.6-preview.1&typed=jharna"
                   "&gave=%E0%A4%9D%E0%A4%B0%E0%A5%8D%E0%A4%A8&choice=%E0%A4%9D%E0%A4%B0%E0%A4%A8%E0%A4%BE"
                   "&choice=a&choice=b&choice=c&choice=d&sentence=%E0%A4%AE%20%E0%A4%9D%E0%A4%B0%E0%A5%8D%E0%A4%A8");
    assert(link({}, 2, "dev") == "https://neptype.com/report/#platform=windows&mode=all&version=dev");
    assert(link({"a&b=c#d", "", "", {}}, 0, "").find("typed=a%26b%3Dc%23d") != std::string::npos);

    // The words the pad uses go with a word, built-in ones (0) too, and never without one.
    const Word na{"na", "न", "", {}};
    assert(link(na, 0, "dev", 42) == "https://neptype.com/report/#platform=windows&mode=mixed&version=dev&words=42&typed=na&gave=%E0%A4%A8");
    assert(link(na, 0, "dev", 0).find("&words=0&") != std::string::npos);
    assert(link({}, 2, "dev", 42) == link({}, 2, "dev"));
    assert(link(na, 0, "dev", std::nullopt).find("words") == std::string::npos); // the engine is not loaded

    std::string lengthy; // Windows would not open a link this long, so the sentence is left out.
    for (int i = 0; i < 250; ++i) lengthy += "न";
    assert(link({"na", "न", lengthy, {}}, 0, "dev") == link({"na", "न", "", {}}, 0, "dev"));

    // The same word twice, spelled differently by choice.
    const std::vector<std::wstring> pani{L"पनि", L"पानी", L"pani"};
    assert(shown(L"ma pani pani", 3, L"म पनि पानी", pani).gave == L"पनि");
    const auto second = shown(L"ma pani pani.", 8, L"म पनि पानी।", pani);
    assert(second.gave == L"पानी" && second.sentence == L"म पनि पानी");
    assert(shown(L"\"pani\"", 1, L"\"pani\"", pani).gave == L"pani");
    // Only its own sentence is offered, and not when it is too long.
    assert(shown(L"mero ghar. pani\rpheri", 11, L"मेरो घर। पनि\rफेरि", pani).sentence == L"पनि");
    assert(shown(L"pani", 0, L"पनि" + std::wstring(400, L'x'), pani).sentence.empty());
    assert(shown(L"pani", 0, L"", pani).gave == L"पनि" && shown(L"", 0, L"", {}).gave.empty());
    std::cout << "report link: all checks passed\n";
}
