// Portable appearance checks: preference store, defaults/migration, palettes, contrast and
// high-contrast override. Runs with tests/run.sh on every host and with CTest on Windows.
#include "appearance.h"
#include <cassert>
#include <cstdio>
#include <chrono>
#include <fstream>
#include <iostream>

namespace fs = std::filesystem;
using namespace neptype::appearance;

static void write_file(const fs::path& path, const char* text) {
    std::ofstream out(path, std::ios::binary); out << text;
}
static void clean(const fs::path& root) { std::error_code error; fs::remove_all(root, error); }

static fs::path fresh_root(const char* name) {
    const auto root = fs::temp_directory_path() / (std::string("neptype-appearance-") + name + "-" + std::to_string(std::chrono::steady_clock::now().time_since_epoch().count()));
    clean(root); fs::create_directories(root); return root;
}

int main() {
    assert(std::string(to_string(Preference::system)) == "system");
    assert(parse("light") == Preference::light && parse("dark\n") == Preference::dark && parse("system") == Preference::system);
    assert(!parse("sepia") && !parse("") && !parse("lights"));
    assert(resolved_dark(Preference::system, true) && !resolved_dark(Preference::system, false));
    assert(resolved_dark(Preference::dark, false) && !resolved_dark(Preference::light, true));
    assert(state_text(Preference::light, true).second == L"Always light on this device");
    assert(state_text(Preference::dark, false).first == L"Dark");
    assert(state_text(Preference::system, true).second == L"Following this device (dark now)");
    assert(state_text(Preference::system, false).second == L"Following this device (light now)");

    const auto light = light_palette(), dark = dark_palette();
    assert(light.background == color(0xF4, 0xF4, 0xF2) && light.ink == color(0x1D, 0x1D, 0x1C));
    assert(light.crimson == color(0xDC, 0x14, 0x3C) && light.emblem == color(0xFF, 0xFF, 0xFF));
    assert(dark.background == color(0x1E, 0x1E, 0x1E) && dark.ink == color(0xE8, 0xE8, 0xE8));
    assert(dark.crimson == color(0x7A, 0x11, 0x29) && dark.emblem == color(0xF3, 0xE4, 0xE7));
    assert(light.faint == color(0x6F, 0x6F, 0x69) && dark.faint == color(0x9A, 0x9A, 0x9A));
    assert(alpha(light.hairline) == 18 && alpha(dark.hairline) == 18);
    assert(red(dark.hairline) == 255 && green(dark.hairline) == 255 && blue(dark.hairline) == 255);
    assert(red(dark.press_highlight) == 255 && alpha(dark.press_highlight) == 60);
    assert(required_contrast(light) && required_contrast(dark));
    // Voice practice uses the brand blue with on-accent text for its primary button.
    assert(contrast_ratio(light.on_accent, light.brand_blue) >= 4.5);
    assert(contrast_ratio(dark.on_accent, dark.brand_blue) >= 4.5);
    assert(contrast_ratio(color(0, 0, 0), color(255, 255, 255)) > 20.9);
    assert(contrast_ratio(color(0x7A, 0x11, 0x29), dark.background) < 2.0); // decorative dim night knob
    assert(contrast_ratio(light.crimson, light.background) >= 3.0);

    const auto hc = contrast_palette(color(0, 0, 0), color(255, 255, 255), color(0, 120, 215), color(255, 255, 255));
    assert(hc.high_contrast && hc.background == color(0, 0, 0) && hc.ink == color(255, 255, 255));
    assert(hc.accent == color(0, 120, 215) && hc.on_accent == color(255, 255, 255));
    // The focus ring touches the selected pill, so the two must not share a colour.
    assert(hc.ring == hc.ink && hc.ring != hc.crimson && hc.ring != hc.accent);
    const auto system = resolve(Preference::system, true, false);
    assert(system.dark && system.palette.is_dark && system.palette.crimson == dark.crimson);
    const auto forced_light = resolve(Preference::light, true, false);
    assert(!forced_light.dark && !forced_light.palette.is_dark);
    const auto forced_dark = resolve(Preference::dark, false, false);
    assert(forced_dark.dark && forced_dark.palette.is_dark);
    const auto overridden = resolve(Preference::light, false, true, color(0, 0, 0), color(255, 255, 255), color(0, 120, 215), color(255, 255, 255));
    assert(overridden.high_contrast && overridden.palette.high_contrast && overridden.preference == Preference::light);
    assert(!overridden.palette.is_dark);
    assert(system_dark_from_setting(true, 0) && !system_dark_from_setting(true, 1) && !system_dark_from_setting(false, 0));

    const auto fresh = fresh_root("fresh");
    assert(!existing_install(fresh));
    assert(read_preference(fresh) == Preference::system);
    { std::ifstream in(fresh / L"appearance"); std::string saved; in >> saved; assert(saved == "system"); }
    assert(write_preference(fresh, Preference::light) && read_stored(fresh) == Preference::light && read_preference(fresh) == Preference::light);
    write_file(fresh / L"appearance", "sepia\n");
    assert(read_preference(fresh) == Preference::system);
    clean(fresh);

    for (const auto* name : {L"draft.txt", L"mode", L"guide", L"learned.json", L"spellings.tsv"}) {
        const auto root = fresh_root("existing");
        write_file(root / name, "old");
        assert(existing_install(root));
        assert(read_preference(root) == Preference::dark);
        { std::ifstream in(root / L"appearance"); std::string saved; in >> saved; assert(saved == "dark"); }
        assert(write_preference(root, Preference::light) && read_preference(root) == Preference::light);
        clean(root);
    }
    const auto empty = fresh_root("empty");
    write_file(empty / L"appearance", "bogus");
    assert(read_preference(empty) == Preference::system);
    clean(empty);

    std::cout << "Windows appearance store, palettes, contrast and high-contrast checks passed\n";
}
