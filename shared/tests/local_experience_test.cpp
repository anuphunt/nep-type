#include "../cpp/local_experience.hpp"
#include <cassert>
#include <iostream>
int main(){
    auto path=std::filesystem::temp_directory_path()/"neptype-product-state-test";
    std::filesystem::remove_all(path);
    neptype::LocalExperience first(path);
    first.source="private draft";first.guide_seen=true;
    assert(first.learned().empty()&&first.earlier_spellings().empty()&&first.save());
    // The engine's table is stored as it is given and read back unchanged.
    const std::string table="{\"v\":1,\"spellings\":{\"pani\":{\"t\":1800000000,\"words\":{\"पानी\":200}}}}";
    assert(first.store_learned(table));
    neptype::LocalExperience restored(path);
    assert(restored.source==first.source&&restored.guide_seen&&restored.learned()==table);
    // Saving the draft leaves the table alone, also one this version cannot read.
    assert(restored.store_learned("{\"v\":2}")&&restored.save()&&neptype::LocalExperience(path).learned()=="{\"v\":2}");
    // Spellings an earlier version saved are offered for the engine to take over, and stay
    // on disk until the caller says the table holds them.
    {std::ofstream old(path/"spellings.tsv",std::ios::binary);old<<"Pani\tपानी\nprivate@example.com\tprivate\nbad row\noffice\toffice\n";}
    const neptype::LocalExperience earlier(path);
    assert(earlier.earlier_spellings()=="{\"office\":\"office\",\"pani\":\"पानी\"}");
    assert(restored.save()&&std::filesystem::exists(path/"spellings.tsv"));
    restored.forget_earlier_spellings();
    assert(!std::filesystem::exists(path/"spellings.tsv")&&restored.earlier_spellings().empty());
    restored.source="";assert(restored.save()&&restored.store_learned(""));
    neptype::LocalExperience empty(path);assert(empty.source.empty()&&empty.learned().empty());
    std::filesystem::remove_all(path);
    std::cout<<"PASS: native local draft, learned table and earlier spellings\n";
}
