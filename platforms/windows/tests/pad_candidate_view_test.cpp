#include "pad_candidate_view.hpp"
#include <cassert>

int main() {
    using List = std::vector<std::string>;
    const List five{"पनि","पानी","अप्नी","पाइन","pani"};
    // A wide row shows every choice; a narrow one keeps the first that fit plus the original.
    assert((neptype::visible_pad_candidates(five,"pani",{80,80,80,80,80},1000) == five));
    assert((neptype::visible_pad_candidates(five,"pani",{80,80,80,80,80},260) == List{"पनि","पानी","pani"}));
    assert((neptype::visible_pad_candidates({"पानी","pani"},"pani",{80,80},1000) == List{"पानी","pani"}));
    // An original ranked first stays first.
    assert((neptype::visible_pad_candidates({"pani","पानी","पनि","पाइन"},"pani",{80,80,80,80},260) == List{"pani","पानी","पनि"}));
    // Too narrow for anything: the original alone, never an empty row.
    assert((neptype::visible_pad_candidates(five,"pani",{80,80,80,80,80},50) == List{"pani"}));
    assert((neptype::visible_pad_candidates({"पानी"},"pani",{80},50) == List{"पानी"}));
    // Never more than Ctrl+1 to Ctrl+9, and the original keeps the last slot.
    List many; std::vector<int> narrow;
    for (int i = 0; i < 12; ++i) { many.push_back("w" + std::to_string(i)); narrow.push_back(10); }
    many.push_back("pani"); narrow.push_back(10);
    const auto capped = neptype::visible_pad_candidates(many,"pani",narrow,10000);
    assert(capped.size() == neptype::kMaxPadCandidates && capped.back() == "pani" && capped[7] == "w7");

    neptype::PadCandidateView row{42,L"ma pani",3,7,3,4,true};
    assert(row.matches(42,L"ma pani",3,7));
    assert(!row.matches(43,L"ma pani",3,7)); // a newer lookup is pending
    assert(!row.matches(42,L"ma mero",3,7)); // text changed before notification
    assert(!row.matches(42,L"ma pani",0,0)); // same text, a different token
    assert(!row.matches(42,L"ma pani",7,7)); // selection changed within same token
    row.ready=false;
    assert(!row.matches(42,L"ma pani",3,7));
    row.ready=true; row.selectionStart=0;
    assert(!row.matches(42,L"ma pani",0,7)); // multiple words selected
    row.selectionStart=3; row.tokenStart=-1;
    assert(!row.matches(42,L"ma pani",3,7)); // no active token
    row.tokenStart=3; row.tokenLength=0;
    assert(!row.matches(42,L"ma pani",3,7));
}
