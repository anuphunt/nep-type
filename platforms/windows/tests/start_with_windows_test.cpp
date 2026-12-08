// Start with Windows: the Run entry's command line, recognising a sign-in
// start, and reading Task Manager's on/off switch. The registry calls are
// checked on Windows by installer/verify.ps1.
#include "start_with_windows.hpp"
#include <cstdio>

using namespace neptype::startup;

static int failures = 0;
static void check(bool ok, const char* name) {
    if (!ok) { std::printf("FAIL %s\n", name); ++failures; }
}

int main() {
    check(command(L"C:\\Program Files\\NepType\\NepType.exe") == L"\"C:\\Program Files\\NepType\\NepType.exe\" --background",
          "Run entry quotes a path with spaces");
    check(command(L"C:\\Program Files\\NepType preview परीक्षण\\NepType.exe") ==
              L"\"C:\\Program Files\\NepType preview परीक्षण\\NepType.exe\" --background",
          "Run entry keeps a Devanagari folder name");

    check(isBackgroundLaunch(L"--background"), "sign-in start");
    check(isBackgroundLaunch(L"  --background  "), "sign-in start with spaces");
    check(isBackgroundLaunch(L"--other\t--background"), "sign-in start after another argument");
    check(!isBackgroundLaunch(L""), "plain start");
    check(!isBackgroundLaunch(L"--backgrounds"), "longer argument is not a sign-in start");
    check(!isBackgroundLaunch(L"x--background"), "argument must match exactly");
    check(!isBackgroundLaunch(L"\"C:\\notes --background.txt\""), "quoted file name is not a sign-in start");

    const unsigned char on[] = {0x02, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0};
    const unsigned char onAgain[] = {0x06, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0};
    const unsigned char off[] = {0x03, 0, 0, 0, 0x10, 0x20, 0x30, 0x40, 0x50, 0x60, 0x70, 0x01};
    check(approvedByWindows(nullptr, 0), "no Task Manager record means on");
    check(approvedByWindows(on, sizeof(on)), "Task Manager on");
    check(approvedByWindows(onAgain, sizeof(onAgain)), "Task Manager on after being turned back on");
    check(!approvedByWindows(off, sizeof(off)), "Task Manager off");

    if (failures) return 1;
    std::printf("start with windows: all checks passed\n");
    return 0;
}
